class_name ChaseCamera
extends Camera3D
## Third-person camera. Speed is sold by five things working together:
## wider FOV, lower height, slight pull-back, fine shake, and screen-edge blur.

@export var min_speed := 6.0
@export var max_speed := 36.0
@export_group("Slow")
@export var slow_fov := 62.0
@export var slow_distance := 3.6
@export var slow_height := 1.95
@export_group("Fast")
@export var fast_fov := 84.0
@export var fast_distance := 3.7
@export var fast_height := 1.5
@export_group("Start")
@export var opening_time := 2.7       ## Seconds of the close-up during the countdown.
@export_group("Feel")
@export var turn_follow := 5.0       ## Higher = camera swings round faster.
@export var look_ahead := 11.0
@export var shake_degrees := 0.35
@export var bank_degrees := 3.5

var target: PlayerSkier
var speed_factor := 0.0              ## 0..1, also drives the blur.

var _yaw := 0.0
var _kick := 0.0
var _opening := 0.0                  ## Seconds of the opening shot left.
var _time := 0.0
var _noise := FastNoiseLite.new()


func _ready() -> void:
	top_level = true
	# This camera moves in _process, so it must not be interpolated itself.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	far = 6000.0
	near = 0.1
	_noise.frequency = 1.0


func follow(skier: PlayerSkier) -> void:
	target = skier
	_yaw = skier.rotation.y
	_opening = opening_time
	_place(1.0)


func kick(amount: float) -> void:
	_kick = maxf(_kick, amount)


func _process(delta: float) -> void:
	if target:
		_place(delta)


func _place(delta: float) -> void:
	_time += delta
	var body := target.get_global_transform_interpolated()
	var wanted := inverse_lerp(min_speed, max_speed, target.speed)
	speed_factor = lerpf(speed_factor, clampf(wanted, 0.0, 1.0), 1.0 - exp(-2.5 * delta))

	# Look along the direction of travel, mixed with where the skis point.
	var heading := target.rotation.y
	var flat := Vector2(target.velocity.x, target.velocity.z)
	if flat.length() > 4.0:
		heading = lerp_angle(heading, atan2(-flat.x, -flat.y), 0.6)
	_yaw = lerp_angle(_yaw, heading, 1.0 - exp(-turn_follow * delta))
	var forward := Vector3(-sin(_yaw), 0.0, -cos(_yaw))

	var distance := lerpf(slow_distance, fast_distance, speed_factor)
	var height := lerpf(slow_height, fast_height, speed_factor)
	var ahead := body.origin + forward * look_ahead
	var slope := 0.0
	if target.track:
		slope = target.track.height_at(ahead.x, ahead.z) - body.origin.y
	var eye := body.origin - forward * distance + Vector3.UP * height
	# On steep ground the snow behind the skier is higher than the skier.
	if target.track:
		eye.y = maxf(eye.y, target.track.height_at(eye.x, eye.z) + 1.1)
	global_position = eye
	look_at(body.origin + forward * look_ahead + Vector3.UP * (slope * 0.75 + 1.0))

	_kick = move_toward(_kick, 0.0, delta * 2.5)
	var shake := (deg_to_rad(shake_degrees) * speed_factor * speed_factor + _kick * 0.05) * Settings.camera_shake
	rotation.x += _noise.get_noise_2d(_time * 14.0, 0.0) * shake
	rotation.y += _noise.get_noise_2d(0.0, _time * 14.0) * shake
	rotation.z = deg_to_rad(bank_degrees) * angle_difference(_yaw, target.rotation.y) * 2.0
	fov = lerpf(slow_fov, fast_fov, speed_factor) + (10.0 if Settings.narrow else 0.0)
	if _opening > 0.0:
		_opening -= delta
		_open_shot(body.origin, forward, smoothstep(0.0, 1.0, _opening / opening_time))


## Starts close in front of the racer and swings round to the chase position.
## amount: 1 = close-up, 0 = normal camera.
func _open_shot(feet: Vector3, forward: Vector3, amount: float) -> void:
	var chase := global_transform
	var arm := chase.origin - feet
	var angle := deg_to_rad(148.0) * amount
	var reach := lerpf(Vector2(arm.x, arm.z).length(), 2.3, sqrt(amount))
	var side := (-forward).rotated(Vector3.UP, angle)
	global_position = feet + side * reach + Vector3.UP * lerpf(arm.y, 1.25, amount)
	look_at(feet + Vector3.UP * 0.95)
	global_basis = chase.basis.slerp(global_basis.orthonormalized(), smoothstep(0.0, 0.35, amount))
	fov = lerpf(fov, 42.0 + (14.0 if Settings.narrow else 0.0), amount)
