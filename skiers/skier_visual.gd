class_name SkierVisual
extends Node3D
## Placeholder skier made of boxes and capsules. Replace the parts with a
## rigged character later and keep the same three functions.

var _hips: Node3D
var _torso: Node3D
var _arms: Array[Node3D] = []


func build(suit: Color) -> void:
	var cloth := TrackProps._material(suit, 0.6)
	var dark := TrackProps._material(Color(0.06, 0.06, 0.08), 0.5)
	for side: float in [-1.0, 1.0]:
		var ski := _part(self, BoxMesh.new(), Vector3(side * 0.16, 0.04, -0.1), cloth)
		(ski.mesh as BoxMesh).size = Vector3(0.09, 0.03, 1.9)
		var leg := _part(self, _capsule(0.09, 0.8), Vector3(side * 0.15, 0.42, 0), dark)
		leg.rotation.x = 0.12
	_hips = Node3D.new()
	_hips.position.y = 0.8
	add_child(_hips)
	_torso = Node3D.new()
	_hips.add_child(_torso)
	_part(_torso, _capsule(0.19, 0.75), Vector3(0, 0.3, 0), cloth)
	var head := SphereMesh.new()
	head.radius = 0.15
	head.height = 0.3
	_part(_torso, head, Vector3(0, 0.82, 0), dark)
	for side: float in [-1.0, 1.0]:
		var arm := Node3D.new()
		arm.position = Vector3(side * 0.24, 0.52, 0)
		_torso.add_child(arm)
		_part(arm, _capsule(0.06, 0.6), Vector3(0, -0.24, 0), cloth)
		var pole := _part(arm, _capsule(0.015, 1.1), Vector3(side * 0.04, -0.62, 0.3), dark)
		pole.rotation.x = 1.0
		_arms.append(arm)


## lean: radians, positive leans left. tuck: 0..1. crouch: 0..1 after landings.
func pose(lean: float, tuck: float, crouch := 0.0) -> void:
	rotation.z = lean
	_hips.position.y = 0.8 - 0.22 * tuck - 0.25 * crouch
	_torso.rotation.x = -lerpf(0.25, 1.15, tuck) - 0.3 * crouch
	for arm in _arms:
		arm.rotation.x = lerpf(0.5, 1.7, tuck)


func tumble(delta: float, speed: float) -> void:
	rotation.x -= delta * clampf(speed * 0.8, 0.0, 10.0)
	rotation.z += delta * clampf(speed * 0.35, 0.0, 4.0)


static func _part(parent: Node3D, mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	mi.material_override = material
	parent.add_child(mi)
	return mi


static func _capsule(radius: float, height: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = radius
	c.height = height
	c.radial_segments = 12
	c.rings = 3
	return c
