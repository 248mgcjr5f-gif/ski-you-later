class_name MiniMap
extends CourseMap
## The course map during a run: the part behind you is blue, the arrow is
## whoever is on camera. Marks: white = split time, yellow = jump, red = finish.

var _length := 1.0
var _at := Vector2.ZERO           ## World x and metres down the course.
var _heading := 0.0
var _marker := Control.new()      ## On its own, so the map is not redrawn every frame.


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	thick = 4.5
	faint = 0.7
	_marker.set_anchors_preset(Control.PRESET_FULL_RECT)
	_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marker.draw.connect(_draw_marker)
	add_child(_marker)


func show_course(data: TrackData) -> void:
	_length = data.length
	super(data)


## Call every frame with whoever is on camera.
func follow(subject: Node3D) -> void:
	var p := subject.global_position
	var ahead := -subject.global_basis.z
	_at = Vector2(p.x, clampf(-p.z, 0.0, _length))
	_heading = atan2(-ahead.x * WIDER, -ahead.z)
	var share := snappedf(_at.y / _length, 1.0 / 120.0)
	if share != drawn:
		drawn = share
	_marker.queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(Look.NIGHT, 0.6))
	super()


func _draw_marker() -> void:
	_marker.draw_set_transform(place(_at), _heading)
	var arrow := PackedVector2Array([Vector2(0, 13), Vector2(-9, -8), Vector2(0, -4), Vector2(9, -8)])
	_marker.draw_colored_polygon(arrow, Look.GATE)
	arrow.append(arrow[0])
	_marker.draw_polyline(arrow, Look.SNOW, 2.0, true)
