class_name Hud
extends CanvasLayer
## Laid out like a ski broadcast: who is on course, the clock, the gap to the
## leader at each intermediate time. Only speed, grip and the next gate are read
## from the player; the rest is pushed.

const AHEAD := Color("38d67a")
const BEHIND := Color("ff5a4a")

var _track: Track
var _player: PlayerSkier
var _camera: Camera3D
var _flash_left := 0.0
var _live := false               ## True while a rival is shown.
var _split_left := 0.0
var _rows := PackedStringArray()
var _section := ""

var next_gate := -1              ## Gate to point at, -1 = none.

var _split_label := Label.new()
var mini_map := MiniMap.new()
var _marks := Control.new()      ## Draws the grip bar and the gate marker.

@onready var time_label: Label = %TimeLabel
@onready var speed_label: Label = %SpeedLabel
@onready var position_label: Label = %PositionLabel
@onready var gap_label: Label = %GapLabel
@onready var standings_label: RichTextLabel = %StandingsLabel
@onready var standings_back: ColorRect = $StandingsBack
@onready var countdown_label: Label = %CountdownLabel
@onready var message_label: Label = %MessageLabel
@onready var wind_label: Label = %WindLabel
@onready var out_panel: Control = %OutPanel
@onready var out_reason: Label = %OutReason


func setup(track: Track, player: PlayerSkier, camera: Camera3D) -> void:
	_track = track
	_camera = camera
	_player = player
	out_panel.hide()
	message_label.text = ""
	countdown_label.text = ""
	wind_label.text = ""
	standings_back.hide()
	_marks.set_anchors_preset(Control.PRESET_FULL_RECT)
	_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marks.draw.connect(_draw_marks)
	add_child(_marks)
	mini_map.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	mini_map.offset_left = -182.0
	mini_map.offset_right = -32.0
	mini_map.offset_top = 88.0
	mini_map.offset_bottom = 448.0
	add_child(mini_map)
	mini_map.show_course(track.data)
	_split_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_split_label.offset_left = -400.0
	_split_label.offset_right = 400.0
	_split_label.offset_top = 96.0
	_split_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_split_label.add_theme_font_size_override(&"font_size", 54)
	_split_label.add_theme_constant_override(&"outline_size", 12)
	_split_label.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.7))
	add_child(_split_label)
	if Settings.web:
		Settings.layout_changed.connect(_fit)
		_fit()


## Browser layout: thumbs cover the bottom corners, so speed moves to the top.
func _fit() -> void:
	# Browser text is larger, so the panel behind the standings grows with it.
	standings_back.offset_right = 374.0
	standings_back.offset_bottom = 420.0
	if Settings.narrow:
		wind_label.offset_top = -190.0
		wind_label.offset_bottom = -140.0
	if Settings.touch:
		speed_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		speed_label.offset_left = -340.0
		speed_label.offset_right = -32.0
		speed_label.offset_top = 72.0
		speed_label.offset_bottom = 142.0
		mini_map.offset_top = 156.0
		mini_map.offset_bottom = 456.0 if Settings.narrow else 338.0  # Above the jump button.
		if not Settings.narrow:  # Below the pause button on a phone held sideways.
			message_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
			message_label.offset_top = 104.0
			message_label.offset_bottom = 154.0
			_split_label.offset_top = 150.0


## The dark panel is as tall as the text in it.
func _fit_panel() -> void:
	standings_back.size.y = standings_label.text.split("\n").size() * standings_label.get_theme_default_font().get_height(standings_label.get_theme_font_size(&"normal_font_size")) + 24.0


func _process(delta: float) -> void:
	if _player == null:
		return
	_marks.queue_redraw()
	if not _live:
		speed_label.text = "%d km/h" % roundi(_player.speed * 3.6)
		_announce_section(_track.progress_of(_player.global_position))
	if _split_left > 0.0:
		_split_left -= delta
		_split_label.modulate.a = clampf(_split_left * 3.0, 0.0, 1.0)
	if _flash_left > 0.0:
		_flash_left -= delta
		if _flash_left <= 0.0:
			message_label.text = ""


func set_clock(t: float) -> void:
	time_label.text = RaceEntry.format_time(t)


## Arrows point the way the wind is pushing you.
func set_wind(wind: float) -> void:
	var arrows := clampi(ceili(absf(wind) / 0.7), 0, 3)
	wind_label.text = "Wind " + (">" if wind > 0.0 else "<").repeat(arrows) if arrows > 0 else ""


