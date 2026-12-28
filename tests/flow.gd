extends Node
## Plays all three modes from the menu by pressing the real buttons, with short
## runs: the player is put just before the finish. Prints OK or what went wrong.
## Run: godot --headless --fixed-fps 60 --path . res://tests/flow.tscn -- only=competition

var _failed := 0
var _save := ""


func _ready() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("only="):
			only = a.trim_prefix("only=")
	_save = "user://flow_%s.cfg" % only
	Game.use_save(_save, true)
	await get_tree().process_frame
	reparent(get_tree().root)  # Outlive the scene changes.
	get_tree().current_scene = null
	Game.go_to_menu()
	await _wait(func() -> bool: return _button("Racer") != null, "menu")
	if only in ["", "competition"]:
		await _competition()
	if only in ["", "single"]:
		await _single()
	if only in ["", "trial"]:
		await _trial()
	print("FLOW %s: %s" % [only, "OK" if _failed == 0 else "%d FAILED" % _failed])
	get_tree().quit(_failed)


func _competition() -> void:
	await _press("Competition")
	await _press("Start competition")
	for i in 7:
		await _run(i != 1)  # The second race goes wrong.
		_check(Game.session.round_index == i and Game.track_index == i, "race %d is on course %d" % [i + 1, i + 1])
		await _press("Standings")
		var total := 0
		for r in Game.session.standings():
			total += r.points
		print("  after race %d: place %d, %s points, %d in all" % [i + 1, Game.session.player_place(), Game.session.points[Session.PLAYER_BIB], total])
		if i == 2:
			var before: int = Game.session.points[Session.PLAYER_BIB]
			await _press("Save and leave")
			Game.use_save(_save)  # As after starting the game again.
			await _press("Competition")
			await _press("Continue: race 4 of 7")
			await _wait(func() -> bool: return Game.session != null and Game.session.round_index == 3, "continue")
			_check(Game.session.points[Session.PLAYER_BIB] == before, "points survive leaving")
		elif i == 6:
			Game.go_to_menu()  # The window closed just before the prizes.
			Game.use_save(_save)
			await _press("Competition")
			await _press("Prize giving")
			await _wait(func() -> bool: return Game.session != null, "prizes")
		else:
			await _press("Next: %s" % Game.track(i + 1).display_name)
	var place := Game.session.player_place()
	await _press("Main menu")
	_check(Game.saved_competition().is_empty(), "competition is over")
	_check(Game.cups().reduce(func(a: int, b: int) -> int: return a + b) == (1 if place <= 3 else 0), "cup in the cabinet for place %d" % place)


func _single() -> void:
	await _press("Single race")
	await _press("Larkspur Valley")
	await get_tree().process_frame
	_check(_button("Start").has_focus(), "choosing a course leads to Start")
	await _press("Start")
	await _run(true)
	_check(Game.session.history[Session.PLAYER_BIB].size() == 1, "one run counted")
	await _press("Next run")
	await _give_up()
	await _press("Next run")
	await _run(true)
	var h: Array = Game.session.history[Session.PLAYER_BIB]
	_check(h.size() == 3 and h[1] == 0.0 and h[0] > 0.0 and h[2] > 0.0, "three runs, the middle one without a time")
	for bib: int in Game.session.history:
		var times: Array = Game.session.history[bib].filter(func(t: float) -> bool: return t > 0.0)
		if not times.is_empty():
			_check(is_equal_approx(times.min(), Game.session.best[bib].time), "best of three for bib %d" % bib)
	_check(Game.best_time(&"larkspur_valley") > 0.0, "own best saved")
	_check(Game.record(Game.track(0)).is_player, "record saved")
	await _press("Race again")
	await _wait(func() -> bool: return Game.session.round_index == 0 and Game.session.history.is_empty(), "a new single race")
	await _wait(func() -> bool: return _race() != null and _race().manager.state > RaceManager.State.SETUP, "race again")
	Game.go_to_menu()


func _trial() -> void:
	await _press("Time trial")
	await _press("Start")
	await _run(true)
	_check(Game.record(Game.track(0)).is_player, "record broken in a time trial")
	await _press("Try again")
	await _wait(_running, "running")
	Input.action_press(&"restart")
	var event := InputEventAction.new()
	event.action = &"restart"
	event.pressed = true
	Input.parse_input_event(event)
	await _wait(func() -> bool: return Game.session.round_index == 2, "restart key")
	await _run(false)
	_check(_button("Try again") != null, "try again after a fall")
	await _press("Main menu")


# --- Hands -----------------------------------------------------------------------

func _race() -> Race:
	return get_tree().current_scene as Race


func _running() -> bool:
	return _race() != null and _race().manager.state == RaceManager.State.RUN


## Skis the last metres of the course, or falls there.
func _run(finish: bool) -> void:
	await _start()
	var race := _race()
	var t := race.track
	var s := t.finish_progress - 25.0
	race.player.place(t, s, 0.0)
	race.player.velocity = (t.point_at(s + 5.0) - t.point_at(s)).normalized() * 22.0
	race.manager.resume_at(s)
	if not finish:
		race.player.force_out("Fell")
	await _boards(race)


func _give_up() -> void:
	await _start()
	var race := _race()
	race.pause_menu.toggle()
	_check(get_tree().paused, "paused")
	await _press("Give up this run")
	await _boards(race)


func _start() -> void:
	await _wait(func() -> bool:
		if _race() and _race().manager.state in [RaceManager.State.BEFORE]:
			_race().manager.skip()
		return _running(), "running")


func _boards(race: Race) -> void:
	await _wait(func() -> bool:
		race.manager.skip()
		return race.results.visible, "results")


func _button(text: String) -> Button:
	for b: Button in get_tree().root.find_children("*", "Button", true, false):
		var says: String = b.heading if b is ModeTile else b.text
		if says.to_lower() == text.to_lower() and b.is_visible_in_tree():
			return b
	return null


func _press(text: String) -> void:
	await _wait(func() -> bool: return _button(text) != null, "button " + text)
	var b := _button(text)
	if b:
		b.pressed.emit()
		if is_instance_valid(b):
			b.pressed.emit()  # An impatient second press must do no harm.
	await get_tree().process_frame


func _wait(done: Callable, what: String) -> void:
	for i in 60 * 40:
		if done.call():
			return
		await get_tree().process_frame
	_check(false, "waited too long for " + what)


func _check(good: bool, what: String) -> void:
	if not good:
		_failed += 1
		print("  FAILED: ", what)
