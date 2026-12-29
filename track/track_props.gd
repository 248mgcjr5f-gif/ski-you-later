class_name TrackProps
extends Node3D
## Trees, rocks, piste markers, fences, crowds, gates and distant peaks.
## Everything repeated is a MultiMesh. Only hazards the player can reach get
## a collider, and each collider is slightly smaller than what you see.

enum Pattern { BOARDS, STONE, SHINGLES }

const HAZARD_GROUP := &"hazard"
const TREE_CHUNK := 150.0
const CROWD_SHADER := preload("res://shaders/crowd.gdshader")
const ROCKS: Array[Mesh] = [preload("res://assets/rocks/rock_0.res"), preload("res://assets/rocks/rock_1.res")]

var crowds: Array[CrowdBlock] = []
var _gates: MultiMeshInstance3D

var _track: Track
var _rng := RandomNumberGenerator.new()


func build(track: Track, report := Callable()) -> void:
	_track = track
	_rng.seed = track.data.terrain_seed
	var mid := lerpf(track.start_progress, track.finish_progress, 0.55)
	var steps: Array[Callable] = [
		_scatter_trees,
		_place_gates,
		_place_sprigs,
		_place_loose_snow,
		_place_netting,
		_place_start_house,
		_place_finish_gantry,
		_place_timing_posts,
		_place_crowd.bind(track.finish_progress - 60.0, track.finish_progress + 30.0, 500),
		_place_crowd.bind(track.start_progress - 10.0, track.start_progress + 25.0, 90),
		_place_crowd.bind(mid - 20.0, mid + 20.0, 140),
		_build_backdrop]
	if track.data.floodlights:
		steps.append(_place_floodlights)
	if track.data.frozen_lake_finish:
		steps.append(_place_frozen_lake)
	for i in steps.size():
		steps[i].call()
		if report.is_valid():
			report.call(lerpf(0.55, 0.95, float(i + 1) / steps.size()))
		await get_tree().process_frame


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
				_add_hazard("a tree", p, 0.28 * size, 5.0)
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
	_add_hazard("a rock", p, radius * 0.85, radius * 1.1)


func _add_hazard(kind: String, p: Vector3, radius: float, height: float) -> void:
	var cylinder := CylinderShape3D.new()
	cylinder.radius = radius
	cylinder.height = height
	var shape := CollisionShape3D.new()
	shape.shape = cylinder
	shape.position.y = height * 0.5 - 0.3
	_hazard_body(kind, shape).position = p


func _hazard_body(kind: String, shape: CollisionShape3D) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = Track.LAYER_HAZARD
	body.collision_mask = 0
	body.add_to_group(HAZARD_GROUP)
	body.set_meta(&"kind", kind)
	body.add_child(shape)
	add_child(body)
	return body


# --- Dressing (no colliders, so none of it can end a race) -----------------

## Red safety nets on the outside of every bend, two rows deep, with a collider
## in the first row. Ski into one at speed and the run is over.
func _place_netting() -> void:
	const STEP := 10.0
	for side: float in [-1.0, 1.0]:
		var from := -1.0
		var s := _track.start_progress + 30.0
		while s < _track.finish_progress - 65.0:
			var wanted := _track.curvature_at(s) * side > 0.0012
			if wanted and from < 0.0:
				from = s
			if from >= 0.0 and (not wanted or s + STEP >= _track.finish_progress - 65.0):
				if s - from > 25.0:
					_net(from, s, side * (_track.data.half_width + 1.8), Color("d3211b"), true)
					_net(from + 4.0, s, side * (_track.data.half_width + 3.8), Color("d3211b"))
					if s - from > 70.0:
						_banners((from + s) * 0.5 - 14.0, (from + s) * 0.5 + 14.0, side * (_track.data.half_width + 1.6))
				from = -1.0
			s += STEP


