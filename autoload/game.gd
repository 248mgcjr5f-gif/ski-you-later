extends Node
## Autoload "Game": choices that survive scene changes, what is being played,
## and everything that is saved: racer, records, cups and a half-done competition.

enum Difficulty { EASY, NORMAL, HARD }

const RACE_SCENE := "res://race/race.tscn"
const MENU_SCENE := "res://ui/main_menu.tscn"
const CEREMONY_SCENE := "res://ui/ceremony.tscn"
const SAVE_PATH := "user://ski_you_later.cfg"
const TRACK_PATHS: Array[String] = [
	"res://data/tracks/01_larkspur_valley.tres",
	"res://data/tracks/02_lantern_birch.tres",
	"res://data/tracks/03_copper_mesa.tres",
	"res://data/tracks/04_nordlys_fjord.tres",
	"res://data/tracks/05_ash_caldera.tres",
	"res://data/tracks/06_viento_blanco.tres",
	"res://data/tracks/07_parete_rossa.tres",
]
## cpu multiplies the rivals' skill. crash_speed is how hard a hit (m/s into the
## obstacle) the player survives. gate_penalty is seconds per missed gate, and
## 0 means a missed gate ends the run, as in a real race.
const TUNING := {
	Difficulty.EASY: {"cpu": 0.74, "crash_speed": 11.0, "gate_penalty": 3.0},
	Difficulty.NORMAL: {"cpu": 0.86, "crash_speed": 9.0, "gate_penalty": 0.0},
	Difficulty.HARD: {"cpu": 1.0, "crash_speed": 7.5, "gate_penalty": 0.0},
}

const DEFAULT_COLORS := {
	&"suit": Color("ff5a1f"), &"panels": Color("2a2125"), &"helmet": Color("ff5a1f"), &"gloves": Color("ff5a1f"),
	&"boots": Color("ff5a1f"), &"skis": Color("ff5a1f"), &"skin": Color.WHITE,
}

var track_index := 0
var difficulty := Difficulty.NORMAL
var player_name := "You"
var player_country := "Austria"
var player_code := "AUT"
var player_colors := DEFAULT_COLORS.duplicate()  ## SkierVisual.PARTS -> Color.
var session: Session              ## Null in the menu.

var _save := ConfigFile.new()
var _path := SAVE_PATH
var _leaving := false            ## On the way to another scene: ignore a second press.


func _ready() -> void:
	use_save(SAVE_PATH)


## Tests pass their own path, so that playing them leaves the real save alone.
func use_save(path: String, empty := false) -> void:
	_path = path
	_save.clear()
	if not empty:
		_save.load(path)  # A missing file just leaves the config empty.
	player_name = _save.get_value("racer", "name", player_name)
	player_country = _save.get_value("racer", "country", player_country)
	player_code = _save.get_value("racer", "code", player_code)
	difficulty = _save.get_value("racer", "difficulty", difficulty)
	var saved: Dictionary = _save.get_value("racer", "colors", {})
	for part: StringName in DEFAULT_COLORS:
		player_colors[part] = saved.get(String(part), DEFAULT_COLORS[part])


func current_track() -> TrackData:
	return track(track_index)


func track(index: int) -> TrackData:
	return load(TRACK_PATHS[index]) as TrackData


func tuning() -> Dictionary:
	return TUNING[difficulty]


func save_racer() -> void:
	_save.set_value("racer", "name", player_name)
	_save.set_value("racer", "country", player_country)
	_save.set_value("racer", "code", player_code)
	_save.set_value("racer", "difficulty", difficulty)
	var colors := {}
	for part: StringName in player_colors:
		colors[String(part)] = player_colors[part]
	_save.set_value("racer", "colors", colors)
	_save.save(_path)


# --- Times and records ---------------------------------------------------------

func best_time(track_id: StringName) -> float:
	return _save.get_value("downhill", String(track_id), 0.0)


