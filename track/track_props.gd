class_name TrackProps
extends Node3D
## Trees, rocks, piste markers, fences, crowds, gates and distant peaks.
## Everything repeated is a MultiMesh. Only hazards the player can reach get
## a collider, and each collider is slightly smaller than what you see.

const HAZARD_GROUP := &"hazard"
const TREE_CHUNK := 150.0
const CROWD_SHADER := preload("res://shaders/crowd.gdshader")

var crowds: Array[CrowdBlock] = []

var _track: Track
var _rng := RandomNumberGenerator.new()


func build(track: Track) -> void:
	_track = track
	_rng.seed = track.data.terrain_seed
	_scatter_trees()
	_scatter_piste_rocks()
	_place_markers()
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
	var mesh := _conifer_mesh() if d.tree_style == TrackData.TreeStyle.CONIFER else _birch_mesh()
	var s := _track.start_progress
	while s < _track.finish_progress + 40.0:
		var xforms: Array[Transform3D] = []
		for i in int(d.trees_per_100m * TREE_CHUNK / 100.0):
			var at := s + _rng.randf() * TREE_CHUNK
			# Never closer than 4 m to the piste edge; denser further out.
			var out := d.half_width + 4.0 + 60.0 * sqrt(_rng.randf())
			var lane := out * (1.0 if _rng.randf() < 0.5 else -1.0)
			var size := _rng.randf_range(0.8, 1.7)
			var p := _track.point_at(at, lane)
			var b := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * size)
			xforms.append(Transform3D(b, p - Vector3.UP * 0.3))
			if out < d.half_width + 30.0:
				_add_hazard("tree", p, at, lane, 0.28 * size, 5.0)
		_multimesh(mesh, xforms, 900.0)
		s += TREE_CHUNK


func _scatter_side_rocks() -> void:
	var d := _track.data
	var xforms: Array[Transform3D] = []
	var s := _track.start_progress + 20.0
	while s < _track.finish_progress:
		var lane := (d.half_width + _rng.randf_range(5.0, 40.0)) * (1.0 if _rng.randf() < 0.5 else -1.0)
		_add_rock(xforms, s, lane, _rng.randf_range(0.9, 2.6))
		s += _rng.randf_range(4.0, 12.0)
	_multimesh(_rock_mesh(), xforms, 900.0)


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
	_multimesh(_rock_mesh(), xforms, 600.0)


func _near_jump_landing(s: float) -> bool:
	for js in _track.jump_marks:
		if s > js - 45.0 and s < js + 110.0:
			return true
	return false


func _add_rock(xforms: Array[Transform3D], s: float, lane: float, radius: float) -> void:
	var p := _track.point_at(s, lane)
	var b := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(radius, radius * 0.9, radius))
	xforms.append(Transform3D(b, p + Vector3.UP * radius * 0.25))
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

func _place_markers() -> void:
	var pole := CylinderMesh.new()
	pole.top_radius = 0.04
	pole.bottom_radius = 0.05
	pole.height = 1.8
	for side: float in [-1.0, 1.0]:
		var xforms: Array[Transform3D] = []
		var s := _track.start_progress
		while s <= _track.finish_progress:
			var p := _track.point_at(s, side * _track.data.half_width)
			xforms.append(Transform3D(Basis.IDENTITY, p + Vector3.UP * 0.8))
			s += 14.0
		var color := Color("e0261c") if side < 0.0 else Color("1c56e0")
		pole = pole.duplicate()
		pole.material = _material(color, 0.5, 0.35)
		_multimesh(pole, xforms, 500.0)


func _warning_poles(s: float, lane: float) -> void:
	var pole := CylinderMesh.new()
	pole.top_radius = 0.05
	pole.bottom_radius = 0.05
	pole.height = 2.2
	pole.material = _material(Color("ffb000"), 0.5, 0.8)
	var a := _track.point_at(s, lane - 0.8) + Vector3.UP
	var b := _track.point_at(s, lane + 0.8) + Vector3.UP
	_multimesh(pole, [Transform3D(Basis(Vector3.BACK, 0.6), a), Transform3D(Basis(Vector3.BACK, -0.6), b)], 400.0)


func _place_arch(s: float, color: Color, text: String) -> void:
	var arch := Node3D.new()
	arch.name = text.capitalize() + "Arch"
	add_child(arch)
	var width := _track.data.half_width + 1.5
	arch.position = _track.point_at(s)
	arch.rotation.y = _yaw_at(s)
	for side: float in [-1.0, 1.0]:
		_box(arch, Vector3(0.5, 7.0, 0.5), Vector3(side * width, 3.0, 0), color)
	_box(arch, Vector3(width * 2.0 + 0.5, 1.4, 0.5), Vector3(0, 6.6, 0), color)
	var label := Label3D.new()
	label.text = text
	label.font_size = 160
	label.outline_size = 0
	label.pixel_size = 0.007
	label.position = Vector3(0, 6.6, 0.3)
	arch.add_child(label)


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
		mm.set_instance_custom_data(i, Color(_rng.randf(), _rng.randf(), 0, 0))
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.visibility_range_end = 350.0
	var block := CrowdBlock.new()
	add_child(block)
	block.setup(node, material, _track.point_at((from + to) * 0.5))
	block.set_meta(&"from", from)
	block.set_meta(&"to", to)
	crowds.append(block)
	# Fence between crowd and piste.
	for side: float in [-1.0, 1.0]:
		var s := from
		while s < to:
			var panel := _box(self, Vector3(0.06, 1.0, 5.0),
				_track.point_at(s, side * (_track.data.half_width + 2.0)) + Vector3.UP * 0.4, Color("e8542a"))
			panel.rotation.y = _yaw_at(s)
			s += 5.0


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


