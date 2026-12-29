class_name PlayerSkier
extends CharacterBody3D
## Player movement and crash detection. Root of player_skier.tscn.
## Origin is at the feet; the skier faces -Z when rotation.y is 0.

signal crashed(reason: String)
signal stumbled(reason: String)
signal landed(impact: float)
signal jumped
signal launched

enum Mode { WAITING, RACING, COASTING, CRASHED }

@export_group("Edging")
@export var edge_on := 2.1              ## Edge angle gained per second. 1 = full edge.
@export var edge_off := 4.5             ## Rolling back to flat skis is quicker.
@export var edge_force := 15.5          ## Sideways m/s² a full edge asks for. Upright that is just past
                                        ## the limit, in a tuck far past it.
@export var max_turn_rate := 2.0        ## rad/s, for slow skiing.
@export var bite := 13.0                ## How fast the path follows the skis, per second.
@export_group("Air")
@export var jump_speed := 4.2
@export var air_turn_rate := 0.5
@export var snap_length := 0.35         ## Keeps the skis down over small bumps.
@export var takeoff_gap := 0.35         ## Metres of daylight needed to leave the snow.
@export_group("Crash rules")
@export var hard_landing_speed := 9.0   ## m/s into the snow: stumble.
@export var crash_landing_speed := 14.0 ## m/s into the snow: crash.
@export var grace_time := 2.0           ## No crashes just after the start.
@export var stumble_cooldown := 0.8

var track: Track
var mode := Mode.WAITING
var crash_speed := 8.0      ## Set from the difficulty by race.gd.
var speed := 0.0            ## m/s along the ground, for HUD, camera, audio.
var side_slip := 0.0        ## m/s sideways, for spray and scraping sound.
var edge := 0.0             ## -1..1, positive = turning left.
var strain := 0.0           ## Share of the available grip in use. Above 1 the skis skid.
var tuck := 0.0
var off_piste := false
var run_clock := -9.0       ## Seconds since GO, negative before it.
var wind := 0.0             ## Current gust in m/s², positive to the right.

var _yaw := 0.0
var _normal := Vector3.UP
var _air_time := 0.0
var _ground_time := 0.0
var _cooldown := 0.0
var _crouch := 0.0
var _side_load := 0.0       ## Sideways m/s² right now, positive to the left.
var _gust := FastNoiseLite.new()
var _motion := SkierVisual.Motion.new()
var _braking := 0.0
var _done := 0.0            ## Seconds since the run ended.
var _pleased := false       ## Crossed the finish line, rather than sent off.

@onready var visual: SkierVisual = $Visual
@onready var spray: SkiSpray = $Spray
@onready var tracks: SkiTracks = $SkiTracks


func _ready() -> void:
	collision_layer = 0
	collision_mask = Track.LAYER_TERRAIN | Track.LAYER_HAZARD
	floor_stop_on_slope = false
	floor_constant_speed = false
	floor_block_on_wall = false
	floor_max_angle = deg_to_rad(60.0)
	floor_snap_length = snap_length
	_gust.frequency = 0.25


func place(on_track: Track, s: float, lane: float) -> void:
	track = on_track
	global_position = track.point_at(s, lane) + Vector3.UP * 0.05
	var f := track.direction_at(s)
	_yaw = atan2(-f.x, -f.z)
	rotation.y = _yaw
	velocity = Vector3.ZERO
	reset_physics_interpolation()


func face(yaw: float) -> void:
	_yaw = yaw
	rotation.y = yaw
	reset_physics_interpolation()


## Sink down for the start. seconds: until GO.
func load_start(seconds: float) -> void:
	run_clock = -seconds


## GO: the racer jumps out of the hut without being asked.
func start_racing() -> void:
	mode = Mode.RACING
	run_clock = 0.0
	velocity = -basis.z * SkiPhysics.LAUNCH_SPEED + Vector3.UP * 1.6
	launched.emit()


