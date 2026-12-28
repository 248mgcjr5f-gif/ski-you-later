class_name Cup
extends Control
## The trophy. One outline makes both the small icon and the real cup that turns
## at the ceremony.

const METALS: Array[Color] = [Look.GOLD, Look.SILVER, Look.BRONZE]
## Radius and height of the outline, from the foot to the rim. The cup is 1 high.
const OUTLINE: Array[Vector2] = [
	Vector2(0.0, 0.0), Vector2(0.21, 0.0), Vector2(0.21, 0.05), Vector2(0.17, 0.07), Vector2(0.09, 0.13),
	Vector2(0.045, 0.22), Vector2(0.04, 0.31), Vector2(0.075, 0.335), Vector2(0.04, 0.36), Vector2(0.06, 0.40),
	Vector2(0.15, 0.46), Vector2(0.22, 0.56), Vector2(0.255, 0.70), Vector2(0.265, 0.85), Vector2(0.30, 0.985),
	Vector2(0.31, 1.0), Vector2(0.29, 1.0), Vector2(0.245, 0.85), Vector2(0.20, 0.60), Vector2(0.0, 0.48),
]

var place := 1


func _init(p_place := 1, height := 30.0) -> void:
	place = p_place
	custom_minimum_size = Vector2(height * 0.95, height)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var h := minf(size.y, size.x / 0.95)
	var foot := Vector2(size.x * 0.5, (size.y + h) * 0.5)
	var right := PackedVector2Array()
	var left := PackedVector2Array()
	for i in 16:  # The inside of the bowl cannot be seen from the side.
		right.append(foot + Vector2(OUTLINE[i].x, -OUTLINE[i].y) * h)
		left.append(foot + Vector2(-OUTLINE[i].x, -OUTLINE[i].y) * h)
	left.reverse()
	for side: float in [-1.0, 1.0]:
		draw_polyline(_handle(side, foot, h), METALS[place - 1].darkened(0.15), maxf(h * 0.05, 1.5), true)
	draw_colored_polygon(right + left, METALS[place - 1])


static func _handle(side: float, foot: Vector2, h: float) -> PackedVector2Array:
	var line := PackedVector2Array()
	for p in handle_points():
		line.append(foot + Vector2(p.x * side, -p.y) * h)
	return line


static func handle_points() -> PackedVector2Array:
	var line := PackedVector2Array()
	for i in 13:
		var a := lerpf(1.35, -1.75, i / 12.0)
		line.append(Vector2(0.25 + 0.17 * cos(a), 0.72 + 0.17 * sin(a)))
	return line


static func build_mesh(p_place: int) -> MeshInstance3D:
	const AROUND := 48
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in OUTLINE.size() - 1:
		tool.set_smooth_group(i if OUTLINE[i].y < 0.08 else 100)
		for k in AROUND:
			var a := _turn(OUTLINE[i], k, AROUND)
			var b := _turn(OUTLINE[i], k + 1, AROUND)
			var c := _turn(OUTLINE[i + 1], k + 1, AROUND)
			var d := _turn(OUTLINE[i + 1], k, AROUND)
			for v: Vector3 in [a, b, c, a, c, d]:
				tool.add_vertex(v)
	# Handles: a round tube along the same curve as the icon.
	tool.set_smooth_group(200)
	var curve := handle_points()
	for side: float in [-1.0, 1.0]:
		for i in curve.size() - 1:
			for k in 8:
				var a := _tube(curve, i, k, side)
				var b := _tube(curve, i, k + 1, side)
				var c := _tube(curve, i + 1, k + 1, side)
				var d := _tube(curve, i + 1, k, side)
				for v: Vector3 in ([a, b, c, a, c, d] if side > 0.0 else [a, c, b, a, d, c]):
					tool.add_vertex(v)
	tool.generate_normals()
	var metal := ShaderMaterial.new()
	metal.shader = preload("res://shaders/cup.gdshader")
	metal.set_shader_parameter(&"metal", METALS[p_place - 1])
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	node.material_override = metal
	return node


static func _turn(p: Vector2, k: int, around: int) -> Vector3:
	var a := TAU * (k % around) / around
	return Vector3(cos(a) * p.x, p.y, sin(a) * p.x)


static func _tube(curve: PackedVector2Array, i: int, k: int, side: float) -> Vector3:
	var along := (curve[mini(i + 1, curve.size() - 1)] - curve[maxi(i - 1, 0)]).normalized()
	var out := Vector2(-along.y, along.x)
	var a := TAU * (k % 8) / 8.0
	var p := curve[i] + out * cos(a) * 0.022
	return Vector3(p.x * side, p.y, sin(a) * 0.022)
