extends Node
## Saves a picture of every menu page and result board, to check them by eye.
## Run: godot --path . --resolution 1600x900 res://tests/menu_tour.tscn -- out=/tmp narrow=0 only=home,courses
## Uses its own save file, so your records and cups stay as they are.

const PAGES: Array[String] = ["home", "courses", "trials", "cup_new", "cup_half", "racer", "colors", "settings", "loading",
	"run1", "run3", "trial", "record", "race", "standings", "pause", "ceremony1", "ceremony5"]

var _args := {"out": "/tmp", "narrow": "0", "only": "", "size": ""}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			_args[kv[0]] = kv[1]
	Settings.narrow = _args.narrow == "1"
	if _args.size != "":  # The size the interface thinks it has, as in a browser.
		var s: PackedStringArray = _args.size.split("x")
		get_window().content_scale_size = Vector2i(int(s[0]), int(s[1]))
	Game.use_save("user://menu_tour.cfg", true)
	Game.player_name = "Anthony"
	Game.player_colors.merge({&"suit": Color("1553d8"), &"panels": Color("10131a"), &"helmet": Color("ffcf1a"),
		&"gloves": Color("f4f6f8"), &"boots": Color("ffcf1a"), &"skis": Color("e0162b")}, true)
	var wanted: PackedStringArray = _args.only.split(",", false)
	for page in PAGES:
		if wanted.is_empty() or page in wanted:
			await _show(page)
			for i in 40:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg("%s/%s.jpg" % [_args.out, page], 0.9)
			print("page ", page)
			for child in get_children():
				child.queue_free()
			get_tree().paused = false
	get_tree().quit()


func _show(page: String) -> void:
	Game.track_index = 0
	match page:
		"home", "courses", "trials", "cup_new", "cup_half", "racer", "colors", "settings":
			if page == "cup_half":
				_play(2, 2, 3)
				Game.save_competition()
			var menu: Control = load(Game.MENU_SCENE).instantiate()
			add_child(menu)
			match page:
				"courses":
					Game.track_index = 3
					menu._choose(Session.Mode.SINGLE)
				"trials":
					Game.track_index = 5
					menu._choose(Session.Mode.TRIAL)
				"cup_new", "cup_half": menu._open(menu._competition)
				"racer": menu._open(menu._racer)
				"colors": menu._open(menu._colors)
				"settings": menu._open(menu._settings)
		"loading":
			Game.track_index = 6
			var screen := LoadingScreen.new(Game.current_track(), "Competition  /  Race 7 of 7")
			add_child(screen)
			screen._share = 0.6
		"pause":
			Game.session = Session.create(Session.Mode.SINGLE)
			var pause: PauseMenu = load("res://ui/pause_menu.tscn").instantiate()
			add_child(pause)
			pause.set_paused(true)
			get_tree().paused = false
		"ceremony1", "ceremony5":
			_play(2, 7, 1 if page == "ceremony1" else 5)
			Game.track_index = 6
			var end: Node = load(Game.CEREMONY_SCENE).instantiate()
			add_child(end)
			await end.built
		_: _boards(page)


## Results without racing. place is where the player ends in every round.
func _play(mode: int, rounds: int, place: int) -> Array[RaceEntry]:
	Game.session = Session.create(mode as Session.Mode)
	var entries: Array[RaceEntry] = []
	for round_index in rounds:
		Game.session.round_index = round_index
		entries = []
		for i in 12:
			var me := i == place - 1
			var k := i if i < place - 1 else i - 1  # The rivals fill the other places.
			k = k if k < 3 else 3 + (k + round_index) % 8
			var r: Dictionary = Competitors.ROSTER[k]
			var bib := Session.PLAYER_BIB if me else k + (1 if k < 7 else 2)
			var e := RaceEntry.create("Anthony" if me else r.name, "Austria" if me else r.country, "AUT" if me else r.code, bib, me)
			e.time = 58.21 + i * 0.37 + round_index * 0.1
			e.splits = PackedFloat32Array([12.0 + i * 0.1, 25.4 + i * 0.1, 37.0, 49.5])
			e.status = RaceEntry.Status.FINISHED if i < 10 else RaceEntry.Status.DNF
			entries.append(e)
		Game.session.take_result(entries)
	return entries


func _boards(page: String) -> void:
	var entries := _play({"run1": 0, "run3": 0, "trial": 1, "record": 1}.get(page, 2), {"run3": 3, "race": 2, "standings": 3}.get(page, 1), 1 if page == "record" else 4)
	var data := Game.current_track()
	var results: ResultsPanel = load("res://ui/results.tscn").instantiate()
	add_child(results)
	var old := Game.record(data)
	if Game.session.mode == Session.Mode.TRIAL:
		entries.assign(entries.filter(func(e: RaceEntry) -> bool: return e.is_player))
		entries[0].splits = PackedFloat32Array([old.splits[0] - 0.12, old.splits[1] + 0.08, old.splits[2] - 0.31, old.splits[3] - 0.4])
		entries[0].time = old.time + (-0.52 if page == "record" else 0.83)
	results.show_results(data, entries, old, entries[0] if page == "record" else null)
	if page == "standings":
		results._open(results._standings)
