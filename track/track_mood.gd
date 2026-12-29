class_name TrackMood
extends Node3D
## Turns the "Look" group of a TrackData into sky, sun, fog and snowfall.

var _camera: Camera3D
var _data: TrackData
var _clouds: MeshInstance3D
var _track: Track
var _mist: ValleyFog
var _aurora: DirectionalLight3D
var _clock := 0.0

@onready var world: WorldEnvironment = $WorldEnvironment
@onready var sun: DirectionalLight3D = $Sun
@onready var snowfall: GPUParticles3D = $Snowfall


func _ready() -> void:
	Settings.changed.connect(func() -> void:
		if _data:
			apply(_data, _track))


## Without a track there is no ground for the mist to lie on, so it stays away.
func apply(data: TrackData, track: Track = null) -> void:
	_data = data
	_track = track
	var quality := Settings.quality
	sun.rotation_degrees = Vector3(data.sun_pitch_deg, data.sun_yaw_deg, 0.0)
	world.environment = _environment(data)
	RenderingServer.global_shader_parameter_set(&"sun_direction", sun.global_basis.z)
	sun.light_color = data.sun_color
	sun.light_energy = data.sun_energy
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY if data.sky_texture else DirectionalLight3D.SKY_MODE_LIGHT_AND_SKY
	sun.light_volumetric_fog_energy = 2.0  # Bright shafts between the trees.
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 140.0 if quality == Settings.Quality.LOW else 220.0
	# Four cascaded shadow maps. The first covers only the racer and the fresh
	# tracks, about 8 metres, so the trenches get crisp shadows too.
	sun.directional_shadow_split_1 = 0.035
	sun.directional_shadow_split_2 = 0.11
	sun.directional_shadow_split_3 = 0.4
	sun.directional_shadow_blend_splits = quality == Settings.Quality.HIGH
	# Above 0 this switches on contact-hardening shadows (Forward+ only).
	# Shadows start sharp at the skis and soften with distance, like real ones.
	sun.light_angular_distance = data.sun_size_deg if quality != Settings.Quality.LOW else 0.0
	# Renderers without that get an even blur instead.
	sun.shadow_blur = clampf(0.9 + data.sun_size_deg * 0.6, 1.0, 2.5)
	_build_clouds(data)
	_build_mist()
	_build_aurora_light(data)
	_move_light(0.0)
	snowfall.emitting = data.snowfall > 0.0
	snowfall.visible = data.snowfall > 0.0
	snowfall.amount_ratio = clampf(data.snowfall, 0.0, 1.0)


func follow(camera: Camera3D) -> void:
	_camera = camera


func _process(delta: float) -> void:
	if _data:
		_move_light(delta)
	if _camera:
		if _clouds:
			_clouds.global_position = _camera.global_position
		snowfall.global_position = _camera.global_position - _camera.global_basis.z * 14.0 + Vector3.UP * 6.0


## Clouds pass in front of the sun, and an aurora glows and changes colour.
func _move_light(delta: float) -> void:
	_clock += delta
	var wind := 7.0 + _data.crosswind * 5.0
	var drift := Vector2(wind, wind * 0.6) * _clock
	var here := 1.0
	if _camera:
		here = 1.0 - _data.cloud_shadows * _cloud_at(_camera.global_position, drift)
	RenderingServer.global_shader_parameter_set(&"cloud_shadow", Vector4(drift.x, drift.y, _data.cloud_shadows, here))
	sun.light_energy = _data.sun_energy * here
	if _mist:
		_mist.set_daylight(here)
	if _aurora:
		var swell := 0.55 + 0.3 * sin(_clock * 0.7) + 0.15 * sin(_clock * 1.9 + 1.0)
		_aurora.light_energy = _data.aurora_light * swell
		_aurora.light_color = Color(0.25, 1.0, 0.6).lerp(Color(0.6, 0.4, 1.0), 0.5 + 0.5 * sin(_clock * 0.37))


## 1 under the middle of a cloud. The same sum as shaders/cloud_shadow.gdshaderinc.
func _cloud_at(p: Vector3, drift: Vector2) -> float:
	var to_sun := sun.global_basis.z
	var q := (Vector2(p.x, p.z) - Vector2(to_sun.x, to_sun.z) / maxf(to_sun.y, 0.3) * p.y + drift) * 0.016
	q += 0.9 * Vector2(sin(q.y * 1.3 + 1.0), sin(q.x * 1.1))
	var f := sin(q.x) + sin(q.y * 1.17 + 2.0) + 0.45 * sin(q.x * 2.3 + q.y * 1.9)
	return smoothstep(-0.1, 1.0, f)


func _build_aurora_light(data: TrackData) -> void:
	if _aurora or data.aurora_light <= 0.0:
		return
	_aurora = DirectionalLight3D.new()
	_aurora.name = "AuroraLight"
	_aurora.rotation_degrees = Vector3(-35.0, 180.0, 0.0)  # From down the course.
	_aurora.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	_aurora.light_specular = 0.6
	add_child(_aurora)


