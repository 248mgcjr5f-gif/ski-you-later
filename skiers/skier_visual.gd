class_name SkierVisual
extends Node3D
## A racer: one skinned mesh and sixteen bones. There are no animation files.
## animate() runs every joint on springs, driven by what the skiing really does:
## how hard the snow pushes back, how quickly the skis roll over, how long the
## jump is. pose() is the same body standing still, for photos.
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
const SIDES: Array[float] = [-1.0, 1.0]    ## Left, right.
const PARTS: Array[StringName] = [&"suit", &"panels", &"helmet", &"gloves", &"boots", &"skis", &"skin"]


## What the skiing asks of the body this tick.
class Motion:
	var lean := 0.0           ## Radians, positive leans left.
	var tuck := 0.0
	var crouch := 0.0         ## 0..1, for the start.
	var poling := 0.0         ## 1 = hands reaching forward, -1 = pushed through.
	var speed := 0.0
	var look := 0.0           ## Radians to where the eyes should go, positive = left.
	var brake := 0.0
	var air := false
	var rough := 0.0          ## 0..1, how much the skis chatter.
	var cheer := 0.0
	var sulk := 0.0
	var ground := Vector3.UP  ## Snow normal in the parent's space.


## Where every joint is asked to be. All zero is the plain racing stance.
class Stance:
	var lean := 0.0
	var upper := 0.0          ## Lean of the body above the hips, which trails the legs.
	var tuck := 0.0
	var crouch := 0.0
	var poling := 0.0
	var life := 0.0
	var nod := 0.0            ## Bends the back further forwards.
	var twist := 0.0          ## Turns the shoulders against the skis.
	var look := 0.0
	var look_down := 0.0
	var wide := 0.0           ## Metres each foot moves outwards.
	var shift := Vector3.ZERO ## Hips.
	var cheer := 0.0
	var feet: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var ski_turn: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var hands: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var poles: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]


## A damped spring. swing: radians per second. damping: 1 = no overshoot.
class Spring:
	var value := Vector3.ZERO
	var rate := Vector3.ZERO
	var swing: float
	var damping: float

	func _init(its_swing: float, its_damping: float) -> void:
		swing = its_swing
		damping = its_damping

	func step(target: Vector3, delta: float) -> Vector3:
		rate += ((target - value) * swing * swing - rate * 2.0 * damping * swing) * delta
		value += rate * delta
		return value

	func rest(at: Vector3) -> void:
		value = at
		rate = Vector3.ZERO


var _skeleton := Skeleton3D.new()
var _pose: Array[Transform3D] = []
var _seed := randf() * 100.0
var _body: MeshInstance3D
var _stance := Stance.new()
var _legs := Spring.new(13.0, 0.80)        ## x: lean, y: tuck, z: poling.
var _trunk := Spring.new(7.5, 0.55)        ## x: lean of the upper body, y: nod, z: twist.
var _squat := Spring.new(15.0, 0.42)       ## x: depth, so landings sink in and bounce back.
var _eyes := Spring.new(9.0, 0.85)         ## x: left and right, y: down.
var _hand_springs: Array[Spring] = [Spring.new(13.0, 0.38), Spring.new(13.0, 0.38)]
var _pole_springs: Array[Spring] = [Spring.new(10.0, 0.25), Spring.new(10.0, 0.25)]
var _normal := Vector3.UP
var _spot := Vector3.ZERO
var _speed := Vector3.ZERO
var _force := Vector3.ZERO                 ## Smoothed acceleration in the parent's space, m/s².
var _started := false
var _time := 0.0
var _travel := 0.0                         ## Metres skied, so chatter follows the speed.
var _air := 0.0
var _reach := 9.0                          ## Seconds since the last change of edge.
var _reach_side := 1.0
var _spin := Vector3.ZERO                  ## Tumbling.


func build(suit: Color, number := 1, skin := Color.WHITE) -> void:
	add_child(_skeleton)
	_stance.tuck = BIND_TUCK
	_solve(_stance)
	for i in BONES.size():
		_skeleton.add_bone(BONES[i])
		_skeleton.set_bone_rest(i, _pose[i])
	var body := MeshInstance3D.new()
	_body = body
	body.mesh = RACER
	body.skin = _skeleton.create_skin_from_rest_transforms()
	body.set_surface_override_material(0, _suit_material(suit, number))
	body.set_surface_override_material(1, _gear_material(suit, skin))
	# Bones move the mesh outside its resting box, so give culling some room.
	body.extra_cull_margin = 0.8
	_skeleton.add_child(body)
	body.skeleton = NodePath("..")
	pose(0.0, 0.0)


