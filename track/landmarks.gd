class_name Landmarks
extends Node3D
## The set pieces that give each place its character. Everything stands well
## outside the course limits or overhead, except arch legs, which get the same
## colliders and rules as any other obstacle.

var _track: Track
var _rng := RandomNumberGenerator.new()
var _flags: ShaderMaterial


func build(track: Track) -> void:
	_track = track
	_rng.seed = track.data.terrain_seed + 500
	match track.data.id:
		&"larkspur_valley": _alpine_village()
		&"lantern_birch": _lantern_forest()
		&"copper_mesa": _red_canyon()
		&"nordlys_fjord": _polar_fjord()
		&"ash_caldera": _volcano()
		&"viento_blanco": _windy_ridge()
		&"parete_rossa": _limestone_wall()


## wind: signed m/s². Turns the flags so gusts can be read from the course.
func set_wind(wind: float) -> void:
	if _flags:
		_flags.set_shader_parameter(&"strength", clampf(absf(wind) / 2.0, 0.1, 1.0))
	for node in get_tree().get_nodes_in_group(&"wind_flag"):
		var flag := node as Node3D
		var target := 0.0 if wind >= 0.0 else PI
		flag.rotation.y = lerp_angle(flag.rotation.y, target, 0.04)


# --- One function per place --------------------------------------------------

func _alpine_village() -> void:
	var finish := _track.finish_progress
	for i in 16:
		var side := 1.0 if i % 2 == 0 else -1.0
		var s := finish - 130.0 + i * 15.0
		_chalet(s, side * (_track.data.half_width + _rng.randf_range(26.0, 52.0)), _rng.randf_range(0.9, 1.3))
	_chapel(finish - 70.0, -(_track.data.half_width + 34.0))
	for f: float in [0.22, 0.4, 0.62]:
		_chalet(_at(f), (_track.data.half_width + 30.0) * (1.0 if f < 0.5 else -1.0), 1.0)


func _lantern_forest() -> void:
	var paper := StandardMaterial3D.new()
	paper.albedo_color = Color(1.0, 0.62, 0.3)
	paper.emission_enabled = true
	paper.emission = Color(1.0, 0.5, 0.18)
	paper.emission_energy_multiplier = 3.0
	var wood := TrackProps._building(TrackProps.Pattern.BOARDS, Color(0.2, 0.12, 0.09), 0.05)
	var globe := SphereMesh.new()
	globe.radius = 0.32
	globe.height = 0.74
	globe.material = paper
	var post := CylinderMesh.new()
	post.top_radius = 0.05
	post.bottom_radius = 0.07
	post.height = 2.8
	post.material = wood
	var globes: Array[Transform3D] = []
	var posts: Array[Transform3D] = []
	var s := _track.start_progress + 20.0
	var side := 1.0
	var lamp := 0
	while s < _track.finish_progress:
		var p := _track.point_at(s, side * (_track.data.half_width + 2.2))
		posts.append(Transform3D(Basis.IDENTITY, p + Vector3.UP * 1.3))
		globes.append(Transform3D(Basis.IDENTITY, p + Vector3.UP * 2.9))
		if lamp % 2 == 0:
			var light := OmniLight3D.new()
			light.light_color = Color(1.0, 0.6, 0.3)
			light.light_energy = 2.5
			light.omni_range = 11.0
			light.distance_fade_enabled = true
			light.distance_fade_begin = 90.0
			light.distance_fade_length = 30.0
			light.position = p + Vector3.UP * 2.6
			add_child(light)
		lamp += 1
		s += 24.0
		side = -side
	_track.props._multimesh(post, posts, 400.0)
	_track.props._multimesh(globe, globes, 700.0)
	for f: float in [0.18, 0.5, 0.82]:
		_timber_gate(_at(f), wood)


func _red_canyon() -> void:
	var rock := _rock_material()
	_stone_arch(_at(0.17), rock)
	_stone_arch(_at(0.74), rock)
	for i in 26:
		var side := 1.0 if _rng.randf() < 0.5 else -1.0
		var base := _track.point_at(_at(_rng.randf()), side * (_track.data.half_width + _rng.randf_range(28.0, 70.0)))
		# A hoodoo is a stack of worn discs with a wider cap.
		var y := -1.0
		var width := _rng.randf_range(1.6, 3.2)
		var levels := _rng.randi_range(4, 7)
		for k in levels:
			var h := _rng.randf_range(1.6, 3.0)
			var w := width * _rng.randf_range(0.65, 1.0) * (1.35 if k == levels - 1 else 1.0)
			_cylinder(base + Vector3(_rng.randf_range(-0.3, 0.3), y + h * 0.5, 0), w, w * 1.1, h, rock)
			y += h * 0.92


