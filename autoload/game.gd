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
## CPU skill is multiplied by the first value. The second is how hard a hit
## (m/s into the obstacle) the player survives.
const TUNING := {
	Difficulty.EASY: {"cpu": 0.84, "crash_speed": 10.0, "catch_up": 0.05},
	Difficulty.NORMAL: {"cpu": 0.93, "crash_speed": 8.0, "catch_up": 0.03},
	Difficulty.HARD: {"cpu": 1.0, "crash_speed": 6.5, "catch_up": 0.0},
}

var track_index := 0
var difficulty := Difficulty.NORMAL
var player_name := "You"
var player_country := "Austria"
var player_code := "AUT"

var _save := ConfigFile.new()


func _ready() -> void:
	_save.load(SAVE_PATH)  # A missing file just leaves the config empty.


func current_track() -> TrackData:
	return load(TRACK_PATHS[track_index]) as TrackData


func tuning() -> Dictionary:
	return TUNING[difficulty]


func best_time(track_id: StringName) -> float:
	return _save.get_value("best", String(track_id), 0.0)


## Returns true when this is a new record.
func submit_time(track_id: StringName, time: float) -> bool:
	var old := best_time(track_id)
	if old > 0.0 and time >= old:
		return false
	_save.set_value("best", String(track_id), time)
	_save.save(SAVE_PATH)
	return true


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
