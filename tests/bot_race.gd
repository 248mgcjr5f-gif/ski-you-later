extends Node
## Drives the player with simulated input and reports the result.
## Run: godot --headless --fixed-fps 60 --path . res://tests/bot_race.tscn -- track=0 mode=finish difficulty=1
## skip=900 starts the player 900 m down the course.
## mode: finish = follow the piste, crash = aim at a hazard, graze = skim past them,
##       jump = finish while jumping every 3 s, wander = leave the course.

var _args := {"track": "0", "mode": "finish", "difficulty": "1", "shot": "", "shot_at": "20", "cap": "240", "skip": "0"}
var _race: Race
var _top_speed := 0.0
var _airborne := 0.0
var _stumbles := 0
var _elapsed := 0.0
var _worst_step := 0.0
var _shot_done := false


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			_args[kv[0]] = kv[1]
	Game.track_index = int(_args.track)
	Game.difficulty = int(_args.difficulty) as Game.Difficulty
	if _args.shot != "":
		# Few drawn frames, many physics ticks each: use with --fixed-fps 4.
		Engine.max_physics_steps_per_frame = 60
	_race = load(Game.RACE_SCENE).instantiate()
	add_child(_race)
	_race.player.stumbled.connect(func(why: String) -> void:
		_stumbles += 1
		print("  stumble at %.0f m: %s" % [_progress(), why]))
	_race.manager.player_out.connect(func(e: RaceEntry) -> void: print("  OUT at %.0f m: %s" % [_progress(), e.note]))
	_race.manager.player_reset.connect(func() -> void: print("  reset at %.0f m" % _progress()))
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
	if _args.shot != "" and not _shot_done and _elapsed >= float(_args.shot_at):
		_shot_done = true
		_shoot()
	if _elapsed > float(_args.cap):
		print("TIMEOUT at %.0f m speed %.1f" % [_progress(), p.speed])
		get_tree().quit(1)
	if p.mode != PlayerSkier.Mode.RACING:
		return
	if float(_args.skip) > 0.0:
		p.place(t, t.start_progress + float(_args.skip), 0.0)
		_args.skip = "0"
	var s := t.progress_of(p.global_position)
	var lane := 0.0
	if _args.mode == "crash":
		for h in t.hazards:
			if h.s > s + 3.0:
				lane = h.lane
				break
		if t.hazards.is_empty():
			lane = 60.0
	elif _args.mode == "wander":
		lane = 90.0 if s > t.start_progress + 200.0 else 0.0
	elif _args.mode == "graze":
		for h in t.hazards:
			if h.s > s - 0.5:
				lane = h.lane - signf(h.lane) * (h.radius + 0.1)
				break
	else:
		if _args.mode == "jump" and Engine.get_physics_frames() % 180 == 0:
			Input.action_press(&"jump")
		else:
			Input.action_release(&"jump")
		for h in t.hazards:
			if h.s > s - 1.0 and h.s < s + 70.0 and absf(h.lane) < 4.5:
				lane = h.lane - signf(h.lane) * 4.5
				break
	var aim := t.point_at(s + clampf(p.speed * 0.8, 6.0, 26.0), lane) - p.global_position
	var error := angle_difference(p.rotation.y, atan2(-aim.x, -aim.z))
	Input.action_press(&"steer_left", clampf(error * 3.0, 0.0, 1.0))
	Input.action_press(&"steer_right", clampf(-error * 3.0, 0.0, 1.0))
	Input.action_press(&"tuck", 1.0 if absf(error) < 0.25 else 0.0)
	Input.action_press(&"brake", 1.0 if absf(error) > 0.5 else 0.0)


func _shoot() -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(_args.shot, 0.9)
	get_tree().quit()


func _report(entries: Array[RaceEntry]) -> void:
	print("RESULT %s mode=%s top=%d km/h air=%.1f s stumbles=%d" % [
		_race.track.data.display_name, _args.mode, roundi(_top_speed * 3.6), _airborne, _stumbles])
	for i in entries.size():
		var e := entries[i]
		print("  %d %s %-18s %s" % [i + 1, e.code, e.racer_name,
			RaceEntry.format_time(e.time) if e.status == RaceEntry.Status.FINISHED else "DNF " + e.note])
	await get_tree().process_frame
	if _args.shot == "":
		get_tree().quit()
