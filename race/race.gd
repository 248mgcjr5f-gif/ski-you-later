class_name Race
extends Node3D
## Root of race.tscn. Builds one downhill and wires every signal in one place.

const CPU_SCENE := preload("res://skiers/cpu_skier.tscn")
const RIVALS := 11

signal loading(share: float)   ## 0..1 while the course is being built.
signal built                   ## Everything is there and the race has begun.

@onready var track: Track = $Track
@onready var mood: TrackMood = $Mood
@onready var player: PlayerSkier = $Player
@onready var player_audio: SkierAudio = $Player/SkierAudio
@onready var cpu_root: Node3D = $CpuSkiers
@onready var camera: ChaseCamera = $ChaseCamera
@onready var manager: RaceManager = $RaceManager
@onready var race_audio: RaceAudio = $RaceAudio
@onready var blur: MotionBlur = $SpeedBlur/Rect
@onready var hud: Hud = $Hud
@onready var results: ResultsPanel = $Results
@onready var pause_menu: PauseMenu = $PauseMenu

var _touch: TouchControls
var _tv := TvCamera.new()
var _snow := SnowPatch.new()
var _burst := SnowBurst.new()
var _flecks := SpeedFlecks.new()
var _runs: Array[CpuRun] = []
var _colors := {}            ## RaceEntry -> suit colour


func _ready() -> void:
	process_priority = 100  # After the cameras, so the blur uses where they are now.
	set_process(false)
	player.process_mode = Node.PROCESS_MODE_DISABLED
	hud.hide()
	if Game.session == null:  # The scene was started by itself from the editor.
		Game.session = Session.create(Session.Mode.SINGLE)
	var view := get_viewport()
	view.disable_3d = true  # Nothing to see yet, so do not draw it.
	await track.build(Game.current_track(), func(share: float) -> void: loading.emit(share))
	_set_up()
	view.disable_3d = false
	for i in 3:
		await get_tree().process_frame  # The first frames prepare the shaders.
	player.process_mode = Node.PROCESS_MODE_INHERIT
	hud.show()
	set_process(true)
	_begin()
	built.emit()


func _set_up() -> void:
	var data := track.data
	var tuning := Game.tuning()
	mood.apply(data, track)
	if Game.session.has_rivals():
		_runs = _simulate_rivals(float(tuning.cpu))
	add_child(_tv)
	add_child(_snow)
	add_child(_burst)
	_snow.setup(track)
	add_child(_flecks)
	player.visual.build(Game.player_colors[&"suit"], Session.PLAYER_BIB)
	player.visual.dress(Game.player_colors)
	player.crash_speed = tuning.crash_speed
	player.place(track, track.start_progress - 1.0, 0.0)
	camera.follow(player)
	camera.make_current()
	player_audio.setup(player, data)
	mood.follow(camera)
	hud.setup(track, player, camera)
	_connect_signals()
	if Settings.touch:
		_touch = TouchControls.new()
		_touch.pause_pressed.connect(pause_menu.toggle)
		add_child(_touch)


func _begin() -> void:
	var session := Game.session
	var entry := RaceEntry.create(Game.player_name, Game.player_country, Game.player_code, Session.PLAYER_BIB, true)
	var earlier: Array[RaceEntry] = []
	match session.mode:
		Session.Mode.SINGLE: earlier = session.ranking()
		Session.Mode.TRIAL: earlier = [Game.record(track.data)]
	manager.begin(track, player, entry, _runs, earlier, float(Game.tuning().gate_penalty), _make_rival,
		session.watch_before(), session.watch_after())


func _connect_signals() -> void:
	manager.countdown_tick.connect(hud.show_countdown)
	manager.countdown_tick.connect(race_audio.play_countdown)
	manager.countdown_tick.connect(func(n: int) -> void:
		if n == 3:
			camera.play_opening()
		elif n == 1:
			player.load_start(1.0))
	player.launched.connect(race_audio.play_launch)
	player.launched.connect(func() -> void: _throw_snow(0.35))
	manager.on_air.connect(_on_air)
	manager.race_started.connect(func() -> void: hud.start_run(manager.leader()))
	manager.split_passed.connect(_on_split_passed)
	manager.finished.connect(_on_finished)
	manager.gate_missed.connect(_on_gate_missed)
	manager.gate_touched.connect(_on_gate_touched)
	manager.off_course_warning.connect(hud.show_off_course)
	manager.player_out.connect(_on_player_out)
	manager.results_ready.connect(_on_results_ready)
	player.stumbled.connect(_on_player_stumbled)
	player.landed.connect(_on_player_landed)


