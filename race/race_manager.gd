class_name RaceManager
extends Node
## Runs one downhill: rivals go one at a time in bib order, then the player,
## then everyone who starts later. Owns the clock and the results. Knows
## nothing about UI: it only emits signals, which race.gd connects.

signal on_air(run: CpuRun)                 ## A rival is being shown.
signal countdown_tick(seconds_left: int)   ## 3, 2, 1, then 0 for GO.
signal race_started
## gap: seconds behind the leader here, negative = ahead, NAN = nobody yet.
signal split_passed(entry: RaceEntry, index: int, gap: float, rank: int)
signal finished(entry: RaceEntry, gap: float, rank: int)
signal player_out(entry: RaceEntry)
signal gate_missed(index: int, penalty: float)
signal gate_touched(index: int)
signal off_course_warning(seconds_left: float)  ## Negative = back on course.
signal results_ready(entries: Array[RaceEntry])

enum State { SETUP, BEFORE, COUNTDOWN, RUN, RUN_DONE, AFTER, RESULTS }

const OFF_COURSE_MARGIN := 22.0   ## Metres beyond the piste edge.
const OFF_COURSE_LIMIT := 4.0     ## Seconds before the run is over.
const STUCK_SPEED := 1.0
const STUCK_LIMIT := 5.0          ## Seconds stopped before the run is over.
const PAUSE_AFTER_RUN := 4.0
const PAUSE_AFTER_FALL := 2.6
const SHOW_BEFORE := 16.0         ## Seconds of the previous skier's run to show.
const SHOW_AFTER := 9.0           ## Seconds of each later skier's run to show.
const LINGER := 2.6               ## Seconds to leave a finished rival on screen.
const MAX_RUN_TIME := 240.0
const TOUCH := 0.45               ## Metres from a pole that count as hitting it.

var state := State.SETUP
var clock := 0.0
var entries: Array[RaceEntry] = []
var player_entry: RaceEntry
var next_gate := 0
var shown: CpuSkier               ## The rival on screen, or null.

var _track: Track
var _player: PlayerSkier
var _runs: Array[CpuRun] = []     ## In bib order.
var _gate_penalty := 0.0          ## Seconds per missed gate. 0 = you are out.
var _countdown := 0.0
var _last_tick := 99
var _off_course := 0.0
var _stuck := 0.0
var _timer := 0.0
var _before := Vector3.ZERO
var _queue: Array[CpuRun] = []
var _shown_splits := 0
var _shown_done := false
var _make_skier: Callable
var _earlier: Array[RaceEntry] = []  ## Best runs from before: earlier rounds, or the record.
var _watch_after := true


func _ready() -> void:
	# Run after the player has moved in the same physics tick.
	process_physics_priority = 10


## make_skier: func(run: CpuRun) -> CpuSkier, so this node needs no scenes.
## earlier: results that already count, which the player has to beat.
func begin(track: Track, player: PlayerSkier, entry: RaceEntry, runs: Array[CpuRun], earlier: Array[RaceEntry], gate_penalty: float, make_skier: Callable, watch_before: bool, watch_after: bool) -> void:
	_earlier = earlier
	_watch_after = watch_after
	_track = track
	_player = player
	_runs = runs
	_gate_penalty = gate_penalty
	_make_skier = make_skier
	player_entry = entry
	entries = [entry]
	for run in runs:
		entries.append(run.entry)
	_player.crashed.connect(_on_player_crashed)
	var last_before: CpuRun
	for run in runs:
		if run.entry.bib < entry.bib:
			last_before = run
	if watch_before and last_before:
		state = State.BEFORE
		_queue = [last_before]
		_show_next(SHOW_BEFORE)
	else:
		_start_countdown()


## Stop watching and go on.
func skip() -> void:
	match state:
		State.BEFORE:
			_clear_shown()
			_start_countdown()
		State.RUN_DONE, State.AFTER:
			_clear_shown()
			_show_results()


