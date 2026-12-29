extends Control
## The menu: one picture that fills the screen and a page of choices on top.
## Pages are built again when they open or when a browser window changes shape.

const HOME_PHOTO := preload("res://ui/art/larkspur.jpg")
const SINGLE_PHOTO := preload("res://ui/art/single.jpg")
const TRIAL_PHOTO := preload("res://ui/art/trial.jpg")
const COMPETITION_PHOTO := preload("res://ui/art/competition.jpg")

const PAINT_COLORS: Array[Color] = [
	Color("ff5a1f"), Color("e0162b"), Color("8f1024"), Color("ff4f9a"), Color("8a35d6"), Color("3a2a9c"),
	Color("1553d8"), Color("22a8f0"), Color("10c4b5"), Color("0c7a44"), Color("5fc92a"), Color("d3ec1e"),
	Color("ffcf1a"), Color("b5793a"), Color("f4f6f8"), Color("98a3ae"), Color("2a2125"), Color("10131a")]
const SKIN_COLORS: Array[Color] = [
	Color(1.08, 1.06, 1.04), Color(1.0, 1.0, 1.0), Color(0.92, 0.86, 0.80), Color(0.72, 0.62, 0.55), Color(0.48, 0.40, 0.36)]

var _photo: PhotoRect
var _shade: TextureRect
var _margin := MarginContainer.new()
var _page: Callable                ## Builds the page that is open.
var _mode := Session.Mode.SINGLE   ## What the course page is choosing for.
var _drift := 0.0
var _start: Button
var _facts: VBoxContainer
var _map: CourseMap
var _course_rows: Array[Button] = []


func _ready() -> void:
	_photo = Look.photo(HOME_PHOTO)
	add_child(_photo)
	_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_margin)
	Settings.layout_changed.connect(func() -> void: _open(_page))
	_open(_home)


func _process(delta: float) -> void:
	# The picture breathes very slowly, so the screen is never quite still.
	_drift += delta
	_photo.pivot_offset = _photo.size * Vector2(0.7, 0.6)
	_photo.scale = Vector2.ONE * (1.03 + 0.03 * sin(_drift * 0.16))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel") and _page != _home:
		get_viewport().set_input_as_handled()
		_open(_home)


func _open(page: Callable) -> void:
	_page = page
	_photo.modulate = Color.WHITE
	for child in _margin.get_children():
		_margin.remove_child(child)
		child.queue_free()
	if _shade:
		_shade.queue_free()
	_shade = Look.shade(0.94)
	add_child(_shade)
	move_child(_shade, 1)
	var edge := 30 if Settings.narrow or get_viewport_rect().size.y < 800.0 else 56
	for side: String in ["left", "right", "top", "bottom"]:
		_margin.add_theme_constant_override("margin_" + side, edge)
	page.call()


func _show_photo(photo: Texture2D) -> void:
	_photo.show_photo(photo)


# --- Home ----------------------------------------------------------------------

func _home() -> void:
	_show_photo(HOME_PHOTO)
	var narrow := Settings.narrow
	var rows := Look.rows(18)
	_margin.add_child(rows)
	var top := Look.columns()
	rows.add_child(top)
	var name_label := Look.title("Ski You\nLater", 100 if narrow else 120)
	name_label.add_theme_constant_override(&"line_spacing", -44)
	top.add_child(name_label)
	top.add_child(Look.gap())
	if not narrow:
		top.add_child(_racer_chip())
	rows.add_child(Look.gap())
	if narrow:
		rows.add_child(_racer_chip())

	var tiles: BoxContainer = VBoxContainer.new() if narrow else HBoxContainer.new()
	tiles.add_theme_constant_override(&"separation", 16 if narrow else -22)
	tiles.custom_minimum_size.y = 720.0 if narrow else minf(get_viewport_rect().size.y * 0.42, 390.0)
	rows.add_child(tiles)
	var single := ModeTile.new("Single race", "One course, three runs. Your best time counts.", SINGLE_PHOTO, _choose.bind(Session.Mode.SINGLE))
	tiles.add_child(single)
	tiles.add_child(ModeTile.new("Time trial", "Alone against the course record.", TRIAL_PHOTO, _choose.bind(Session.Mode.TRIAL)))
	tiles.add_child(ModeTile.new("Competition", "Seven races, one standing, one cup.", COMPETITION_PHOTO, _open.bind(_competition)))

	var bottom := Look.columns(8)
	rows.add_child(bottom)
	bottom.add_child(Look.button("Racer", _open.bind(_racer), false, 25))
	bottom.add_child(Look.button("Colours", _open.bind(_colors), false, 25))
	bottom.add_child(Look.button("Settings", _open.bind(_settings), false, 25))
	if not Settings.web:
		bottom.add_child(Look.button("Quit", func() -> void: get_tree().quit(), false, 25))
	Look.focus(single)


