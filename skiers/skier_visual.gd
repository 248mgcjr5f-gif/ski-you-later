class_name SkierVisual
extends Node3D
## A racer: one skinned mesh and sixteen bones. pose() works out where every
## joint has to be for the current lean and tuck, so there are no animation
## files to keep in step with the physics.
## The numbers match tools/racer/rig.py, which the mesh was sculpted from.

const THIGH := 0.43
const SHIN := 0.43
const UPPER_ARM := 0.29
const FOREARM := 0.26
const TORSO := 0.50
const STANCE := 0.135      ## Metres from the middle to each ski.
const BIND_TUCK := 0.5     ## The stance the mesh was sculpted in.
const RACER: Mesh = preload("res://assets/skier/racer.res")
const BONES: Array[StringName] = [
	&"hips", &"spine", &"chest", &"head",
	&"thigh_l", &"shin_l", &"foot_l", &"upper_l", &"fore_l", &"hand_l",
	&"thigh_r", &"shin_r", &"foot_r", &"upper_r", &"fore_r", &"hand_r"]

var _skeleton := Skeleton3D.new()
var _pose: Array[Transform3D] = []
var _seed := randf() * 100.0


func build(suit: Color, number := 1, skin := Color.WHITE) -> void:
	add_child(_skeleton)
	_solve(0.0, BIND_TUCK, 0.0, 0.0)
	for i in BONES.size():
		_skeleton.add_bone(BONES[i])
		_skeleton.set_bone_rest(i, _pose[i])
	var body := MeshInstance3D.new()
	body.mesh = RACER
	body.skin = _skeleton.create_skin_from_rest_transforms()
	body.set_surface_override_material(0, _suit_material(suit, number))
	body.set_surface_override_material(1, _gear_material(suit, skin))
	# Bones move the mesh outside its resting box, so give culling some room.
	body.extra_cull_margin = 0.8
	_skeleton.add_child(body)
	body.skeleton = NodePath("..")
	pose(0.0, 0.0)


## How far a skier leans in to balance a sideways pull, in radians.
static func lean_for(side_load: float) -> float:
	return atan(side_load / SkiPhysics.GRAVITY) * 1.05


## The start, as extra (lean, crouch, poling) on top of the normal stance.
## t: seconds after GO, negative during the countdown. The racer sinks down,
## throws the body out of the hut and then skates and poles up to speed.
static func start_move(t: float) -> Vector3:
	if t < 0.0:
		var loading := smoothstep(-0.95, -0.2, t)
		return Vector3(0.0, 0.9 * loading, loading)
	var fade := smoothstep(SkiPhysics.LAUNCH_TIME, SkiPhysics.LAUNCH_TIME - 0.9, t)
	if fade <= 0.0:
		return Vector3.ZERO
	var stroke := cos(TAU * t / 0.8)
	var skate := sin(TAU * t / 1.6) * smoothstep(0.3, 0.8, t)
	return Vector3(0.30 * skate, 0.9 * smoothstep(0.18, 0.0, t) + 0.45 * maxf(-stroke, 0.0), stroke) * fade


## lean: radians, positive leans left. tuck: 0..1. crouch: 0..1 after landings.
## poling: 1 = both hands reaching forward, -1 = pushed through to the back.
func pose(lean: float, tuck: float, crouch := 0.0, poling := 0.0) -> void:
	rotation = Vector3.ZERO
	# Small, irregular knee and hand movement, so nobody looks frozen.
	var t := Time.get_ticks_msec() * 0.001 + _seed
	var life := sin(t * 5.3) * 0.5 + sin(t * 8.9 + 1.0) * 0.3
	_solve(lean, tuck, crouch, life, poling)
	for i in BONES.size():
		_skeleton.set_bone_pose(i, _pose[i])


## Relative to the feet. The motion blur keeps the body in between sharp.
func head_position() -> Vector3:
	return basis * _pose[3].origin


