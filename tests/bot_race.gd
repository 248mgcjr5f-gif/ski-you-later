extends Node
## Drives the player with simulated input and reports the result.
## Run: godot --headless --fixed-fps 60 --path . res://tests/bot_race.tscn -- track=0 mode=finish difficulty=1
## skip=900 starts the player 900 m down the course.
## mode: finish = ski the fast line, miss = go round the outside of gate 4,
##       net = aim for the netting, wander = leave the course.
## watch=1 also shows the rival before the player. care=0..1 is how close to
## the limit the bot skis. count=1 prints the number of gates and the drop. keys=1 steers with late on/off key presses.

var _args := {"track": "0", "mode": "finish", "difficulty": "1", "shot": "", "shot_at": "20", "cap": "240", "skip": "0", "watch": "0", "play": "0", "round": "1", "care": "0.85", "keys": "0"}
var _race: Race
var _top_speed := 0.0
var _airborne := 0.0
var _stumbles := 0
var _elapsed := 0.0
var _worst_step := 0.0
var _shot_done := false
var _limits := PackedFloat32Array()
var _skids := 0.0
var _delayed: Array[float] = []
var _touches := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			_args[kv[0]] = kv[1]
	Game.use_save("user://bot.cfg", _args.get("keep", "0") == "0")
	Game.track_index = int(_args.track)
	Game.difficulty = int(_args.difficulty) as Game.Difficulty
	if _args.shot != "":
		# Few drawn frames, many physics ticks each: use with --fixed-fps 4.
		Engine.max_physics_steps_per_frame = 60
	# play=0 single race, 1 time trial, 2 competition. round= starts at a later one.
	Game.session = Session.create(int(_args.play) as Session.Mode)
	Game.session.field_seed = int(_args.get("seed", "1"))
	Game.session.round_index = 0 if _args.watch == "1" else int(_args.round)
	_race = load(Game.RACE_SCENE).instantiate()
	add_child(_race)
	set_physics_process(false)
	await _race.built
	if _args.has("count"):
		_print_facts()
		return
	set_physics_process(true)
	_race.player.stumbled.connect(func(why: String) -> void:
		_stumbles += 1
		print("  stumble at %.0f m: %s" % [_progress(), why]))
	_race.manager.player_out.connect(func(e: RaceEntry) -> void: print("  OUT at %.0f m: %s" % [_progress(), e.note]))
	_race.manager.gate_touched.connect(func(_i: int) -> void: _touches += 1)
	_race.manager.gate_missed.connect(func(i: int, _p: float) -> void: print("  missed gate %d at %.0f m" % [i + 1, _progress()]))
	_race.manager.split_passed.connect(func(e: RaceEntry, i: int, gap: float, rank: int) -> void:
		print("  split %d %s %s gap %.2f rank %d" % [i + 1, e.code, RaceEntry.format_time(e.splits[i]), gap, rank]))
	_race.manager.finished.connect(func(e: RaceEntry, _gap: float, _rank: int) -> void:
		if e.is_player and _args.shot == "":
			_race.manager.skip.call_deferred())
	_limits = _race.track.course.speed_limits(SkiPhysics.hold(0.0, _race.track.data.grip) * float(_args.care), 4.0)
	_race.manager.results_ready.connect(_report)


func _progress() -> float:
	return _race.track.progress_of(_race.player.global_position) - _race.track.start_progress


