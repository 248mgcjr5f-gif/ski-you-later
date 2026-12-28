class_name ResultsPanel
extends CanvasLayer
## Final leaderboard: rank, country, racer, time, gap.

signal retry_pressed
signal menu_pressed

@onready var title: Label = %Title
@onready var grid: GridContainer = %Grid
@onready var retry_button: Button = %RetryButton
@onready var menu_button: Button = %MenuButton


func _ready() -> void:
	hide()
	retry_button.pressed.connect(retry_pressed.emit)
	menu_button.pressed.connect(menu_pressed.emit)


func show_results(track: TrackData, entries: Array[RaceEntry]) -> void:
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.text = "%s  ·  %s" % [track.display_name, track.location]
	for child in grid.get_children():
		child.queue_free()
	grid.columns = 5
	grid.add_theme_constant_override(&"h_separation", 16 if Settings.narrow else 44)
	for heading: String in ["#", "Country", "Racer", "Time", "Behind"]:
		_cell(heading, Color(1, 1, 1, 0.55))
	var best := entries[0].time
	for i in entries.size():
		var e := entries[i]
		var color := Color("ffb43a") if e.is_player else Color.WHITE
		var done := e.status == RaceEntry.Status.FINISHED
		_cell(str(i + 1) if done else "-", color)
		_cell(e.code if Settings.narrow else "%s  %s" % [e.code, e.country], color)
		_cell(e.racer_name, color)
		_cell(RaceEntry.format_time(e.time) if done else "DNF", color)
		_cell((RaceEntry.format_gap(e.time - best) if i > 0 else "") if done else ("" if Settings.narrow else e.note), color)
		if Settings.narrow and e.is_player and not done:
			title.text += "\n" + e.note  # No room for the reason in the table.
	show()
	retry_button.grab_focus()


func _cell(text: String, color: Color) -> void:
	var label := Label.new()
	label.text = text
	label.modulate = color
	grid.add_child(label)