## One net hung between posts, following the snow.
func _net(from: float, to: float, lane: float, color: Color, solid := false) -> void:
	const HEIGHT := 1.5
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/net.gdshader")
	material.set_shader_parameter(&"color", color)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var posts: Array[Transform3D] = []
	var steps := maxi(1, roundi((to - from) / 2.5))
	var last := Vector3.ZERO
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
			if solid and i > 0:
				_net_wall(last, p)
			last = p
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
	const NAMES: Array[String] = ["SKI YOU LATER", "KITE & LARCH", "POLAR TEA", "SNOWLINE FM"]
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


func _net_wall(a: Vector3, b: Vector3) -> void:
	var box := BoxShape3D.new()
	box.size = Vector3(0.12, 2.4, a.distance_to(b) + 0.4)
	var shape := CollisionShape3D.new()
	shape.shape = box
	_hazard_body("the safety net", shape).look_at_from_position((a + b) * 0.5 + Vector3.UP * 0.8, b + Vector3.UP * 0.8)


# --- The course ------------------------------------------------------------

## A gate is two pairs of poles, each with a panel. You ski between the pairs,
## and the pair you turn round is the one next to the blue line.
func _place_gates() -> void:
	const ORANGE := Color("ff4a12")
	var cloth := ShaderMaterial.new()
	cloth.shader = preload("res://shaders/flag.gdshader")
	cloth.set_shader_parameter(&"color_a", ORANGE)
	cloth.set_shader_parameter(&"color_b", Color("ff6a2a"))
	cloth.set_shader_parameter(&"strength", 1.0)
	cloth.set_shader_parameter(&"pinned", 1.0)
	var panel := PlaneMesh.new()
	panel.orientation = PlaneMesh.FACE_Z
	panel.size = Vector2(1.45, 1.0)
	panel.subdivide_width = 8
	var pole := _material(ORANGE, 0.4, 0.25)
	var foot := _material(Color("35c04a"), 0.5)
	var parts := [[panel, Transform3D(Basis.IDENTITY, Vector3(0.725, 1.5, 0)), cloth]]
	for x: float in [0.0, 1.45]:
		parts.append([_cone(0.024, 0.034, 2.1), Transform3D(Basis.IDENTITY, Vector3(x, 1.05, 0)), pole])
		parts.append([_cone(0.042, 0.042, 0.34), Transform3D(Basis.IDENTITY, Vector3(x, 0.15, 0)), foot])
	var xforms: Array[Transform3D] = []
	for g in _track.course.gates:
		# Panels hang outside the opening, so the first pole is the one that counts.
		for lane: float in [g.left, g.right]:
			var out := -1.0 if lane == g.left else 1.0
			var turn := _yaw_at(g.s) + (PI if out < 0.0 else 0.0)
			xforms.append(Transform3D(Basis(Vector3.UP, turn), _track.point_at(g.s, lane)))
	_gates = _multimesh(_merge(parts), xforms, 700.0)


## Fir twigs stuck in the snow along both edges, as real course crews do. They
## show where the piste ends in flat light, and how fast you are going.
func _place_sprigs() -> void:
	const GAP := 5.0
	var twig := _fir_mesh(1)
	var s := _track.start_progress + 12.0
	while s < _track.finish_progress - 5.0:
		var xforms: Array[Transform3D] = []
		var end := minf(s + TREE_CHUNK, _track.finish_progress - 5.0)
		while s < end:
			for side: float in [-1.0, 1.0]:
				var p := _track.point_at(s + side * GAP * 0.25, side * (_track.data.half_width + 0.4))
				var b := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(0.07, 0.10))
				xforms.append(Transform3D(b, p - Vector3.UP * 0.08))
			s += GAP
		_multimesh(twig, xforms, 170.0)


