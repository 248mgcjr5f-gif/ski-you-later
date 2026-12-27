class_name Hud
extends CanvasLayer
## Race HUD. Reads nothing by itself except player speed; the rest is pushed.

var _track: Track
var _player: PlayerSkier
var _flash_left := 0.0

@onready var time_label: Label = %TimeLabel
@onready var speed_label: Label = %SpeedLabel
@onready var position_label: Label = %PositionLabel
@onready var gap_label: Label = %GapLabel
@onready var standings_label: RichTextLabel = %StandingsLabel
@onready var standings_back: ColorRect = $StandingsBack
@onready var progress_bar: ProgressBar = %ProgressBar
@onready var countdown_label: Label = %CountdownLabel
@onready var message_label: Label = %MessageLabel
@onready var wind_label: Label = %WindLabel
@onready var out_panel: Control = %OutPanel
@onready var out_reason: Label = %OutReason


func setup(track: Track, player: PlayerSkier) -> void:
	_track = track
	_player = player
	out_panel.hide()
	message_label.text = ""
	countdown_label.text = ""
	wind_label.text = ""
	standings_back.hide()
	if Settings.web:
		Settings.layout_changed.connect(_fit)
		_fit()


## Browser layout: thumbs cover the bottom corners, so speed moves to the top.
func _fit() -> void:
	progress_bar.offset_left = 40.0 if Settings.narrow else 360.0
	progress_bar.offset_right = -progress_bar.offset_left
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


func _process(delta: float) -> void:
	if _player == null:
		return
	speed_label.text = "%d km/h" % roundi(_player.speed * 3.6)
	var s := _track.progress_of(_player.global_position)
	progress_bar.value = inverse_lerp(_track.start_progress, _track.finish_progress, s) * 100.0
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
		flash("Hold Tuck for speed" if Settings.touch else "Hold W or Up for speed", 3.0)
		tween.tween_property(countdown_label, ^"modulate:a", 0.0, 0.5).set_delay(0.5)


func show_standings(entries: Array[RaceEntry]) -> void:
	var lines := PackedStringArray()
	for i in entries.size():
		var e := entries[i]
		var row := "%d  %s  %s" % [i + 1, e.code, e.racer_name]
		if e.status == RaceEntry.Status.DNF:
			row = "-  %s  %s  DNF" % [e.code, e.racer_name]
		lines.append("[b][color=#ffb43a]%s[/color][/b]" % row if e.is_player else row)
		if e.is_player:
			position_label.text = "%d / %d" % [i + 1, entries.size()]
			gap_label.text = _gap_text(entries, i)
	standings_back.show()
	standings_label.text = "\n".join(lines)


## Gap in seconds to the skier in front, or to the one behind when leading.
func _gap_text(entries: Array[RaceEntry], i: int) -> String:
	var me := entries[i]
	if me.status != RaceEntry.Status.RACING:
		return ""
	var pace := maxf(me.speed, 5.0)
	if i > 0 and entries[i - 1].status == RaceEntry.Status.RACING:
		return "+%.1f s to %s" % [(entries[i - 1].progress - me.progress) / pace, entries[i - 1].racer_name]
	if i == 0 and entries.size() > 1:
		return "%.1f s ahead" % ((me.progress - entries[1].progress) / pace)
	return ""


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


func show_finish(entry: RaceEntry, record: bool) -> void:
	flash("FINISH  %s%s" % [RaceEntry.format_time(entry.time), "  NEW RECORD" if record else ""], 10.0)
