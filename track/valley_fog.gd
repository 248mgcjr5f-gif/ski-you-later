class_name ValleyFog
extends Node3D
## Banks of mist that lie on the course. In Forward+ this feeds Godot's own
## volumetric fog, with light and shadow. The browser's renderer has none, and
## Low quality switches it off, so there a screen-wide shader draws the banks.

const STEPS: Array[int] = [7, 9, 16]    ## Per quality, for the drawn version.

var _material: ShaderMaterial


## Godot's own fog needs Forward+ and costs too much for Low.
static func is_native() -> bool:
	return RenderingServer.get_current_rendering_method() == "forward_plus" and Settings.quality != Settings.Quality.LOW


func build(track: Track, to_sun: Vector3) -> void:
	for child in get_children():
		child.queue_free()
	var data := track.data
	_material = ShaderMaterial.new()
	if is_native():
		_material.shader = preload("res://shaders/fog_banks.gdshader")
		var volume := FogVolume.new()
		volume.shape = RenderingServer.FOG_VOLUME_SHAPE_WORLD
		volume.material = _material
		add_child(volume)
	else:
		_material.shader = preload("res://shaders/fog_march.gdshader")
		_material.render_priority = 100  # Over nets, spray and ski tracks.
		var screen := QuadMesh.new()
		screen.size = Vector2(2, 2)
		screen.material = _material
		var mi := MeshInstance3D.new()
		mi.mesh = screen
		mi.custom_aabb = AABB(Vector3.ONE * -10000.0, Vector3.ONE * 20000.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.layers = 1 << 19  # Not in the reflection on the ice.
		add_child(mi)
		_material.set_shader_parameter(&"steps", STEPS[Settings.quality])
		_material.set_shader_parameter(&"to_sun", to_sun)
		_material.set_shader_parameter(&"glow_color", data.sun_color * data.sun_energy * (0.05 if data.floodlights else 0.22))
	var color := data.sky_horizon.lerp(Color.WHITE, 0.15 if data.floodlights else 0.55)
	_material.set_shader_parameter(&"mist_color", color)
	_material.set_shader_parameter(&"valley", ImageTexture.create_from_image(track.valley_image()))
	_material.set_shader_parameter(&"valley_start", Track.START_PAD)
	_material.set_shader_parameter(&"noise", Track._noise_texture(0.012, false))
	_material.set_shader_parameter(&"bank_density", data.mist_density)
	_material.set_shader_parameter(&"bank_height", data.mist_height)
	_material.set_shader_parameter(&"cover", data.mist_cover)
	_material.set_shader_parameter(&"drift", Vector2(1.0 + data.crosswind * 3.0, 0.5))


## share: how much sun gets past the clouds, 0..1.
func set_daylight(share: float) -> void:
	if _material and not is_native():
		_material.set_shader_parameter(&"daylight", lerpf(0.72, 1.0, share))


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera and _material:
		_material.set_shader_parameter(&"eye", camera.get_camera_transform().origin)
