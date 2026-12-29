class_name SnowPatch
extends Node3D
## Fine snow around the skier: a dense mesh with real bumps, in which the skis
## press trenches and push up banks. It lies on the coarse terrain, which sinks
## away underneath it. Only for the eye: skiing still uses the smooth terrain.

const CELLS := Vector2i(10, 20)         ## Size in cells of the coarse terrain.
const BEHIND := 6                       ## Of those, cells behind the skier.
const FINENESS: Array[int] = [5, 8, 12] ## Pieces per cell, by quality.
const WINDOW := 26.0                    ## Metres covered by the painted trenches.
const PIXELS := 1024
const STEP := 0.4                       ## Metres between trench points.
const KEEP := 40                        ## Points, enough for the window.
const SKI_GAP := 0.135
const NEAR_TIP := 0.95                  ## The trench starts under the tips.

var _track: Track
var _subject: Node3D
var _mesh := MeshInstance3D.new()
var _material := ShaderMaterial.new()
var _painter := SubViewport.new()
var _strips := MeshInstance2D.new()
var _strip_mesh := ArrayMesh.new()
# One entry per point: position, direction across, half width, depth, joined.
var _points: Array[Array] = []
var _fineness := 0


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_mesh)
	_painter.size = Vector2i(PIXELS, PIXELS)
	_painter.disable_3d = true
	_painter.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var plain := ColorRect.new()
	plain.color = Color8(128, 128, 128)
	plain.size = Vector2(PIXELS, PIXELS)
	_painter.add_child(plain)
	var ink := ShaderMaterial.new()
	ink.shader = preload("res://shaders/ski_press.gdshader")
	_strips.material = ink
	_strips.mesh = _strip_mesh
	_painter.add_child(_strips)
	add_child(_painter)
	Settings.changed.connect(_build_mesh)


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set(&"snow_patch", Vector4.ZERO)
	RenderingServer.global_shader_parameter_set(&"pressed_circle", Vector3.ZERO)


func setup(track: Track) -> void:
	_track = track
	_material.shader = preload("res://shaders/snow_dense.gdshader")
	# Everything that makes this course's snow look the way it does.
	for p: Dictionary in _track.snow.shader.get_shader_uniform_list():
		var value: Variant = _track.snow.get_shader_parameter(p.name)
		if value != null:
			_material.set_shader_parameter(p.name, value)
	_material.set_shader_parameter(&"coarse_ground", track.coarse_ground)
	_material.set_shader_parameter(&"coarse_rows", track.coarse_rows)
	_material.set_shader_parameter(&"first_at", Vector2(-track.data.half_width, -Track.START_PAD))
	_material.set_shader_parameter(&"cell_size", Vector2(Track.COLUMN_STEP, Track.ROW_STEP))
	_material.set_shader_parameter(&"half_width", track.data.half_width)
	_material.set_shader_parameter(&"pressed", _painter.get_texture())
	_mesh.material_override = _material
	_mesh.custom_aabb = AABB(Vector3.ONE * -20000.0, Vector3.ONE * 40000.0)
	_build_mesh()


## Call every frame with whoever is on camera.
func follow(subject: Node3D) -> void:
	if subject != _subject:
		_subject = subject
		_points.clear()
	var now := subject.get_global_transform_interpolated()
	var d := -now.origin.z
	var u := now.origin.x - _track.center_x(d)
	var column := int(floor((u + _track.data.half_width) / Track.COLUMN_STEP)) - CELLS.x / 2
	var row := int(floor((d + Track.START_PAD) / Track.ROW_STEP)) - BEHIND
	column = clampi(column, 0, _track.piste_columns() - 1 - CELLS.x)
	row = clampi(row, 0, _track.coarse_rows.get_width() - 1 - CELLS.y)
	_material.set_shader_parameter(&"first_cell", Vector2i(column, row))
	var left := column * Track.COLUMN_STEP - _track.data.half_width
	var top := row * Track.ROW_STEP - Track.START_PAD
	RenderingServer.global_shader_parameter_set(&"snow_patch", Vector4(
		top, top + CELLS.y * Track.ROW_STEP, left, left + CELLS.x * Track.COLUMN_STEP))

	# Move by whole pixels, or the trenches shimmer.
	var pixel := WINDOW / PIXELS
	var middle := Vector2(snappedf(now.origin.x, pixel), snappedf(now.origin.z, pixel))
	_material.set_shader_parameter(&"pressed_window", Vector3(middle.x, middle.y, WINDOW))
	# Off the piste there is no fine snow, so the simple tracks stay visible.
	var on_patch := u > left and u < left + CELLS.x * Track.COLUMN_STEP
	RenderingServer.global_shader_parameter_set(&"pressed_circle", Vector3(middle.x, middle.y, WINDOW * 0.45 if on_patch else 0.0))
	_remember(now)
	_paint(now, middle)


