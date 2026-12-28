class_name LoadingScreen
extends CanvasLayer
## Drawn over everything while the next course is built. The blue line on the map
## and along the bottom shows how far the work really is.

const TIPS: Array[String] = [
	"Start your turn before the gate. Your skis need half a second to take the edge.",
	"Stand up to turn, tuck on the straights. A tuck has less grip.",
	"Past the white mark on the grip bar your skis skid, and you lose speed.",
	"The blue lines join the gates. Stay between them and you will not miss one.",
	"Brake before a tight gate, not in it.",
	"Both skis must pass between the two flags.",
	"On icy courses the edges hold less, so leave more room.",
	"Three blue lines close together across the snow announce a jump.",
]

var _map := CourseMap.new()
var _line := ColorRect.new()
var _root := Control.new()
var _share := 0.0
var _scene: Node


func _init(track: TrackData, heading: String) -> void:
	layer = 100
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var back := ColorRect.new()
	back.color = Look.NIGHT
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(back)
	_root.add_child(Look.photo(track.photo))
	_root.add_child(Look.shade())

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 36 if Settings.narrow else 72)
	_root.add_child(margin)
	var rows := VBoxContainer.new()
	rows.alignment = BoxContainer.ALIGNMENT_END
	rows.add_theme_constant_override(&"separation", 4)
	margin.add_child(rows)
	rows.add_child(Look.label(heading, 30, Look.GATE.lightened(0.25)))
	var name_label := Look.title(track.display_name, 84 if Settings.narrow else 132)
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_label.add_theme_constant_override(&"line_spacing", -26)
	rows.add_child(name_label)
	rows.add_child(Look.label("%s, %d gates, %d m drop" % [track.location, track.gate_count, track.drop], 30))
	var gap := Control.new()
	gap.custom_minimum_size.y = 26
	rows.add_child(gap)
	var tip := Look.body(TIPS[randi() % TIPS.size()], 26, Look.SNOW)
	tip.custom_minimum_size.y = 66
	rows.add_child(tip)

	_map.show_course(track)
	_map.drawn = 0.0
	_map.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	_map.offset_left = -230.0 if Settings.narrow else -330.0
	_map.offset_right = -20.0 if Settings.narrow else -60.0
	_map.offset_top = 40.0 if Settings.narrow else 60.0
	_map.offset_bottom = -520.0 if Settings.narrow else -90.0
	var plate := Panel.new()
	plate.add_theme_stylebox_override(&"panel", Look.slab(Color(Look.NIGHT, 0.55), 0.0))
	plate.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	for edge: String in ["offset_left", "offset_right", "offset_top", "offset_bottom"]:
		plate.set(edge, _map.get(edge))
	_root.add_child(plate)
	_root.add_child(_map)

	_line.color = Look.DYE
	_line.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_line.offset_top = -10.0
	_line.anchor_right = 0.0
	_root.add_child(_line)


func _process(delta: float) -> void:
	if _scene == null and get_tree().current_scene and get_tree().current_scene.has_signal(&"built"):
		_scene = get_tree().current_scene
		_scene.connect(&"loading", func(share: float) -> void: _share = share)
		_scene.connect(&"built", _leave)
	_map.drawn = move_toward(_map.drawn, _share, delta * 1.5 + 0.004)
	_line.anchor_right = _map.drawn


func _leave() -> void:
	_share = 1.0
	var fade := create_tween()
	fade.tween_property(_root, "modulate:a", 0.0, 0.3)
	fade.tween_callback(queue_free)
