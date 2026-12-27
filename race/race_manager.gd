class_name RaceManager
extends Node
## Owns the race state, the clock and the standings. Knows nothing about UI:
## it only emits signals, which race.gd connects to the HUD, audio and camera.

signal countdown_tick(seconds_left: int)   ## 3, 2, 1, then 0 for GO.
signal race_started
signal standings_changed(entries: Array[RaceEntry])
signal player_finished(entry: RaceEntry)
signal player_out(entry: RaceEntry)
signal off_course_warning(seconds_left: float)  ## Negative = back on course.
signal player_reset
signal results_ready(entries: Array[RaceEntry])

enum State { SETUP, COUNTDOWN, RACING, PLAYER_DONE, RESULTS }

const OFF_COURSE_MARGIN := 22.0   ## Metres beyond the piste edge.
const OFF_COURSE_LIMIT := 4.0     ## Seconds before the run is over.
const STUCK_SPEED := 1.5
const STUCK_LIMIT := 3.0          ## Seconds stopped before a reset to the piste.
const RESULTS_DELAY := 3.0
const STANDINGS_INTERVAL := 0.2
const MAX_RACE_TIME := 300.0

var state := State.SETUP
var clock := 0.0
var entries: Array[RaceEntry] = []
var player_entry: RaceEntry

var _track: Track
var _player: PlayerSkier
var _cpus: Array[CpuSkier] = []
var _catch_up := 0.0
var _countdown := 0.0
var _last_tick := 99
var _off_course := 0.0
var _stuck := 0.0
var _done_timer := 0.0
var _standings_timer := 0.0


func _ready() -> void:
	# Run after the player has moved in the same physics tick.
	process_physics_priority = 10


func begin(track: Track, player: PlayerSkier, cpus: Array[CpuSkier], entry: RaceEntry, catch_up: float) -> void:
	_track = track
	_player = player
	_cpus = cpus
	_catch_up = catch_up
	player_entry = entry
	entries = [entry]
	for c in cpus:
		entries.append(c.entry)
	_player.crashed.connect(_on_player_crashed)
	_countdown = 3.999
	state = State.COUNTDOWN


func _physics_process(delta: float) -> void:
	match state:
		State.COUNTDOWN:
			_tick_countdown(delta)
		State.RACING:
			clock += delta
			_step_cpus(delta, true)
			_step_player(delta)
			_keep_apart(delta)
			_emit_standings(delta)
		State.PLAYER_DONE:
			clock += delta
			_step_cpus(delta, true)
			_emit_standings(delta)
			_done_timer -= delta
			if _done_timer <= 0.0:
				_finish_remaining()


func _tick_countdown(delta: float) -> void:
	_countdown -= delta
	var whole := int(floor(_countdown))
	if whole > 0 and whole < _last_tick:
		_last_tick = whole
		countdown_tick.emit(whole)
	if _countdown < 1.0:
		# "GO" is shown on the tick the clock starts, never after it.
		countdown_tick.emit(0)
		state = State.RACING
		clock = 0.0
		_player.start_racing()
		race_started.emit()


func _step_player(delta: float) -> void:
	var s := _track.progress_of(_player.global_position)
	player_entry.speed = _player.speed
	if s >= _track.finish_progress and player_entry.status == RaceEntry.Status.RACING:
		player_entry.progress = s
		_mark_finished(player_entry, s, _player.speed)
		_player.coast()
		_end_player_race()
		player_finished.emit(player_entry)
		return
	player_entry.progress = s
	_check_off_course(delta, s)
	_check_stuck(delta, s)
	if clock >= MAX_RACE_TIME:
		_player.force_out("Time limit")


func _step_cpus(delta: float, near_player: bool) -> void:
	var ps := player_entry.progress if near_player else NAN
	var pl := _track.lane_of(_player.global_position, ps) if near_player else NAN
	for c in _cpus:
		# Catch-up only trims drag a few percent and is off on Hard.
		var gap := clampf((player_entry.progress - c.progress) / 150.0, -1.0, 1.0)
		c.pace = 1.0 + _catch_up * gap if state == State.RACING else 1.0
		c.simulate(delta, _cpus, ps, pl)
		if c.entry.status == RaceEntry.Status.RACING:
			c.entry.progress = c.progress
			c.entry.speed = c.speed
			if c.progress >= _track.finish_progress:
				_mark_finished(c.entry, c.progress, c.speed)


## Side by side is fine, inside each other is not: both drift apart.
func _keep_apart(delta: float) -> void:
	var lane := _track.lane_of(_player.global_position, player_entry.progress)
	for c in _cpus:
		var gap := c.lane - lane
		if absf(c.progress - player_entry.progress) < 1.7 and absf(gap) < 0.95:
			var side := 1.0 if gap >= 0.0 else -1.0
			c.lane += side * 2.5 * delta
			_player.shove(-side * 5.0 * delta)


## Subtract the part of the tick spent beyond the line, so two skiers who
## cross in the same tick still get different, correct times.
func _mark_finished(e: RaceEntry, s: float, speed: float) -> void:
	var overshoot := (s - _track.finish_progress) / maxf(speed, 1.0)
	e.status = RaceEntry.Status.FINISHED
	e.time = clock - overshoot


func _check_off_course(delta: float, s: float) -> void:
	var lane := absf(_track.lane_of(_player.global_position, s))
	if lane > _track.data.half_width + OFF_COURSE_MARGIN:
		_off_course += delta
		off_course_warning.emit(maxf(0.0, OFF_COURSE_LIMIT - _off_course))
		if _off_course >= OFF_COURSE_LIMIT:
			_player.force_out("Left the course")
	elif _off_course > 0.0:
		_off_course = 0.0
		off_course_warning.emit(-1.0)


## Stopped against a tree or in deep snow is not a crash. Put the skier back
## on a clear bit of piste; the lost seconds are the penalty.
func _check_stuck(delta: float, s: float) -> void:
	_stuck = _stuck + delta if _player.speed < STUCK_SPEED and clock > 5.0 else 0.0
	if _stuck >= STUCK_LIMIT and state == State.RACING:
		_stuck = 0.0
		_player.place(_track, s, _track.clear_lane(s))
		player_reset.emit()


func _on_player_crashed(reason: String) -> void:
	if state != State.RACING:
		return
	player_entry.status = RaceEntry.Status.DNF
	player_entry.note = reason
	_end_player_race()
	player_out.emit(player_entry)


func _end_player_race() -> void:
	state = State.PLAYER_DONE
	_done_timer = RESULTS_DELAY


## Run the CPU skiers to the line without waiting for real time to pass.
func _finish_remaining() -> void:
	for c in _cpus:
		c.leave_tracks = false
	const STEP := 1.0 / 60.0
	while clock < MAX_RACE_TIME and _cpus.any(
			func(c: CpuSkier) -> bool: return c.entry.status == RaceEntry.Status.RACING):
		clock += STEP
		_step_cpus(STEP, false)
	for c in _cpus:
		if c.entry.status == RaceEntry.Status.RACING:
			c.entry.status = RaceEntry.Status.DNF
			c.entry.note = "Time limit"
	state = State.RESULTS
	RaceEntry.sort(entries)
	results_ready.emit(entries)


func _emit_standings(delta: float) -> void:
	_standings_timer -= delta
	if _standings_timer <= 0.0:
		_standings_timer = STANDINGS_INTERVAL
		RaceEntry.sort(entries)
		standings_changed.emit(entries)
