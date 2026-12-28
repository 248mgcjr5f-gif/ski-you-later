class_name CpuRun
extends RefCounted
## One rival's whole run, worked out before it is shown. Rivals ski alone, so
## nothing the player does can change it, and the intermediate times are known
## the moment the player needs to be compared with them.

const STEP := 1.0 / 60.0
const KEEP_EVERY := 3            ## One stored sample per this many steps.
const SAMPLE_TIME := STEP * KEEP_EVERY
const TIME_LIMIT := 240.0

var entry: RaceEntry
var progress := PackedFloat32Array()
var lane := PackedFloat32Array()
var speed := PackedFloat32Array()
var tuck := PackedFloat32Array()
var load := PackedFloat32Array()   ## Sideways m/s², positive to the left.


## skill: 0..1 after the difficulty multiplier.
func simulate(track: Track, who: RaceEntry, skill: float, seed_value: int) -> void:
	entry = who
	var course := track.course
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var form := clampf(skill + rng.randf_range(-0.03, 0.03), 0.3, 1.0)
	# Better skiers dare to use more of the grip, and brake later.
	var hold := SkiPhysics.hold(0.0, track.data.grip) * lerpf(0.42, 0.97, form)
	var limits := course.speed_limits(hold, lerpf(2.5, 5.0, form))
	var tucked_hold := SkiPhysics.hold(1.0, track.data.grip) * lerpf(0.6, 0.98, form)
	# Which gates go wrong, and whether one of them ends the run.
	var slips := {}
	for g in course.gates.size():
		if rng.randf() < lerpf(0.16, 0.02, form):
			slips[g] = rng.randf_range(0.8, 3.0)
	var fails_at := rng.randi_range(2, course.gates.size() - 1) if rng.randf() < 0.05 else -1

	var s := track.start_progress - 1.0
	var v := SkiPhysics.LAUNCH_SPEED
	var crouch := 0.0
	var t := 0.0
	var off_line := 0.0
	var drift := rng.randf() * 100.0
	var next_gate := 0
	var step := 0
	while t < TIME_LIMIT:
		var bend := course.bend_at(s)
		var side_load := v * v * bend
		var limit := limits[clampi(int(s), 0, limits.size() - 1)]
		var braking := clampf((v - limit) * 0.6, 0.0, 1.0)
		if s > track.finish_progress:
			braking = 0.7
		var wants_tuck := braking <= 0.0 and absf(side_load) < tucked_hold and t > SkiPhysics.LAUNCH_TIME * 0.8
		crouch = move_toward(crouch, form if wants_tuck else 0.0, STEP * 2.5)
		var accel := SkiPhysics.GRAVITY * course.grade_at(s) - SkiPhysics.resistance(v, crouch)
		accel -= SkiPhysics.CARVE_COST * minf(absf(side_load) / SkiPhysics.HOLD_UPRIGHT, 1.0)
		accel -= braking * SkiPhysics.BRAKE_DECEL
		if braking == 0.0:
			accel += SkiPhysics.push(v, t)
		v = maxf(0.0, v + accel * STEP)
		var before := s
		s += v * STEP / course.stretch_at(s)
		t += STEP

		while next_gate < course.gates.size() and s >= course.gates[next_gate].s:
			if slips.has(next_gate):
				v = maxf(v - slips[next_gate], 3.0)
				off_line = course.gates[next_gate].side * slips[next_gate] * 0.7
			if next_gate == fails_at:
				entry.status = RaceEntry.Status.DNF
				entry.note = "Missed a gate"
			next_gate += 1
		for i in range(entry.splits.size(), course.splits.size()):
			if s >= course.splits[i]:
				entry.splits.append(t - (s - course.splits[i]) / maxf(v, 1.0))
		if entry.status == RaceEntry.Status.WAITING and s >= track.finish_progress and before < track.finish_progress:
			entry.time = t - (s - track.finish_progress) / maxf(v, 1.0)
			entry.status = RaceEntry.Status.FINISHED

		off_line = move_toward(off_line, 0.0, STEP * 1.6)
		if step % KEEP_EVERY == 0:
			progress.append(s)
			lane.append(course.line_at(s) + off_line + sin(s * 0.02 + drift) * lerpf(0.6, 0.1, form))
			speed.append(v)
			tuck.append(crouch)
			load.append(side_load)
		step += 1
		if entry.status == RaceEntry.Status.DNF and entry.time == 0.0:
			break
		if s > track.finish_progress + 90.0 or (s > track.finish_progress and v < 0.5):
			break
	if entry.status == RaceEntry.Status.WAITING:
		entry.status = RaceEntry.Status.DNF
		entry.note = "Time limit"


func length() -> float:
	return (progress.size() - 1) * SAMPLE_TIME


## The clock when this run was still "seconds" away from its end.
func clock_before_end(seconds: float) -> float:
	var end := entry.time if entry.status == RaceEntry.Status.FINISHED else length()
	return maxf(0.0, end - seconds)


func read(table: PackedFloat32Array, t: float) -> float:
	var f := clampf(t / SAMPLE_TIME, 0.0, table.size() - 1.001)
	var i := int(f)
	return lerpf(table[i], table[i + 1], f - i)
