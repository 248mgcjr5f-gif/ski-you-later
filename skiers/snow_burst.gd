class_name SnowBurst
extends Node3D
## One-off explosions of snow: a cloud that hangs in the air and clods that fall
## back. Used for the start, landings, gate poles, stumbles and crashes.

const POOL := 3                       ## Bursts that can be in the air at once.
const CLOUD := 90
const CLODS := 70

var _sets: Array[Array] = []
var _next := 0
# How fast each cloud and its clods still travel along, in m/s.
var _travel := PackedVector3Array()


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for i in POOL:
		_sets.append([_emitter(CLOUD, 1.1, false), _emitter(CLODS, 1.3, true)])
	_travel.resize(POOL)


## The whole burst flies on with the skier and is braked by the air, the cloud
## much sooner than the clods. That way it opens up around the skis even at speed.
func _process(delta: float) -> void:
	for i in POOL:
		var age: float = _sets[i][0].get_meta(&"age", 10.0)
		if age > 2.0:
			continue
		_sets[i][0].set_meta(&"age", age + delta)
		_sets[i][0].global_position += _travel[i] * exp(-3.0 * age) * delta
		_sets[i][1].global_position += _travel[i] * exp(-1.2 * age) * delta


## strength: 0..1. carry: how fast the burst travels along, in m/s.
func burst(at: Vector3, carry: Vector3, strength: float) -> void:
	if strength < 0.05:
		return
	for p: GPUParticles3D in _sets[_next]:
		var m := p.process_material as ParticleProcessMaterial
		var heavy: bool = p == _sets[_next][1]
		var push := lerpf(1.8, 5.5, strength) * (1.25 if heavy else 1.0)
		m.initial_velocity_min = push * 0.35
		m.initial_velocity_max = push
		m.scale_min = lerpf(0.5, 0.9, strength)
		m.scale_max = lerpf(0.9, 2.2, strength)
		p.amount_ratio = lerpf(0.25, 1.0, strength)
		p.global_position = at + Vector3.UP * 0.1
		p.set_meta(&"age", 0.0)
		p.restart()
		p.emitting = true
	_travel[_next] = carry
	_next = (_next + 1) % POOL


func _emitter(count: int, seconds: float, heavy: bool) -> GPUParticles3D:
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = Vector3(0.45, 0.05, 0.45)
	m.direction = Vector3.UP
	m.spread = 55.0 if heavy else 70.0
	m.gravity = Vector3(0, -9.8 if heavy else -2.6, 0)
	m.damping_min = 0.0 if heavy else 2.5
	m.damping_max = 0.5 if heavy else 5.0
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.9 if heavy else 0.35))
	grow.add_point(Vector2(1, 0.7 if heavy else 1.0))
	var size := CurveTexture.new()
	size.curve = grow
	m.scale_curve = size
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.95 if heavy else 0.2))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	m.color_ramp = ramp

	var soft := GradientTexture2D.new()
	soft.gradient = Gradient.new()
	soft.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(0.5, 0.0)
	soft.width = 64
	soft.height = 64
	var look := StandardMaterial3D.new()
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	look.vertex_color_use_as_albedo = true
	look.albedo_color = Color(0.96, 0.98, 1.0)
	look.albedo_texture = soft
	look.roughness = 1.0
	if not heavy:
		# No hard edge where the cloud meets the snow, no white-out at the camera.
		look.proximity_fade_enabled = true
		look.proximity_fade_distance = 0.5
		look.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		look.distance_fade_min_distance = 0.8
		look.distance_fade_max_distance = 3.0
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * (0.07 if heavy else 0.75)
	quad.material = look

	var p := GPUParticles3D.new()
	p.amount = count
	p.lifetime = seconds
	p.one_shot = true
	p.explosiveness = 0.95
	p.emitting = false
	p.local_coords = true
	p.visibility_aabb = AABB(Vector3.ONE * -25.0, Vector3.ONE * 50.0)
	p.process_material = m
	p.draw_pass_1 = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p
