class_name ResultsPanel
extends CanvasLayer
## The boards after a run: this run, everybody's best, or the points so far.
## What comes next depends on the mode, and this panel starts it.

var _track: TrackData
var _entries: Array[RaceEntry] = []
var _old: RaceEntry                ## The course record before this run.
var _record: RaceEntry             ## The entry that broke it, or null.
var _page: Callable
var _root := Control.new()


func _ready() -> void:
	hide()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	Settings.layout_changed.connect(func() -> void:
		if visible:
			_open(_page))


## old: the record before this run. record: the entry that beat it, or null.
func show_results(track: TrackData, entries: Array[RaceEntry], old: RaceEntry, record: RaceEntry) -> void:
	_track = track
	_entries = entries
	_old = old
	_record = record
	show()
	match Game.session.mode:
		Session.Mode.SINGLE: _open(_single)
		Session.Mode.TRIAL: _open(_trial)
		Session.Mode.COMPETITION: _open(_race)


# --- Single race: three runs, best time ----------------------------------------------

func _single() -> void:
	var session := Game.session
	var list := session.ranking()
	var last := session.is_last_round()
	var place := session.player_place()
	var heading := session.round_title()
	if last:
		heading = "You win" if place == 1 else ("Final result" if place == 0 else "You finish %s" % Look.ordinal(place))
	var rows := _frame(heading, "%s, best of %d runs" % [_track.display_name, session.round_index + 1] if session.round_index > 0 else _track.display_name)
	var narrow := Settings.narrow
	var columns := [[34, 2], [54, 0], [0, 0]]
	var headings := ["", "", "Racer"]
	if not narrow:
		for i in session.round_index + 1:
			columns.append([110, 2])
			headings.append("Run %d" % (i + 1))
	columns.append_array([[120, 2], [90, 2]])
	headings.append_array(["Best", "Behind"])
	var table := _table(rows, columns, headings)
	var first := list[0].time
	for i in list.size():
		var e := list[i]
		var done := e.status == RaceEntry.Status.FINISHED
		var cells := [str(i + 1) if done else "", e.code, e.racer_name]
		if not narrow:
			for t: float in session.history[e.bib]:
				cells.append([RaceEntry.format_time(t) if t > 0.0 else "out", Look.SNOW if done and t == e.time else Look.QUIET])
		cells.append(RaceEntry.format_time(e.time) if done else "no time")
		cells.append(RaceEntry.format_gap(e.time - first) if done and i > 0 else "")
		table.add_row(cells, e.is_player)
	if last:
		_buttons(rows, "Race again", Game.play_single)
	else:
		_buttons(rows, "Next run", Game.next_round)


# --- Time trial: you against the record ------------------------------------------------

func _trial() -> void:
	var me := _entries[0]
	for e in _entries:
		if e.is_player:
			me = e
	var done := me.status == RaceEntry.Status.FINISHED
	var heading := "Record: %s" % RaceEntry.format_time(me.time) if _record else (RaceEntry.format_time(me.time) if done else "No time")
	var rows := _frame(heading, "%s, %s" % [_track.display_name, Game.session.round_title().to_lower()])
	var gap := me.time - _old.time
	if done:
		var line := "%s to the %srecord of %s by %s" % [RaceEntry.format_gap(gap), "old " if _record else "",
			RaceEntry.format_time(_old.time), "you" if _old.is_player else _old.racer_name]
		rows.add_child(Look.body(line, 28, Look.AHEAD if gap < 0.0 else Look.SNOW))
	var table := _table(rows, [[0, 0], [150, 2], [150, 2], [120, 2]], ["", "You", "Old record" if _record else "Record", "Gap"])
	table.row_height = 54.0
	var names := []
	for i in Course.SPLITS.size():
		names.append("Split %d" % (i + 1))
	for i in names.size() + 1:
		var finish := i == names.size()
		var mine := me.time if finish and done else (me.splits[i] if not finish and i < me.splits.size() else 0.0)
		var theirs := _old.time if finish else (_old.splits[i] if i < _old.splits.size() else 0.0)
		var diff := mine - theirs
		table.add_row(["Finish" if finish else names[i], RaceEntry.format_time(mine) if mine > 0.0 else "",
			RaceEntry.format_time(theirs) if theirs > 0.0 else "",
			[RaceEntry.format_gap(diff), Look.AHEAD if diff < 0.0 else Look.BEHIND] if mine > 0.0 and theirs > 0.0 else ""])
	var best := Game.best_time(_track.id)
	if best > 0.0:
		rows.add_child(Look.label("Your best here: %s" % RaceEntry.format_time(best), 26, Look.QUIET))
	_buttons(rows, "Try again", Game.next_round)


# --- Competition: the race, then the points ----------------------------------------------

