class_name PlayerSkier
extends CharacterBody3D
## Player movement and crash detection. Root of player_skier.tscn.
## Origin is at the feet; the skier faces -Z when rotation.y is 0.

signal crashed(reason: String)
signal stumbled(reason: String)
signal landed(impact: float)
signal jumped

enum Mode { WAITING, RACING, COASTING, CRASHED }

@export_group("Steering")
@export var turn_rate_slow := 1.9       ## rad/s at walking pace.
@export var turn_rate_fast := 0.75      ## rad/s at 30 m/s.
@export var steer_smoothing := 7.0
@export var edge_grip := 4.5            ## How fast sideways slip dies, per second.
@export var carve_retention := 0.55     ## Share of slip energy turned into forward speed.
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
var tuck := 0.0
var off_piste := false
var wind := 0.0             ## Current gust in m/s², positive to the right.

var _steer := 0.0
var _yaw := 0.0
var _normal := Vector3.UP
var _air_time := 0.0
var _ground_time := 0.0
var _race_time := 0.0
var _cooldown := 0.0
var _crouch := 0.0
var _gust := FastNoiseLite.new()

@onready var visual: SkierVisual = $Visual
@onready var spray: GPUParticles3D = $Spray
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


func start_racing() -> void:
	mode = Mode.RACING


## Called after the finish line: input is ignored and the skier brakes.
func coast() -> void:
	if mode == Mode.RACING:
		mode = Mode.COASTING


func _physics_process(delta: float) -> void:
	match mode:
		Mode.WAITING:
			visual.pose(0.0, 0.3)
		Mode.RACING, Mode.COASTING:
			_race_time += delta
			_ski(delta)
			tracks.mark(global_position, basis.x, is_on_floor())
		Mode.CRASHED:
			_slide_to_rest(delta)
	spray.amount_ratio = clampf((side_slip * 0.16 + speed * 0.006) if is_on_floor() else 0.0, 0.0, 1.0)


func _ski(delta: float) -> void:
	var racing := mode == Mode.RACING
	var steer_input := Input.get_axis(&"steer_right", &"steer_left") if racing else 0.0
	var braking := Input.get_action_strength(&"brake") if racing else 0.8
	var tuck_input := Input.get_action_strength(&"tuck") if racing else 0.0
	_steer = lerpf(_steer, steer_input, 1.0 - exp(-steer_smoothing * delta))
	# Turning hard or braking breaks the tuck, which is what makes corners cost time.
	var tuck_target := tuck_input * (1.0 - braking) * (1.0 - 0.6 * absf(_steer))
	tuck = move_toward(tuck, tuck_target, delta * 3.0)
	_cooldown = maxf(0.0, _cooldown - delta)
	_crouch = move_toward(_crouch, 0.0, delta * 2.0)

	var grounded := is_on_floor()
	if grounded:
		# The start is flat, so the skier poles away without being asked.
		var idle := racing and braking < 0.1 and speed < 4.0
		_ground_move(delta, braking, tuck_input > 0.5 or idle)
	else:
		_yaw += _steer * air_turn_rate * delta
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
		floor_snap_length = 0.0 if _should_take_off() else snap_length

	# In grounded mode move_and_slide() wipes the vertical part of velocity on
	# every floor contact. On a slope that eats speed each tick, so keep the
	# value from before the move and lay it along the new floor instead.
	var before := velocity
	move_and_slide()
	if is_on_floor():
		velocity = before.slide(get_floor_normal())
	speed = velocity.length() if not grounded else Vector2(velocity.dot(-basis.z), velocity.y).length()

	if racing:
		_check_hazards(before)
	if mode != Mode.CRASHED and not grounded and is_on_floor():
		_check_landing(before)
	if is_on_floor():
		_air_time = 0.0
		_ground_time += delta
	else:
		_ground_time = 0.0
	visual.pose(_steer * clampf(speed / 25.0, 0.15, 1.0) * 0.65, tuck, _crouch)


func _ground_move(delta: float, braking: float, pushing: bool) -> void:
	# Smooth the normal so facets of the terrain mesh are not felt as jolts.
	_normal = _normal.lerp(get_floor_normal(), 1.0 - exp(-14.0 * delta)).normalized()
	var turn := lerpf(turn_rate_slow, turn_rate_fast, clampf(speed / 30.0, 0.0, 1.0))
	_yaw += _steer * turn * delta

	var forward := Vector3(-sin(_yaw), 0.0, -cos(_yaw)).slide(_normal).normalized()
	var right := forward.cross(_normal)
	velocity = velocity.slide(_normal)
	velocity += (Vector3.DOWN * SkiPhysics.GRAVITY).slide(_normal) * delta

	var along := velocity.dot(forward)
	var side := velocity.dot(right)

	# Edges kill sideways slip. Part of its ENERGY comes back as forward speed;
	# adding the raw speeds instead would let you accelerate by wiggling.
	var s := track.progress_of(global_position)
	var lane := track.lane_of(global_position, s)
	off_piste = absf(lane) > track.data.half_width + 0.5
	var grip := edge_grip * track.data.grip
	var kept := side * exp(-grip * delta)
	along = signf(along) * sqrt(along * along + (side * side - kept * kept) * carve_retention)
	side = kept
	side_slip = absf(side)

	var slow := SkiPhysics.resistance(along, tuck) + braking * SkiPhysics.BRAKE_DECEL
	if off_piste:
		slow += 1.5 + along * 0.14  # Deep snow drags harder the faster you go.
	along = move_toward(along, 0.0, slow * delta)
	if pushing and along < SkiPhysics.PUSH_MAX_SPEED:
		along += SkiPhysics.PUSH_ACCEL * delta

	velocity = forward * along + right * side
	if track.data.crosswind > 0.0 and mode == Mode.RACING:
		wind = wind_at(_race_time)
		velocity += track.right_at(s) * wind * delta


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
		var kind: String = other.get_meta(&"kind", "obstacle")
		if impact >= crash_speed and _race_time > grace_time:
			_crash("Hit a %s at %d km/h" % [kind, roundi(before.length() * 3.6)], before, n)
			return
		if impact > 1.0 and _cooldown <= 0.0:
			_stumble("Clipped a %s" % kind)
			velocity = before.slide(n) * 0.65 + n * 2.5
			return


func _check_landing(before: Vector3) -> void:
	if _air_time < 0.2:
		return
	var impact := -before.dot(get_floor_normal())
	landed.emit(impact)
	_crouch = clampf(impact / hard_landing_speed, 0.0, 1.0)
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


## Gentle sideways push when another skier is alongside. Never a crash.
func shove(amount: float) -> void:
	if mode == Mode.RACING and is_on_floor():
		velocity += basis.x * amount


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
