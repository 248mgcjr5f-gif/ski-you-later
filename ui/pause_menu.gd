class_name PauseMenu
extends CanvasLayer
## Freezes the race. This layer keeps running because its process mode is
## "Always"; everything else inherits the paused state.

@onready var resume_button: Button = %ResumeButton
@onready var restart_button: Button = %RestartButton
@onready var menu_button: Button = %MenuButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	hide()
	resume_button.pressed.connect(set_paused.bind(false))
	restart_button.pressed.connect(_leave.bind(Game.start_race))
	menu_button.pressed.connect(_leave.bind(Game.go_to_menu))


func set_paused(on: bool) -> void:
	visible = on
	get_tree().paused = on
	if on:
		resume_button.grab_focus()


## Touch screens have no Esc key, so the on-screen pause button calls this.
func toggle() -> void:
	if can_pause():
		set_paused(not visible)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"pause"):
		set_paused(not visible)
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	# Pause when the player switches to another window.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready():
		if DisplayServer.get_name() != "headless" and not visible and can_pause():
			set_paused(true)


func can_pause() -> bool:
	var race := get_parent() as Race
	return race != null and race.manager.state != RaceManager.State.RESULTS


func _leave(go: Callable) -> void:
	set_paused(false)
	go.call()