func _physics_process(delta: float) -> void:
	var p := _race.player
	var t := _race.track
	_elapsed += delta
	_top_speed = maxf(_top_speed, p.speed)
	if p.mode == PlayerSkier.Mode.RACING and not p.is_on_floor():
		_airborne += delta
	if _args.has("trace") and Engine.get_physics_frames() % int(_args.trace) == 0:
		print("%.1fs s=%.0f v=%s along=%.1f floor=%s n=%s h=%.2f tuck=%.1f slip=%.1f off=%s" % [_elapsed, _progress(), p.velocity, p.speed, p.is_on_floor(), p.get_floor_normal(), p.position.y - t.height_at(p.position.x, p.position.z), p.tuck, p.side_slip, p.off_piste])
	if _args.shot != "":
		# Undrawn frames are quick. Draw only the last second, for the particles.
		RenderingServer.render_loop_enabled = _elapsed > float(_args.shot_at) - 1.0
	if _args.shot != "" and not _shot_done and _elapsed >= float(_args.shot_at):
		_shot_done = true
		_shoot()
	if _elapsed > float(_args.cap):
		print("TIMEOUT at %.0f m speed %.1f" % [_progress(), p.speed])
		get_tree().quit(1)
	if p.mode != PlayerSkier.Mode.RACING:
		return
	if float(_args.skip) > 0.0:
		var from := t.start_progress + float(_args.skip)
		p.place(t, from, t.course.line_at(from))
		var ahead := t.point_at(from + 6.0, t.course.line_at(from + 6.0)) - p.global_position
		p.face(atan2(-ahead.x, -ahead.z))
		p.velocity = ahead.normalized() * minf(_limits[int(from)], 24.0)
		_race.manager.resume_at(from)
		_args.skip = "0"
	var s := t.progress_of(p.global_position)
	if p.strain > 1.0:
		_skids += delta
	var look := clampf(p.speed * 0.62, 7.0, 24.0)
	var lane := t.course.line_at(s + look)
	match _args.mode:
		"wander":
			lane = 90.0 if s > t.start_progress + 200.0 else lane
		"net":
			lane = 40.0 * signf(t.curvature_at(s + 40.0)) if s > t.start_progress + 330.0 else lane
		"miss":
			var gate := t.course.gates[3]
			if s > gate.s - 90.0 and s < gate.s + 5.0:
				lane = gate.inner - gate.side * 2.5
	var aim := t.point_at(s + look, lane) - p.global_position
	var error := angle_difference(atan2(-p.velocity.x, -p.velocity.z) if p.speed > 4.0 else p.rotation.y, atan2(-aim.x, -aim.z))
	var full := p.edge_force * SkiPhysics.bite_of(t.data.grip)
	# Turn rate that reaches the aim point, as a share of a full edge.
	var asked := 2.0 * sin(error) * p.speed * p.speed / maxf(look, 1.0) / full
	if _args.keys == "1":
		# Like a person on a keyboard: all or nothing, and a fifth of a second late.
		_delayed.append(asked - p.edge)
		var seen: float = _delayed.pop_front() if _delayed.size() > 12 else 0.0
		asked = 0.0 if absf(seen) < 0.18 else signf(seen)
	Input.action_press(&"steer_left", clampf(asked, 0.0, 1.0))
	Input.action_press(&"steer_right", clampf(-asked, 0.0, 1.0))
	var limit := _limits[clampi(int(s), 0, _limits.size() - 1)]
	Input.action_press(&"tuck", 1.0 if absf(p.edge if _args.keys == "1" else asked) * full < SkiPhysics.hold(1.0, t.data.grip) * 0.9 and p.speed < limit else 0.0)
	Input.action_press(&"brake", clampf((p.speed - limit) * 0.4, 0.0, 1.0))


func _shoot() -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(_args.shot, 0.9)
	get_tree().quit()


func _report(entries: Array[RaceEntry]) -> void:
	print("RESULT %s mode=%s top=%d km/h air=%.1f s stumbles=%d skid=%.1f s poles=%d" % [
		_race.track.data.display_name, _args.mode, roundi(_top_speed * 3.6), _airborne, _stumbles, _skids, _touches])
	for i in entries.size():
		var e := entries[i]
		print("  %d %s%s %-18s %s" % [i + 1, "*" if e.is_player else " ", e.code, e.racer_name,
			RaceEntry.format_time(e.time) if e.status == RaceEntry.Status.FINISHED else "DNF " + e.note])
	await get_tree().process_frame
	if _args.shot == "":
		get_tree().quit()


## The numbers that data/tracks/*.tres keeps for the menu, and a course record:
## the best of eight clean runs by a skier of skill 0.8.
func _print_facts() -> void:
	var t := _race.track
	print("GATES %s %d length %d drop %d" % [t.data.display_name, t.course.gates.size(), t.data.length, t.point_at(t.start_progress).y - t.point_at(t.finish_progress).y])
	var best: RaceEntry
	for i in 8:
		var e := RaceEntry.create("", "", "", 0)
		CpuRun.new().simulate(t, e, 0.8, i)
		if e.status == RaceEntry.Status.FINISHED and (best == null or e.time < best.time):
			best = e
	print("RECORD %d %.2f %s" % [Game.track_index, best.time, best.splits])
	get_tree().quit()