func _process(delta: float) -> void:
	hud.set_clock(manager.clock + (manager.player_entry.penalty if manager.state == RaceManager.State.RUN else 0.0))
	hud.next_gate = manager.next_gate if manager.state == RaceManager.State.RUN else -1
	var subject: Node3D = manager.shown if manager.shown else player
	_snow.follow(subject)
	hud.mini_map.follow(subject)
	blur.update(track, subject, 0.0 if _tv.current else camera.speed_factor, delta)
	_flecks.follow(player, camera.speed_factor)
	var racers := PackedFloat32Array()
	if manager.shown:
		racers.append(manager.shown.progress)
	else:
		racers.append(track.progress_of(player.global_position))
	track.props.update_crowds(racers, delta)
	if track.data.crosswind > 0.0:
		track.landmarks.set_wind(player.wind)
		hud.set_wind(player.wind)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"restart"):
		Game.retry()
	elif event.is_action_pressed(&"ui_accept") or event.is_action_pressed(&"jump"):
		manager.skip()
	elif event is InputEventScreenTouch and event.pressed and _tv.current:
		manager.skip()


## Rivals ski alone, so their runs are worked out here in one go.
func _simulate_rivals(skill_scale: float) -> Array[CpuRun]:
	var rng := RandomNumberGenerator.new()
	rng.seed = Game.session.field_seed
	var runs: Array[CpuRun] = []
	var bib := 1
	var field := Competitors.pick(RIVALS, rng)  # The same skiers and bibs every round.
	rng.seed = Game.session.run_seed()
	for info in field:
		if bib == Session.PLAYER_BIB:
			bib += 1
		var entry := RaceEntry.create(info.name, info.country, info.code, bib)
		var run := CpuRun.new()
		run.simulate(track, entry, float(info.skill) * skill_scale, rng.randi())
		_colors[entry] = info.color
		runs.append(run)
		bib += 1
	return runs


func _make_rival(run: CpuRun) -> CpuSkier:
	var cpu := CPU_SCENE.instantiate() as CpuSkier
	cpu_root.add_child(cpu)
	cpu.setup(track, run, _colors[run.entry])
	return cpu


func _on_air(run: CpuRun) -> void:
	if _touch:
		_touch.visible = run == null
	if run == null:
		_tv.watch(track, null)
		camera.make_current()
		hud.show_racer(manager.player_entry, manager.leader(), false)
		return
	_tv.watch(track, manager.shown)
	hud.show_racer(run.entry, manager.leader(), true)
	hud.show_standings(manager.standings())


func _on_split_passed(entry: RaceEntry, index: int, gap: float, rank: int) -> void:
	hud.show_split(index, entry.splits[index], gap, rank if Game.session.has_rivals() else 0)
	if entry.is_player:
		race_audio.play_split(is_nan(gap) or gap <= 0.0)


func _on_gate_missed(index: int, penalty: float) -> void:
	if penalty > 0.0:
		hud.flash("MISSED GATE %d   +%.0f s" % [index + 1, penalty], 2.0)
		race_audio.play_split(false)


## strength: 0..1. The snow flies on with the skier.
func _throw_snow(strength: float) -> void:
	var carry := player.velocity
	if player.is_on_floor():
		# At a landing the speed still points into the ground.
		carry = carry.slide(player.get_floor_normal())
	_burst.burst(player.global_position, carry, strength)


func _on_gate_touched(index: int) -> void:
	var s: float = track.course.gates[index].s
	track.props.bend_gate(index, track.lane_of(player.global_position, s))
	race_audio.play_bump()
	camera.kick(0.35)
	_throw_snow(0.3)


func _on_player_stumbled(reason: String) -> void:
	hud.flash(reason)
	camera.kick(0.6)
	_throw_snow(0.65)
	race_audio.play_bump()


func _on_player_landed(impact: float) -> void:
	camera.kick(clampf(impact / 14.0, 0.0, 1.0))
	race_audio.play_landing(impact)
	_throw_snow(clampf(impact / 7.0, 0.0, 1.0))


func _on_player_out(entry: RaceEntry) -> void:
	hud.show_out(entry.note)
	camera.kick(1.5)
	_throw_snow(1.0)
	race_audio.play_crash()
	track.props.gasp()


func _on_finished(entry: RaceEntry, gap: float, rank: int) -> void:
	hud.show_standings(manager.standings())
	if entry.status == RaceEntry.Status.DNF:
		hud.flash("%s is out" % entry.racer_name, 2.4)
		return
	var record := entry.is_player and entry.time < Game.record(track.data).time
	hud.show_finish(entry, gap, rank if Game.session.has_rivals() else 0, record)
	if entry.is_player:
		race_audio.play_finish()


func _on_results_ready(entries: Array[RaceEntry]) -> void:
	hud.hide()
	if _touch:
		_touch.queue_free()
		_touch = null
	var record: RaceEntry = null
	var old := Game.record(track.data)
	for e in entries:  # Fastest first, so only the best can be the new record.
		if Game.submit_run(track.data, e):
			record = e
	Game.session.take_result(entries)
	if Game.session.mode == Session.Mode.COMPETITION:
		Game.save_competition()
	results.show_results(track.data, entries, old, record)
