extends Node3D
## Films the racer through a made-up run, as a sheet of small pictures, to
## judge the movement without playing: start, two turns, bumps, a jump, a
## landing, braking, cheering and a fall.
## godot --path . --resolution 480x480 res://tests/motion_view.tscn -- out=/tmp/motion.jpg from=0 every=8

const COLUMNS := 10
const ROWS := 6

var _root := Node3D.new()
var _speed := 0.0
var _height := 0.0
var _rise := 0.0


func _ready() -> void:
	var args := {"out": "/tmp/motion.jpg", "from": "0", "every": "8", "side": "0"}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	var mood: TrackMood = load("res://race/race.tscn").instantiate().get_node("Mood")
	mood.get_parent().remove_child(mood)
	mood.owner = null
	add_child(mood)
	mood.apply(load(Game.TRACK_PATHS[0]))
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.8, 0.84, 0.9)
	plane.material = white
	ground.mesh = plane
	add_child(ground)
	add_child(_root)
	var racer := SkierVisual.new()
	_root.add_child(racer)
	racer.build(Color("ff5a1f"), 8)
	var camera := Camera3D.new()
	camera.fov = 30.0
	add_child(camera)
	var sheet := Image.create(240 * COLUMNS, 240 * ROWS, false, Image.FORMAT_RGB8)
	var shot := 0
	var tick := 0
	while shot < COLUMNS * ROWS:
		_play(racer, tick / 60.0)
		ground.position = Vector3(_root.position.x, 0.0, _root.position.z)
		if tick >= int(args.from) and (tick - int(args.from)) % int(args.every) == 0:
			var offset := Vector3(1.6, 1.3, 4.6) if args.side == "0" else Vector3(4.8, 1.0, -0.6)
			camera.position = _root.position * Vector3(1, 0, 1) + offset
			camera.look_at(_root.position * Vector3(1, 0, 1) + Vector3(0.0, 0.9, 0.0))
			await RenderingServer.frame_post_draw
			var picture := get_viewport().get_texture().get_image()
			picture.convert(Image.FORMAT_RGB8)
			picture.resize(240, 240, Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(picture, Rect2i(0, 0, 240, 240), Vector2i(shot % COLUMNS, shot / COLUMNS) * 240)
			shot += 1
		tick += 1
	sheet.save_jpg(args.out, 0.9)
	get_tree().quit()


func _play(racer: SkierVisual, t: float) -> void:
	const D := 1.0 / 60.0
	var m := SkierVisual.Motion.new()
	_speed = move_toward(_speed, 25.0 if t < 6.0 else 0.0, D * (12.0 if t < 6.0 else 9.0))
	m.speed = _speed
	if t > 8.5:
		racer.tumble(D, maxf(18.0 - (t - 8.5) * 10.0, 0.0))
		return
	var load := 9.0 * sin((t - 1.0) * 2.6) if t > 1.0 and t < 3.4 else 0.0
	m.lean = SkierVisual.lean_for(load)
	m.look = 0.5 * sin((t - 0.6) * 2.6) if t > 1.0 and t < 3.4 else 0.0
	m.tuck = 1.0 if t > 3.6 and t < 5.2 else 0.0
	# A jump from 4.4 s, about a second long.
	if t > 4.4 and t < 4.4 + D * 1.5:
		_rise = 4.6
	if _height > 0.0 or _rise > 0.0:
		m.air = true
		_height += _rise * D
		_rise -= 9.8 * D
		if _height <= 0.0:
			_height = 0.0
			_rise = 0.0
	m.crouch = clampf(1.0 - (t - 5.36) * 2.5, 0.0, 0.5) if t > 5.36 else 0.0
	m.brake = smoothstep(6.0, 6.4, t)
	m.cheer = smoothstep(7.2, 7.7, t)
	_root.position += Vector3(-sin(m.look * 0.4), 0.0, -1.0) * _speed * D
	_root.position.y = _height + 0.02 * sin(t * 21.0) * float(t > 3.4 and t < 4.4)
	racer.animate(D, m)