func _polar_fjord() -> void:
	var noise := FastNoiseLite.new()
	noise.frequency = 0.02
	var texture := NoiseTexture2D.new()
	texture.seamless = true
	texture.width = 256
	texture.height = 256
	texture.noise = noise
	var middle := _track.point_at(_track.finish_progress)
	for band in 3:
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/aurora.gdshader")
		m.set_shader_parameter(&"noise", texture)
		m.set_shader_parameter(&"brightness", 1.8 - band * 0.4)
		var curtain := MeshInstance3D.new()
		curtain.mesh = _curtain(7000.0, 2000.0, 260.0 + 90.0 * band, band * 2.1)
		curtain.material_override = m
		curtain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		curtain.position = middle + Vector3(-330.0 + band * 570.0, 290.0 + band * 240.0, -3000.0 - band * 350.0)
		add_child(curtain)
	var red := TrackProps._building(TrackProps.Pattern.BOARDS, Color(0.55, 0.08, 0.06), 0.06)
	for i in 8:
		var side := 1.0 if i % 2 == 0 else -1.0
		_hut(_track.finish_progress + 40.0 + i * 13.0, side * (_track.data.half_width + 14.0 + _rng.randf() * 8.0), red, true, 0.8)


func _volcano() -> void:
	var basalt := _rock_material()
	basalt.set_shader_parameter(&"rock_scale", 0.3)
	basalt.set_shader_parameter(&"rock_color", Color(0.09, 0.09, 0.105))
	for i in 14:
		var side := -1.0 if _rng.randf() < 0.7 else 1.0
		var center := _track.point_at(_at(0.05 + 0.93 * i / 14.0), side * (_track.data.half_width + _rng.randf_range(26.0, 44.0)))
		# Hexagonal columns in a rough honeycomb.
		for k in 13:
			var a := k * 2.4
			var r := 0.62 * sqrt(float(k)) * 1.25
			var h := _rng.randf_range(4.0, 11.0) * (1.0 - r * 0.12)
			var c := _cylinder(center + Vector3(cos(a) * r, h * 0.5 - 1.0, sin(a) * r), 0.66, 0.66, h, basalt)
			(c.mesh as CylinderMesh).radial_segments = 6
	for i in 9:
		var side := 1.0 if i % 2 == 0 else -1.0
		_steam_vent(_track.point_at(_at(0.08 + 0.1 * i), side * (_track.data.half_width + _rng.randf_range(9.0, 18.0))))


func _windy_ridge() -> void:
	_flags = ShaderMaterial.new()
	_flags.shader = preload("res://shaders/flag.gdshader")
	_flags.set_shader_parameter(&"color_a", Color(1.0, 0.42, 0.05))
	var cloth := PlaneMesh.new()
	cloth.size = Vector2(1.8, 0.9)
	cloth.orientation = PlaneMesh.FACE_Z
	cloth.subdivide_width = 14
	cloth.subdivide_depth = 3
	cloth.center_offset = Vector3(0.9, 0, 0)
	cloth.material = _flags
	var steel := TrackProps._material(Color(0.25, 0.27, 0.3), 0.5)
	var s := _track.start_progress + 30.0
	var side := 1.0
	while s < _track.finish_progress:
		var p := _track.point_at(s, side * (_track.data.half_width + 2.5))
		_cylinder(p + Vector3.UP * 1.9, 0.04, 0.05, 4.0, steel)
		# The pivot faces across the course, so the flag shows left or right.
		var pivot := Node3D.new()
		pivot.position = p + Vector3.UP * 3.4
		pivot.rotation.y = _track.props._yaw_at(s)
		add_child(pivot)
		var flag := MeshInstance3D.new()
		flag.mesh = cloth
		flag.visibility_range_end = 260.0
		flag.add_to_group(&"wind_flag")
		pivot.add_child(flag)
		s += 38.0
		side = -side


func _limestone_wall() -> void:
	var stone := _rock_material()
	for i in 22:
		var side := 1.0 if i % 2 == 0 else -1.0
		var base := _track.point_at(_at(i / 22.0), side * (_track.data.half_width + _rng.randf_range(52.0, 76.0)))
		var h := _rng.randf_range(38.0, 95.0)
		for k in 3:
			var w := _rng.randf_range(6.0, 13.0)
			var off := Vector3(_rng.randf_range(-8, 8), h * (0.5 - k * 0.12) - 8.0, _rng.randf_range(-8, 8))
			var tower := _cylinder(base + off, w * 0.35, w, h * (1.0 - k * 0.22), stone)
			(tower.mesh as CylinderMesh).radial_segments = 7
			tower.rotation = Vector3(_rng.randf_range(-0.05, 0.05), _rng.randf() * TAU, _rng.randf_range(-0.05, 0.05))
	# Stepped grandstands beside the finish.
	var steel := TrackProps._material(Color(0.2, 0.22, 0.28), 0.6)
	for side: float in [-1.0, 1.0]:
		var s := _track.finish_progress - 14.0
		for step in 6:
			var lane := side * (_track.data.half_width + 12.0 + step * 1.6)
			var row := _slab(_track.point_at(s, side * (_track.data.half_width + 12.0)), Vector3(1.6, 0.8 + step * 0.8, 42.0), steel)
			row.position = _track.point_at(s, lane)
			row.position.y = _track.point_at(s, side * (_track.data.half_width + 11.0)).y + (0.8 + step * 0.8) * 0.5
			row.rotation.y = _track.props._yaw_at(s)