## Dress the racer in chosen colours: any of PARTS. Missing ones stay as built.
func dress(look: Dictionary) -> void:
	var cloth: ShaderMaterial = _body.get_surface_override_material(0)
	var gear: ShaderMaterial = _body.get_surface_override_material(1)
	if look.has(&"suit"):
		cloth.set_shader_parameter(&"team_color", look[&"suit"])
	if look.has(&"panels"):
		cloth.set_shader_parameter(&"dark_color", look[&"panels"])
	if look.has(&"skin"):
		gear.set_shader_parameter(&"skin_tone", look[&"skin"])
	var paint: PackedColorArray = gear.get_shader_parameter(&"part_colors")
	for i in 4:
		paint[i] = look.get(PARTS[i + 2], paint[i])
	gear.set_shader_parameter(&"part_colors", paint)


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


## A racer standing still in one stance.
## lean: radians, positive leans left. tuck: 0..1. crouch: 0..1.
## poling: 1 = both hands reaching forward, -1 = pushed through to the back.
func pose(lean: float, tuck: float, crouch := 0.0, poling := 0.0) -> void:
	transform = Transform3D.IDENTITY
	_stance = Stance.new()
	_stance.lean = lean
	_stance.upper = lean
	_stance.tuck = tuck
	_stance.crouch = crouch
	_stance.poling = poling
	_stance.look = lean * 0.45
	_apply()