## Lumps of snow thrown out by the skiers before you. Too small to feel, but
## near the camera they make the ground rush by.
func _place_loose_snow() -> void:
	const PER_METRE := 2.2
	const CHUNK := 40.0
	var lump := SphereMesh.new()
	lump.radius = 0.5
	lump.height = 0.8
	lump.radial_segments = 6
	lump.rings = 3
	var snow := _material(_track.data.snow_tint, 0.95)
	lump.material = snow
	var s := _track.start_progress + 6.0
	while s < _track.finish_progress:
		var xforms: Array[Transform3D] = []
		for i in int(CHUNK * PER_METRE):
			var at := s + _rng.randf() * CHUNK
			var edges := _track.course.edges_at(at)
			var lane := _rng.randf_range(edges.x - 2.0, edges.y + 2.0)
			var size := 0.05 + 0.17 * pow(_rng.randf(), 3.0)
			var b := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(size, size * 0.7, size * _rng.randf_range(0.7, 1.5)))
			xforms.append(Transform3D(b, _track.point_at(at, lane) + Vector3.UP * size * 0.1))
		var lumps := _multimesh(lump, xforms, 60.0)
		lumps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s += CHUNK


## Knock down the pole that was hit and let it spring back up.
func bend_gate(index: int, lane: float) -> void:
	var g := _track.course.gates[index]
	var which := index * 2 + (0 if absf(lane - g.left) < absf(lane - g.right) else 1)
	var home := _gates.multimesh.get_instance_transform(which)
	var axis := _track.right_at(g.s)
	var swing := func(angle: float) -> void:
		_gates.multimesh.set_instance_transform(which, Transform3D(Basis(axis, -angle) * home.basis, home.origin))
	var tween := create_tween()
	tween.tween_method(swing, 0.0, 1.25, 0.08)
	tween.tween_method(swing, 1.25, 0.0, 1.1).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


## The start hut: open at the back so the camera can look down the hill.
func _place_start_house() -> void:
	var s := _track.start_progress - 1.6
	var hut := Node3D.new()
	hut.name = "StartHouse"
	add_child(hut)
	hut.position = _track.point_at(s)
	hut.rotation.y = _yaw_at(s)
	const RED := Color("c81f26")
	const BLUE := Color("1550a8")
	for side: float in [-1.0, 1.0]:
		_box(hut, Vector3(1.1, 3.3, 3.0), Vector3(side * 2.35, 1.4, 0), RED)
		_box(hut, Vector3(0.86, 1.5, 0.06), Vector3(side * 2.35, 1.9, -1.52), BLUE)
		_box(hut, Vector3(0.06, 1.2, 2.2), Vector3(side * 1.78, 1.6, 0), BLUE)
		_sign(hut, "KITE", Vector3(side * 2.35, 2.2, -1.57), PI, 0.0032)
		_sign(hut, "LARCH", Vector3(side * 2.35, 1.6, -1.57), PI, 0.0028)
		_sign(hut, "SKI YOU LATER", Vector3(side * 1.74, 1.6, 0), -side * PI * 0.5, 0.0034)
		# The two posts that hold the starting wand.
		_box(hut, Vector3(0.14, 0.85, 0.14), Vector3(side * 0.62, 0.42, -1.1), Color(0.93, 0.94, 0.96))
	_box(hut, Vector3(5.8, 0.75, 3.0), Vector3(0, 3.42, 0), RED)
	_box(hut, Vector3(6.2, 0.1, 3.4), Vector3(0, 3.84, 0), Color(0.93, 0.95, 0.98))
	_sign(hut, "SKI YOU LATER", Vector3(0, 3.42, 1.54), 0.0, 0.0056)
	_sign(hut, _track.data.display_name.to_upper(), Vector3(0, 3.42, -1.54), PI, 0.0056)


func _sign(parent: Node3D, text: String, at: Vector3, yaw: float, pixel_size: float) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 96
	label.pixel_size = pixel_size
	label.outline_size = 0
	label.shaded = true
	label.double_sided = false
	label.position = at
	label.rotation.y = yaw
	label.visibility_range_end = 260.0
	parent.add_child(label)


