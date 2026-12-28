extends Control
## Track and difficulty selection.

@onready var margin: MarginContainer = $Margin
@onready var columns: BoxContainer = $Margin/Columns
@onready var track_list: ItemList = %TrackList
@onready var info: Label = %Info
@onready var difficulty: OptionButton = %Difficulty
@onready var country: OptionButton = %Country
@onready var name_edit: LineEdit = %NameEdit
@onready var start_button: Button = %StartButton
@onready var quit_button: Button = %QuitButton
@onready var settings_button: Button = %SettingsButton
@onready var settings: SettingsPanel = %Settings


func _ready() -> void:
	for path in Game.TRACK_PATHS:
		var t := load(path) as TrackData
		track_list.add_item("%s  (%s)" % [t.display_name, "I".repeat(t.difficulty)])
	for label: String in ["Easy", "Normal", "Hard"]:
		difficulty.add_item(label)
	difficulty.select(Game.difficulty)
	for r in Competitors.ROSTER:
		country.add_item(r.country)
		if r.country == Game.player_country:
			country.select(country.item_count - 1)
	name_edit.text = Game.player_name
	track_list.item_selected.connect(_on_track_selected)
	track_list.item_activated.connect(func(_i: int) -> void: _start())
	start_button.pressed.connect(_start)
	quit_button.pressed.connect(func() -> void: get_tree().quit())
	for state: StringName in [&"normal", &"hover", &"pressed"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color("ff5a1f").lightened(0.15 if state == &"hover" else 0.0)
		box.set_corner_radius_all(8)
		start_button.add_theme_stylebox_override(state, box)
	settings.hide()
	settings_button.pressed.connect(func() -> void:
		settings.visible = not settings.visible
		info.visible = not settings.visible)
	track_list.select(Game.track_index)
	_on_track_selected(Game.track_index)
	track_list.grab_focus()
	if Settings.web:
		quit_button.hide()
		track_list.add_theme_constant_override(&"v_separation", 14)
		for c: Control in [name_edit, country, difficulty, settings_button]:
			c.custom_minimum_size.y = 54.0
		Settings.layout_changed.connect(_fit)
		_fit()


func _fit() -> void:
	columns.vertical = Settings.narrow
	# Stacked, the list would shrink to nothing, so size it to its rows.
	track_list.auto_height = Settings.narrow
	columns.add_theme_constant_override(&"separation", 16 if Settings.narrow else 48)
	for side: StringName in [&"margin_left", &"margin_right", &"margin_top", &"margin_bottom"]:
		margin.add_theme_constant_override(side, 28)


func _on_track_selected(index: int) -> void:
	Game.track_index = index
	var t := Game.current_track()
	var best := Game.best_time(t.id)
	info.text = "%s\n%s\n\n%s\n\n%d gates over %d m, %d m drop\nBest %s" % [
		t.display_name, t.location, t.description, roundi((t.length - 130.0) / t.gate_spacing), roundi(t.length), roundi(t.length * tan(deg_to_rad(t.slope_deg))),
		RaceEntry.format_time(best) if best > 0.0 else "none yet"]


func _start() -> void:
	Game.difficulty = difficulty.selected as Game.Difficulty
	Game.player_name = name_edit.text.strip_edges() if name_edit.text.strip_edges() != "" else "You"
	var chosen: Dictionary = Competitors.ROSTER[maxi(country.selected, 0)]
	Game.player_country = chosen.country
	Game.player_code = chosen.code
	Game.new_race()
