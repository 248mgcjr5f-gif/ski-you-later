class_name LoadingScreen
extends CanvasLayer
## Drawn over everything while the next race is built.


func _init(track: TrackData) -> void:
	layer = 100
	var back := ColorRect.new()
	back.color = Color(0.05, 0.11, 0.19)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var label := Label.new()
	label.text = "%s\n%s" % [track.display_name, track.location]
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override(&"font_size", 44)
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(label)