## One tick of moving like a skier. Call it after the racer has moved.
func animate(delta: float, m: Motion) -> void:
	var parent := get_parent_node_3d()
	var frame := parent.global_basis.orthonormalized()
	var at := parent.global_position
	var fresh := not _started or delta <= 0.0 or at.distance_to(_spot) > maxf(4.0, 80.0 * delta)
	if fresh:
		_begin_at(at, m)
	delta = clampf(delta, 0.0, 0.05)
	_time += delta
	_travel += m.speed * delta

	# What the body feels: the push of the snow, the brakes, the turn.
	if not fresh and delta > 0.0:
		var speed := (at - _spot) / delta
		var push := (frame.inverse() * (speed - _speed) / delta).limit_length(45.0)
		_force = _force.lerp(push, 1.0 - exp(-14.0 * delta))
		_speed = speed
	_spot = at
	_air = move_toward(_air, 1.0 if m.air else 0.0, delta * (4.0 if m.air else 9.0))
	_normal = _normal.lerp(m.ground, 1.0 - exp(-(3.0 if m.air else 12.0) * delta)).normalized()

	var pace := smoothstep(2.0, 22.0, m.speed)
	var still := smoothstep(1.5, 0.0, m.speed) * (1.0 - m.cheer)
	var before := _legs.value.x
	var legs := _legs.step(Vector3(m.lean, m.tuck, m.poling), delta)
	var rolling := _legs.rate.x
	if signf(before) != signf(legs.x) and absf(rolling) > 0.7:
		_reach = 0.0
		_reach_side = -signf(rolling)
	_reach += delta

	var p := _stance
	var t := _time + _seed
	p.lean = legs.x * (1.0 - 0.7 * _air) + 0.035 * sin(t * 1.3) * still
	p.tuck = clampf(legs.y, -0.05, 1.04) * (1.0 - 0.45 * _air)
	p.poling = clampf(legs.z, -1.1, 1.1)

	# The legs lead and the shoulders follow, facing down the hill rather than
	# along the skis. Braking throws the body forwards.
	var trunk := _trunk.step(Vector3(m.lean,
		clampf(_force.z * 0.012, -0.08, 0.22) + 0.10 * _air - 0.12 * m.brake + 0.20 * m.sulk,
		-0.30 * m.lean - 0.05 * clampf(rolling, -4.0, 4.0)), delta)
	p.upper = trunk.x * (1.0 - 0.7 * _air)
	p.nod = trunk.y + 0.018 * sin(t * 1.9) * still
	p.twist = trunk.z

	# Knees: sink under load, fold while the skis pass beneath the body, pull up
	# in the air and reach for the snow again.
	var chatter := (sin(_travel * 0.83 + _seed) + 0.6 * sin(_travel * 1.71)) * pace
	var fold := 0.30 * smoothstep(0.8, 3.5, absf(rolling)) * (1.0 - m.tuck * 0.5)
	var depth := m.crouch + clampf(_force.y * 0.022, -0.35, 0.75) * (1.0 - _air) + fold + 0.30 * _air + 0.10 * m.sulk
	p.crouch = clampf(_squat.step(Vector3(depth, 0.0, 0.0), delta).x + 0.055 * chatter * (0.6 + m.rough), -0.30, 1.25)
	p.life = chatter + 0.5 * sin(t * 1.9) * still
	p.shift = Vector3(clampf(-rolling * 0.012, -0.05, 0.05) + 0.03 * sin(t * 1.3) * still, 0.0, 0.04 * m.brake)
	p.wide = 0.05 * m.brake + 0.03 * _air + 0.02 * still

	# The eyes are already at the next gate.
	var eyes := _eyes.step(Vector3(clampf(m.look, -0.9, 0.9) + 0.30 * sin(t * 0.7) * sin(t * 0.31) * still, 0.55 * m.sulk, 0.0), delta)
	p.look = eyes.x
	p.look_down = eyes.y - 0.25 * m.cheer

	p.cheer = m.cheer
	var tap := sin(PI * clampf(_reach / 0.42, 0.0, 1.0)) * (1.0 - m.tuck) * pace
	for i in 2:
		var side := SIDES[i]
		var own := t * (1.0 + 0.07 * side) + i * 2.4
		# Each ski finds its own little bumps. The unloaded one skips most.
		var loose := clampf(0.5 + 0.8 * side * signf(-p.lean) * minf(absf(p.lean), 0.6), 0.1, 1.0)
		var hop := maxf(sin(_travel * 1.35 + i * 1.9) + 0.7 * sin(_travel * 2.9 + i), 0.0) * pace
		p.feet[i] = Vector3(0.0, 0.011 * hop * loose * (0.5 + m.rough) + 0.03 * _air * (1.0 + sin(own * 3.0)), 0.05 * _air * sin(own * 2.3))
		p.ski_turn[i] = Vector3(0.012 * hop * loose + _air * (0.10 + 0.05 * sin(own * 2.7)),
			side * 0.11 * m.brake * (1.0 - minf(absf(p.lean) * 2.0, 1.0)) + 0.05 * _air * sin(own * 1.9),
			-side * 0.16 * m.brake)
		# Hands have weight: they swing on when the body stops, and lift in the air.
		var pull := Vector3(-_force.x * 0.004, -_force.y * 0.007, -_force.z * 0.006)
		var aim := pull.limit_length(0.13)
		aim += Vector3(side * 0.012 * sin(own * 4.1), 0.014 * sin(own * 5.3 + 1.0), 0.014 * sin(own * 3.7)) * (0.4 + pace)
		aim += Vector3(side * 0.16, 0.13 + 0.07 * sin(own * 6.5), 0.09 * cos(own * 6.5)) * _air
		aim += Vector3(side * 0.10, 0.02, 0.0) * m.brake + Vector3(0.0, -0.12, 0.08) * m.sulk
		if side == _reach_side:
			aim += Vector3(side * 0.03, 0.05, -0.17) * tap
		p.hands[i] = _hand_springs[i].step(aim, delta)
		p.poles[i] = _pole_springs[i].step(Vector3(-_force.x * 0.010, 0.18 * _air, -_force.z * 0.012)
			- _hand_springs[i].rate * 0.10 + Vector3(0.0, -0.25, -0.35) * tap * float(side == _reach_side), delta)
	transform = Transform3D(Basis(Quaternion(Vector3.UP, _normal)), Vector3.ZERO)
	_apply()


func _begin_at(at: Vector3, m: Motion) -> void:
	_started = true
	_spot = at
	_speed = -get_parent_node_3d().global_basis.z * m.speed
	_force = Vector3.ZERO
	_normal = m.ground
	_air = 0.0
	_legs.rest(Vector3(m.lean, m.tuck, m.poling))
	_trunk.rest(Vector3(m.lean, 0.0, -0.30 * m.lean))
	_squat.rest(Vector3(m.crouch, 0.0, 0.0))
	_eyes.rest(Vector3(m.look, 0.0, 0.0))
	for i in 2:
		_hand_springs[i].rest(Vector3.ZERO)
		_pole_springs[i].rest(Vector3.ZERO)


## Relative to the feet. The motion blur keeps the body in between sharp.
func head_position() -> Vector3:
	return transform * _pose[3].origin


