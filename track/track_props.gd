class_name TrackProps
extends Node3D
## Trees, rocks, piste markers, fences, crowds, gates and distant peaks.
## Everything repeated is a MultiMesh. Only hazards the player can reach get
## a collider, and each collider is slightly smaller than what you see.

const HAZARD_GROUP := &"hazard"
const TREE_CHUNK := 150.0
const CROWD_SHADER := preload("res://shaders/crowd.gdshader")
const ROCKS: Array[Mesh] = [preload("res://assets/rocks/rock_0.res"), preload("res://assets/rocks/rock_1.res")]

var crowds: Array[CrowdBlock] = []

var _track: Track
var _rng := RandomNumberGenerator.new()


func build(track: Track) -> void:
	_track = track
	_rng.seed = track.data.terrain_seed
	_scatter_trees()
	_scatter_piste_rocks()
	_place_markers()
	_place_gate_flags()
	_place_netting()
	_place_arch(track.start_progress, Color("1e66c9"), "START")
	_place_arch(track.finish_progress, Color("c9271e"), "FINISH")
	_place_crowd(track.finish_progress - 60.0, track.finish_progress + 30.0, 500)
	_place_crowd(track.start_progress - 10.0, track.start_progress + 25.0, 90)
	var mid := lerpf(track.start_progress, track.finish_progress, 0.55)
	_place_crowd(mid - 20.0, mid + 20.0, 140)
	_build_backdrop()
	if track.data.floodlights:
		_place_floodlights()
	if track.data.frozen_lake_finish:
		_place_frozen_lake()


# --- Hazards ---------------------------------------------------------------

func _scatter_trees() -> void:
	var d := _track.data
	if d.tree_style == TrackData.TreeStyle.NONE:
		_scatter_side_rocks()
		return
	var conifers := d.tree_style == TrackData.TreeStyle.CONIFER
	var meshes: Array[Mesh] = []
	if conifers:
		meshes.assign([_fir_mesh(0), _fir_mesh(1)])
	else:
		meshes.assign([_birch_mesh(1), _birch_mesh(2)])
	var s := _track.start_progress
	while s < _track.finish_progress + 40.0:
		var groups: Array[Array] = [[], []]
		for i in int(d.trees_per_100m * TREE_CHUNK / 100.0):
			var at := s + _rng.randf() * TREE_CHUNK
			# Never closer than 4 m to the piste edge; denser further out.
			var out := d.half_width + 4.0 + 60.0 * sqrt(_rng.randf())
			var lane := out * (1.0 if _rng.randf() < 0.5 else -1.0)
			var size := _rng.randf_range(0.8, 1.7)
			var p := _track.point_at(at, lane)
			var b := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * size)
			groups[i % 2].append(Transform3D(b, p - Vector3.UP * 0.3))
			if out < d.half_width + 30.0:
				_add_hazard("tree", p, at, lane, 0.28 * size, 5.0)
		for k in 2:
			var xforms: Array[Transform3D] = []
			xforms.assign(groups[k])
			_multimesh(meshes[k], xforms, 900.0)
		s += TREE_CHUNK


func _scatter_side_rocks() -> void:
	var d := _track.data
	var xforms: Array[Transform3D] = []
	var s := _track.start_progress + 20.0
	while s < _track.finish_progress:
		var lane := (d.half_width + _rng.randf_range(5.0, 40.0)) * (1.0 if _rng.randf() < 0.5 else -1.0)
		_add_rock(xforms, s, lane, _rng.randf_range(0.9, 2.6))
		s += _rng.randf_range(4.0, 12.0)
	_place_rocks(xforms, 900.0, 0.66)


## Rocks on the piste always leave at least 60% of the width clear, never sit
## in the first 120 m, after a jump, or on the finish approach.
func _scatter_piste_rocks() -> void:
	var d := _track.data
	if d.piste_hazard_spacing <= 0.0:
		return
	var xforms: Array[Transform3D] = []
	var s := _track.start_progress + 120.0
	while s < _track.finish_progress - 80.0:
		if not _near_jump_landing(s):
			var lane := _rng.randf_range(0.25, 0.8) * d.half_width * (1.0 if _rng.randf() < 0.5 else -1.0)
			_add_rock(xforms, s, lane, _rng.randf_range(0.8, 1.2))
			_warning_poles(s - 25.0, lane)
		s += d.piste_hazard_spacing * _rng.randf_range(0.7, 1.3)
	# Less snow on these, so they stand out against the piste.
	_place_rocks(xforms, 600.0, 0.86)