## Called after the finish line: input is ignored and the skier brakes.
func coast() -> void:
	if mode == Mode.RACING:
		mode = Mode.COASTING
		_pleased = true


func _physics_process(delta: float) -> void:
	match mode:
		Mode.WAITING:
			run_clock = minf(run_clock + delta, 0.0) if run_clock > -5.0 else run_clock
			var ready := SkierVisual.start_move(run_clock)
			_show(delta, 0.0, 0.42, ready)
		Mode.RACING, Mode.COASTING:
			run_clock += delta
			_ski(delta)
			tracks.mark(global_position, basis.x, is_on_floor())
		Mode.CRASHED:
			_slide_to_rest(delta)
	spray.throw(_side_load, side_slip, speed, is_on_floor())


func _ski(delta: float) -> void:
	var racing := mode == Mode.RACING
	var steer_input := Input.get_axis(&"steer_right", &"steer_left") if racing else 0.0
	var braking := Input.get_action_strength(&"brake") if racing else 0.8
	var tuck_input := Input.get_action_strength(&"tuck") if racing else 0.0
	# Skis take time to roll from one edge to the other, so a turn has to be
	# started before the gate, and holding the key longer gives more edge.
	var rolling_on := signf(steer_input) == signf(edge) and absf(steer_input) > absf(edge) or absf(edge) < 0.02
	edge = move_toward(edge, steer_input, (edge_on if rolling_on else edge_off) * delta)
	# Staying low is faster but leaves less grip. Opening up is the player's call.
	var tuck_target := tuck_input * (1.0 - braking)
	tuck = move_toward(tuck, tuck_target, delta * 3.0)
	_cooldown = maxf(0.0, _cooldown - delta)
	_crouch = move_toward(_crouch, 0.0, delta * 2.0)

	var grounded := is_on_floor()
	if grounded:
		# Skating off the start needs no key, and neither does a standstill.
		var idle := racing and braking < 0.1 and (speed < 4.0 or run_clock < SkiPhysics.LAUNCH_TIME)
		_ground_move(delta, braking, tuck_input > 0.5 or idle)
	else:
		_yaw += edge * air_turn_rate * delta
		_side_load = 0.0
		side_slip = 0.0
		strain = 0.0
		velocity.y -= SkiPhysics.GRAVITY * delta
		# Air resistance applies in flight too, or hopping would beat skiing.
		var v := velocity.length()
		velocity = velocity.move_toward(Vector3.ZERO, SkiPhysics.DRAG_UPRIGHT * v * v * delta)
		_air_time += delta
	rotation.y = _yaw

	if racing and grounded and Input.is_action_just_pressed(&"jump"):
		velocity += _normal * jump_speed
		floor_snap_length = 0.0
		jumped.emit()
	else:
		floor_snap_length = 0.0 if _should_take_off() or run_clock < 0.15 else snap_length

	# In grounded mode move_and_slide() wipes the vertical part of velocity on
	# every floor contact. On a slope that eats speed each tick, so keep the
	# value from before the move and lay it along the new floor instead.
	var before := velocity
	move_and_slide()
	if is_on_floor():
		velocity = before.slide(get_floor_normal())
	speed = velocity.length()

	if racing:
		_check_hazards(before)
	if mode != Mode.CRASHED and not grounded and is_on_floor():
		_check_landing(before)
	if is_on_floor():
		_air_time = 0.0
		_ground_time += delta
	else:
		_ground_time = 0.0
	var move := SkierVisual.start_move(run_clock)
	_braking = move_toward(_braking, braking if grounded else 0.0, delta * 4.0)
	_show(delta, SkierVisual.lean_for(_side_load) + move.x * (1.0 - absf(edge)),
		tuck * (1.0 - 0.35 * minf(absf(edge), 1.0)), Vector3(0.0, maxf(_crouch, move.y), move.z))


