class_name Look
## The look of every menu in one place: colours, type and the slanted shapes.
## The colours come from the course: gate orange, the blue dye line, night and
## snow. Settings installs the theme when the game starts.

const NIGHT := Color("0a1626")        ## Panels and shade.
const SNOW := Color("eef5fb")         ## Text.
const GATE := Color("ff4a12")         ## The one thing to press, and you in a table.
const DYE := Color("3b96ff")          ## Lines, records and rank changes.
const GOLD := Color("f7bd45")
const SILVER := Color("c9d3dc")
const BRONZE := Color("cf8450")
const AHEAD := Color("38d67a")
const BEHIND := Color("ff6a58")
const QUIET := Color(0.93, 0.96, 0.98, 0.66)
const SLANT := 0.2                    ## Sideways lean of buttons and rows.

const TITLE_FONT := preload("res://ui/fonts/barlow-condensed-latin-800-italic.woff2")
const LABEL_FONT := preload("res://ui/fonts/barlow-condensed-latin-600-normal.woff2")
const BODY_FONT := preload("res://ui/fonts/barlow-semi-condensed-latin-500-normal.woff2")
const BOLD_FONT := preload("res://ui/fonts/barlow-semi-condensed-latin-700-normal.woff2")


## Adds the style to Godot's default theme, which every control falls back on.
static func install(font_size: int) -> void:
	var t := Theme.new()
	for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		t.set_stylebox(state, "Button", slab(Color(NIGHT, 0.72)))
	t.set_stylebox("hover", "Button", slab(Color(NIGHT.lightened(0.18), 0.92)))
	t.set_stylebox("focus", "Button", outline(SNOW))
	t.set_font("font", "Button", LABEL_FONT)
	for state: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(state, "Button", SNOW)
	for kind: String in ["OptionButton", "LineEdit"]:
		for state: String in ["normal", "hover", "pressed", "read_only"]:
			t.set_stylebox(state, kind, slab(Color(NIGHT.lightened(0.10), 0.95), 0.0))
		t.set_stylebox("focus", kind, outline(SNOW, 0.0))
	t.set_stylebox("panel", "PopupMenu", slab(NIGHT.lightened(0.06), 0.0))
	t.set_stylebox("hover", "PopupMenu", slab(GATE, 0.0))
	t.set_constant("v_separation", "PopupMenu", 14)
	var track := slab(Color(SNOW, 0.22), 0.0)
	track.content_margin_top = 4
	track.content_margin_bottom = 4
	var filled := track.duplicate() as StyleBoxFlat
	filled.bg_color = GATE
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", filled)
	t.set_stylebox("grabber_area_highlight", "HSlider", filled)
	var bar := StyleBoxFlat.new()
	bar.bg_color = Color(NIGHT, 0.5)
	var done := StyleBoxFlat.new()
	done.bg_color = DYE
	t.set_stylebox("background", "ProgressBar", bar)
	t.set_stylebox("fill", "ProgressBar", done)
	t.set_font("normal_font", "RichTextLabel", BODY_FONT)
	t.set_font("bold_font", "RichTextLabel", BOLD_FONT)
	var base := ThemeDB.get_default_theme()
	base.merge_with(t)
	base.default_font = BODY_FONT
	base.default_font_size = font_size


## A flat leaning shape.
static func slab(color: Color, slant := SLANT) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.skew = Vector2(slant, 0.0)
	s.content_margin_left = 18
	s.content_margin_right = 18
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s


static func outline(color: Color, slant := SLANT) -> StyleBoxFlat:
	var s := slab(Color.TRANSPARENT, slant)
	s.draw_center = false
	s.border_color = color
	s.set_border_width_all(3)
	return s


static func title(text: String, size: int, color := SNOW) -> Label:
	return _label(text.to_upper(), TITLE_FONT, size, color)


static func label(text: String, size := 24, color := SNOW) -> Label:
	return _label(text, LABEL_FONT, size, color)


