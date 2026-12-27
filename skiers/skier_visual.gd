class_name SkierVisual
extends Node3D
## Procedural stand-in skier with jointed arms and legs. Replace it with a
## rigged character later and keep build(), pose() and tumble().

const THIGH := 0.44
const SHIN := 0.44
const UPPER_ARM := 0.30
const FOREARM := 0.30

var _parts := {}          # name -> MeshInstance3D
var _torso_length := 0.52


func build(suit: Color) -> void:
	var cloth := TrackProps._material(suit, 0.55)
	var trim := TrackProps._material(Color(0.10, 0.11, 0.15), 0.6)
	var bib := TrackProps._material(Color(0.95, 0.95, 0.97), 0.7)
	var dark := TrackProps._material(Color(0.05, 0.05, 0.07), 0.35)
	var skin := TrackProps._material(Color(0.78, 0.58, 0.47), 0.7)
	var visor := TrackProps._material(Color(0.95, 0.55, 0.1), 0.08)
	visor.metallic = 0.8
	for side: float in [-1.0, 1.0]:
		var n := "l" if side < 0.0 else "r"
		_box("ski_" + n, Vector3(0.085, 0.025, 1.75), cloth).position = Vector3(side * 0.16, 0.03, -0.12)
		var tip := _box("tip_" + n, Vector3(0.085, 0.02, 0.22), cloth)
		tip.position = Vector3(side * 0.16, 0.065, -1.09)
		tip.rotation.x = 0.38
		_box("boot_" + n, Vector3(0.12, 0.2, 0.3), dark).position = Vector3(side * 0.16, 0.14, 0.0)
		_limb("shin_" + n, 0.07, SHIN, trim)
		_limb("thigh_" + n, 0.095, THIGH, trim)
		_limb("upper_" + n, 0.06, UPPER_ARM, cloth)
		_limb("fore_" + n, 0.05, FOREARM, trim)
		_ball("glove_" + n, 0.065, dark)
		_limb("pole_" + n, 0.011, 1.05, dark)
	_limb("torso", 0.17, _torso_length + 0.2, cloth)
	_limb("bib", 0.176, 0.12, bib)
	_limb("hips", 0.13, 0.34, trim)
	_ball("helmet", 0.145, bib)
	_ball("face", 0.115, skin)
	_box("goggles", Vector3(0.2, 0.075, 0.06), visor)
	pose(0.0, 0.0)


## lean: radians, positive leans left. tuck: 0..1. crouch: 0..1 after landings.
func pose(lean: float, tuck: float, crouch := 0.0) -> void:
	rotation = Vector3(0.0, 0.0, lean)
	var hip := Vector3(0.0, lerpf(0.86, 0.60, tuck) - 0.22 * crouch, lerpf(0.10, 0.30, tuck) + 0.05 * crouch)
	var bend := lerpf(0.42, 1.32, tuck) + 0.25 * crouch
	var spine := Vector3(0.0, cos(bend), -sin(bend))
	var chest := hip + spine * _torso_length
	_span("torso", hip + spine * 0.05, chest)
	_span("bib", hip + spine * 0.24, hip + spine * 0.42)
	_span("hips", hip + Vector3.LEFT * 0.12, hip + Vector3.RIGHT * 0.12)
	var head := chest + spine * 0.16 + Vector3(0.0, 0.10, -0.06)
	_parts["helmet"].position = head
	_parts["face"].position = head + Vector3(0.0, -0.045, -0.05)
	_parts["goggles"].position = head + Vector3(0.0, -0.005, -0.125)
	for side: float in [-1.0, 1.0]:
		var n := "l" if side < 0.0 else "r"
		# When leaning, the inside leg bends more, as in a real carve.
		var ankle := Vector3(side * 0.16, 0.22, 0.02)
		var hip_joint := hip + Vector3(side * 0.11, 0.0, 0.0)
		var knee := _joint(hip_joint, ankle, THIGH, SHIN, Vector3.FORWARD)
		_span("thigh_" + n, hip_joint, knee)
		_span("shin_" + n, knee, ankle)
		var shoulder := chest + Vector3(side * 0.21, -0.02, 0.0)
		var wide := Vector3(side * 0.42, 0.92, -0.30 + 0.1 * side * lean)
		var tight := head + Vector3(side * 0.09, -0.16, -0.27)
		var hand := wide.lerp(tight, tuck)
		hand = shoulder + (hand - shoulder).limit_length(UPPER_ARM + FOREARM - 0.02)
		var elbow := _joint(shoulder, hand, UPPER_ARM, FOREARM, Vector3(side * 0.8, -0.6, 0.3))
		_span("upper_" + n, shoulder, elbow)
		_span("fore_" + n, elbow, hand)
		_parts["glove_" + n].position = hand
		var along := Vector3(side * 0.12, -0.75, 0.75).lerp(Vector3(side * 0.10, 0.02, 1.0), tuck).normalized()
		_span("pole_" + n, hand - along * 0.05, hand + along)


func tumble(delta: float, speed: float) -> void:
	rotation.x -= delta * clampf(speed * 0.8, 0.0, 10.0)
	rotation.z += delta * clampf(speed * 0.35, 0.0, 4.0)


## Middle joint of a two-bone limb that bends towards "hint".
static func _joint(a: Vector3, b: Vector3, len_a: float, len_b: float, hint: Vector3) -> Vector3:
	var to := b - a
	var d := clampf(to.length(), 0.05, len_a + len_b - 0.001)
	var dir := to.normalized()
	var x := (len_a * len_a - len_b * len_b + d * d) / (2.0 * d)
	var h := sqrt(maxf(len_a * len_a - x * x, 0.0))
	return a + dir * x + hint.slide(dir).normalized() * h


## Point a capsule (which stands along Y) from a to b.
func _span(part: String, a: Vector3, b: Vector3) -> void:
	var y := (b - a).normalized()
	var x := y.cross(Vector3.BACK if absf(y.z) < 0.9 else Vector3.UP).normalized()
	(_parts[part] as Node3D).transform = Transform3D(Basis(x, y, x.cross(y)), (a + b) * 0.5)


func _limb(part: String, radius: float, length: float, material: Material) -> MeshInstance3D:
	var c := CapsuleMesh.new()
	c.radius = radius
	c.height = maxf(length + radius, radius * 2.0)
	c.radial_segments = 12
	c.rings = 3
	return _add(part, c, material)


func _ball(part: String, radius: float, material: Material) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	s.radial_segments = 16
	s.rings = 8
	return _add(part, s, material)


func _box(part: String, size: Vector3, material: Material) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _add(part, b, material)


func _add(part: String, mesh: Mesh, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = part
	mi.mesh = mesh
	mi.material_override = material
	add_child(mi)
	_parts[part] = mi
	return mi