func tumble(delta: float, speed: float) -> void:
	rotation.x -= delta * clampf(speed * 0.8, 0.0, 10.0)
	rotation.z += delta * clampf(speed * 0.35, 0.0, 4.0)


func _solve(lean: float, tuck: float, crouch: float, life: float, poling := 0.0) -> void:
	_pose.resize(BONES.size())
	var fwd := Vector3.FORWARD
	var roll := Basis(Vector3.BACK, lean)
	var carve := smoothstep(0.25, 0.95, absf(lean))  # 1 = hips almost on the snow.
	var stance := STANCE + 0.10 * carve
	# Skis stay on the snow and roll onto their edges; the hips drop inside.
	var hip := roll * Vector3(0.0,
		lerpf(0.88, 0.57, tuck) - 0.20 * crouch - 0.10 * carve + 0.010 * life,
		lerpf(0.10, 0.27, tuck) + 0.05 * crouch)
	var ankles: Array[Vector3] = []
	var sockets: Array[Vector3] = []
	# Pelvis and chest stay more upright than the legs.
	var pelvis_roll := Basis(Vector3.BACK, lean * 0.55)
	for side: float in [-1.0, 1.0]:
		ankles.append(Vector3(side * stance, 0.0, -side * signf(lean) * 0.10 * carve) + roll * Vector3(0.0, 0.165, 0.03))
		sockets.append(pelvis_roll * Vector3(side * 0.095, -0.01, 0.0))
	# A leg can't stretch: sink until the longer one reaches.
	for k in 4:
		for i in 2:
			var leg := hip + sockets[i] - ankles[i]
			var over := leg.length() - (THIGH + SHIN) * 0.985
			if over > 0.0:
				hip -= leg.normalized() * over
	var bend := lerpf(0.50, 1.34, tuck) + 0.22 * crouch
	var low := pelvis_roll * _lean_dir(bend - 0.28)
	var mid := Basis(Vector3.BACK, lean * 0.42) * _lean_dir(bend)
	var top := Basis(Vector3.BACK, lean * 0.30) * _lean_dir(bend + 0.18)
	var belly := hip + low * 0.15
	var ribs := belly + mid * 0.17
	var chest := ribs + top * (TORSO - 0.32)
	var look := Basis(Vector3.UP, lean * 0.45) * Basis(Vector3.BACK, lean * 0.12)
	var head := chest + top * 0.09 + Vector3(0.0, 0.105, -0.045)
	_pose[0] = Transform3D(_frame(low, pelvis_roll * _belly_side(bend - 0.28)), hip)
	_pose[1] = Transform3D(_frame(mid, Basis(Vector3.BACK, lean * 0.42) * _belly_side(bend)), belly)
	var chest_frame := _frame(top, Basis(Vector3.BACK, lean * 0.30) * _belly_side(bend + 0.18))
	_pose[2] = Transform3D(chest_frame, ribs)
	_pose[3] = Transform3D(_frame(look * _lean_dir(lerpf(0.05, 0.18, tuck)), look * fwd), head)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var at := 4 + i * 6
		var socket := hip + sockets[i]
		var knee := _joint(socket, ankles[i], THIGH, SHIN, roll * Vector3(side * 0.10, 0.0, -1.0))
		var kneecap := (knee - (socket + ankles[i]) * 0.5).normalized()
		_pose[at] = Transform3D(_frame(knee - socket, kneecap), socket)
		_pose[at + 1] = Transform3D(_frame(ankles[i] - knee, kneecap), knee)
		_pose[at + 2] = Transform3D(roll, ankles[i])
		var shoulder := chest + Basis(Vector3.BACK, lean * 0.30) * Vector3(side * 0.185, -0.015, 0.0)
		# In a turn the inside hand drops and the outside hand reaches forward.
		var wide := Vector3(side * 0.40 + hip.x * 0.6, 0.93 - side * lean * -0.16, -0.33 + 0.10 * side * lean)
		wide.y += 0.012 * life * side
		# Deep in a carve the inside hand brushes the snow and the outside arm balances.
		if side * lean < 0.0:
			wide = wide.lerp(Vector3(chest.x + side * 0.34, 0.16, chest.z - 0.16), carve)
		else:
			wide = wide.lerp(chest + Vector3(side * 0.46, 0.10, -0.18), carve)
		var tight := head + Vector3(side * 0.085, -0.20, -0.27)
		if poling > 0.0:
			wide = wide.lerp(chest + Vector3(side * 0.26, 0.05, -0.48), poling)
		else:
			wide = wide.lerp(chest + Vector3(side * 0.26, -0.34, 0.34), -poling)
		var hand := wide.lerp(tight, tuck * (1.0 - carve) * (1.0 - absf(poling)))
		hand = shoulder + (hand - shoulder).limit_length(UPPER_ARM + FOREARM - 0.015)
		var elbow := _joint(shoulder, hand, UPPER_ARM, FOREARM, Vector3(side * 0.8, -0.6, 0.3).normalized())
		var inside := ((shoulder + hand) * 0.5 - elbow).normalized()
		_pose[at + 3] = Transform3D(_frame(elbow - shoulder, inside), shoulder)
		_pose[at + 4] = Transform3D(_frame(hand - elbow, inside), elbow)
		var pole := Vector3(side * 0.12, -0.75, 0.75).lerp(Vector3(side * 0.12, -0.10, 1.0), tuck)
		_pose[at + 5] = Transform3D(_frame(pole, (hand - elbow).normalized()), hand)


