class_name ModeTile
extends Button
## One of the big leaning choices in the main menu: a picture with a title and
## one line about the mode. The chosen tile grows an orange foot.

const LEAN := 46.0               ## Pixels the top edge stands further right.

var heading := ""
var line := ""
var picture: Texture2D
var side := 0.68                 ## Which part of the picture stays in view.

var _lit := 0.0


func _init(p_heading: String, p_line: String, p_picture: Texture2D, action: Callable) -> void:
	heading = p_heading.to_upper()
	line = p_line
	picture = p_picture
	accessibility_name = p_heading
	flat = true
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_stylebox_override(&"focus", StyleBoxEmpty.new())
	pressed.connect(action)
	Look.wire(self)


func _process(delta: float) -> void:
	var goal := 1.0 if has_focus() else 0.0
	if _lit != goal:
		_lit = move_toward(_lit, goal, delta * 6.0)
		queue_redraw()


func _draw() -> void:
	var rise := 10.0 * _lit
	var shape := _slab(0.0, size.y, -rise)
	# The part of the picture that fills this shape without stretching.
	var whole := picture.get_size()
	var fit := maxf(size.x / whole.x, size.y / whole.y) * (1.0 + 0.05 * _lit)
	var shown := size / fit / whole
	var from := Vector2((1.0 - shown.x) * side, (1.0 - shown.y) * 0.5)
	var uv := PackedVector2Array()
	for p in shape:
		uv.append(from + (p + Vector2(0, rise)) / size * shown)
	draw_colored_polygon(shape, Color.WHITE.lerp(Color(0.62, 0.68, 0.76), 1.0 - _lit), uv, picture)
	# Dark towards the bottom, so the words can be read on snow.
	var dark := _slab(size.y * 0.30, size.y, -rise)
	var clear := Color(Look.NIGHT, 0.0)
	var solid := Color(Look.NIGHT, 0.94)
	draw_polygon(dark, PackedColorArray([clear, clear, solid, solid]))
	var foot := _slab(size.y - lerpf(5.0, 12.0, _lit), size.y, -rise)
	draw_colored_polygon(foot, Color(Look.SNOW, 0.5).lerp(Look.GATE, _lit))
	var small := size.x < 380.0
	var big := 44 if small else 56
	var x := 24.0
	var room := size.x - LEAN - x
	var text_size := 21 if small else 23
	var lines := Look.BODY_FONT.get_multiline_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, room, text_size)
	var y := size.y - rise - 26.0 - lines.y
	draw_multiline_string(Look.BODY_FONT, Vector2(x, y + Look.BODY_FONT.get_ascent(text_size)), line, HORIZONTAL_ALIGNMENT_LEFT, room, text_size, -1, Color(Look.SNOW, 0.85))
	draw_string(Look.TITLE_FONT, Vector2(x + 6.0, y - 8.0), heading, HORIZONTAL_ALIGNMENT_LEFT, room, big, Look.SNOW)


func _slab(top: float, bottom: float, shift: float) -> PackedVector2Array:
	var at := func(y: float) -> float: return LEAN * (1.0 - y / size.y)
	return PackedVector2Array([Vector2(at.call(top), top + shift), Vector2(size.x - LEAN + at.call(top), top + shift),
		Vector2(size.x - LEAN + at.call(bottom), bottom + shift), Vector2(at.call(bottom), bottom + shift)])
