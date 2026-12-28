class_name TouchControls
extends CanvasLayer
## On-screen buttons for phones and tablets. Each finger holds whatever button
## it is over, so you can steer with one thumb and tuck with the other.

signal pause_pressed

const SIZE := 148.0
const GAP := 14.0

var _pad := Control.new()
var _buttons := {}           ## action -> Rect2
var _fingers := {}           ## finger index -> action


func _init() -> void:
	layer = 1


func _ready() -> void:
	_pad.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pad.draw.connect(_draw_pad)
	_pad.resized.connect(_place)
	add_child(_pad)
	visibility_changed.connect(_release_all)
	_place()


func _exit_tree() -> void:
	_release_all()


func _notification(what: int) -> void:
	# Never leave a button stuck down behind the pause menu.
	if what == NOTIFICATION_PAUSED:
		_release_all()


func _place() -> void:
	var s := _pad.size
	var y := s.y - SIZE - 48.0
	var far := s.x - SIZE - 24.0
	_buttons = {
		&"steer_left": Rect2(24.0, y, SIZE, SIZE),
		&"steer_right": Rect2(24.0 + SIZE + GAP, y, SIZE, SIZE),
		&"brake": Rect2(far - SIZE - GAP, y, SIZE, SIZE),
		&"tuck": Rect2(far, y, SIZE, SIZE),
		&"jump": Rect2(far, y - SIZE - GAP, SIZE, SIZE),
		&"pause": Rect2(s.x * 0.5 - 44.0, 18.0, 88.0, 72.0),
	}
	_pad.queue_redraw()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch:
		var action := _action_at(event.position) if event.pressed else &""
		if action == &"pause":
			pause_pressed.emit()
			return
		_hold(event.index, action)
	elif event is InputEventScreenDrag:
		var action := _action_at(event.position)
		if action != &"pause":
			_hold(event.index, action)


func _action_at(at: Vector2) -> StringName:
	for action: StringName in _buttons:
		if (_buttons[action] as Rect2).grow(GAP * 0.5).has_point(at):
			return action
	return &""


func _hold(finger: int, action: StringName) -> void:
	var old: StringName = _fingers.get(finger, &"")
	if old == action:
		return
	_fingers.erase(finger)
	if old != &"" and not _fingers.values().has(old):
		Input.action_release(old)
	if action != &"":
		_fingers[finger] = action
		Input.action_press(action)
	_pad.queue_redraw()


func _release_all() -> void:
	for finger: int in _fingers.keys():
		_hold(finger, &"")


func _draw_pad() -> void:
	var font := ThemeDB.fallback_font
	for action: StringName in _buttons:
		var r: Rect2 = _buttons[action]
		var held: bool = _fingers.values().has(action)
		var box := StyleBoxFlat.new()
		box.bg_color = Color(1.0, 0.7, 0.23, 0.6) if held else Color(0.03, 0.07, 0.13, 0.42)
		box.set_corner_radius_all(30)
		box.set_border_width_all(3)
		box.border_color = Color(1, 1, 1, 0.55)
		_pad.draw_style_box(box, r)
		var c := r.get_center()
		match action:
			&"steer_left", &"steer_right":
				var x := -30.0 if action == &"steer_left" else 30.0
				_pad.draw_colored_polygon(PackedVector2Array([
					c + Vector2(x, 0), c + Vector2(-x * 0.7, -36), c + Vector2(-x * 0.7, 36)]), Color.WHITE)
			&"pause":
				_pad.draw_rect(Rect2(c + Vector2(-16, -18), Vector2(10, 36)), Color.WHITE)
				_pad.draw_rect(Rect2(c + Vector2(6, -18), Vector2(10, 36)), Color.WHITE)
			_:
				_pad.draw_string(font, Vector2(r.position.x, c.y + 11.0), String(action).capitalize(),
					HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 32)
