class_name ResultTable
extends VBoxContainer
## Rows with fixed columns on leaning bars, like the boards on television.

var row_height := 40.0
var font_size := 24

var _columns: Array = []         ## [width, alignment 0 left / 2 right] each. Width 0 takes the rest.


func _init(columns: Array, headings: Array) -> void:
	_columns = columns
	add_theme_constant_override(&"separation", 3)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if Settings.narrow:
		font_size = 25
	_row(headings, StyleBoxEmpty.new(), Look.QUIET, 19)


## highlight: the player's own row.
func add_row(cells: Array, highlight := false) -> void:
	var box := Look.slab(Look.GATE if highlight else Color(Look.NIGHT, 0.72))
	_row(cells, box, Look.SNOW, font_size)


## A cell is a text, or [text, colour].
func _row(cells: Array, box: StyleBox, color: Color, text_size: int) -> void:
	box.content_margin_left = 16
	box.content_margin_right = 20
	box.content_margin_top = 0
	box.content_margin_bottom = 0
	var panel := PanelContainer.new()
	panel.custom_minimum_size.y = row_height if text_size > 19 else 26.0
	panel.add_theme_stylebox_override(&"panel", box)
	add_child(panel)
	var line := HBoxContainer.new()
	line.add_theme_constant_override(&"separation", 10)
	panel.add_child(line)
	for i in cells.size():
		var cell: Variant = cells[i]
		var own: bool = cell is Array
		var l := Look.label(str(cell[0] if own else cell), text_size, cell[1] if own else color)
		l.custom_minimum_size.x = _columns[i][0]
		l.horizontal_alignment = _columns[i][1] as HorizontalAlignment
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.size_flags_vertical = Control.SIZE_FILL
		if _columns[i][0] == 0:
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.clip_text = true
			l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		line.add_child(l)