## A flat banner on two slanting legs across the finish line.
func _place_finish_gantry() -> void:
	const RED := Color("d01226")
	const HIGH := 6.8
	var s := _track.finish_progress
	var half := _track.data.half_width - 1.0
	var gantry := Node3D.new()
	gantry.name = "FinishGantry"
	add_child(gantry)
	gantry.position = _track.point_at(s)
	gantry.rotation.y = _yaw_at(s)
	_box(gantry, Vector3(half * 2.0 + 3.9, 2.5, 0.8), Vector3(0, HIGH, 0), RED)
	for side: float in [-1.0, 1.0]:
		var foot := gantry.to_local(_track.point_at(s, side * half))
		var top := Vector3(side * (half + 1.0), HIGH, 0)
		var leg := _box(gantry, Vector3(2.0, top.distance_to(foot) + 0.6, 0.76), (top + foot) * 0.5, RED)
		leg.rotation.z = -side * atan2(1.0, HIGH - foot.y)
		_box(gantry, Vector3(1.4, 0.9, 0.82), foot.lerp(top, 0.42), Color("12306b")).rotation.z = leg.rotation.z
		_sign(gantry, "KITE", foot.lerp(top, 0.42) + Vector3(0, 0, 0.43), 0.0, 0.0046)
	for face: Array in [[0.42, 0.0], [-0.42, PI]]:
		var z: float = face[0]
		_sign(gantry, "FINISH", Vector3(0, HIGH, z), face[1], 0.017)
		for side: float in [-1.0, 1.0]:
			_sign(gantry, "SKI YOU LATER" if side < 0.0 else "KITE & LARCH", Vector3(side * half * 0.62, HIGH, z), face[1], 0.0085)


## Two small posts with a light beam at every intermediate time.
func _place_timing_posts() -> void:
	for i in _track.course.splits.size():
		var s := _track.course.splits[i]
		for side: float in [-1.0, 1.0]:
			var p := _track.point_at(s, side * (_track.data.half_width - 0.3))
			var post := Node3D.new()
			add_child(post)
			post.position = p
			post.rotation.y = _yaw_at(s)
			_box(post, Vector3(0.16, 1.3, 0.16), Vector3(0, 0.6, 0), Color("f2c21a"))
			_box(post, Vector3(1.3, 0.8, 0.06), Vector3(side * 0.5, 1.7, 0), Color("12306b"))
			_sign(post, "TIME %d" % (i + 1), Vector3(side * 0.5, 1.7, 0.05), 0.0, 0.0034)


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


