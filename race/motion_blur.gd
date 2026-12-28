class_name MotionBlur
extends ColorRect
## Measures how the active camera moves and hands that to speed_blur.gdshader.

## Seconds the shutter stays open with the "Speed blur" setting at 1. A film
## camera uses 0.02; games need more, because the screen is smaller.
const SHUTTER := 0.06
## Share of the blur from turning the view. Full blur hides the next gate in a turn.
const TURN_SHARE := 0.3
const CUT := 6.0          ## Metres in one frame that mean a new camera position.

var _last := Transform3D()
var _last_camera: Camera3D
var _move := Vector3.ZERO
var _turn := Vector3.ZERO


## Call after the cameras have moved. subject: the skier who stays sharp,
## a PlayerSkier or a CpuSkier.
func update(track: Track, subject: Node3D, rush: float, delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	visible = Settings.motion_blur > 0.01 and camera != null
	if not visible or delta <= 0.0:
		return
	var now := camera.global_transform.orthonormalized()
	var step := now.origin - _last.origin
	if camera != _last_camera or step.length() > maxf(CUT, 60.0 * delta):
		_move = Vector3.ZERO
		_turn = Vector3.ZERO
	else:
		var t := 1.0 - exp(-30.0 * delta)
		_move = _move.lerp(step / delta, t)
		var spin := (now.basis * _last.basis.inverse()).get_rotation_quaternion()
		_turn = _turn.lerp(spin.get_axis() * spin.get_angle() / delta if spin.get_angle() > 0.00001 else Vector3.ZERO, t)
	_last = now
	_last_camera = camera
	draw_for(track, subject, camera, _move, _turn * (TURN_SHARE if camera is ChaseCamera else 0.6), rush)


## move: m/s and turn: rad/s of the camera, in world space.
func draw_for(track: Track, subject: Node3D, camera: Camera3D, move: Vector3, turn: Vector3, rush: float) -> void:
	var now := camera.global_transform.orthonormalized()
	var head: Vector3 = subject.global_basis * (subject.get(&"visual") as SkierVisual).head_position() + subject.get_global_transform_interpolated().origin
	var to_view := now.basis.inverse()
	var at := subject.get_global_transform_interpolated().origin
	var s := track.progress_of(at)
	var downhill := (track.point_at(s + 25.0) - track.point_at(s)).normalized()
	var right := track.right_at(s)
	var lane := track.lane_of(now.origin, s)
	var reach := track.data.half_width + 6.0
	var tall := 1.0 / tan(deg_to_rad(camera.fov) * 0.5)
	var m := material as ShaderMaterial
	m.set_shader_parameter(&"shutter", SHUTTER * Settings.motion_blur)
	m.set_shader_parameter(&"darken", 0.28 * rush * Settings.motion_blur)
	m.set_shader_parameter(&"samples", 8 if Settings.quality == Settings.Quality.LOW else 14)
	m.set_shader_parameter(&"focal", Vector2(tall * size.y / maxf(size.x, 1.0), tall))
	m.set_shader_parameter(&"camera_move", to_view * move)
	m.set_shader_parameter(&"camera_turn", to_view * turn)
	m.set_shader_parameter(&"ground_point", to_view * (at - now.origin))
	m.set_shader_parameter(&"ground_normal", to_view * right.cross(downhill).normalized())
	m.set_shader_parameter(&"to_right", to_view * right)
	m.set_shader_parameter(&"walls", Vector2(maxf(reach + lane, 4.0), maxf(reach - lane, 4.0)))
	m.set_shader_parameter(&"feet", to_view * (at - now.origin + Vector3.UP * 0.1))
	m.set_shader_parameter(&"head", to_view * (head - now.origin))