func _near_jump_landing(s: float) -> bool:
	for js in _track.jump_marks:
		if s > js - 45.0 and s < js + 110.0:
			return true
	return false


func _place_rocks(xforms: Array[Transform3D], view_distance: float, snow_hold: float) -> void:
	var material := Track.snow_material(_track.data)
	material.set_shader_parameter(&"use_piste_mask", 0.0)
	material.set_shader_parameter(&"rock_scale", 0.45)
	material.set_shader_parameter(&"snow_hold", snow_hold)
	material.set_shader_parameter(&"sparkle", 0.0)
	material.set_shader_parameter(&"rock_color", _track.data.rock_color)
	for k in ROCKS.size():
		var mine: Array[Transform3D] = []
		for i in range(k, xforms.size(), ROCKS.size()):
			mine.append(xforms[i])
		var node := _multimesh(ROCKS[k], mine, view_distance)
		if node:
			node.material_override = material


func _add_rock(xforms: Array[Transform3D], s: float, lane: float, radius: float) -> void:
	var p := _track.point_at(s, lane)
	var b := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(radius, radius * 0.9, radius))
	xforms.append(Transform3D(b, p + Vector3.UP * radius * 0.45))
	_add_hazard("rock", p, s, lane, radius * 0.85, radius * 1.1)


func _add_hazard(kind: String, p: Vector3, s: float, lane: float, radius: float, height: float) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Track.LAYER_HAZARD
	body.collision_mask = 0
	body.add_to_group(HAZARD_GROUP)
	body.set_meta(&"kind", kind)
	var cylinder := CylinderShape3D.new()
	cylinder.radius = radius
	cylinder.height = height
	var shape := CollisionShape3D.new()
	shape.shape = cylinder
	shape.position.y = height * 0.5 - 0.3
	body.add_child(shape)
	body.position = p
	add_child(body)
	if absf(lane) < _track.data.half_width + 1.0:
		_track.hazards.append({"s": s, "lane": lane, "radius": radius})


# --- Dressing (no colliders, so none of it can end a race) -----------------

## Edge poles: red on the left, blue on the right, with a bright band on top.
func _place_markers() -> void:
	for side: float in [-1.0, 1.0]:
		var xforms: Array[Transform3D] = []
		var s := _track.start_progress
		while s <= _track.finish_progress:
			var p := _track.point_at(s, side * _track.data.half_width)
			var lean := Basis.from_euler(Vector3(_rng.randf_range(-0.06, 0.06), 0, _rng.randf_range(-0.06, 0.06)))
			xforms.append(Transform3D(lean, p))
			s += 14.0
		var color := Color("e0261c") if side < 0.0 else Color("1c56e0")
		var mesh := _merge([
			[_cone(0.035, 0.045, 1.9), Transform3D(Basis.IDENTITY, Vector3(0, 0.8, 0)), _material(color, 0.5, 0.25)],
			[_cone(0.052, 0.052, 0.22), Transform3D(Basis.IDENTITY, Vector3(0, 1.5, 0)), _material(Color(1.0, 0.86, 0.1), 0.4, 0.4)],
			[_cone(0.05, 0.05, 0.12), Transform3D(Basis.IDENTITY, Vector3(0, 1.08, 0)), _material(Color.WHITE, 0.5)],
		])
		_multimesh(mesh, xforms, 500.0)


