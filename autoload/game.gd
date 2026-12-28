extends Node
## Autoload "Game": choices that survive scene changes, plus saved best times.

enum Difficulty { EASY, NORMAL, HARD }

const RACE_SCENE := "res://race/race.tscn"
const MENU_SCENE := "res://ui/main_menu.tscn"
const SAVE_PATH := "user://fly_to_the_ski.cfg"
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

var track_index := 0
var difficulty := Difficulty.NORMAL
var player_name := "You"
var player_country := "Austria"
var player_code := "AUT"
var field_seed := 0        ## Same rivals and same times when you try again.
var watch_first := true    ## Show the skier before you. Off after a restart.

var _save := ConfigFile.new()


func _ready() -> void:
	_save.load(SAVE_PATH)  # A missing file just leaves the config empty.


func current_track() -> TrackData:
	return load(TRACK_PATHS[track_index]) as TrackData


func tuning() -> Dictionary:
	return TUNING[difficulty]


func best_time(track_id: StringName) -> float:
	return _save.get_value("downhill", String(track_id), 0.0)


## Returns true when this is a new record.
func submit_time(track_id: StringName, time: float) -> bool:
	var old := best_time(track_id)
	if old > 0.0 and time >= old:
		return false
	_save.set_value("downhill", String(track_id), time)
	_save.save(SAVE_PATH)
	return true


## From the menu: a new field of rivals.
func new_race() -> void:
	field_seed = randi()
	watch_first = true
	start_race()


## Another try against the same times, straight from the start hut.
func retry() -> void:
	watch_first = false
	start_race()


func start_race() -> void:
	# Building a track blocks for a moment, so draw a loading screen first.
	var screen := LoadingScreen.new(current_track())
	get_tree().root.add_child(screen)
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().change_scene_to_file(RACE_SCENE)
	await get_tree().scene_changed
	await get_tree().process_frame
	screen.queue_free()


func go_to_menu() -> void:
	get_tree().change_scene_to_file(MENU_SCENE)