## A fall: the body rolls about its hips with loose arms and legs, and ends up
## lying on the snow.
func tumble(delta: float, speed: float) -> void:
	var wild := clampf(speed * 0.09, 0.0, 1.0)
	_time += delta
	if wild > 0.12:
		_spin.x -= delta * clampf(speed * 0.8, 0.0, 10.0)
		_spin.z += delta * clampf(speed * 0.35, 0.0, 4.0)
	else:  # Flat on the back or the belly, whichever is closer.
		var t := 1.0 - exp(-5.0 * delta)
		_spin.x = lerpf(_spin.x, (floorf(_spin.x / PI) + 0.5) * PI, t)
		_spin.z = lerpf(_spin.z, roundf(_spin.z / PI) * PI, t)
	var p := _stance
	var ease_in := 1.0 - exp(-6.0 * delta)
	var t := _time * 7.0 + _seed
	p.lean = lerpf(p.lean, 0.25 * sin(t * 0.7) * wild, ease_in)
	p.upper = lerpf(p.upper, 0.5 * sin(t * 0.6 + 1.0) * wild, ease_in)
	p.tuck = lerpf(p.tuck, 0.12 + 0.35 * wild * (1.0 + sin(t * 0.8)), ease_in)
	p.crouch = lerpf(p.crouch, 0.5 * wild, ease_in)
	p.twist = lerpf(p.twist, 0.6 * sin(t * 0.9) * wild + 0.2, ease_in)
	p.nod = lerpf(p.nod, 0.3 * sin(t * 0.5) * wild, ease_in)
	p.poling = lerpf(p.poling, 0.0, ease_in)
	for i in 2:
		var side := SIDES[i]
		var own := t + i * 2.2
		p.hands[i] = p.hands[i].lerp(Vector3(side * 0.25, 0.10, 0.05)
			+ Vector3(side * sin(own), sin(own * 1.3), cos(own * 1.1)) * 0.32 * wild, ease_in)
		p.poles[i] = p.poles[i].lerp(Vector3(sin(own * 1.2), cos(own), sin(own * 0.8)) * 0.8 * wild, ease_in)
		p.feet[i] = p.feet[i].lerp(Vector3(side * (0.06 + 0.10 * wild), 0.10 * wild * (1.0 + sin(own * 1.1)), 0.20 * wild * sin(own)), ease_in)
		p.ski_turn[i] = p.ski_turn[i].lerp(Vector3(0.35 * sin(own * 0.9), 0.3 * sin(own * 0.7), 0.0) * wild
			+ Vector3(0.0, -side * 0.25, 0.0), ease_in)
	var turn := Basis.from_euler(_spin)
	var middle := Vector3(0.0, 0.62, 0.0)
	# Rolling head over heels needs more room than lying down.
	var room := lerpf(0.16, 0.62, maxf(absf(turn.y.y), 0.6 * wild))
	transform = Transform3D(turn, Vector3.UP * room - turn * middle)
	_apply()


func _apply() -> void:
	_solve(_stance)
	for i in BONES.size():
		_skeleton.set_bone_pose(i, _pose[i])


