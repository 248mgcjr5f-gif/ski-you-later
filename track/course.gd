class_name Course
extends RefCounted
## The course setter's work: where the gates stand, the fastest line through
## them, and where the clock is read. Built once per track and then only read.
##
## s is progress along the centreline and lane is metres right of it, the same
## two numbers the rest of the game uses.

const FIRST_GATE := 100.0      ## Metres after the start.
const LAST_GATE := 55.0        ## Metres before the finish.
const APEX_CLEARANCE := 1.3    ## How far from the turning pole the fast line runs.
const SPLITS: Array[float] = [0.2, 0.4, 0.6, 0.8]

## {s, side, inner, outer, left, right}. side is +1 when the gate sends you to
## the right of its turning pole. left and right are the lanes of the poles.
var gates: Array[Dictionary] = []
var splits := PackedFloat32Array()  ## Progress of each intermediate time.

## One value per metre of progress, for the fast line.
var line := PackedFloat32Array()    ## Lane.
var bend := PackedFloat32Array()    ## 1 / turn radius. Positive turns left.
var grade := PackedFloat32Array()   ## Sine of the downhill angle along the line.
var stretch := PackedFloat32Array() ## Metres skied per metre of progress.

var _track: Track
var _left := PackedFloat32Array()
var _right := PackedFloat32Array()


func build(track: Track) -> void:
	_track = track
	_set_gates()
	for f in SPLITS:
		splits.append(lerpf(track.start_progress, track.finish_progress, f))
	_draw_lines()
	_measure()


func line_at(s: float) -> float:
	return _read(line, s)


func bend_at(s: float) -> float:
	return _read(bend, s)


func grade_at(s: float) -> float:
	return _read(grade, s)


func stretch_at(s: float) -> float:
	return _read(stretch, s)


## Lanes of the two blue lines that join the gates.
func edges_at(s: float) -> Vector2:
	return Vector2(_read(_left, s), _read(_right, s))


## Highest speed at every metre that still makes the next turns.
## hold: sideways m/s² the skier can carry. brake: how hard they slow down.
func speed_limits(hold: float, brake: float) -> PackedFloat32Array:
	var v := PackedFloat32Array()
	v.resize(bend.size())
	var next := 60.0
	for i in range(bend.size() - 1, -1, -1):
		next = minf(sqrt(hold / maxf(absf(bend[i]), 0.0004)), sqrt(next * next + 2.0 * brake * stretch[i]))
		v[i] = next
	return v


func _read(table: PackedFloat32Array, s: float) -> float:
	var f := clampf(s, 0.0, table.size() - 1.001)
	var i := int(f)
	return lerpf(table[i], table[i + 1], f - i)


func _set_gates() -> void:
	var d := _track.data
	var rng := RandomNumberGenerator.new()
	rng.seed = d.terrain_seed * 31 + 7
	# Fast, flowing gates first and last, the tight ones in between.
	const RHYTHM: Array[float] = [1.15, 1.0, 0.95, 0.85, 0.85, 1.0, 1.35, 0.9, 0.85, 0.95]
	var s := _track.start_progress + FIRST_GATE
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	var n := 0
	while s < _track.finish_progress - LAST_GATE:
		# Nobody can turn in the air: keep take-off and landing straight.
		for lip in _track.jump_marks:
			if s > lip - 26.0 and s < lip + 62.0:
				s = lip + 62.0
		var width := d.gate_width
		var inner := minf(d.gate_offset * rng.randf_range(0.8, 1.1), d.half_width - 1.2 - width)
		var outer := inner + width
		gates.append({
			"s": s, "side": side, "inner": side * inner, "outer": side * outer,
			"left": minf(side * inner, side * outer), "right": maxf(side * inner, side * outer)})
		s += d.gate_spacing * _track.spacing_at(s) * RHYTHM[n % RHYTHM.size()] * rng.randf_range(0.95, 1.05)
		side = -side
		n += 1


func _draw_lines() -> void:
	var count := int(_track.curve.get_baked_length()) + 1
	line.resize(count)
	_left.resize(count)
	_right.resize(count)
	var half := _track.data.gate_width * 0.5
	# Start and finish count as straight-through gates in the middle.
	var at := PackedFloat32Array([_track.start_progress + 12.0])
	var apex := PackedFloat32Array([0.0])
	var low := PackedFloat32Array([-half])
	var high := PackedFloat32Array([half])
	for g in gates:
		at.append(g.s)
		apex.append(g.inner + g.side * APEX_CLEARANCE)
		low.append(g.left)
		high.append(g.right)
	at.append(_track.finish_progress)
	apex.append(0.0)
	low.append(-half)
	high.append(half)
	var k := 0
	for i in count:
		while k < at.size() - 2 and i > at[k + 1]:
			k += 1
		var t := clampf((i - at[k]) / (at[k + 1] - at[k]), 0.0, 1.0)
		t = 0.5 - 0.5 * cos(PI * t)
		line[i] = lerpf(apex[k], apex[k + 1], t)
		_left[i] = lerpf(low[k], low[k + 1], t)
		_right[i] = lerpf(high[k], high[k + 1], t)


func _measure() -> void:
	var count := line.size()
	var points := PackedVector3Array()
	points.resize(count)
	for i in count:
		points[i] = _track.point_at(i, line[i])
	bend.resize(count)
	grade.resize(count)
	stretch.resize(count)
	const REACH := 7
	for i in count:
		var a := points[maxi(i - REACH, 0)]
		var b := points[i]
		var c := points[mini(i + REACH, count - 1)]
		var before := Vector2(b.x - a.x, b.z - a.z)
		var after := Vector2(c.x - b.x, c.z - b.z)
		var run := before.length() + after.length()
		bend[i] = -before.angle_to(after) / maxf(run * 0.5, 0.1) if i >= REACH and i < count - REACH else 0.0
		var whole := c - a
		grade[i] = -whole.y / maxf(whole.length(), 0.1)
		stretch[i] = whole.length() / maxf(mini(i + REACH, count - 1) - maxi(i - REACH, 0), 1)