# --- Building blocks ---------------------------------------------------------

func _at(fraction: float) -> float:
	return lerpf(_track.start_progress, _track.finish_progress, fraction)


func _rock_material() -> ShaderMaterial:
	var m := Track.snow_material(_track.data)
	m.set_shader_parameter(&"sparkle", 0.0)
	m.set_shader_parameter(&"use_piste_mask", 0.0)
	return m


## Snow on every side, for roofs and ledges.
func _snow_cover() -> ShaderMaterial:
	var m := _rock_material()
	m.set_shader_parameter(&"snow_hold", -2.0)
	return m


func _chalet(s: float, lane: float, size: float) -> void:
	var timber := TrackProps._building(TrackProps.Pattern.BOARDS, Color(0.36, 0.21, 0.11).lightened(_rng.randf() * 0.12), 0.07)
	_hut(s, lane, timber, false, size)


## Walls, pitched snowy roof and lit windows, facing the course.
func _hut(s: float, lane: float, walls: Material, lit: bool, size: float) -> void:
	var house := _placed(s, lane)
	house.scale = Vector3.ONE * size
	_add_box(house, Vector3(6.0, 4.2, 7.5), Vector3(0, 1.5, 0), walls)
	_add_box(house, Vector3(6.2, 1.4, 7.7), Vector3(0, 0.1, 0), TrackProps._building(TrackProps.Pattern.STONE, Color(0.72, 0.7, 0.66), 0.09))
	var roof := PrismMesh.new()
	roof.size = Vector3(8.0, 2.6, 9.2)
	roof.material = _snow_cover()
	_add_mesh(house, roof, Vector3(0, 4.9, 0))
	_add_box(house, Vector3(0.7, 1.8, 0.7), Vector3(1.7, 5.4, 1.8), TrackProps._building(TrackProps.Pattern.STONE, Color(0.42, 0.36, 0.33), 0.07))
	var glow := TrackProps._material(Color(1.0, 0.72, 0.36), 0.4, 2.5 if lit else 0.35)
	for z: float in [-2.2, 0.0, 2.2]:
		for x: float in [-3.02, 3.02]:
			_add_box(house, Vector3(0.06, 0.95, 0.85), Vector3(x, 2.1, z), glow)


func _chapel(s: float, lane: float) -> void:
	var chapel := _placed(s, lane)
	var white := TrackProps._building(TrackProps.Pattern.STONE, Color(0.9, 0.87, 0.8), 0.04)
	var slate := TrackProps._building(TrackProps.Pattern.SHINGLES, Color(0.24, 0.26, 0.31), 0.05)
	_add_box(chapel, Vector3(6.0, 6.0, 11.0), Vector3(0, 2.4, 0), white)
	var roof := PrismMesh.new()
	roof.size = Vector3(7.2, 3.4, 12.0)
	roof.material = slate
	_add_mesh(chapel, roof, Vector3(0, 7.1, 0))
	_add_box(chapel, Vector3(3.6, 13.0, 3.6), Vector3(0, 5.8, 6.6), white)
	var spire := CylinderMesh.new()
	spire.top_radius = 0.0
	spire.bottom_radius = 2.9
	spire.height = 9.0
	spire.radial_segments = 4
	spire.material = TrackProps._building(TrackProps.Pattern.SHINGLES, Color(0.24, 0.26, 0.31), 0.05, 1.6)
	var top := _add_mesh(chapel, spire, Vector3(0, 16.7, 6.6))
	top.rotation.y = PI * 0.25