## Running text that wraps.
static func body(text: String, size := 22, color := QUIET) -> Label:
	var l := _label(text, BODY_FONT, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


static func _label(text: String, font: Font, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override(&"font", font)
	l.add_theme_font_size_override(&"font_size", size)
	l.add_theme_color_override(&"font_color", color)
	return l


## main: the one button the screen is about.
static func button(text: String, action: Callable, main := false, size := 28) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 62)
	b.add_theme_font_size_override(&"font_size", size)
	b.pressed.connect(action)
	tint(b, GATE if main else Color(NIGHT, 0.78))
	if main:
		b.add_theme_font_override(&"font", TITLE_FONT)
		b.text = text.to_upper()
	wire(b)
	return b


static func tint(b: Button, color: Color) -> void:
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		var box := slab(color.lightened(0.0 if state in [&"normal", &"disabled"] else 0.12))
		box.content_margin_left = 30
		box.content_margin_right = 30
		b.add_theme_stylebox_override(state, box)


## Mouse, keyboard and gamepad share one highlight, with a click for each step.
## follow_mouse: pointing at it is choosing it. Off where the choice changes the page.
static func wire(b: BaseButton, follow_mouse := true) -> void:
	if follow_mouse:
		b.mouse_entered.connect(func() -> void:
			if not b.disabled:
				b.grab_focus())
	b.focus_entered.connect(_sound.bind(b, 1500.0, 0.05))
	b.pressed.connect(_sound.bind(b, 780.0, 0.14))


static func _sound(from: Node, hertz: float, volume: float) -> void:
	if not from.is_inside_tree():
		return
	var p := AudioStreamPlayer.new()
	p.stream = Synth.beep(hertz, 0.05)
	p.volume_linear = volume
	from.get_tree().root.add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


## Three buttons that share the difficulty setting.
static func difficulty_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 6)
	var names: Array[String] = ["Easy", "Normal", "Hard"]
	var paint := func() -> void:
		for i in 3:
			var on := Game.difficulty == i
			tint(row.get_child(i), SNOW if on else Color(NIGHT, 0.78))
			for state: StringName in [&"font_color", &"font_hover_color", &"font_focus_color", &"font_pressed_color"]:
				(row.get_child(i) as Button).add_theme_color_override(state, NIGHT if on else SNOW)
	for i in 3:
		row.add_child(button(names[i], func() -> void:
			Game.difficulty = i as Game.Difficulty
			Game.save_racer()
			paint.call()))
	paint.call()
	return row


## Empty space that keeps its size, or takes what is left with 0.
static func gap(pixels := 0.0) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(pixels, pixels)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if pixels == 0.0:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return c


static func rows(separation := 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override(&"separation", separation)
	return v


static func columns(separation := 12) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override(&"separation", separation)
	return h


## A picture that fills its place. side: which part stays in view, 0 left, 1 right.
static func photo(texture: Texture2D, side := 0.68) -> TextureRect:
	var r := PhotoRect.new()
	r.side = side
	r.texture = texture
	return r


## Darkens the left (or the bottom, on a phone held upright) for text.
static func shade(strength := 0.9) -> TextureRect:
	var g := Gradient.new()
	g.set_color(0, Color(NIGHT, strength))
	g.set_color(1, Color(NIGHT, 0.0))
	g.add_point(0.45, Color(NIGHT, strength * 0.62))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 128
	t.height = 128
	if Settings.narrow:
		t.fill_from = Vector2(0, 1)
		t.fill_to = Vector2(0, 0)
		g.set_color(g.get_point_count() - 1, Color(NIGHT, 0.75))  # The title is at the top.
		g.add_point(0.8, Color(NIGHT, 0.12))
	var r := TextureRect.new()
	r.texture = t
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func ordinal(n: int) -> String:
	return "%d%s" % [n, {1: "st", 2: "nd", 3: "rd"}.get(n if n < 20 else n % 10, "th")]


## Selects a control as soon as its page is really there.
static func focus(control: Control) -> void:
	if not control.is_inside_tree():
		return
	await control.get_tree().process_frame
	if is_instance_valid(control) and control.is_inside_tree():
		control.grab_focus()
