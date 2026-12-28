class_name PauseMenu
extends CanvasLayer
## Freezes the race. This layer keeps running because its process mode is
## "Always"; everything else inherits the paused state.

var _root := Control.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	hide()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)


func set_paused(on: bool) -> void:
	visible = on
	get_tree().paused = on
	if on:
		_build()


## Touch screens have no Esc key, so the on-screen pause button calls this.
func toggle() -> void:
	if visible or can_pause():
		set_paused(not visible)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"pause"):
		toggle()
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	# Pause when the player switches to another window.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready():
		if DisplayServer.get_name() != "headless" and not visible and can_pause():
			set_paused(true)


func can_pause() -> bool:
	var race := get_parent() as Race
	return race != null and race.manager.state != RaceManager.State.RESULTS and race.manager.state != RaceManager.State.SETUP


func _build() -> void:
	for child in _root.get_children():
		child.queue_free()
	var back := ColorRect.new()
	back.color = Color(Look.NIGHT, 0.45)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(back)
	_root.add_child(Look.shade(0.95))
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 36)
	_root.add_child(margin)
	var rows := Look.rows(9)
	rows.alignment = BoxContainer.ALIGNMENT_CENTER
	rows.custom_minimum_size.x = 0.0 if Settings.narrow else 560.0
	rows.size_flags_horizontal = Control.SIZE_FILL if Settings.narrow else Control.SIZE_SHRINK_BEGIN
	margin.add_child(rows)
	var session := Game.session
	rows.add_child(Look.label("%s, %s" % [session.title(), session.round_title().to_lower()], 26, Look.GATE.lightened(0.25)))
	rows.add_child(Look.title("Paused", 84))
	var resume := Look.button("Resume", set_paused.bind(false), true, 32)
	rows.add_child(resume)
	var race := get_parent() as Race
	if session.mode == Session.Mode.TRIAL:
		rows.add_child(Look.button("Restart run", _leave.bind(Game.retry)))
	elif race and race.manager.state == RaceManager.State.RUN:
		rows.add_child(Look.button("Give up this run", _leave.bind(race.manager.give_up)))
	rows.add_child(Look.button("Leave: this race starts again later" if session.mode == Session.Mode.COMPETITION else "Main menu", _leave.bind(Game.go_to_menu)))
	rows.add_child(Look.gap(10.0))
	rows.add_child(SettingsPanel.new())
	resume.grab_focus()


func _leave(go: Callable) -> void:
	set_paused(false)
	go.call()
