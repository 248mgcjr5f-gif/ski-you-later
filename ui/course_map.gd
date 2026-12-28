class_name CourseMap
extends Control
## The course from above, drawn as the blue line on the snow. Start at the top.
## Swings are drawn wider than they are, or a long course would look straight.

const WIDER := 2.6

var drawn := 1.0:                 ## 0..1, how much of the line is there.
	set(value):
		drawn = value
		queue_redraw()

var _points := PackedVector2Array()
var _jumps := PackedInt32Array()


func show_course(data: TrackData) -> void:
	var track := Track.new()
	track.data = data
	_points.clear()
	_jumps.clear()
	const STEPS := 120
	for i in STEPS + 1:
		var d := data.length * i / STEPS
		_points.append(Vector2(track.center_x(d) * WIDER, d))
	for j in data.jumps:
		_jumps.append(roundi(j / data.length * STEPS))
	track.free()
	queue_redraw()


func _draw() -> void:
	if _points.is_empty():
		return
	var box := Rect2(_points[0], Vector2.ZERO)
	for p in _points:
		box = box.expand(p)
	var fit := minf((size.x - 30.0) / maxf(box.size.x, 1.0), (size.y - 30.0) / box.size.y)
	var place := func(p: Vector2) -> Vector2:
		return (p - box.get_center()) * fit + size * 0.5
	var line := PackedVector2Array()
	for p in _points:
		line.append(place.call(p))
	draw_polyline(line, Color(Look.SNOW, 0.28), 4.0, true)
	var count := roundi(drawn * (line.size() - 1)) + 1
	if count > 1:
		draw_polyline(line.slice(0, count), Look.DYE, 6.0, true)
	for i in Course.SPLITS.size():
		var at := roundi(Course.SPLITS[i] * (line.size() - 1))
		draw_line(line[at] - Vector2(9, 0), line[at] + Vector2(9, 0), Look.SNOW if at < count else Color(Look.SNOW, 0.4), 3.0)
	for at in _jumps:
		draw_circle(line[at], 6.0, Look.GOLD if at < count else Color(Look.GOLD, 0.4))
	draw_circle(line[0], 8.0, Look.SNOW)
	var end := line[line.size() - 1]
	draw_line(end - Vector2(16, 0), end + Vector2(16, 0), Look.GATE, 6.0)