func show_countdown(n: int) -> void:
	countdown_label.text = "GO!" if n == 0 else str(n)
	countdown_label.pivot_offset = countdown_label.size * 0.5
	countdown_label.modulate.a = 1.0
	countdown_label.scale = Vector2.ONE * 1.6
	var tween := create_tween().set_parallel()
	tween.tween_property(countdown_label, ^"scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if n == 0:
		flash("Tuck on the straights, open up to turn" if Settings.touch else "W to tuck, let go to turn harder", 3.5)
		tween.tween_property(countdown_label, ^"modulate:a", 0.0, 0.5).set_delay(0.5)


## A new skier on course: the player, or a rival on television.
func show_racer(entry: RaceEntry, leader: RaceEntry, live: bool) -> void:
	_live = live
	_split_left = 0.0
	_split_label.modulate.a = 0.0
	_rows.clear()
	position_label.text = "%d  %s" % [entry.bib, entry.code]
	gap_label.text = entry.racer_name
	speed_label.visible = not live
	standings_back.hide()
	standings_label.text = ""
	message_label.text = ""
	if live:
		flash("Tap to skip" if Settings.touch else "Enter to skip", 3.0)
	elif leader:
		gap_label.text = "To beat: %s  %s" % [leader.racer_name, RaceEntry.format_time(leader.time)]


func start_run(_leader: RaceEntry) -> void:
	_rows.clear()


## The gap to the leader, large for a moment and then kept in the list.
func show_split(index: int, time: float, gap: float, rank: int) -> void:
	var color := AHEAD if is_nan(gap) or gap <= 0.0 else BEHIND
	var text := RaceEntry.format_time(time) if is_nan(gap) else RaceEntry.format_gap(gap)
	_split_label.text = "%s   %s" % [text, _ordinal(rank)]
	_split_label.modulate = color
	_split_left = 3.2
	_rows.append("Time %d   [color=#%s]%s[/color]   %s" % [index + 1, color.to_html(false), text, _ordinal(rank)])
	standings_label.text = "\n".join(_rows)
	standings_back.show()
	_fit_panel()


## Ranking of everyone who has finished.
func show_standings(done: Array[RaceEntry]) -> void:
	if done.is_empty():
		return
	var lines := PackedStringArray()
	var best := done[0].time
	for i in mini(done.size(), 8):
		var e := done[i]
		if e.status != RaceEntry.Status.FINISHED:
			break
		var gap := RaceEntry.format_time(e.time) if i == 0 else RaceEntry.format_gap(e.time - best)
		var row := "%d  %s  %s  %s" % [i + 1, e.code, e.racer_name.get_slice(" ", e.racer_name.get_slice_count(" ") - 1), gap]
		lines.append("[b][color=#ffb43a]%s[/color][/b]" % row if e.is_player else row)
	standings_back.show()
	standings_label.text = "\n".join(lines)
	_fit_panel()


func _ordinal(rank: int) -> String:
	if rank < 1:
		return ""
	return "%d%s" % [rank, {1: "st", 2: "nd", 3: "rd"}.get(rank, "th")]


func _announce_section(s: float) -> void:
	var section := _track.section_name_at(s)
	if section != _section:
		_section = section
		if section != "" and _flash_left <= 0.3 and next_gate >= 0:
			flash(section, 1.6)


## Grip bar: how much of the edge is used. Past the line the skis skid.
## Gate marker: a small arrow over the opening of the next gate.
func _draw_marks() -> void:
	if _live or next_gate < 0 or not is_instance_valid(_player):
		return
	var view := _marks.size
	var bar := Rect2(view.x * 0.5 - 110.0, view.y - (232.0 if Settings.touch else 74.0), 220.0, 9.0)
	var used := clampf(_player.strain, 0.0, 1.35) / 1.35
	var color := AHEAD.lerp(Color("ffc23a"), smoothstep(0.55, 0.74, used))
	if _player.strain > 1.0:
		color = BEHIND
	_marks.draw_rect(bar.grow(3.0), Color(0, 0, 0, 0.4))
	_marks.draw_rect(Rect2(bar.position, Vector2(bar.size.x * used, bar.size.y)), color)
	_marks.draw_string(Look.LABEL_FONT, bar.position + Vector2(0, -8), "GRIP", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 1, 1, 0.8))
	var limit := bar.position.x + bar.size.x / 1.35
	_marks.draw_line(Vector2(limit, bar.position.y - 5.0), Vector2(limit, bar.end.y + 5.0), Color.WHITE, 2.0)
	if Game.difficulty == Game.Difficulty.HARD or next_gate >= _track.course.gates.size():
		return
	var gate := _track.course.gates[next_gate]
	var at: Vector3 = _track.point_at(gate.s, (gate.left + gate.right) * 0.5) + Vector3.UP * 3.2
	if _camera.is_position_behind(at):
		return
	var p := _camera.unproject_position(at)
	if not Rect2(Vector2.ZERO, view).grow(60.0).has_point(p):
		return
	var size := clampf(620.0 / _camera.global_position.distance_to(at), 9.0, 26.0)
	_marks.draw_colored_polygon(PackedVector2Array([
		p + Vector2(-size, -size), p + Vector2(size, -size), p + Vector2(0, size * 0.4)]), Color(1.0, 0.42, 0.1, 0.9))


func flash(text: String, seconds := 1.4) -> void:
	message_label.text = text
	_flash_left = seconds


func show_off_course(seconds_left: float) -> void:
	if seconds_left < 0.0:
		flash("Back on course")
	else:
		flash("OFF COURSE: return in %.1f s" % seconds_left, 0.5)


func show_out(reason: String) -> void:
	out_reason.text = reason
	out_panel.show()


func show_finish(entry: RaceEntry, gap: float, rank: int, record: bool) -> void:
	_split_label.modulate = AHEAD if is_nan(gap) or gap <= 0.0 else BEHIND
	_split_label.text = "%s   %s   %s" % [RaceEntry.format_time(entry.time), "" if is_nan(gap) else RaceEntry.format_gap(gap), _ordinal(rank)]
	_split_left = 8.0
	if entry.penalty > 0.0:
		flash("Including %.0f s for missed gates" % entry.penalty, 6.0)
	elif record:
		flash("New course record", 6.0)
