class_name SettingsPanel
extends VBoxContainer
## Settings rows, built in code. Used by the main menu and the pause menu.


func _ready() -> void:
	add_theme_constant_override(&"separation", 10)
	var quality := OptionButton.new()
	for label: String in ["Low", "Medium", "High"]:
		quality.add_item(label)
	quality.select(Settings.quality)
	quality.item_selected.connect(func(i: int) -> void: Settings.change("quality", i))
	_row("Graphics", quality)
	_slider("Speed blur", "motion_blur")
	_slider("Camera shake", "camera_shake")
	_slider("Volume", "master_volume")
	_slider("Crowd volume", "crowd_volume")
	if Settings.web:
		return  # The browser decides about fullscreen.
	var full := CheckButton.new()
	full.button_pressed = Settings.fullscreen
	full.toggled.connect(func(on: bool) -> void: Settings.change("fullscreen", on))
	_row("Fullscreen", full)


func _slider(text: String, key: String) -> void:
	var s := HSlider.new()
	s.max_value = 1.0
	s.step = 0.05
	s.value = Settings.get(key)
	s.value_changed.connect(func(v: float) -> void: Settings.change(key, v))
	_row(text, s)


func _row(text: String, control: Control) -> void:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = text
	label.custom_minimum_size = Vector2(170, 40)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.custom_minimum_size.x = 220
	row.add_child(label)
	row.add_child(control)
	add_child(row)
