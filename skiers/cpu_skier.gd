class_name CpuSkier
extends Node3D
## A CPU racer that follows the track centreline with its own lane offset.
## It uses the same gravity, friction and drag as the player, but no physics
## body, so eight of them cost almost nothing and simulate() can also be run
## in a loop to work out finish times after the player is done.

## Multiplied with the painted skin.
const SKIN_TONES: Array[Color] = [
	Color(1.0, 1.0, 1.0), Color(1.08, 1.06, 1.04), Color(0.72, 0.62, 0.55), Color(0.92, 0.86, 0.80), Color(0.48, 0.40, 0.36)]

const LOOK_AHEAD := 55.0
const SKIER_WIDTH := 1.5
const LANE_SPEED := 4.5       ## Max sideways speed in m/s.

var entry: RaceEntry
var skill := 0.8              ## 0..1 after the difficulty multiplier.
var progress := 0.0
var lane := 0.0
var speed := 0.0
var pace := 1.0               ## Gentle catch-up factor set by the race manager.
var mistakes_left := 0
var leave_tracks := true     ## Off while results are being fast-forwarded.

var _track: Track
var _phase := 0.0
var _home_lane := 0.0
var _lane_velocity := 0.0
var _wobble := 0.0            ## Seconds left of a mistake.
var _next_mistake := 0.0
var _tuck := 0.0
var _air_height := NAN       ## World height while flying off a jump, else NAN.
var _air_speed := 0.0
var _rng := RandomNumberGenerator.new()

@onready var visual: SkierVisual = $Visual
@onready var tracks: SkiTracks = $SkiTracks


func setup(track: Track, info: Dictionary, s: float, start_lane: float, skill_scale: float, seed_value: int, number := 2) -> void:
	_track = track
	_rng.seed = seed_value
	entry = RaceEntry.create(info.name, info.country, info.code)
	skill = clampf(float(info.skill) * skill_scale + _rng.randf_range(-0.02, 0.02), 0.3, 1.0)
	progress = s
	lane = start_lane
	_phase = _rng.randf() * 1000.0
	_home_lane = _rng.randf_range(-0.45, 0.45) * track.data.half_width
	# Weak skiers make up to three small mistakes per race, strong ones up to one.
	mistakes_left = _rng.randi_range(0, 1 if skill > 0.85 else 3)
	_schedule_mistake()
	visual.build(info.color, number, SKIN_TONES[number % SKIN_TONES.size()])
	_apply_transform(0.0)
	reset_physics_interpolation()


## One fixed step. others = every CpuSkier in the race. player_* may be NAN.
func simulate(delta: float, others: Array[CpuSkier], player_s := NAN, player_lane := NAN) -> void:
	_update_speed(delta)
	_update_lane(delta, others, player_s, player_lane)
	var before := progress
	progress += speed * delta
	_update_air(before, delta)
	_apply_transform(delta)


func _update_speed(delta: float) -> void:
	# Corner speed: v² * curvature must stay below what the edges can hold.
	var curve_ahead := maxf(absf(_track.curvature_at(progress + 12.0)),
			absf(_track.curvature_at(progress + speed * 1.1)))
	var side_limit := lerpf(5.0, 10.0, skill) * lerpf(0.4, 1.0, _track.data.grip)
	var corner_speed := sqrt(side_limit / maxf(curve_ahead, 0.0005))

	var accel := SkiPhysics.GRAVITY * _track.grade_at(progress)
	var braking := 0.0
	if progress > _track.finish_progress:
		braking = 0.7
	elif speed > corner_speed:
		braking = clampf((speed - corner_speed) * 0.25, 0.0, 0.8)
	# Skill decides how much of the race is spent in a clean tuck.
	var tuck_target := skill if braking == 0.0 and _wobble <= 0.0 else 0.0
	_tuck = move_toward(_tuck, tuck_target, delta * 2.0)
	accel -= SkiPhysics.resistance(speed, _tuck) / pace + braking * SkiPhysics.BRAKE_DECEL
	if speed < SkiPhysics.PUSH_MAX_SPEED and braking == 0.0:
		accel += SkiPhysics.PUSH_ACCEL
	if _wobble > 0.0:
		_wobble -= delta
		accel -= 2.5
	elif mistakes_left > 0 and progress > _next_mistake:
		mistakes_left -= 1
		_wobble = _rng.randf_range(0.6, 1.4)
		_schedule_mistake()
	speed = maxf(0.0, speed + accel * delta)