func _build_mist() -> void:
	if _track == null or _data.mist_density <= 0.0:
		return
	if _mist == null:
		_mist = ValleyFog.new()
		_mist.name = "Mist"
		add_child(_mist)
	_mist.build(_track, sun.global_basis.z)


## A dome that travels with the camera, so the clouds never get closer.
func _build_clouds(data: TrackData) -> void:
	if _clouds or data.cloud_cover <= 0.0:
		return
	var dome := SphereMesh.new()
	dome.radius = 5200.0
	dome.height = 5200.0
	dome.is_hemisphere = true
	dome.radial_segments = 32
	dome.rings = 12
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/clouds.gdshader")
	m.render_priority = -20  # Behind the aurora, snow and spray.
	m.set_shader_parameter(&"noise", Track._noise_texture(0.012, false))
	m.set_shader_parameter(&"cover", data.cloud_cover)
	var speed := 0.003 + data.crosswind * 0.002
	m.set_shader_parameter(&"drift", Vector2(speed, speed * 0.35))
	m.set_shader_parameter(&"lit_color", data.sky_horizon.lerp(data.sun_color, 0.6).lightened(0.0 if data.floodlights else 0.35))
	m.set_shader_parameter(&"shade_color", data.sky_top.lerp(data.sky_horizon, 0.7))
	m.set_shader_parameter(&"sun_direction", sun.global_basis.z)
	_clouds = MeshInstance3D.new()
	_clouds.name = "Clouds"
	_clouds.mesh = dome
	_clouds.material_override = m
	_clouds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_clouds.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_clouds)


func _environment(data: TrackData) -> Environment:
	var sky := Sky.new()
	if data.sky_texture:
		sky.sky_material = _photo_sky(data)
	else:
		var m := ProceduralSkyMaterial.new()
		m.sky_top_color = data.sky_top
		m.sky_horizon_color = data.sky_horizon
		m.ground_horizon_color = data.sky_horizon
		m.ground_bottom_color = data.sky_horizon.darkened(0.3)
		m.sun_angle_max = 8.0
		sky.sky_material = m

	var quality := Settings.quality
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = data.ambient_energy
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.tonemap_exposure = 1.05

	e.adjustment_enabled = true
	e.adjustment_contrast = 1.12
	e.adjustment_saturation = 1.12

	e.fog_enabled = true
	e.fog_density = data.fog_density
	e.fog_light_color = data.sky_horizon
	e.fog_aerial_perspective = 0.35
	e.fog_sun_scatter = 0.15
	e.fog_sky_affect = 0.0 if data.fog_density < 0.003 else 0.3

	e.ssao_enabled = quality != Settings.Quality.LOW
	e.ssao_radius = 0.9
	e.ssao_intensity = 2.6
	e.ssao_power = 1.6
	# A little in direct sun too, so boots and tree trunks sit in the snow.
	e.ssao_light_affect = 0.25
	e.ssao_ao_channel_affect = 0.3
	e.ssil_enabled = false  # Costly, and hardly visible on open snow.

	e.glow_enabled = true
	e.glow_intensity = 0.25
	e.glow_hdr_threshold = 1.2

	e.volumetric_fog_enabled = ValleyFog.is_native() and (data.volumetric_density > 0.0 or data.mist_density > 0.0)
	e.volumetric_fog_density = data.volumetric_density
	e.volumetric_fog_anisotropy = 0.6
	# Without this, haze in overcast weather turns dark grey instead of white.
	e.volumetric_fog_ambient_inject = 0.0 if data.floodlights else clampf(1.1 / data.ambient_energy, 0.8, 3.0)
	e.volumetric_fog_length = 130.0
	# At racing speed more than this leaves ghosts behind the trees.
	e.volumetric_fog_temporal_reprojection_amount = 0.8
	e.volumetric_fog_albedo = data.sky_horizon.lightened(0.4)
	return e


func _photo_sky(data: TrackData) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/photo_sky.gdshader")
	m.set_shader_parameter(&"panorama", data.sky_texture)
	m.set_shader_parameter(&"light_panorama", data.sky_light)
	m.set_shader_parameter(&"energy", data.sky_energy)
	m.set_shader_parameter(&"haze", data.sky_horizon)
	m.set_shader_parameter(&"sun_glow", 0.0 if data.floodlights else data.sun_energy)
	var to_sun := sun.global_basis.z
	m.set_shader_parameter(&"to_sun", to_sun)
	m.set_shader_parameter(&"sun_color", data.sun_color)
	var light_u := atan2(to_sun.x, -to_sun.z) / TAU + 0.5
	m.set_shader_parameter(&"turn", data.sky_sun_deg / 360.0 - light_u)
	return m