## Hand the body what it needs to know. This never changes the skiing itself.
func _show(delta: float, lean: float, how_low: float, start: Vector3) -> void:
	var m := _motion
	m.lean = lean
	m.tuck = how_low
	m.crouch = start.y
	m.poling = start.z
	m.speed = speed
	m.brake = _braking
	m.air = mode != Mode.WAITING and not is_on_floor()
	m.rough = clampf(0.3 * strain + (0.7 if off_piste else 0.0), 0.0, 1.0)
	m.look = _to_next_gate() if mode == Mode.RACING else 0.0
	var up := velocity.normalized().cross(basis.x) * -1.0 if m.air and speed > 5.0 else _normal
	m.ground = (basis.inverse() * up).normalized()
	if mode == Mode.COASTING:
		_done += delta
		var shown := smoothstep(0.5, 1.2, _done) * smoothstep(20.0, 14.0, speed)
		m.cheer = shown * smoothstep(5.5, 4.5, _done) if _pleased else 0.0
		m.sulk = 0.0 if _pleased else shown
		m.crouch += 0.25 * m.cheer * maxf(sin(_done * 9.0), 0.0)
	visual.animate(delta, m)


## Radians from the skis to the middle of the next gate, positive to the left.
func _to_next_gate() -> float:
	var s := track.progress_of(global_position)
	for gate in track.course.gates:
		if gate.s > s + 6.0:
			var to := track.point_at(gate.s, (gate.left + gate.right) * 0.5) - global_position
			return angle_difference(_yaw, atan2(-to.x, -to.z))
	return 0.0


func _ground_move(delta: float, braking: float, pushing: bool) -> void:
	# Smooth the normal so facets of the terrain mesh are not felt as jolts.
	_normal = _normal.lerp(get_floor_normal(), 1.0 - exp(-14.0 * delta)).normalized()
	var s := track.progress_of(global_position)
	off_piste = absf(track.lane_of(global_position, s)) > track.data.half_width + 0.5
	var grip := SkiPhysics.hold(tuck, track.data.grip) * (0.55 if off_piste else 1.0)

	var v := velocity.slide(_normal) + (Vector3.DOWN * SkiPhysics.GRAVITY).slide(_normal) * delta
	var pace := v.length()

	# The skis turn by themselves once they are on edge.
	var asked := edge * edge_force * SkiPhysics.bite_of(track.data.grip)
	var skid := _angle_to_skis(v)
	grip *= SkiPhysics.sliding(skid)
	var turn := clampf(asked / maxf(pace, 1.0), -max_turn_rate, max_turn_rate)
	if signf(skid) == signf(turn):
		turn *= clampf(1.0 - (absf(skid) - 0.35) / 0.4, 0.0, 1.0)
	_yaw += turn * delta
	# Flat skis swing back to where the skier is really going.
	_yaw -= skid * 2.2 * (1.0 - absf(edge)) * delta

	# Then the edges bend the path towards the skis, as hard as the snow allows.
	# This only turns the velocity, so a clean carve keeps its speed.
	skid = _angle_to_skis(v)
	var forward := _ski_direction()
	if pace < 3.0:
		v = forward * maxf(v.dot(forward), 0.0)
		skid = 0.0
	else:
		var most := grip / pace * delta
		var follow := clampf(skid * (1.0 - exp(-bite * delta)), -most, most)
		v = v.rotated(_normal, follow)
		skid -= follow
	_side_load = clampf(turn * pace, -grip, grip)
	strain = absf(turn * pace) / grip
	side_slip = pace * absf(sin(skid))

	var slow := SkiPhysics.resistance(pace, tuck) + braking * SkiPhysics.BRAKE_DECEL
	slow += SkiPhysics.CARVE_COST * minf(absf(_side_load) / SkiPhysics.HOLD_UPRIGHT, 1.0)
	slow += SkiPhysics.SKID_COST * maxf(absf(sin(skid)) - 0.03, 0.0)
	if off_piste:
		slow += 1.5 + pace * 0.14  # Deep snow drags harder the faster you go.
	v = v.move_toward(Vector3.ZERO, slow * delta)
	if pushing:
		v += forward * SkiPhysics.push(v.length(), run_clock) * delta
	if track.data.crosswind > 0.0 and mode == Mode.RACING:
		wind = wind_at(run_clock)
		v += track.right_at(s) * wind * delta
	velocity = v