## Unit vector tipped forwards from straight up.
static func _lean_dir(angle: float) -> Vector3:
	return Vector3(0.0, cos(angle), -sin(angle))


static func _belly_side(angle: float) -> Vector3:
	return Vector3(0.0, -sin(angle), -cos(angle))


## Y runs along the bone and Z points away from "front".
static func _frame(along: Vector3, front: Vector3) -> Basis:
	var y := along.normalized()
	var z := -front.slide(y).normalized()
	return Basis(y.cross(z), y, z)


## Middle joint of a two-bone limb that bends towards "hint".
static func _joint(a: Vector3, b: Vector3, len_a: float, len_b: float, hint: Vector3) -> Vector3:
	var to := b - a
	var d := clampf(to.length(), 0.05, len_a + len_b - 0.001)
	var dir := to.normalized()
	var x := (len_a * len_a - len_b * len_b + d * d) / (2.0 * d)
	var h := sqrt(maxf(len_a * len_a - x * x, 0.0))
	return a + dir * x + hint.slide(dir).normalized() * h


static func _suit_material(team: Color, number: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/racer_suit.gdshader")
	m.set_shader_parameter(&"team_color", team)
	# The dark panels carry a hint of the team colour.
	m.set_shader_parameter(&"dark_color", Color(0.13, 0.15, 0.20).lerp(team, 0.10).darkened(0.25))
	m.set_shader_parameter(&"number", number)
	m.set_shader_parameter(&"zone_map", preload("res://assets/skier/suit_zones.png"))
	m.set_shader_parameter(&"detail_map", preload("res://assets/skier/suit_normal.png"))
	m.set_shader_parameter(&"depth_map", preload("res://assets/skier/racer_depth.png"))
	m.set_shader_parameter(&"bib_prints", preload("res://assets/skier/bibs.png"))
	m.set_shader_parameter(&"knit", preload("res://assets/skier/knit.png"))
	return m


static func _gear_material(team: Color, skin: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/racer_gear.gdshader")
	m.set_shader_parameter(&"team_color", team)
	m.set_shader_parameter(&"skin_tone", skin)
	m.set_shader_parameter(&"color_map", preload("res://assets/skier/gear_color.png"))
	m.set_shader_parameter(&"detail_map", preload("res://assets/skier/gear_normal.png"))
	m.set_shader_parameter(&"depth_map", preload("res://assets/skier/racer_depth.png"))
	return m