## Giant-slalom flags at the piste edge, turned to face the skier. They stand
## on the outside of each bend, where a racer looks for the next line.
func _place_gate_flags() -> void:
	const SPACING := 52.0
	for color_index in 2:
		var color := Color("d8231a") if color_index == 0 else Color("1a4fd0")
		var cloth := ShaderMaterial.new()
		cloth.shader = preload("res://shaders/flag.gdshader")
		cloth.set_shader_parameter(&"color_a", color)
		cloth.set_shader_parameter(&"strength", 1.0)
		cloth.set_shader_parameter(&"pinned", 1.0)
		var panel := PlaneMesh.new()
		panel.orientation = PlaneMesh.FACE_Z
		panel.size = Vector2(1.5, 0.75)
		panel.subdivide_width = 8
		var pole := _material(color, 0.45, 0.2)
		var mesh := _merge([
			[_cone(0.022, 0.026, 2.1), Transform3D(Basis.IDENTITY, Vector3(-0.75, 0.9, 0)), pole],
			[_cone(0.022, 0.026, 2.1), Transform3D(Basis.IDENTITY, Vector3(0.75, 0.9, 0)), pole],
			[panel, Transform3D(Basis.IDENTITY, Vector3(0, 1.45, 0)), cloth],
		])
		var xforms: Array[Transform3D] = []
		var s := _track.start_progress + 45.0 + color_index * SPACING
		while s < _track.finish_progress - 20.0:
			var bend := _track.curvature_at(s)
			var side := signf(bend) if absf(bend) > 0.0008 else (1.0 if color_index == 0 else -1.0)
			var lane := side * (_track.data.half_width + 0.9)
			xforms.append(Transform3D(Basis(Vector3.UP, _yaw_at(s)), _track.point_at(s, lane)))
			s += SPACING * 2.0
		_multimesh(mesh, xforms, 600.0)


## Red safety nets along the outside of every real bend.
func _place_netting() -> void:
	const STEP := 10.0
	for side: float in [-1.0, 1.0]:
		var from := -1.0
		var s := _track.start_progress + 60.0
		while s < _track.finish_progress - 70.0:
			var bend := _track.curvature_at(s) * side
			if bend > 0.0022 and from < 0.0:
				from = s
			elif bend <= 0.0022 and from >= 0.0:
				if s - from > 25.0:
					_net(from, s, side * (_track.data.half_width + 2.6), Color("d3211b"))
				from = -1.0
			s += STEP


## One net hung between posts, following the snow.
func _net(from: float, to: float, lane: float, color: Color) -> void:
	const HEIGHT := 1.5
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/net.gdshader")
	material.set_shader_parameter(&"color", color)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var posts: Array[Transform3D] = []
	var steps := maxi(1, roundi((to - from) / 2.5))
	for i in steps + 1:
		var s := lerpf(from, to, float(i) / steps)
		var p := _track.point_at(s, lane)
		var sag := 0.0 if i % 2 == 0 else 0.08
		st.set_normal(_track.right_at(s) * -signf(lane))
		st.set_uv(Vector2(s, 0.0))
		st.add_vertex(p + Vector3.UP * (HEIGHT + 0.1 - sag))
		st.set_uv(Vector2(s, HEIGHT))
		st.add_vertex(p + Vector3.UP * 0.05)
		if i % 2 == 0:
			posts.append(Transform3D(Basis.IDENTITY, p + Vector3.UP * 0.75))
	var net := MeshInstance3D.new()
	net.mesh = st.commit()
	net.material_override = material
	net.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	net.visibility_range_end = 420.0
	add_child(net)
	var post := _cone(0.03, 0.03, 1.9)
	post.material = _material(Color(0.85, 0.72, 0.12), 0.5)
	_multimesh(post, posts, 260.0)


## Low advertising boards in front of the crowd. The names are made up.
func _banners(from: float, to: float, lane: float) -> void:
	const NAMES: Array[String] = ["FLY TO THE SKI", "KITE & LARCH", "POLAR TEA", "SNOWLINE FM"]
	const COLORS: Array[Color] = [Color("12306b"), Color("f1f3f5"), Color("c4231c"), Color("f2b10e")]
	var s := from + 3.0
	var i := 0
	while s < to - 2.0:
		var board := Node3D.new()
		add_child(board)
		var color := COLORS[i % COLORS.size()]
		var ahead := _track.point_at(s + 2.6, lane)
		var behind := _track.point_at(s - 2.6, lane)
		board.position = (ahead + behind) * 0.5 + Vector3.UP * 0.38
		# Long side along the slope, printed side towards the piste.
		var along := (behind - ahead).normalized() * signf(lane)
		var facing := along.cross(Vector3.UP).normalized()
		board.basis = Basis(along, facing.cross(along), facing)
		_box(board, Vector3(5.2, 0.8, 0.05), Vector3.ZERO, color).visibility_range_end = 400.0
		var label := Label3D.new()
		label.text = NAMES[i % NAMES.size()]
		label.font_size = 96
		label.pixel_size = 0.0052
		label.outline_size = 0
		label.modulate = Color("12306b") if color.get_luminance() > 0.45 else Color.WHITE
		label.shaded = true
		label.position.z = 0.04
		label.visibility_range_end = 160.0
		board.add_child(label)
		i += 1
		s += 5.5