func _update_lane(delta: float, others: Array[CpuSkier], player_s: float, player_lane: float) -> void:
	var limit := _track.data.half_width - 1.8
	# Slow drift around a personal line, so the pack does not move in single file.
	var target := _home_lane + sin(progress * 0.018 + _phase) * limit * 0.3

	# Overtake: move beside a slower skier in the way instead of through them.
	for o in others:
		if o != self:
			target = _pass_target(target, o.progress, o.lane, o.speed, limit)
	if not is_nan(player_s):
		target = _pass_target(target, player_s, player_lane, 0.0, limit)

	# Hazards last, because missing a rock matters more than anything above.
	for h in _track.hazards:
		var ahead: float = h.s - progress
		if ahead < -2.0 or ahead > LOOK_AHEAD:
			continue
		var clear: float = h.radius + SKIER_WIDTH
		if absf(target - h.lane) < clear:
			var side := 1.0 if lane >= h.lane else -1.0
			if absf(h.lane + side * clear) > limit:
				side = -side
			target = h.lane + side * clear

	target = clampf(target, -limit, limit)
	var wanted := clampf((target - lane) * 1.6, -LANE_SPEED, LANE_SPEED)
	wanted *= clampf(speed / 8.0, 0.0, 1.0)
	_lane_velocity = move_toward(_lane_velocity, wanted, 9.0 * delta)
	lane = clampf(lane + _lane_velocity * delta, -limit, limit)


func _pass_target(target: float, s: float, other_lane: float, other_speed: float, limit: float) -> float:
	var ahead := s - progress
	if ahead < -1.5 or ahead > 14.0 or absf(lane - other_lane) > SKIER_WIDTH * 1.5:
		return target
	if ahead > 3.0 and other_speed > speed:
		return target
	var side := 1.0 if lane >= other_lane else -1.0
	if absf(other_lane + side * SKIER_WIDTH * 1.4) > limit:
		side = -side
	return other_lane + side * SKIER_WIDTH * 1.4


## Leave the snow at a jump lip and fly a real arc until the ground returns.
func _update_air(before: float, delta: float) -> void:
	if is_nan(_air_height):
		for lip in _track.jump_marks:
			if before < lip and progress >= lip:
				_air_height = _track.point_at(lip, lane).y
				_air_speed = _track.direction_at(lip - 5.0).y * speed
		return
	_air_speed -= SkiPhysics.GRAVITY * delta
	_air_height += _air_speed * delta
	if _air_height <= _track.point_at(progress, lane).y:
		_air_height = NAN


func _schedule_mistake() -> void:
	var left := maxf(_track.finish_progress - progress, 100.0)
	_next_mistake = progress + _rng.randf_range(0.15, 0.6) * left


func _apply_transform(delta: float) -> void:
	position = _track.point_at(progress, lane)
	var flying := not is_nan(_air_height)
	if flying:
		position.y = maxf(position.y, _air_height)
	var f := _track.direction_at(progress)
	var drift := atan2(_lane_velocity, maxf(speed, 4.0))
	rotation = Vector3(asin(clampf(f.y, -1.0, 1.0)), atan2(-f.x, -f.z) - drift, 0.0)
	if delta > 0.0:
		var lean := -_track.curvature_at(progress) * speed * speed * 0.05 - _lane_velocity * 0.08
		if _wobble > 0.0:
			lean += sin(_wobble * 18.0) * 0.25
		visual.pose(clampf(lean, -0.7, 0.7), _tuck)
		if leave_tracks:
			tracks.mark(position, basis.x, not flying)