func _timber_gate(s: float, wood: Material) -> void:
	var gate := _placed(s, 0.0)
	var half := _track.data.half_width + 3.2
	var post_wood := TrackProps._building(TrackProps.Pattern.BOARDS, Color(0.2, 0.12, 0.09), 0.04, 0.3)
	for side: float in [-1.0, 1.0]:
		var post := CylinderMesh.new()
		post.top_radius = 0.26
		post.bottom_radius = 0.34
		post.height = 9.5
		post.material = post_wood
		_add_mesh(gate, post, Vector3(side * half, 3.7, 0))
		_track.props._add_hazard("a gate post", _track.point_at(s, side * half), 0.3, 6.0)
	_add_box(gate, Vector3(half * 2.0 + 4.0, 0.55, 0.6), Vector3(0, 8.4, 0), wood)
	_add_box(gate, Vector3(half * 2.0 + 1.0, 0.35, 0.4), Vector3(0, 7.2, 0), wood)
	_add_box(gate, Vector3(half * 2.0 + 4.4, 0.22, 0.9), Vector3(0, 8.8, 0), _snow_cover())


func _stone_arch(s: float, rock: Material) -> void:
	var half := _track.data.half_width + 7.0
	var right := _track.right_at(s)
	var center := _track.point_at(s)
	const PIECES := 34
	for i in PIECES + 1:
		var a := PI * i / PIECES
		var at := center + right * (cos(a) * (half + 1.5)) + Vector3.UP * (sin(a) * 17.0 - 2.0)
		var ball := SphereMesh.new()
		var r := lerpf(5.2, 3.1, sin(a)) * _rng.randf_range(0.85, 1.12)
		ball.radius = r
		ball.height = r * 2.0
		ball.radial_segments = 10
		ball.rings = 6
		ball.material = rock
		var mi := _add_mesh(self, ball, at)
		mi.rotation = Vector3(_rng.randf(), _rng.randf() * TAU, 0.0)
		mi.scale = Vector3(_rng.randf_range(0.9, 1.35), _rng.randf_range(0.7, 1.0), _rng.randf_range(0.9, 1.3))
	for side: float in [-1.0, 1.0]:
		var lane := side * (half + 1.5)
		_track.props._add_hazard("a rock arch", _track.point_at(s, lane), 4.2, 9.0)


func _steam_vent(at: Vector3) -> void:
	var process := ParticleProcessMaterial.new()
	process.direction = Vector3.UP
	process.spread = 9.0
	process.initial_velocity_min = 3.0
	process.initial_velocity_max = 5.5
	process.gravity = Vector3(0.6, 0.5, 0)
	process.scale_min = 1.5
	process.scale_max = 3.5
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.25))
	grow.add_point(Vector2(1, 1))
	var grow_texture := CurveTexture.new()
	grow_texture.curve = grow
	process.scale_curve = grow_texture
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.15, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0)])
	var ramp_texture := GradientTexture1D.new()
	ramp_texture.gradient = ramp
	process.color_ramp = ramp_texture
	var soft := GradientTexture2D.new()
	soft.gradient = Gradient.new()
	soft.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(0.5, 0.0)
	var puff := StandardMaterial3D.new()
	puff.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puff.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	puff.vertex_color_use_as_albedo = true
	puff.albedo_texture = soft
	var quad := QuadMesh.new()
	quad.size = Vector2(1.6, 1.6)
	quad.material = puff
	var steam := GPUParticles3D.new()
	steam.amount = 36
	steam.lifetime = 4.0
	steam.preprocess = 4.0
	steam.process_material = process
	steam.draw_pass_1 = quad
	steam.position = at
	steam.visibility_range_end = 260.0
	steam.visibility_aabb = AABB(Vector3(-8, -2, -8), Vector3(20, 32, 16))
	add_child(steam)


## A tall wavy sheet for the aurora, facing back up the course.
func _curtain(width: float, height: float, wave: float, phase: float) -> ArrayMesh:
	const STEPS := 60
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in STEPS + 1:
		var t := float(i) / STEPS
		var z := sin(t * 9.0 + phase) * wave + sin(t * 23.0 + phase) * wave * 0.3
		for up in 2:
			st.set_uv(Vector2(t, 1.0 - up))
			st.add_vertex(Vector3((t - 0.5) * width, up * height, z))
	return st.commit()


## An empty node on the snow whose -Z looks down the course.
func _placed(s: float, lane: float) -> Node3D:
	var node := Node3D.new()
	node.position = _track.point_at(s, lane)
	node.rotation.y = _track.props._yaw_at(s)
	add_child(node)
	return node


func _slab(at: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	return _add_box(self, size, at, material)


func _cylinder(at: Vector3, r_top: float, r_bottom: float, height: float, material: Material) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bottom
	c.height = height
	c.radial_segments = 10
	c.material = material
	return _add_mesh(self, c, at)


func _add_box(parent: Node3D, size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	b.material = material
	return _add_mesh(parent, b, at)


func _add_mesh(parent: Node3D, mesh: Mesh, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	mi.visibility_range_end = 1400.0
	parent.add_child(mi)
	return mi