## Who is skiing, and the cups won so far.
func _racer_chip() -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override(&"panel", Look.slab(Color(Look.NIGHT, 0.72)))
	panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var line := Look.columns(12)
	panel.add_child(line)
	line.add_child(Look.label(Game.player_code, 28, Look.GATE.lightened(0.25)))
	line.add_child(Look.label(Game.player_name, 28))
	var cups := Game.cups()
	for i in 3:
		if cups[i] > 0:
			line.add_child(Cup.new(i + 1, 30.0))
			line.add_child(Look.label(str(cups[i]), 28))
	return panel


# --- Choosing a course -----------------------------------------------------------

func _choose(mode: Session.Mode) -> void:
	_mode = mode
	_open(_courses)


func _courses() -> void:
	var trial := _mode == Session.Mode.TRIAL
	var narrow := Settings.narrow
	var tight := not narrow and get_viewport_rect().size.y < 800.0
	var rows := Look.rows(10)
	_margin.add_child(rows)
	rows.add_child(_header("Time trial" if trial else "Single race",
		"Pick a course and beat its record." if trial else "Three runs down one course. The best time wins."))
	if narrow:
		rows.add_child(Look.gap())
	var body: BoxContainer = VBoxContainer.new() if narrow else HBoxContainer.new()
	body.add_theme_constant_override(&"separation", 14)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL if not narrow else Control.SIZE_FILL
	rows.add_child(body)

	var list := Look.rows(5)
	list.custom_minimum_size.x = 0.0 if narrow else 560.0
	list.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_child(list)
	_course_rows.clear()
	for i in Game.TRACK_PATHS.size():
		var b := _course_row(i, 54.0 if tight or narrow else 68.0)
		list.add_child(b)
		_course_rows.append(b)

	var card := PanelContainer.new()
	var box := Look.slab(Color(Look.NIGHT, 0.80), 0.0)
	box.content_margin_top = 16
	box.content_margin_bottom = 16
	card.add_theme_stylebox_override(&"panel", box)
	card.custom_minimum_size.x = 0.0 if narrow else 480.0
	card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	body.add_child(card)
	var inside := Look.columns(18)
	card.add_child(inside)
	_facts = Look.rows(4)
	_facts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inside.add_child(_facts)
	_map = CourseMap.new()
	_map.custom_minimum_size = Vector2(150, 250) if narrow else Vector2(150, 340 if tight else 460)
	inside.add_child(_map)

	_start = Look.button("Start", Game.play_trial if trial else Game.play_single, true, 34)
	_start.custom_minimum_size.x = 260
	if narrow:
		if not trial:
			rows.add_child(_spread(Look.difficulty_row()))
		rows.add_child(_start)
	else:
		var foot := Look.columns(24)
		rows.add_child(foot)
		if not trial:
			foot.add_child(Look.label("Rivals", 26, Look.QUIET))
			foot.add_child(Look.difficulty_row())
		foot.add_child(Look.gap())
		foot.add_child(_start)
	_pick(Game.track_index)
	Look.focus(_course_rows[Game.track_index])