## The course record as a result row: a rival's from the course file until
## somebody, you or a rival, goes faster in a single race or a time trial.
func record(data: TrackData) -> RaceEntry:
	var saved: Dictionary = _save.get_value("records", String(data.id), {})
	var mine := best_time(data.id)
	if saved.is_empty() and mine > 0.0 and mine < data.record_time:
		# A best time from before records were kept. Its splits are an estimate.
		var splits := data.record_splits.duplicate()
		for i in splits.size():
			splits[i] *= mine / data.record_time
		saved = {"time": mine, "splits": splits, "name": player_name, "code": player_code, "mine": true}
	var e := RaceEntry.create(saved.get("name", data.record_name), "", saved.get("code", data.record_code), 0, saved.get("mine", false))
	e.time = saved.get("time", data.record_time)
	e.splits = saved.get("splits", data.record_splits)
	e.status = RaceEntry.Status.FINISHED if e.time > 0.0 else RaceEntry.Status.WAITING
	return e


## Returns true when this run is the new course record.
func submit_run(data: TrackData, entry: RaceEntry) -> bool:
	if entry.status != RaceEntry.Status.FINISHED:
		return false
	if entry.is_player:
		var mine := best_time(data.id)
		if mine <= 0.0 or entry.time < mine:
			_save.set_value("downhill", String(data.id), entry.time)
	var old := record(data)
	var beaten := old.time <= 0.0 or entry.time < old.time
	if beaten:
		_save.set_value("records", String(data.id), {"time": entry.time, "splits": entry.splits,
			"name": entry.racer_name, "code": entry.code, "mine": entry.is_player})
	_save.save(_path)
	return beaten


# --- Playing -------------------------------------------------------------------

func play_single() -> void:
	if _leaving:
		return
	session = Session.create(Session.Mode.SINGLE)
	start_race()


func play_trial() -> void:
	if _leaving:
		return
	session = Session.create(Session.Mode.TRIAL)
	start_race()


func play_competition() -> void:
	if _leaving:
		return
	session = Session.create(Session.Mode.COMPETITION)
	track_index = 0
	save_competition()
	start_race()


func continue_competition() -> void:
	if _leaving:
		return
	var saved := saved_competition()
	session = Session.from_save(saved)
	difficulty = saved.difficulty
	if session.round_index >= TRACK_PATHS.size():  # Only the prizes were still to come.
		session.round_index = TRACK_PATHS.size() - 1
		track_index = session.round_index
		start_ceremony()
		return
	track_index = session.round_index
	start_race()


## The next run, try or race of what is being played.
func next_round() -> void:
	if _leaving:
		return
	session.round_index += 1
	if session.mode == Session.Mode.COMPETITION:
		track_index = session.round_index
	start_race()


## Straight back to the start hut. Only the time trial allows it.
func retry() -> void:
	if session and session.mode == Session.Mode.TRIAL:
		next_round()


func start_race() -> void:
	_load(RACE_SCENE, "%s  /  %s" % [session.title(), session.round_title()])


func start_ceremony() -> void:
	if _leaving:
		return
	finish_competition()
	_load(CEREMONY_SCENE, "Prize giving")


func _load(scene: String, heading: String) -> void:
	# The screen removes itself when the new scene says it is ready.
	_leaving = true
	var screen := LoadingScreen.new(current_track(), heading)
	get_tree().root.add_child(screen)
	get_tree().paused = false
	for i in 2:
		await get_tree().process_frame  # Let it draw before the work starts.
	get_tree().change_scene_to_file(scene)
	await get_tree().scene_changed
	_leaving = false


func go_to_menu() -> void:
	if _leaving:
		return
	session = null
	get_tree().change_scene_to_file(MENU_SCENE)


# --- The competition -------------------------------------------------------------

func saved_competition() -> Dictionary:
	return _save.get_value("competition", "state", {})


## Call after each race, with the results already in the session.
func save_competition() -> void:
	var state := session.to_save()
	if not session.points.is_empty():
		state.round = session.round_index + 1  # This race is done, so go on with the next.
	_save.set_value("competition", "state", state)
	_save.save(_path)


func drop_competition() -> void:
	_save.set_value("competition", "state", {})
	_save.save(_path)


## The last race is over: forget the save and put the cup in the cabinet.
func finish_competition() -> void:
	_save.set_value("competition", "state", {})
	var place := session.player_place()
	if place >= 1 and place <= 3:
		var shelf := cups()
		shelf[place - 1] += 1
		_save.set_value("racer", "cups", shelf)
	_save.save(_path)


## Cups won: gold, silver, bronze.
func cups() -> Array:
	return (_save.get_value("racer", "cups", [0, 0, 0]) as Array).duplicate()