## Everyone whose run is over, best first, each with their best run so far. The
## rival on screen is not in it yet.
func standings() -> Array[RaceEntry]:
	var found := {}
	for e in _earlier:
		found[e.bib] = e
	for e in entries:
		if not _is_done(e):
			continue
		var old: RaceEntry = found.get(e.bib)
		if old == null or (e.status == RaceEntry.Status.FINISHED and (old.status != e.status or e.time < old.time)):
			found[e.bib] = e
	var done: Array[RaceEntry] = []
	done.assign(found.values())
	RaceEntry.sort(done)
	return done


## The fastest finished skier, or null.
func leader() -> RaceEntry:
	var done := standings()
	return done[0] if not done.is_empty() and done[0].status == RaceEntry.Status.FINISHED else null


## The player gives up this run from the pause menu.
func give_up() -> void:
	if state == State.RUN:
		_player.force_out("Gave up")


func _is_done(e: RaceEntry) -> bool:
	if e == player_entry:
		return e.status == RaceEntry.Status.FINISHED or e.status == RaceEntry.Status.DNF
	if state == State.RESULTS:
		return true
	if shown and e == shown.run.entry:
		return _shown_done
	for run in _queue:
		if run.entry == e:
			return false
	# Later starters stay out of the ranking until the player is down.
	return e.bib < player_entry.bib or state == State.AFTER


func _physics_process(delta: float) -> void:
	match state:
		State.BEFORE, State.AFTER:
			_step_shown(delta)
		State.COUNTDOWN:
			_tick_countdown(delta)
		State.RUN:
			clock += delta
			_step_player(delta)
		State.RUN_DONE:
			_timer -= delta
			if _timer <= 0.0 and (not _watch_after or player_entry.status == RaceEntry.Status.DNF):
				_show_results()  # Out, or nobody left to wait for.
			elif _timer <= 0.0:
				_queue = []
				for run in _runs:
					if run.entry.bib > player_entry.bib:
						_queue.append(run)
				state = State.AFTER
				_show_next(SHOW_AFTER)


# --- Watching a rival ------------------------------------------------------

func _show_next(seconds: float) -> void:
	_clear_shown()
	if _queue.is_empty():
		if state == State.BEFORE:
			_start_countdown()
		else:
			_show_results()
		return
	var run: CpuRun = _queue.pop_front()
	shown = _make_skier.call(run)
	clock = run.clock_before_end(seconds)
	shown.jump_to(clock)
	_shown_splits = 0
	while _shown_splits < run.entry.splits.size() and run.entry.splits[_shown_splits] < clock:
		_shown_splits += 1
	_shown_done = false
	_timer = LINGER
	on_air.emit(run)


func _step_shown(delta: float) -> void:
	if shown == null:
		return
	var entry := shown.run.entry
	shown.advance(delta)
	if _shown_done:
		_timer -= delta
		if _timer <= 0.0:
			_show_next(SHOW_AFTER)
		return
	clock += delta
	if _shown_splits < entry.splits.size() and clock >= entry.splits[_shown_splits]:
		_emit_split(entry, _shown_splits)
		_shown_splits += 1
	if entry.status == RaceEntry.Status.FINISHED and clock >= entry.time:
		clock = entry.time
		_finish(entry)
		_shown_done = true
	elif entry.status == RaceEntry.Status.DNF and clock >= shown.run.length():
		_shown_done = true
		finished.emit(entry, NAN, 0)


## For tests: carry on from progress s as if everything before it went well.
func resume_at(s: float) -> void:
	_before = _player.global_position
	while next_gate < _track.course.gates.size() and _track.course.gates[next_gate].s <= s:
		next_gate += 1
	while player_entry.splits.size() < _track.course.splits.size() and _track.course.splits[player_entry.splits.size()] <= s:
		player_entry.splits.append(clock)


func _clear_shown() -> void:
	if shown:
		shown.queue_free()
		shown = null
	_shown_done = false


# --- The player's run --------------------------------------------------------

func _start_countdown() -> void:
	clock = 0.0
	_countdown = 3.999
	_last_tick = 99
	state = State.COUNTDOWN
	on_air.emit(null)