func _course_row(index: int, height: float) -> Button:
	var t := Game.track(index)
	var b := Button.new()
	b.custom_minimum_size.y = height
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.text = t.display_name.to_upper()
	b.add_theme_font_override(&"font", Look.TITLE_FONT)
	b.add_theme_font_size_override(&"font_size", 34 if height < 60.0 else 40)
	b.focus_entered.connect(_pick.bind(index))
	b.pressed.connect(func() -> void:
		_pick(index)
		_start.grab_focus())
	Look.wire(b, false)
	# How hard it is: one leaning bar per level.
	b.draw.connect(func() -> void:
		for k in 5:
			var at := Vector2(b.size.x - 118.0 + k * 18.0, b.size.y * 0.5)
			b.draw_line(at + Vector2(-4, 11), at + Vector2(4, -11), Look.SNOW if k < t.difficulty else Color(Look.SNOW, 0.25), 7.0, true))
	return b


func _pick(index: int) -> void:
	Game.track_index = index
	var t := Game.current_track()
	for i in _course_rows.size():
		Look.tint(_course_rows[i], Look.GATE if i == index else Color(Look.NIGHT, 0.72))
	_show_photo(t.photo)
	_map.show_course(t)
	var grow := _map.create_tween()
	_map.drawn = 0.0
	grow.tween_property(_map, ^"drawn", 1.0, 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	for child in _facts.get_children():
		_facts.remove_child(child)
		child.queue_free()
	_facts.add_child(Look.label(t.location, 30))
	var words := Look.body(t.description, 22)
	words.custom_minimum_size.x = 250
	_facts.add_child(words)
	_facts.add_child(Look.gap())
	var record := Game.record(t)
	_fact("Length", "%d m" % roundi(t.length))
	_fact("Drop", "%d m" % t.drop)
	_fact("Gates", str(t.gate_count))
	_fact("Record", RaceEntry.format_time(record.time), Look.DYE.lightened(0.25))
	_fact("Held by", "You" if record.is_player else "%s  %s" % [record.code, record.racer_name])
	var mine := Game.best_time(t.id)
	_fact("Your best", RaceEntry.format_time(mine) if mine > 0.0 else "no time yet", Look.GATE.lightened(0.25))


func _fact(heading: String, value: String, color := Look.SNOW) -> void:
	var line := Look.columns()
	_facts.add_child(line)
	var l := Look.label(heading, 24, Look.QUIET)
	l.custom_minimum_size.x = 110
	line.add_child(l)
	line.add_child(Look.label(value, 26, color))


# --- Competition -------------------------------------------------------------------

func _competition() -> void:
	_show_photo(COMPETITION_PHOTO)
	var narrow := Settings.narrow
	var saved := Game.saved_competition()
	var done: int = saved.get("round", 0)
	var rows := Look.rows(10)
	_margin.add_child(rows)
	rows.add_child(_header("Competition", "Seven races in a row, one run each. Points decide who takes the cup."))
	var list := Look.rows(4)
	list.custom_minimum_size.x = 0.0 if narrow else 620.0
	list.size_flags_horizontal = Control.SIZE_FILL if narrow else Control.SIZE_SHRINK_BEGIN
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.alignment = BoxContainer.ALIGNMENT_END if narrow else BoxContainer.ALIGNMENT_CENTER
	rows.add_child(list)
	var table := ResultTable.new([[34, 2], [0, 0], [200, 2]], ["", "Course", ""])
	table.row_height = 38.0 if not narrow and get_viewport_rect().size.y < 800.0 else 46.0
	for i in Game.TRACK_PATHS.size():
		var t := Game.track(i)
		var state := "Skied" if i < done else ("Next" if i == done else t.location.get_slice(", ", t.location.get_slice_count(", ") - 1))
		table.add_row([str(i + 1), t.display_name, [state, Look.QUIET if i != done else Look.SNOW]], i == done)
	list.add_child(table)
	list.add_child(Look.gap(8.0))
	var cups := Look.columns(10)
	list.add_child(cups)
	for i in 3:
		cups.add_child(Cup.new(i + 1, 44.0))
	cups.add_child(Look.gap(6.0))
	var rule := Look.body("100 points for a win, 80 for second, 60 for third, down to 22 for twelfth. Out means no points, and there are no restarts.", 21)
	rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cups.add_child(rule)

	var foot: BoxContainer = VBoxContainer.new() if narrow else HBoxContainer.new()
	foot.add_theme_constant_override(&"separation", 14)
	rows.add_child(foot)
	var main: Button
	if saved.is_empty():
		foot.add_child(_spread(Look.difficulty_row()) if narrow else Look.difficulty_row())
		if not narrow:
			foot.add_child(Look.gap())
		main = Look.button("Start competition", Game.play_competition, true, 34)
	else:
		var session := Session.from_save(saved)
		var place := session.player_place()
		var words := "First race still to come" if place == 0 else "You are %s with %d points" % [Look.ordinal(place), session.points[Session.PLAYER_BIB]]
		var again := Look.button("Start over", func() -> void:
			Game.drop_competition()
			_open(_competition), false, 25)
		if narrow:
			foot.add_child(Look.label(words, 28))
			foot.add_child(again)
		else:
			foot.add_child(again)
			foot.add_child(Look.label(words, 28))
			foot.add_child(Look.gap())
		main = Look.button("Continue: race %d of %d" % [done + 1, Game.TRACK_PATHS.size()] if done < Game.TRACK_PATHS.size() else "Prize giving", Game.continue_competition, true, 34)
	foot.add_child(main)
	Look.focus(main)


# --- Racer and settings ---------------------------------------------------------------

func _racer() -> void:
	_show_photo(SINGLE_PHOTO)
	var form := _form("Racer", "The name and country on every start list.")
	var field := LineEdit.new()
	field.text = Game.player_name
	field.max_length = 18
	field.custom_minimum_size.y = 58
	field.text_changed.connect(func(text: String) -> void:
		Game.player_name = text.strip_edges() if text.strip_edges() != "" else "You"
		Game.save_racer())
	form.add_child(Look.label("Name", 24, Look.QUIET))
	form.add_child(field)
	form.add_child(Look.label("Country", 24, Look.QUIET))
	var grid := GridContainer.new()
	grid.columns = 2 if Settings.narrow else 3
	form.add_child(grid)
	var buttons: Array[Button] = []
	var paint := func() -> void:
		for i in buttons.size():
			Look.tint(buttons[i], Look.GATE if Competitors.ROSTER[i].code == Game.player_code else Color(Look.NIGHT, 0.78))
	for r in Competitors.ROSTER:
		var b := Look.button(r.country, func() -> void:
			Game.player_country = r.country
			Game.player_code = r.code
			Game.save_racer()
			paint.call(), false, 25)
		b.custom_minimum_size = Vector2(0, 54)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		buttons.append(b)
		grid.add_child(b)
	paint.call()
	Look.focus(buttons[0])


## Dress your racer. What you see is the real model, so it is what you ski with.
func _colors() -> void:
	_show_photo(HOME_PHOTO)
	_photo.modulate = Color(0.34, 0.38, 0.46)  # So the racer on show stands out.
	var narrow := Settings.narrow
	var tight := not narrow and get_viewport_rect().size.y < 800.0
	var rows := Look.rows(12)
	_margin.add_child(rows)
	rows.add_child(_header("Colours", "Pick a part, then a colour. Drag the racer to turn around."))
	var middle: BoxContainer = VBoxContainer.new() if narrow else HBoxContainer.new()
	middle.add_theme_constant_override(&"separation", 24)
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rows.add_child(middle)
	var preview := RacerPreview.new()
	var form := Look.rows(8 if tight else 14)
	form.alignment = BoxContainer.ALIGNMENT_CENTER
	form.custom_minimum_size.x = 0.0 if narrow else 640.0
	if narrow:
		middle.add_child(preview)
		middle.add_child(form)
	else:
		middle.add_child(form)
		middle.add_child(preview)

	var side := 60.0 if tight else 74.0
	var parts := GridContainer.new()
	parts.columns = 4
	form.add_child(parts)
	var swatches := GridContainer.new()
	swatches.columns = 9
	form.add_child(swatches)
	var part_buttons: Array[Button] = []
	var chosen := [SkierVisual.PARTS[0]]
	# Declared before use, because the swatches call it and it makes the swatches.
	var show_part := [Callable()]
	show_part[0] = func() -> void:
		for i in part_buttons.size():
			Look.tint(part_buttons[i], Look.GATE if SkierVisual.PARTS[i] == chosen[0] else Color(Look.NIGHT, 0.78))
		for old in swatches.get_children():
			swatches.remove_child(old)
			old.queue_free()
		for color: Color in SKIN_COLORS if chosen[0] == &"skin" else PAINT_COLORS:
			# Skin colours multiply the painted face, so show about what comes out.
			var shown: Color = color * Color(0.80, 0.60, 0.48) if chosen[0] == &"skin" else color
			var now: Color = Game.player_colors[chosen[0]]
			var s := _swatch(shown, now.is_equal_approx(color), side)
			swatches.add_child(s)
			s.pressed.connect(func() -> void:
				Game.player_colors[chosen[0]] = color
				Game.save_racer()
				preview.racer.dress(Game.player_colors)
				for other: Button in swatches.get_children():
					_mark(other, other == s))
	for part in SkierVisual.PARTS:
		var b := Look.button(String(part).capitalize(), func() -> void:
			chosen[0] = part
			show_part[0].call(), false, 25)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 54
		part_buttons.append(b)
		parts.add_child(b)
	show_part[0].call()

	var foot := Look.columns(10)
	form.add_child(foot)
	var dress := func() -> void:
		Game.save_racer()
		preview.racer.dress(Game.player_colors)
		show_part[0].call()
	foot.add_child(Look.button("Surprise me", func() -> void:
		var picks := PAINT_COLORS.duplicate()
		picks.shuffle()
		# Two colours and a dark or light one look like a team. Seven do not.
		Game.player_colors.merge({&"suit": picks[0], &"panels": picks[1], &"helmet": picks[randi() % 2],
			&"gloves": picks[randi() % 2], &"boots": picks[2], &"skis": picks[randi() % 3]}, true)
		dress.call(), false, 25))
	foot.add_child(Look.button("Original", func() -> void:
		Game.player_colors = Game.DEFAULT_COLORS.duplicate()
		dress.call(), false, 25))
	Look.focus(part_buttons[0])


func _swatch(color: Color, on: bool, side: float) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(side, side * 0.78)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.set_meta(&"color", color)
	Look.wire(b, false)
	_mark(b, on)
	return b


func _mark(b: Button, on: bool) -> void:
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
		var box := Look.slab(b.get_meta(&"color"))
		box.border_color = Look.SNOW if on else Color(Look.SNOW, 0.8 if state == &"hover" else 0.18)
		box.set_border_width_all(6 if on else 2)
		b.add_theme_stylebox_override(state, box)


func _settings() -> void:
	_show_photo(TRIAL_PHOTO)
	var form := _form("Settings", "Changes apply at once.")
	var panel := SettingsPanel.new()
	form.add_child(panel)
	Look.focus(panel.get_child(0).get_child(1))


func _form(heading: String, line: String) -> VBoxContainer:
	var rows := Look.rows(14)
	_margin.add_child(rows)
	rows.add_child(_header(heading, line))
	var middle := Look.rows(10)
	middle.alignment = BoxContainer.ALIGNMENT_END if Settings.narrow else BoxContainer.ALIGNMENT_CENTER
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.custom_minimum_size.x = 0.0 if Settings.narrow else 640.0
	middle.size_flags_horizontal = Control.SIZE_FILL if Settings.narrow else Control.SIZE_SHRINK_BEGIN
	rows.add_child(middle)
	return middle


# --- Shared parts ------------------------------------------------------------------------

func _header(heading: String, line: String) -> Control:
	var top := Look.columns(20)
	var back := Look.button("Back", _open.bind(_home), false, 25)
	back.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var words := Look.rows(-6)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_child(Look.title(heading, 62 if Settings.narrow else 76))
	words.add_child(Look.body(line, 24))
	top.add_child(words)
	top.add_child(back)
	return top


func _spread(row: HBoxContainer) -> HBoxContainer:
	for b: Control in row.get_children():
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return row