func _race() -> void:
	var session := Game.session
	var place := 0
	for i in _entries.size():
		if _entries[i].is_player and _entries[i].status == RaceEntry.Status.FINISHED:
			place = i + 1
	var rows := _frame("Out" if place == 0 else ("Race win" if place == 1 else "%s place" % Look.ordinal(place)),
		"%s, %s" % [_track.display_name, session.round_title().to_lower()])
	var narrow := Settings.narrow
	var table := _table(rows, [[34, 2], [54, 0], [0, 0], [120, 2], [90, 2], [90, 2]], ["", "", "Racer", "Time", "Behind", "Points"])
	var first := _entries[0].time
	for i in _entries.size():
		var e := _entries[i]
		var done := e.status == RaceEntry.Status.FINISHED
		table.add_row([str(i + 1) if done else "", e.code, e.racer_name, RaceEntry.format_time(e.time) if done else "out",
			RaceEntry.format_gap(e.time - first) if done and i > 0 else "", "+%d" % session.gained[e.bib]], e.is_player)
	_buttons(rows, "Standings", _open.bind(_standings), not narrow and not session.is_last_round())


func _standings() -> void:
	var session := Game.session
	var last := session.is_last_round()
	var rows := _frame("Final standings" if last else "Standings", "After %d of %d races" % [session.round_index + 1, session.rounds()])
	points_table(rows, _row_height())
	if last:
		_buttons(rows, "Prize giving", Game.start_ceremony, false)
	else:
		_buttons(rows, "Next: %s" % Game.track(session.round_index + 1).display_name, Game.next_round)


## Also shown at the ceremony.
static func points_table(into: Control, height: float) -> void:
	var table := ResultTable.new([[34, 2], [44, 0], [54, 0], [0, 0], [60, 2], [70, 2], [80, 2]], ["", "", "", "Racer", "Wins", "Last", "Points"])
	table.row_height = height
	into.add_child(table)
	var list := Game.session.standings()
	for i in list.size():
		var r := list[i]
		var moved := ["", Look.QUIET]
		if r.moved > 0:
			moved = ["\u25b2%d" % r.moved, Look.AHEAD]
		elif r.moved < 0:
			moved = ["\u25bc%d" % -int(r.moved), Look.BEHIND]
		if r.is_player:
			moved[1] = Look.SNOW  # Green and red do not show on orange.
		table.add_row([str(i + 1), moved, r.code, r.name, str(r.wins) if r.wins > 0 else "", "+%d" % r.gained, str(r.points)], r.is_player)


# --- Shared parts -------------------------------------------------------------------------

func _open(page: Callable) -> void:
	_page = page
	for child in _root.get_children():
		_root.remove_child(child)
		child.queue_free()
	page.call()


## Background, title and the lines everyone wants to see first. Returns the column to fill.
func _frame(heading: String, line: String) -> VBoxContainer:
	var back := ColorRect.new()
	back.color = Color(Look.NIGHT, 0.72)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(back)
	if _track.photo:
		var photo := Look.photo(_track.photo)
		photo.modulate = Color(0.74, 0.80, 0.88)
		_root.add_child(photo)
	_root.add_child(Look.shade(0.95))
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 26 if _tight() else 48)
	_root.add_child(margin)
	var rows := Look.rows(8)
	rows.alignment = BoxContainer.ALIGNMENT_CENTER
	rows.size_flags_horizontal = Control.SIZE_FILL if Settings.narrow else Control.SIZE_SHRINK_BEGIN
	rows.custom_minimum_size.x = 0.0 if Settings.narrow else 960.0
	margin.add_child(rows)
	var top := Look.rows(-8)
	rows.add_child(top)
	top.add_child(Look.label(line, 26, Look.GATE.lightened(0.25)))
	top.add_child(Look.title(heading, 56 if _tight() else 84))
	for e in _entries:
		if e.is_player and e.status != RaceEntry.Status.FINISHED and e.note != "":
			top.add_child(Look.body(e.note, 24, Look.SNOW))
	if _record and Game.session.mode != Session.Mode.TRIAL:
		var who := "you" if _record.is_player else _record.racer_name
		top.add_child(Look.label("New course record: %s by %s" % [RaceEntry.format_time(_record.time), who], 26, Look.DYE.lightened(0.3)))
	return rows


func _table(rows: Control, columns: Array, headings: Array) -> ResultTable:
	var table := ResultTable.new(columns, headings)
	table.row_height = _row_height()
	rows.add_child(table)
	return table


## Twelve racers must fit under the title in any window.
func _row_height() -> float:
	return clampf((_root.get_viewport_rect().size.y - 330.0) / 12.0 - 3.0, 30.0, 44.0)


func _tight() -> bool:
	return _root.get_viewport_rect().size.y < 800.0 or Settings.narrow


func _buttons(rows: Control, main_text: String, main: Callable, with_menu := true) -> void:
	rows.add_child(Look.gap(6.0))
	var line := Look.columns(10)
	rows.add_child(line)
	var go := Look.button(main_text, main, true, 30)
	line.add_child(go)
	if with_menu:
		var in_competition := Game.session.mode == Session.Mode.COMPETITION
		line.add_child(Look.button("Save and leave" if in_competition else "Main menu", Game.go_to_menu, false, 26))
	Look.focus(go)
