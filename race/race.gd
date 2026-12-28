class_name Race
extends Node3D
## Root of race.tscn. Builds the race and wires every signal in one place.

const CPU_SCENE := preload("res://skiers/cpu_skier.tscn")
const CPU_COUNT := 7

@onready var track: Track = $Track
@onready var mood: TrackMood = $Mood
@onready var player: PlayerSkier = $Player
@onready var player_audio: SkierAudio = $Player/SkierAudio
@onready var cpu_root: Node3D = $CpuSkiers
@onready var camera: ChaseCamera = $ChaseCamera
@onready var manager: RaceManager = $RaceManager
@onready var race_audio: RaceAudio = $RaceAudio
@onready var blur: ColorRect = $SpeedBlur/Rect
@onready var hud: Hud = $Hud
@onready var results: ResultsPanel = $Results
@onready var pause_menu: PauseMenu = $PauseMenu

var _touch: TouchControls


func _ready() -> void:
	var data := Game.current_track()
	var tuning := Game.tuning()
	track.build(data)
	mood.apply(data)
	var cpus := _spawn_cpus(float(tuning.cpu))
	player.visual.build(Color("ff5a1f"), 1)
	player.crash_speed = tuning.crash_speed
	player.place(track, track.start_progress - 2.0, 0.0)
	camera.follow(player)
	camera.make_current()
	player_audio.setup(player, data)
	mood.follow(camera)
	var entry := RaceEntry.create(Game.player_name, Game.player_country, Game.player_code, true)
	hud.setup(track, player)
	_connect_signals()
	if Settings.touch:
		_touch = TouchControls.new()
		_touch.pause_pressed.connect(pause_menu.toggle)
		add_child(_touch)
	manager.begin(track, player, cpus, entry, float(tuning.catch_up))


func _connect_signals() -> void:
	manager.countdown_tick.connect(hud.show_countdown)
	manager.countdown_tick.connect(race_audio.play_countdown)
	manager.standings_changed.connect(hud.show_standings)
	manager.off_course_warning.connect(hud.show_off_course)
	manager.player_out.connect(_on_player_out)
	manager.player_finished.connect(_on_player_finished)
	manager.results_ready.connect(_on_results_ready)
	manager.player_reset.connect(hud.flash.bind("Back on the piste"))
	player.stumbled.connect(_on_player_stumbled)
	player.landed.connect(_on_player_landed)
	results.retry_pressed.connect(Game.start_race)
	results.menu_pressed.connect(Game.go_to_menu)


func _process(delta: float) -> void:
	hud.set_clock(manager.clock)
	(blur.material as ShaderMaterial).set_shader_parameter(&"strength", camera.speed_factor * Settings.motion_blur)
	var racers := PackedFloat32Array()
	for e in manager.entries:
		if e.status == RaceEntry.Status.RACING:
			racers.append(e.progress)
	track.props.update_crowds(racers, delta)
	if track.data.crosswind > 0.0:
		track.landmarks.set_wind(player.wind)
		hud.set_wind(player.wind)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"restart"):
		Game.start_race()


func _spawn_cpus(skill_scale: float) -> Array[CpuSkier]:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var list: Array[CpuSkier] = []
	var picked := Competitors.pick(CPU_COUNT, rng)
	for i in picked.size():
		var cpu := CPU_SCENE.instantiate() as CpuSkier
		cpu_root.add_child(cpu)
		# Two rows of a grid; the player starts mid-front.
		var column := i % 4
		@warning_ignore("integer_division")
		var row := i / 4
		var lane: float = [-3.0, 3.0, -6.0, 6.0][column]
		cpu.setup(track, picked[i], track.start_progress - 2.0 - row * 3.5, lane, skill_scale, rng.randi(), i + 2)
		list.append(cpu)
	return list


func _on_player_stumbled(reason: String) -> void:
	hud.flash(reason)
	camera.kick(0.6)
	race_audio.play_bump()


func _on_player_landed(impact: float) -> void:
	camera.kick(clampf(impact / 14.0, 0.0, 1.0))
	race_audio.play_landing(impact)


func _on_player_out(entry: RaceEntry) -> void:
	hud.show_out(entry.note)
	camera.kick(1.5)
	race_audio.play_crash()
	track.props.gasp()


func _on_player_finished(entry: RaceEntry) -> void:
	var record := Game.submit_time(track.data.id, entry.time)
	hud.show_finish(entry, record)
	race_audio.play_finish()


func _on_results_ready(entries: Array[RaceEntry]) -> void:
	hud.hide()
	if _touch:
		_touch.queue_free()
		_touch = null
	results.show_results(track.data, entries)