## A ring of peaks far outside the course, cut from one eroded landscape that is
## turned another way for every course. Rings are close together near the course
## and wider apart in the distance, where nobody can tell.
func _build_backdrop() -> void:
	const SEGMENTS := 640
	const RINGS := 60
	const TILE := 8192.0
	const HEIGHT := 1250.0
	const DEPTH := 3400.0
	const RISE := 1100.0              # Metres from the first ring to full height.
	var d := _track.data
	var picture: Image = preload("res://assets/tex/mountain_height.png").get_image()
	picture.convert(Image.FORMAT_RGB8)
	var bytes := picture.get_data()
	var wide := picture.get_width()
	var center := _track.point_at(lerpf(_track.start_progress, _track.finish_progress, 0.5))
	center.y = _track.point_at(_track.finish_progress).y - 60.0
	var reach := d.length * 0.5 + 480.0
	var rng := RandomNumberGenerator.new()
	rng.seed = d.terrain_seed
	var turned := Vector2.from_angle(rng.randf() * TAU)
	var shift := Vector2(rng.randf(), rng.randf())

	var verts := PackedVector3Array()
	for r in RINGS:
		var radius := reach + DEPTH * pow(float(r) / (RINGS - 1), 1.35)
		var rise := smoothstep(0.0, RISE, radius - reach) * HEIGHT
		for i in SEGMENTS + 1:
			var a := TAU * (i % SEGMENTS) / SEGMENTS
			var x := cos(a) * radius
			var z := sin(a) * radius
			# Height between four pixels. Red is the coarse part, green the fine.
			var u := fposmod((x * turned.x - z * turned.y) / TILE + shift.x, 1.0) * wide - 0.5
			var v := fposmod((x * turned.y + z * turned.x) / TILE + shift.y, 1.0) * wide - 0.5
			var u0 := floori(u)
			var v0 := floori(v)
			var top := (posmod(v0, wide) * wide + posmod(u0, wide)) * 3
			var top_next := (posmod(v0, wide) * wide + posmod(u0 + 1, wide)) * 3
			var low := (posmod(v0 + 1, wide) * wide + posmod(u0, wide)) * 3
			var low_next := (posmod(v0 + 1, wide) * wide + posmod(u0 + 1, wide)) * 3
			var h := lerpf(
				lerpf(bytes[top] * 256 + bytes[top + 1], bytes[top_next] * 256 + bytes[top_next + 1], u - u0),
				lerpf(bytes[low] * 256 + bytes[low + 1], bytes[low_next] * 256 + bytes[low_next + 1], u - u0), v - v0) / 65535.0
			verts.append(center + Vector3(x, h * rise, z))
	# The valley floor inside the first ring, seen from courses along a ridge.
	verts.append(center)
	var indices := PackedInt32Array()
	for i in SEGMENTS:
		indices.append_array([RINGS * (SEGMENTS + 1), i, i + 1])
	for r in RINGS - 1:
		for i in SEGMENTS:
			var a := r * (SEGMENTS + 1) + i
			var b := a + SEGMENTS + 1
			indices.append_array([a, b, a + 1, a + 1, b, b + 1])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in verts:
		st.add_vertex(p)
	for i in indices:
		st.add_index(i)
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
	m.set_shader_parameter(&"bedded", 1.0 if d.layered_rock else 0.0)
	m.set_shader_parameter(&"variation", Track._noise_texture(0.008, false))
	m.set_shader_parameter(&"detail", preload("res://assets/tex/mountain_detail.png"))
	m.set_shader_parameter(&"heights", preload("res://assets/tex/mountain_height.png"))
	m.set_shader_parameter(&"middle", center)
	m.set_shader_parameter(&"shape", Vector4(reach, RISE, HEIGHT, 0.0))
	m.set_shader_parameter(&"turn", Vector4(turned.x, turned.y, shift.x, shift.y))
	m.set_shader_parameter(&"tile", TILE)
	m.set_shader_parameter(&"haze_color", d.sky_horizon.lerp(d.sky_top, 0.65 if d.floodlights else 0.3))
	# The browser's renderer shows the same haze much paler.
	var clear := 1.0 if RenderingServer.get_current_rendering_method() == "forward_plus" else 0.45
	m.set_shader_parameter(&"haze", (0.00003 + d.fog_density * 0.18) * clear)
	if d.tree_line > 0.0:
		m.set_shader_parameter(&"tree_line", center.y + 60.0 + d.tree_line)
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


## Walls, roofs and posts whose boards, stones or shingles have real depth.
static func _building(pattern: Pattern, color: Color, depth := 0.05, round_radius := 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/building.gdshader")
	m.set_shader_parameter(&"depth_map", preload("res://assets/tex/building_depth.png"))
	m.set_shader_parameter(&"color", color)
	m.set_shader_parameter(&"channel", [Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)][pattern])
	m.set_shader_parameter(&"depth", depth)
	m.set_shader_parameter(&"round_radius", round_radius)
	# Boards run up a post, not round it.
	m.set_shader_parameter(&"turned", 1.0 if round_radius > 0.0 and pattern == Pattern.BOARDS else 0.0)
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
	m.set_shader_parameter(&"depth_map", preload("res://assets/tex/fir_depth.png"))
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