func _solve(p: Stance) -> void:
	_pose.resize(BONES.size())
	var lean := p.lean
	var tuck := p.tuck
	var fwd := Vector3.FORWARD
	var roll := Basis(Vector3.BACK, lean)
	var carve := smoothstep(0.25, 0.95, absf(lean))  # 1 = hips almost on the snow.
	var stance := STANCE + 0.10 * carve + p.wide
	# Skis stay on the snow and roll onto their edges; the hips drop inside.
	var hip := roll * Vector3(0.0,
		lerpf(0.88, 0.57, tuck) - 0.20 * p.crouch - 0.10 * carve + 0.010 * p.life,
		lerpf(0.10, 0.27, tuck) + 0.05 * p.crouch) + p.shift
	var ankles: Array[Vector3] = []
	var sockets: Array[Vector3] = []
	# Pelvis and chest stay more upright than the legs.
	var pelvis_roll := Basis(Vector3.BACK, lean * 0.40 + p.upper * 0.15)
	var ribs_roll := Basis(Vector3.BACK, p.upper * 0.42)
	var chest_roll := Basis(Vector3.BACK, p.upper * 0.30)
	for i in 2:
		var side := SIDES[i]
		ankles.append(Vector3(side * stance, 0.0, -side * signf(lean) * 0.10 * carve) + roll * Vector3(0.0, 0.165, 0.03) + p.feet[i])
		sockets.append(pelvis_roll * Vector3(side * 0.095, -0.01, 0.0))
	# A leg can't stretch: sink until the longer one reaches.
	for k in 4:
		for i in 2:
			var leg := hip + sockets[i] - ankles[i]
			var over := leg.length() - (THIGH + SHIN) * 0.985
			if over > 0.0:
				hip -= leg.normalized() * over
	var bend := lerpf(0.50, 1.34, tuck) + 0.22 * p.crouch + p.nod
	var low := pelvis_roll * _lean_dir(bend - 0.28)
	var mid := ribs_roll * _lean_dir(bend)
	var top := chest_roll * _lean_dir(bend + 0.18)
	# The spine shares the twist, so the shoulders turn furthest.
	var turned := Basis(top, p.twist)
	var belly := hip + low * 0.15
	var ribs := belly + mid * 0.17
	var chest := ribs + top * (TORSO - 0.32)
	var look := Basis(Vector3.UP, p.look) * Basis(Vector3.BACK, p.upper * 0.12)
	var head := chest + top * 0.09 + Vector3(0.0, 0.105, -0.045)
	_pose[0] = Transform3D(_frame(low, (pelvis_roll * _belly_side(bend - 0.28)).rotated(low, p.twist * 0.2)), hip)
	_pose[1] = Transform3D(_frame(mid, (ribs_roll * _belly_side(bend)).rotated(mid, p.twist * 0.6)), belly)
	_pose[2] = Transform3D(_frame(top, turned * chest_roll * _belly_side(bend + 0.18)), ribs)
	var face := lerpf(0.05, 0.18, tuck) + p.look_down
	_pose[3] = Transform3D(_frame(look * _lean_dir(face), look * fwd.rotated(Vector3.RIGHT, -p.look_down)), head)
	for i in 2:
		var side := SIDES[i]
		var at := 4 + i * 6
		var socket := hip + sockets[i]
		var knee := _joint(socket, ankles[i], THIGH, SHIN, roll * Vector3(side * 0.10, 0.0, -1.0))
		var kneecap := (knee - (socket + ankles[i]) * 0.5).normalized()
		_pose[at] = Transform3D(_frame(knee - socket, kneecap), socket)
		_pose[at + 1] = Transform3D(_frame(ankles[i] - knee, kneecap), knee)
		_pose[at + 2] = Transform3D(roll * Basis.from_euler(p.ski_turn[i]), ankles[i])
		var shoulder := chest + turned * chest_roll * Vector3(side * 0.185, -0.015, 0.0)
		# In a turn the inside hand drops and the outside hand reaches forward.
		var wide := Vector3(side * 0.40 + hip.x * 0.6, 0.93 - side * lean * -0.16, -0.33 + 0.10 * side * lean)
		wide.y += 0.012 * p.life * side
		# Deep in a carve the inside hand brushes the snow and the outside arm balances.
		if side * lean < 0.0:
			wide = wide.lerp(Vector3(chest.x + side * 0.34, 0.16, chest.z - 0.16), carve)
		else:
			wide = wide.lerp(chest + Vector3(side * 0.46, 0.10, -0.18), carve)
		var tight := head + Vector3(side * 0.085, -0.20, -0.27)
		if p.poling > 0.0:
			wide = wide.lerp(chest + Vector3(side * 0.26, 0.05, -0.48), p.poling)
		else:
			wide = wide.lerp(chest + Vector3(side * 0.26, -0.34, 0.34), -p.poling)
		var hand := wide.lerp(tight, tuck * (1.0 - carve) * (1.0 - minf(absf(p.poling), 1.0)))
		# Hands held together in the tuck have less room to swing.
		hand += p.hands[i] * (1.0 - 0.65 * clampf(tuck, 0.0, 1.0))
		hand = hand.lerp(chest + Vector3(side * 0.30, 0.44, -0.10) + p.hands[i], p.cheer)
		hand = shoulder + (hand - shoulder).limit_length(UPPER_ARM + FOREARM - 0.015)
		var elbow := _joint(shoulder, hand, UPPER_ARM, FOREARM, Vector3(side * 0.8, -0.6, 0.3).normalized())
		var inside := ((shoulder + hand) * 0.5 - elbow).normalized()
		_pose[at + 3] = Transform3D(_frame(elbow - shoulder, inside), shoulder)
		_pose[at + 4] = Transform3D(_frame(hand - elbow, inside), elbow)
		var pole := Vector3(side * 0.12, -0.75, 0.75).lerp(Vector3(side * 0.12, -0.10, 1.0), tuck) + p.poles[i]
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
	m.set_shader_parameter(&"part_colors", PackedColorArray([team, team, team, team]))
	m.set_shader_parameter(&"skin_tone", skin)
	m.set_shader_parameter(&"color_map", preload("res://assets/skier/gear_color.png"))
	m.set_shader_parameter(&"detail_map", preload("res://assets/skier/gear_normal.png"))
	m.set_shader_parameter(&"depth_map", preload("res://assets/skier/racer_depth.png"))
	return m