## A ring of noisy peaks far outside the course.
func _build_backdrop() -> void:
	const SEGMENTS := 160
	const RINGS := 9
	var noise := FastNoiseLite.new()
	noise.seed = _track.data.terrain_seed + 99
	noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	noise.frequency = 0.0011
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var center := _track.point_at(lerpf(_track.start_progress, _track.finish_progress, 0.5))
	var base := _track.point_at(_track.finish_progress).y - 60.0
	var reach := _track.data.length * 0.5 + 500.0
	for r in RINGS:
		for i in SEGMENTS + 1:
			var a := TAU * (i % SEGMENTS) / SEGMENTS
			var radius := reach + r * 260.0
			var p := Vector3(cos(a) * radius, 0, sin(a) * radius)
			var lift := smoothstep(0.0, 6.0, r)
			p.y = base + lift * (320.0 + 900.0 * maxf(0.0, noise.get_noise_2d(p.x, p.z) + 0.35))
			st.set_color(Color(0, 0, 0))
			st.set_uv(Vector2(p.x, p.z) * 0.01)
			st.add_vertex(p + Vector3(center.x, 0, center.z))
	for r in RINGS - 1:
		for i in SEGMENTS:
			var a := r * (SEGMENTS + 1) + i
			var b := a + SEGMENTS + 1
			for k: int in [a, b, a + 1, a + 1, b, b + 1]:
				st.add_index(k)
	st.generate_normals()
	st.generate_tangents()
	var mi := MeshInstance3D.new()
	mi.name = "Backdrop"
	mi.mesh = st.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ShaderMaterial.new()
	m.shader = Track.SNOW_SHADER
	m.set_shader_parameter(&"snow_tint", _track.data.snow_tint)
	m.set_shader_parameter(&"rock_color", _track.data.rock_color)
	m.set_shader_parameter(&"detail_normal", Track._noise_texture(0.035, true))
	m.set_shader_parameter(&"variation", Track._noise_texture(0.008, false))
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


func _multimesh(mesh: Mesh, xforms: Array[Transform3D], view_distance: float) -> void:
	if xforms.is_empty():
		return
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


static func _conifer_mesh() -> ArrayMesh:
	var green := _material(Color(0.07, 0.17, 0.12), 0.95)
	var white := _material(Color(0.9, 0.94, 1.0), 0.85)
	var bark := _material(Color(0.2, 0.13, 0.09), 0.95)
	var parts := [[_cone(0.22, 0.28, 2.0), Transform3D(Basis.IDENTITY, Vector3(0, 1.0, 0)), bark]]
	for i in 4:
		var y := 2.0 + i * 1.45
		var r := 1.9 - i * 0.42
		parts.append([_cone(0.0, r, 2.4), Transform3D(Basis.IDENTITY, Vector3(0, y, 0)), green])
		parts.append([_cone(0.0, r * 0.74, 1.8), Transform3D(Basis.IDENTITY, Vector3(0, y + 0.42, 0)), white])
	return _merge(parts)


static func _birch_mesh() -> ArrayMesh:
	var bark := _material(Color(0.82, 0.8, 0.76), 0.8)
	var twig := _material(Color(0.3, 0.22, 0.2), 0.95)
	var parts := [[_cone(0.06, 0.2, 8.0), Transform3D(Basis.IDENTITY, Vector3(0, 4.0, 0)), bark]]
	for i in 7:
		var b := Basis(Vector3.UP, i * 2.4) * Basis(Vector3.BACK, 0.75)
		parts.append([_cone(0.01, 0.05, 2.6), Transform3D(b, Vector3(0, 3.6 + i * 0.6, 0) + b.y * 1.2), twig])
	return _merge(parts)


static func _rock_mesh() -> ArrayMesh:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 9
	sphere.rings = 5
	return _merge([[sphere, Transform3D.IDENTITY, _material(Color(0.22, 0.21, 0.22), 0.95)]])


static func _person_mesh() -> ArrayMesh:
	var body := CapsuleMesh.new()
	body.radius = 0.24
	body.height = 1.3
	body.radial_segments = 8
	body.rings = 2
	var head := SphereMesh.new()
	head.radius = 0.15
	head.height = 0.3
	head.radial_segments = 8
	head.rings = 4
	var st := SurfaceTool.new()
	st.append_from(body, 0, Transform3D(Basis.IDENTITY, Vector3(0, 0.7, 0)))
	st.append_from(head, 0, Transform3D(Basis.IDENTITY, Vector3(0, 1.52, 0)))
	return st.commit()


static func _cone(top_radius: float, bottom_radius: float, height: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top_radius
	c.bottom_radius = bottom_radius
	c.height = height
	c.radial_segments = 8
	c.rings = 1
	return c
