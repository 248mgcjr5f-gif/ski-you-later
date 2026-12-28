class_name Session
extends RefCounted
## What is being played from the menu until the final result: which mode, which
## run of how many, and how everyone stands. Races only report their result.

## SINGLE       one course, three runs, the best of the three counts.
## TRIAL        one course, alone, against the record. As many runs as you like.
## COMPETITION  every course once, points for each, a cup for the first three.
enum Mode { SINGLE, TRIAL, COMPETITION }

const RUNS := 3
const PLAYER_BIB := 8
## The first twelve places of the points table used in ski racing.
const POINTS: Array[int] = [100, 80, 60, 50, 45, 40, 36, 32, 29, 26, 24, 22]

var mode := Mode.SINGLE
var round_index := 0             ## Run (SINGLE), try (TRIAL) or race (COMPETITION), from 0.
var field_seed := 0              ## Fixes who starts and how every rival skis.
var best := {}                   ## bib -> RaceEntry with that skier's best run. SINGLE only.
var history := {}                ## bib -> Array[float] of run times, 0 = no time. SINGLE only.
var points := {}                 ## bib -> points. COMPETITION only, like the rest below.
var wins := {}                   ## bib -> races won.
var gained := {}                 ## bib -> points from the last race.
var old_ranks := {}              ## bib -> rank before the last race.
var racers := {}                 ## bib -> {name, code, country, is_player}.


static func create(p_mode: Mode) -> Session:
	var s := Session.new()
	s.mode = p_mode
	s.field_seed = randi() % 1000000
	return s


func rounds() -> int:
	match mode:
		Mode.SINGLE: return RUNS
		Mode.COMPETITION: return Game.TRACK_PATHS.size()
		_: return 0


func is_last_round() -> bool:
	return rounds() > 0 and round_index >= rounds() - 1


func title() -> String:
	return ["Single race", "Time trial", "Competition"][mode]


## "Run 2 of 3", "Race 4 of 7", "Try 5".
func round_title() -> String:
	match mode:
		Mode.SINGLE: return "Run %d of %d" % [round_index + 1, RUNS]
		Mode.COMPETITION: return "Race %d of %d" % [round_index + 1, rounds()]
		_: return "Try %d" % (round_index + 1)


## Rivals ski a different run every round, but the same one if you come back.
func run_seed() -> int:
	return field_seed * 31 + round_index * 7919


func has_rivals() -> bool:
	return mode != Mode.TRIAL


## Showing other skiers takes time, so only do it where it adds something.
func watch_before() -> bool:
	return has_rivals() and (mode == Mode.COMPETITION or round_index == 0)


func watch_after() -> bool:
	return has_rivals() and (mode == Mode.COMPETITION or is_last_round())


# --- Taking in a result ------------------------------------------------------

func take_result(entries: Array[RaceEntry]) -> void:
	match mode:
		Mode.SINGLE: _take_run(entries)
		Mode.COMPETITION: _take_race(entries)


func _take_run(entries: Array[RaceEntry]) -> void:
	for e in entries:
		var done := e.status == RaceEntry.Status.FINISHED
		if not history.has(e.bib):
			history[e.bib] = []
		history[e.bib].append(e.time if done else 0.0)
		var old: RaceEntry = best.get(e.bib)
		if old == null or old.status != RaceEntry.Status.FINISHED or (done and e.time < old.time):
			best[e.bib] = e


func _take_race(entries: Array[RaceEntry]) -> void:
	old_ranks = {}
	if not points.is_empty():
		var table := standings()
		for i in table.size():
			old_ranks[table[i].bib] = i + 1
	gained = {}
	for i in entries.size():
		var e := entries[i]
		var got := POINTS[i] if e.status == RaceEntry.Status.FINISHED and i < POINTS.size() else 0
		racers[e.bib] = {"name": e.racer_name, "code": e.code, "country": e.country, "is_player": e.is_player}
		gained[e.bib] = got
		points[e.bib] = int(points.get(e.bib, 0)) + got
		wins[e.bib] = int(wins.get(e.bib, 0)) + (1 if i == 0 and got > 0 else 0)


## SINGLE: everybody's best run so far, fastest first.
func ranking() -> Array[RaceEntry]:
	var list: Array[RaceEntry] = []
	list.assign(best.values())
	RaceEntry.sort(list)
	return list


## COMPETITION: {bib, name, points, wins, gained, moved, code, country, is_player}, best
## first. Equal points: most wins goes first.
func standings() -> Array[Dictionary]:
	var table: Array[Dictionary] = []
	for bib: int in points:
		var row := {"bib": bib, "points": points[bib], "wins": wins[bib], "gained": gained.get(bib, 0), "moved": 0}
		row.merge(racers[bib])
		table.append(row)
	table.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.points != b.points:
			return a.points > b.points
		if a.wins != b.wins:
			return a.wins > b.wins
		return a.bib < b.bib)
	for i in table.size():
		if old_ranks.has(table[i].bib):
			table[i].moved = int(old_ranks[table[i].bib]) - (i + 1)
	return table


## The player's place in the final table, from 1. 0 = not raced yet.
func player_place() -> int:
	if mode == Mode.COMPETITION:
		var table := standings()
		for i in table.size():
			if table[i].is_player:
				return i + 1
	else:
		var list := ranking()
		for i in list.size():
			if list[i].is_player and list[i].status == RaceEntry.Status.FINISHED:
				return i + 1
	return 0


# --- Saving a competition halfway --------------------------------------------

func to_save() -> Dictionary:
	return {"round": round_index, "seed": field_seed, "points": points, "wins": wins, "racers": racers,
		"difficulty": Game.difficulty, "player": Game.player_name}


static func from_save(d: Dictionary) -> Session:
	var s := Session.new()
	s.mode = Mode.COMPETITION
	s.round_index = d.round
	s.field_seed = d.seed
	s.points = d.points
	s.wins = d.wins
	s.racers = d.racers
	return s
