class_name TvCamera
extends Camera3D
## Television coverage of a rival: fixed cameras beside the course that pan and
## zoom with the skier, and cut to the next one when they have gone past.

const SPACING := 105.0
const PAST := 22.0        ## Metres beyond the camera before the cut.

var _track: Track
var _target: CpuSkier
var _post := -1.0
var _aim := Vector3.ZERO
var _lamp := SpotLight3D.new()    ## Television light, only for night races.


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	far = 6000.0
	near = 0.2
	_lamp.light_energy = 9.0
	_lamp.light_color = Color(1.0, 0.96, 0.88)
	_lamp.spot_range = 130.0
	_lamp.spot_angle = 9.0
	_lamp.spot_attenuation = 0.4
	_lamp.hide()
	add_child(_lamp)


func watch(track: Track, skier: CpuSkier) -> void:
	_track = track
	_target = skier
	_post = -1.0
	_lamp.visible = skier != null and track.data.floodlights
	if skier:
		make_current()
		_cut()


func _process(delta: float) -> void:
	if not is_instance_valid(_target):
		return
	if _target.progress > _post + PAST:
		_cut()
	var at := _target.get_global_transform_interpolated().origin + Vector3.UP * 0.8
	_aim = _aim.lerp(at, 1.0 - exp(-14.0 * delta))
	look_at(_aim)
	# Keep the skier about a third of the picture high, whatever the distance.
	var wanted := rad_to_deg(2.0 * atan(2.6 / maxf(global_position.distance_to(at), 1.0)))
	fov = lerpf(fov, clampf(wanted, 7.0, 58.0), 1.0 - exp(-5.0 * delta))


func _cut() -> void:
	_post = maxf(_target.progress + SPACING * 0.75, _target.progress + 40.0)
	_post = minf(_post, _track.finish_progress + 32.0)
	if _target.progress > _post - 12.0:
		_post = _target.progress + 60.0
	# Stand on the inside of the bend, where the skier leans towards you.
	var side := 1.0 if _track.course.bend_at(_post - 20.0) < 0.0 else -1.0
	var p := _track.point_at(_post, side * (_track.data.half_width + 1.2))
	global_position = p + Vector3.UP * 2.6
	_aim = _target.global_position + Vector3.UP * 0.8
	fov = clampf(rad_to_deg(2.0 * atan(2.6 / global_position.distance_to(_aim))), 7.0, 58.0)
	look_at(_aim)
