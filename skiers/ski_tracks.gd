class_name SkiTracks
extends Node3D
## Two grooves behind a skier. Finished pieces are frozen, so only the newest
## short piece of mesh is rebuilt as the skier moves.

const POINTS_PER_PIECE := 14
const LIFT := 0.025        ## Metres above the snow, to avoid flicker.
const SKI_GAP := 0.135
const SKI_WIDTH := 0.05

@export var step := 0.8        ## Metres between points.
@export var max_pieces := 14

static var _material: ShaderMaterial

var _pieces: Array[MeshInstance3D] = []
var _points: Array[Transform3D] = []
var _last := Vector3.INF


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = preload("res://shaders/ski_groove.gdshader")
		_material.set_shader_parameter(&"half_width", SKI_WIDTH)


## Call every physics tick. at: position on the snow. right: unit vector.
## Pass touching = false in the air to leave a gap.
func mark(at: Vector3, right: Vector3, touching: bool) -> void:
	if not touching:
		_break()
		return
	if _last.is_finite() and at.distance_to(_last) > 8.0:
		_break()  # Teleported by a reset.
	if _last.is_finite() and at.distance_to(_last) < step:
		return
	_last = at
	if _points.is_empty():
		_start_piece()
	_points.append(Transform3D(Basis(right, Vector3.UP, Vector3.BACK), at + Vector3.UP * LIFT))
	if _points.size() >= 2:
		_rebuild()
	if _points.size() >= POINTS_PER_PIECE:
		var joint := _points[-1]
		_points.clear()
		_start_piece()
		_points.append(joint)


func _break() -> void:
	_points.clear()
	_last = Vector3.INF


func _start_piece() -> void:
	var piece: MeshInstance3D
	if _pieces.size() >= max_pieces:
		piece = _pieces.pop_front()
		piece.mesh = null
	else:
		piece = MeshInstance3D.new()
		piece.material_override = _material
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		piece.visibility_range_end = 90.0
		add_child(piece)
	_pieces.append(piece)


func _rebuild() -> void:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var tangents := PackedFloat32Array()
	for side: float in [-1.0, 1.0]:
		for i in _points.size() - 1:
			var a := _points[i]
			var b := _points[i + 1]
			var in_a := a.origin + a.basis.x * (side * SKI_GAP - SKI_WIDTH)
			var out_a := a.origin + a.basis.x * (side * SKI_GAP + SKI_WIDTH)
			var in_b := b.origin + b.basis.x * (side * SKI_GAP - SKI_WIDTH)
			var out_b := b.origin + b.basis.x * (side * SKI_GAP + SKI_WIDTH)
			verts.append_array([in_a, in_b, out_a, out_a, in_b, out_b])
			for left: bool in [true, true, false, false, true, false]:
				uvs.append(Vector2(-1.0 if left else 1.0, 0.0))
			for x: Vector3 in [a.basis.x, b.basis.x, a.basis.x, a.basis.x, b.basis.x, b.basis.x]:
				tangents.append_array([x.x, x.y, x.z, 1.0])
	normals.resize(verts.size())
	normals.fill(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_pieces[-1].mesh = mesh
