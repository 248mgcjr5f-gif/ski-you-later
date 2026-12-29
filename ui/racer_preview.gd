class_name RacerPreview
extends SubViewportContainer
## The player's racer, alive on a small disc of snow: stands ready, turns,
## tucks and cheers. Drag to look from another side.

const ROUND := 13.0                  ## Seconds before the show starts again.

var racer := SkierVisual.new()

var _view := SubViewport.new()
var _motion := SkierVisual.Motion.new()
var _camera := Camera3D.new()
var _turntable := Node3D.new()
var _time := 0.0
var _angle := 2.6
var _still := 0.0                    ## Seconds left before it turns by itself again.


func _init() -> void:
	stretch = true
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(300, 300)


func _ready() -> void:
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_4X
	add_child(_view)
	var sky := Sky.new()
	var air := ProceduralSkyMaterial.new()
	air.sky_top_color = Color(0.30, 0.48, 0.75)
	air.sky_horizon_color = Color(0.85, 0.90, 0.97)
	air.ground_horizon_color = Color(0.85, 0.90, 0.97)
	air.ground_bottom_color = Color(0.70, 0.76, 0.85)
	sky.sky_material = air
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.sky = sky
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	world.environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	world.environment.ambient_light_energy = 0.6
	world.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_view.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.75, 2.5, 0.0)
	sun.light_energy = 0.85
	sun.light_color = Color(1.0, 0.96, 0.90)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 12.0
	_view.add_child(sun)
	_view.add_child(_turntable)
	var disc := MeshInstance3D.new()
	var round_shape := CylinderMesh.new()
	round_shape.top_radius = 1.25
	round_shape.bottom_radius = 1.32
	round_shape.height = 0.08
	round_shape.radial_segments = 96
	var snow := StandardMaterial3D.new()
	snow.albedo_color = Color(0.62, 0.67, 0.75)
	snow.roughness = 0.8
	round_shape.material = snow
	disc.mesh = round_shape
	disc.position.y = -0.04
	_turntable.add_child(disc)
	_turntable.add_child(racer)
	racer.build(Game.player_colors[&"suit"], Session.PLAYER_BIB)
	racer.dress(Game.player_colors)
	_camera.fov = 30.0
	_view.add_child(_camera)
	_process(0.0)


func _process(delta: float) -> void:
	_time = fmod(_time + delta, ROUND)
	_still = maxf(_still - delta, 0.0)
	if _still <= 0.0:
		_angle += delta * 0.35
	_turntable.rotation.y = _angle
	# Far enough to fit the skis, however wide the page is.
	var shape := _view.size.x / maxf(_view.size.y, 1.0)
	var far := 5.3 / minf(shape * 0.95, 1.0)
	_camera.position = Vector3(0.0, 1.35, far)
	_camera.look_at(Vector3(0.0, 0.72, 0.0))
	var m := _motion
	var turning := smoothstep(3.0, 3.6, _time) * smoothstep(8.2, 7.6, _time)
	var bend := sin((_time - 3.0) * 2.4) * turning
	m.lean = 0.62 * bend
	m.look = 0.5 * sin((_time - 2.6) * 2.4) * turning
	m.tuck = smoothstep(8.2, 8.6, _time) * smoothstep(10.6, 10.2, _time)
	m.speed = 20.0 * maxf(turning, m.tuck)
	m.cheer = smoothstep(10.8, 11.2, _time) * smoothstep(12.8, 12.3, _time)
	racer.animate(delta, m)


func _gui_input(event: InputEvent) -> void:
	# Touches arrive as mouse motion too.
	var drag := event as InputEventMouseMotion
	if drag and drag.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_angle += drag.relative.x * 0.01
		_still = 4.0