func _warning_poles(s: float, lane: float) -> void:
	var pole := CylinderMesh.new()
	pole.top_radius = 0.05
	pole.bottom_radius = 0.05
	pole.height = 2.2
	pole.material = _material(Color("ffb000"), 0.5, 0.8)
	var a := _track.point_at(s, lane - 0.8) + Vector3.UP
	var b := _track.point_at(s, lane + 0.8) + Vector3.UP
	_multimesh(pole, [Transform3D(Basis(Vector3.BACK, 0.6), a), Transform3D(Basis(Vector3.BACK, -0.6), b)], 400.0)


## An inflatable arch, the kind real races use.
func _place_arch(s: float, color: Color, text: String) -> void:
	var arch := Node3D.new()
	arch.name = text.capitalize() + "Arch"
	add_child(arch)
	var width := _track.data.half_width + 1.5
	arch.position = _track.point_at(s)
	arch.rotation.y = _yaw_at(s)
	var skin := _material(color, 0.42)
	var pale := _material(Color(0.95, 0.96, 0.98), 0.45)
	var parts: Array[Array] = []
	const TOP := 6.6
	for side: float in [-1.0, 1.0]:
		var foot := arch.to_local(_track.point_at(s, side * width)).y - 0.6
		var leg := _cone(0.62, 0.72, TOP - foot - 0.6)
		leg.radial_segments = 20
		parts.append([leg, Vector3(side * width, (TOP - 0.6 + foot) * 0.5, 0), Vector3.ZERO, skin])
		var bend := _cone(0.62, 0.62, 1.5)
		bend.radial_segments = 20
		parts.append([bend, Vector3(side * (width - 0.36), TOP - 0.3, 0), Vector3(0, 0, side * PI * 0.25), pale])
		var knuckle := SphereMesh.new()
		knuckle.radius = 0.63
		knuckle.height = 1.26
		parts.append([knuckle, Vector3(side * width, TOP - 0.75, 0), Vector3.ZERO, pale])
		parts.append([knuckle, Vector3(side * (width - 0.8), TOP, 0), Vector3.ZERO, pale])
	var beam := _cone(0.62, 0.62, width * 2.0 - 1.6)
	beam.radial_segments = 20
	parts.append([beam, Vector3(0, TOP, 0), Vector3(0, 0, PI * 0.5), skin])
	for part in parts:
		var mi := MeshInstance3D.new()
		mi.mesh = part[0]
		mi.position = part[1]
		mi.rotation = part[2]
		mi.material_override = part[3]
		arch.add_child(mi)
	_box(arch, Vector3(9.0, 1.7, 0.1), Vector3(0, TOP, 0.68), color.darkened(0.25))
	var checks := _box(arch, Vector3(width * 2.0, 0.5, 0.06), Vector3(0, TOP - 0.95, 0), Color.WHITE)
	checks.material_override = _checks(width * 4.0)
	var label := Label3D.new()
	label.text = text
	label.font_size = 160
	label.outline_size = 0
	label.pixel_size = 0.0085
	label.position = Vector3(0, TOP, 0.76)
	arch.add_child(label)


func _checks(count: float) -> StandardMaterial3D:
	var image := Image.create(2, 2, false, Image.FORMAT_RGB8)
	image.fill(Color(0.95, 0.95, 0.95))
	image.set_pixel(0, 0, Color(0.03, 0.03, 0.03))
	image.set_pixel(1, 1, Color(0.03, 0.03, 0.03))
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(image)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * 2.0
	return m