func _ski_direction() -> Vector3:
	return Vector3(-sin(_yaw), 0.0, -cos(_yaw)).slide(_normal).normalized()


## Radians from the direction of travel to the skis, positive = skis point left.
func _angle_to_skis(v: Vector3) -> float:
	return v.signed_angle_to(_ski_direction(), _normal) if v.length() > 1.0 else 0.0


## True when a thrown ball would clear the snow just ahead: the lip of a jump
## or a sharp roll-over. Without this, floor snapping glues the skier down.
func _should_take_off() -> bool:
	if not is_on_floor() or speed < 8.0 or _ground_time < 0.3:
		return false
	const T := 0.25
	var p := global_position + velocity * T
	p.y -= 0.5 * SkiPhysics.GRAVITY * T * T
	return p.y - track.height_at(p.x, p.z) > takeoff_gap


## Sideways wind in m/s². Smooth noise, so gusts build up and can be read.
func wind_at(t: float) -> float:
	return _gust.get_noise_1d(t) * 2.0 * track.data.crosswind


# --- Crash rules -------------------------------------------------------------

func _check_hazards(before: Vector3) -> void:
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		var other := hit.get_collider() as Node
		if other == null or not other.is_in_group(TrackProps.HAZARD_GROUP):
			continue
		# Only the speed INTO the obstacle counts, so a scrape is not a crash.
		var n := hit.get_normal()
		n.y = 0.0
		if n.length() < 0.1:
			continue
		n = n.normalized()
		var impact := -before.dot(n)
		var kind: String = other.get_meta(&"kind", "an obstacle")
		if impact >= crash_speed and run_clock > grace_time:
			_crash("Hit %s at %d km/h" % [kind, roundi(before.length() * 3.6)], before, n)
			return
		if impact > 1.0 and _cooldown <= 0.0:
			_stumble("Brushed %s" % kind)
			velocity = before.slide(n) * 0.65 + n * 2.5
			return


func _check_landing(before: Vector3) -> void:
	if _air_time < 0.2:
		return
	var impact := -before.dot(get_floor_normal())
	landed.emit(impact)
	_crouch = clampf(impact / hard_landing_speed, 0.0, 1.0)
	if run_clock > 1.0:
		velocity *= 1.0 - 0.08 * minf(impact / 4.0, 1.0)  # Every landing scrubs speed.
	if mode != Mode.RACING:
		return
	if impact >= crash_landing_speed:
		_crash("Landed too hard", before, get_floor_normal())
	elif impact >= hard_landing_speed:
		_stumble("Heavy landing")
		velocity *= 0.75


func _stumble(reason: String) -> void:
	_cooldown = stumble_cooldown
	tuck = 0.0
	stumbled.emit(reason)


func _crash(reason: String, before: Vector3, normal: Vector3) -> void:
	mode = Mode.CRASHED
	velocity = before.bounce(normal) * 0.35 + Vector3.UP * 2.0
	crashed.emit(reason)


## A gate pole gives way, but it costs a little speed.
func clip_gate() -> void:
	velocity *= 0.965


## Lets the race manager end the run for reasons other than an impact.
func force_out(reason: String) -> void:
	if mode == Mode.RACING:
		mode = Mode.COASTING
		crashed.emit(reason)


func _slide_to_rest(delta: float) -> void:
	velocity.y -= SkiPhysics.GRAVITY * delta
	if is_on_floor():
		velocity = velocity.move_toward(Vector3.ZERO, 9.0 * delta)
	move_and_slide()
	speed = velocity.length()
	side_slip = speed
	visual.tumble(delta, speed)