## Notes where the skis are, how deep they cut and how much they skid.
func _remember(now: Transform3D) -> void:
	var speed: float = _subject.get(&"speed")
	var load_share := 0.0
	var skid := 0.0
	var touching := true
	if _subject is PlayerSkier:
		var player := _subject as PlayerSkier
		touching = player.is_on_floor()
		load_share = minf(player.strain, 1.2)
		skid = player.side_slip / maxf(speed, 3.0)
	elif _subject is CpuSkier:
		var rival := _subject as CpuSkier
		load_share = absf(rival.run.read(rival.run.load, rival.clock)) / SkiPhysics.HOLD_UPRIGHT
	var point := _point(now, load_share, skid, touching)
	if not _points.is_empty():
		var gap: float = (_points[-1][0] as Vector2).distance_to(point[0])
		if gap > 8.0:
			_points.clear()  # Moved by a reset.
		elif gap < STEP:
			return
	_points.append(point)
	if _points.size() > KEEP:
		_points.pop_front()


func _point(now: Transform3D, load_share: float, skid: float, touching: bool) -> Array:
	var across := Vector2(now.basis.x.x, now.basis.x.z).normalized()
	# A skidding ski scrapes sideways and ploughs a wide, shallow path.
	var half := 0.055 + 0.42 * clampf(skid, 0.0, 0.8)
	var depth := (0.045 + 0.045 * load_share) * (1.0 - 0.3 * clampf(skid * 2.0, 0.0, 1.0))
	return [Vector2(now.origin.x, now.origin.z), across, half, depth, touching]


func _paint(now: Transform3D, middle: Vector2) -> void:
	_strip_mesh.clear_surfaces()
	if _points.is_empty():
		return
	var line := _points.duplicate()
	# The newest stretch runs on to the tips of the skis.
	var ahead := Vector2(-now.basis.z.x, -now.basis.z.z).normalized()
	var last: Array = _points[-1]
	for reach: float in [0.05, NEAR_TIP]:
		line.append([Vector2(now.origin.x, now.origin.z) + ahead * reach, last[1], last[2], last[3] * (1.0 if reach < 0.5 else 0.3), last[4]])
	var verts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var scale_up := PIXELS / WINDOW
	for side: float in [-1.0, 1.0]:
		for i in line.size() - 1:
			if not line[i][4] or not line[i + 1][4]:
				continue
			var corners: Array[Vector2] = []
			for p: Array in [line[i], line[i + 1]]:
				var at: Vector2 = p[0] + p[1] * side * SKI_GAP - middle
				corners.append((at - p[1] * p[2] * 2.0) * scale_up + Vector2.ONE * PIXELS * 0.5)
				corners.append((at + p[1] * p[2] * 2.0) * scale_up + Vector2.ONE * PIXELS * 0.5)
			for k: int in [0, 2, 1, 1, 2, 3]:
				var p: Array = line[i + (k >> 1)]
				verts.append(corners[k])
				uvs.append(Vector2(-1.0 if k % 2 == 0 else 1.0, p[2] * 2.0))
				colors.append(Color(p[1].x * 0.5 + 0.5, p[1].y * 0.5 + 0.5, p[3] / 0.2))
	if verts.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	_strip_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


## A flat grid counted in cells. The shader lays it on the snow.
func _build_mesh() -> void:
	var pieces := FINENESS[Settings.quality]
	if pieces == _fineness or _track == null:
		return
	_fineness = pieces
	# In the browser four shadow maps of this mesh cost more than they show.
	_mesh.cast_shadow = (GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if Settings.quality == Settings.Quality.LOW or OS.has_feature("web")
		else GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
	var across := CELLS.x * pieces + 1
	var down := CELLS.y * pieces + 1
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for r in down:
		for c in across:
			verts.append(Vector3(float(c) / pieces, 0.0, float(r) / pieces))
			uvs.append(Vector2(CELLS))
			normals.append(Vector3.UP)
	for r in down - 1:
		for c in across - 1:
			var a := r * across + c
			for i: int in [a, a + across, a + 1, a + 1, a + across, a + across + 1]:
				indices.append(i)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_mesh.mesh = mesh