func _place_crowd(from: float, to: float, count: int) -> void:
	var person := _person_mesh()
	var material := ShaderMaterial.new()
	material.shader = CROWD_SHADER
	person.surface_set_material(0, material)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = person
	mm.instance_count = count
	for i in count:
		var s := _rng.randf_range(from, to)
		var side := 1.0 if i % 2 == 0 else -1.0
		var lane := side * (_track.data.half_width + 3.0 + 7.0 * _rng.randf() * _rng.randf())
		var p := _track.point_at(s, lane)
		var yaw := _yaw_at(s) + side * PI * 0.5 + _rng.randf_range(-0.4, 0.4)
		var b := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * _rng.randf_range(0.9, 1.08))
		mm.set_instance_transform(i, Transform3D(b, p))
		mm.set_instance_color(i, Color.from_hsv(_rng.randf(), _rng.randf_range(0.3, 0.9), _rng.randf_range(0.4, 0.95)))
		mm.set_instance_custom_data(i, Color(_rng.randf(), _rng.randf(), _rng.randf(), _rng.randf()))
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.visibility_range_end = 350.0
	var block := CrowdBlock.new()
	add_child(block)
	block.setup(node, material, _track.point_at((from + to) * 0.5))
	block.set_meta(&"from", from)
	block.set_meta(&"to", to)
	crowds.append(block)
	for side: float in [-1.0, 1.0]:
		_net(from, to, side * (_track.data.half_width + 2.0), Color("1a56c4"))
		_banners(from, to, side * (_track.data.half_width + 1.7))


func _place_floodlights() -> void:
	var s := _track.start_progress
	var side := 1.0
	while s < _track.finish_progress + 40.0:
		var lane := side * (_track.data.half_width + 3.0)
		var foot := _track.point_at(s, lane)
		_box(self, Vector3(0.25, 10.0, 0.25), foot + Vector3.UP * 5.0, Color(0.15, 0.16, 0.2))
		var lamp := SpotLight3D.new()
		lamp.light_color = Color(1.0, 0.86, 0.66)
		lamp.light_energy = 14.0
		lamp.spot_range = 45.0
		lamp.spot_angle = 55.0
		lamp.light_volumetric_fog_energy = 1.5
		lamp.distance_fade_enabled = true
		lamp.distance_fade_begin = 180.0
		lamp.distance_fade_length = 40.0
		lamp.position = foot + Vector3.UP * 10.0
		add_child(lamp)
		lamp.look_at(_track.point_at(s + 8.0, -lane * 0.2))
		s += 45.0
		side = -side


func _place_frozen_lake() -> void:
	var lake := PlanarMirror.new()
	lake.name = "FrozenLake"
	add_child(lake)
	var s := _track.finish_progress + 72.0
	lake.position = _track.point_at(s) + Vector3.UP * 0.06
	lake.setup(Vector2(_track.data.half_width * 2.0, 90.0))


## A ring of peaks far outside the course. Rings are close together near the
## course and wider apart in the distance, where nobody can tell.
func _build_backdrop() -> void:
	const SEGMENTS := 400
	const RINGS := 34
	var d := _track.data
	var ridges := FastNoiseLite.new()
	ridges.seed = d.terrain_seed + 99
	ridges.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	ridges.fractal_octaves = 6
	ridges.fractal_gain = 0.40
	ridges.frequency = 0.00052
	ridges.domain_warp_enabled = true
	ridges.domain_warp_amplitude = 260.0
	ridges.domain_warp_frequency = 0.0009
	var massif := FastNoiseLite.new()
	massif.seed = d.terrain_seed + 7
	massif.frequency = 0.00035
	var center := _track.point_at(lerpf(_track.start_progress, _track.finish_progress, 0.5))
	var base := _track.point_at(_track.finish_progress).y - 60.0
	var reach := d.length * 0.5 + 480.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in RINGS:
		var out := float(r) / (RINGS - 1)
		var radius := reach + 3400.0 * pow(out, 1.35)
		for i in SEGMENTS + 1:
			var a := TAU * (i % SEGMENTS) / SEGMENTS
			var p := Vector3(cos(a) * radius, 0, sin(a) * radius)
			var crest := maxf(0.0, ridges.get_noise_2d(p.x, p.z) * 0.5 + 0.5)
			var bulk := 0.55 + 0.75 * smoothstep(-0.4, 0.5, massif.get_noise_2d(p.x, p.z))
			p.y = base + smoothstep(0.0, 0.42, out) * (90.0 + 1050.0 * pow(crest, 1.5) * bulk * lerpf(0.55, 1.35, out))
			st.add_vertex(p + Vector3(center.x, 0, center.z))
	for r in RINGS - 1:
		for i in SEGMENTS:
			var a := r * (SEGMENTS + 1) + i
			var b := a + SEGMENTS + 1
			for k: int in [a, b, a + 1, a + 1, b, b + 1]:
				st.add_index(k)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "Backdrop"
	mi.mesh = st.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/mountain.gdshader")
	m.set_shader_parameter(&"snow_tint", d.snow_tint)
	m.set_shader_parameter(&"rock_color", d.rock_color)
	m.set_shader_parameter(&"rock_detail_map", Track.rock_texture(d))
	m.set_shader_parameter(&"variation", Track._noise_texture(0.008, false))
	if d.tree_line > 0.0:
		m.set_shader_parameter(&"tree_line", base + 60.0 + d.tree_line)
	mi.material_override = m
	add_child(mi)