func _tick_countdown(delta: float) -> void:
	_countdown -= delta
	var whole := int(floor(_countdown))
	if whole > 0 and whole < _last_tick:
		_last_tick = whole
		countdown_tick.emit(whole)
	if _countdown < 1.0:
		# "GO" is shown on the tick the clock starts, never after it.
		countdown_tick.emit(0)
		state = State.RUN
		player_entry.status = RaceEntry.Status.RACING
		_before = _player.global_position
		_player.start_racing()
		race_started.emit()


func _step_player(delta: float) -> void:
	var s := _track.progress_of(_player.global_position)
	var last := _track.progress_of(_before)
	_check_gates(last, s)
	_before = _player.global_position
	if state != State.RUN:
		return
	var course := _track.course
	var i := player_entry.splits.size()
	if i < course.splits.size() and s >= course.splits[i]:
		player_entry.splits.append(clock - _overshoot(s, course.splits[i]) + player_entry.penalty)
		_emit_split(player_entry, i)
	if s >= _track.finish_progress:
		player_entry.time = clock - _overshoot(s, _track.finish_progress) + player_entry.penalty
		player_entry.status = RaceEntry.Status.FINISHED
		_player.coast()
		_end_run()
		_finish(player_entry)
		return
	_check_off_course(delta, s)
	_stuck = _stuck + delta if _player.speed < STUCK_SPEED and clock > 5.0 else 0.0
	if _stuck >= STUCK_LIMIT:
		_player.force_out("Stopped on the course")
	elif clock >= MAX_RUN_TIME:
		_player.force_out("Time limit")


## Seconds of this tick spent beyond a line, so times do not snap to ticks.
func _overshoot(s: float, mark: float) -> float:
	return (s - mark) / maxf(_player.speed, 1.0)


## Both skis must pass between the two poles of every gate.
func _check_gates(last: float, s: float) -> void:
	var gates := _track.course.gates
	while next_gate < gates.size() and s >= gates[next_gate].s:
		var gate := gates[next_gate]
		var t := clampf(inverse_lerp(last, s, gate.s), 0.0, 1.0) if s > last else 1.0
		var lane := _track.lane_of(_before.lerp(_player.global_position, t), gate.s)
		var index := next_gate
		next_gate += 1
		if lane < gate.left - 0.1 or lane > gate.right + 0.1:
			gate_missed.emit(index, _gate_penalty)
			if _gate_penalty <= 0.0:
				_player.force_out("Missed gate %d" % (index + 1))
				return
			player_entry.penalty += _gate_penalty
		elif minf(absf(lane - gate.left), absf(lane - gate.right)) < TOUCH:
			_player.clip_gate()
			gate_touched.emit(index)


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


func _on_player_crashed(reason: String) -> void:
	if state != State.RUN:
		return
	player_entry.status = RaceEntry.Status.DNF
	player_entry.note = reason
	_end_run()
	_timer = PAUSE_AFTER_FALL
	player_out.emit(player_entry)


func _end_run() -> void:
	state = State.RUN_DONE
	_timer = PAUSE_AFTER_RUN


# --- Comparing times ---------------------------------------------------------

func _emit_split(entry: RaceEntry, index: int) -> void:
	var mine := entry.splits[index]
	var best := INF
	var rank := 1
	for e in standings():
		if e.bib != entry.bib and e.splits.size() > index and e.splits[index] < mine:
			rank += 1
	# The gap is to whoever leads the race, not to the best split.
	var first := leader()
	if first and first != entry and first.splits.size() > index:
		best = first.splits[index]
	split_passed.emit(entry, index, mine - best if best < INF else NAN, rank)


func _finish(entry: RaceEntry) -> void:
	var best := INF
	var rank := 1
	for e in standings():
		if e != entry and e.status == RaceEntry.Status.FINISHED:
			best = minf(best, e.time)
			if e.time < entry.time and e.bib != entry.bib:
				rank += 1
	finished.emit(entry, entry.time - best if best < INF else NAN, rank)


func _show_results() -> void:
	state = State.RESULTS
	RaceEntry.sort(entries)
	results_ready.emit(entries)