# --- Reactions -------------------------------------------------------------

## racers: progress of everyone still skiing, in metres.
func update_crowds(racers: PackedFloat32Array, delta: float) -> void:
	for block in crowds:
		var from: float = block.get_meta(&"from")
		var to: float = block.get_meta(&"to")
		var nearest := INF
		for s in racers:
			nearest = minf(nearest, maxf(0.0, maxf(from - s, s - to)))
		block.update(nearest, delta)


func gasp() -> void:
	for block in crowds:
		block.gasp()


# --- Small helpers ---------------------------------------------------------

func _yaw_at(s: float) -> float:
	var f := _track.direction_at(s)
	return atan2(-f.x, -f.z)


func _multimesh(mesh: Mesh, xforms: Array[Transform3D], view_distance: float) -> MultiMeshInstance3D:
	if xforms.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.visibility_range_end = view_distance
	add_child(node)
	return node


func _box(parent: Node3D, size: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = _material(color, 0.6)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	parent.add_child(mi)
	return mi


static func _material(color: Color, roughness := 0.8, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = glow
	return m


static func _merge(parts: Array) -> ArrayMesh:
	# Each part is [PrimitiveMesh, Transform3D, Material]; one surface per part.
	var out := ArrayMesh.new()
	for part: Array in parts:
		var st := SurfaceTool.new()
		st.append_from(part[0], 0, part[1])
		st.set_material(part[2])
		st.commit(out)
	return out


## Three crossed cards showing a scanned fir from three sides. kind picks the
## row of the texture.
static func _fir_mesh(kind: int) -> ArrayMesh:
	const HEIGHTS: Array[float] = [8.9, 7.85]
	var tall := HEIGHTS[kind]
	var half := tall * 0.5 * 680.0 / 1024.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for view in 3:
		var angle := PI / 3.0 * view
		var front := Vector3(sin(angle), 0, cos(angle))
		var right := Vector3.UP.cross(front)
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			st.set_normal(front)
			st.set_uv(Vector2((view + corner.x) / 3.0, (kind + corner.y) / 2.0))
			st.add_vertex(right * (corner.x * 2.0 - 1.0) * half + Vector3.UP * (1.0 - corner.y) * tall)
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/tree_card.gdshader")
	m.set_shader_parameter(&"albedo_map", preload("res://assets/tex/fir.png"))
	m.set_shader_parameter(&"normal_map", preload("res://assets/tex/fir_normal.png"))
	st.set_material(m)
	return st.commit()


## A bare winter birch: trunk, limbs and fine twigs in one surface.
static func _birch_mesh(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trunk := PackedVector3Array()
	for i in 6:
		trunk.append(Vector3(rng.randf_range(-0.14, 0.14) * i * 0.5, i * 1.75 - 0.3, rng.randf_range(-0.14, 0.14) * i * 0.5))
	for i in 5:
		_limb(st, trunk[i], trunk[i + 1], 0.17 - i * 0.03, 0.14 - i * 0.03, 8, 1.0)
	for i in 17:
		var t := rng.randf_range(1.5, 4.9)
		var root := trunk[int(t)].lerp(trunk[int(t) + 1], fposmod(t, 1.0))
		var yaw := i * 2.4 + rng.randf()
		var length := lerpf(2.5, 0.9, (t - 1.5) / 3.4)
		var out := Vector3(cos(yaw), rng.randf_range(0.7, 1.3), sin(yaw)).normalized()
		var elbow := root + out * length * 0.5
		var tip := elbow + (out + Vector3(0, -0.25, 0)).normalized() * length * 0.6
		_limb(st, root, elbow, 0.045, 0.028, 4, 0.0)
		_limb(st, elbow, tip, 0.028, 0.012, 4, 0.0)
		for k in 7:
			var from := elbow.lerp(tip, rng.randf_range(-0.4, 1.0))
			var droop := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.55, 0.6), rng.randf_range(-1, 1)).normalized()
			_limb(st, from, from + (droop + out * 0.8).normalized() * rng.randf_range(0.4, 0.95), 0.013, 0.004, 3, 0.0)
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/birch.gdshader")
	m.set_shader_parameter(&"variation", Track._noise_texture(0.02, false))
	st.set_material(m)
	return st.commit()


static func _limb(st: SurfaceTool, a: Vector3, b: Vector3, r_a: float, r_b: float, sides: int, bark: float) -> void:
	var up := (b - a).normalized()
	var x := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	var y := up.cross(x)
	st.set_color(Color(bark, 0, 0))
	for i in sides:
		var p := TAU * i / sides
		var q := TAU * (i + 1) / sides
		var n0 := x * cos(p) + y * sin(p)
		var n1 := x * cos(q) + y * sin(q)
		for v: Array in [[a, n0, r_a], [a, n1, r_a], [b, n1, r_b], [a, n0, r_a], [b, n1, r_b], [b, n0, r_b]]:
			st.set_normal(v[1])
			st.add_vertex(v[0] + v[1] * v[2])


## One spectator. UV.x tells crowd.gdshader which body part each vertex is in.
static func _person_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [-1.0, 1.0]:
		_body_part(st, _tube(0.085, 0.075, 0.82), Vector3(side * 0.1, 0.41, 0), 0)
		var sleeve := _tube(0.075, 0.055, 0.62)
		_body_part(st, sleeve, Vector3(side * 0.23, 1.05, 0), 3 if side < 0.0 else 4)
		_body_part(st, _ball(0.06, 0.12), Vector3(side * 0.23, 0.72, 0), 3 if side < 0.0 else 4)
	_body_part(st, _tube(0.2, 0.235, 0.62), Vector3(0, 1.07, 0), 1)
	_body_part(st, _ball(0.21, 0.2), Vector3(0, 1.38, 0), 1)
	_body_part(st, _ball(0.115, 0.26), Vector3(0, 1.6, 0), 2)
	_body_part(st, _ball(0.128, 0.2), Vector3(0, 1.68, 0.012), 5)
	_body_part(st, _ball(0.045, 0.09), Vector3(0, 1.8, 0.012), 5)
	# A flag held in the right hand, hanging down along with the arm.
	_body_part(st, _tube(0.012, 0.012, 1.1), Vector3(0.23, 0.25, 0), 7)
	var cloth := PlaneMesh.new()
	cloth.orientation = PlaneMesh.FACE_Z
	cloth.size = Vector2(0.75, 0.48)
	cloth.subdivide_width = 5
	_body_part(st, cloth, Vector3(0.615, -0.04, 0), 6)
	st.index()
	return st.commit()


static func _body_part(st: SurfaceTool, mesh: PrimitiveMesh, at: Vector3, part: int) -> void:
	var a := mesh.get_mesh_arrays()
	for i: int in a[Mesh.ARRAY_INDEX]:
		st.set_normal(a[Mesh.ARRAY_NORMAL][i])
		st.set_uv(Vector2(part, 0))
		st.set_uv2(a[Mesh.ARRAY_TEX_UV][i])
		st.add_vertex(a[Mesh.ARRAY_VERTEX][i] + at)


static func _tube(top: float, bottom: float, height: float) -> CylinderMesh:
	var c := _cone(top, bottom, height)
	c.radial_segments = 6
	c.cap_bottom = false
	return c


static func _ball(radius: float, height: float) -> SphereMesh:
	var b := SphereMesh.new()
	b.radius = radius
	b.height = height
	b.radial_segments = 8
	b.rings = 4
	return b


static func _cone(top_radius: float, bottom_radius: float, height: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top_radius
	c.bottom_radius = bottom_radius
	c.height = height
	c.radial_segments = 8
	c.rings = 1
	return c
