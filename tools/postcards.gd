extends Node3D
## Takes the pictures for the menus and loading screens inside the game itself,
## so they always show the real courses. Run after changing how a course looks:
## godot --path . --resolution 1600x900 res://tools/postcards.tscn -- out=ui/art
## Add only=larkspur,hero to take fewer.

## Every picture: the course, the gate the racer is at, how much of a carve,
## and the camera in metres ahead of, right of and above the racer.
## aim: metres right and up of the racer where the middle of the picture is.
const PICTURES := {
	"larkspur": {"track": 0, "gate": 5, "camera": Vector3(-3.5, 1.5, 1.0), "aim": Vector2(-1.1, 1.35), "fov": 60.0},
	"birch": {"track": 1, "gate": 7, "camera": Vector3(-3.5, 1.5, 1.0), "aim": Vector2(-1.1, 1.35), "fov": 60.0},
	"mesa": {"track": 2, "gate": 6, "camera": Vector3(-3.5, 1.5, 1.0), "aim": Vector2(-1.1, 1.35), "fov": 60.0},
	"nordlys": {"track": 3, "gate": 6, "camera": Vector3(-3.5, 1.5, 1.0), "aim": Vector2(-1.1, 1.35), "fov": 60.0},
	"ash": {"track": 4, "spray": 0.12, "gate": 8, "camera": Vector3(-3.5, 1.5, 1.0), "aim": Vector2(-1.1, 1.35), "fov": 60.0},
	"viento": {"track": 5, "gate": 11, "camera": Vector3(-3.5, 1.5, 1.0), "aim": Vector2(-1.1, 1.35), "fov": 60.0},
	"parete": {"track": 6, "gate": 8, "camera": Vector3(-3.5, 1.5, 1.0), "aim": Vector2(-1.1, 1.35), "fov": 60.0},
	"single": {"track": 2, "gate": 8, "camera": Vector3(5.2, 2.2, 0.75), "aim": Vector2(-1.0, 0.9), "fov": 44.0},
	"trial": {"track": 5, "gate": 12, "camera": Vector3(3.0, 5.0, 0.9), "aim": Vector2(-1.0, 0.9), "fov": 40.0, "tuck": 1.0, "load": 0.5, "blur": 1.0, "past": 14.0},
	"competition": {"track": 0, "at_finish": -9.0, "camera": Vector3(-3.2, 1.3, 0.8), "aim": Vector2(-0.9, 1.7), "fov": 68.0, "tuck": 1.0, "load": 0.4},
}
const SPEED := 27.0

var _track: Track
var _shown := -1


func _ready() -> void:
	var out := "/tmp"
	var only := PackedStringArray()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.trim_prefix("out=")
		elif a.begins_with("only="):
			only = a.trim_prefix("only=").split(",")
	Settings.quality = Settings.Quality.HIGH
	Settings.apply()
	for picture: String in PICTURES:
		if only.is_empty() or picture in only:
			await _take(PICTURES[picture])
			get_viewport().get_texture().get_image().save_jpg("%s/%s.jpg" % [out, picture], 0.86)
			print("saved ", picture)
	get_tree().quit()


func _take(shot: Dictionary) -> void:
	for child in get_children():
		child.queue_free()
	await get_tree().process_frame
	get_viewport().disable_3d = true
	var race: Node3D = load("res://race/race.tscn").instantiate()
	race.set_script(null)  # Only its light, sky and blur are wanted here.
	for unwanted: String in ["Player", "ChaseCamera", "RaceManager", "RaceAudio", "Hud", "Results", "PauseMenu", "CpuSkiers"]:
		race.get_node(unwanted).free()
	add_child(race)
	_track = race.get_node("Track")
	var mood: TrackMood = race.get_node("Mood")
	await _track.build(Game.track(shot.track))
	mood.apply(_track.data, _track)

	var s: float = _track.finish_progress + float(shot.at_finish) if shot.has("at_finish") else _track.course.gates[shot.gate].s + float(shot.get("past", 0.5))
	var racer: CpuSkier = preload("res://skiers/cpu_skier.tscn").instantiate()
	add_child(racer)
	racer.visual.build(Color("ff5a1f"), Session.PLAYER_BIB)
	var load_side: float = shot.get("load", SPEED * SPEED * _track.course.bend_at(s) * 1.25)
	_stand(racer, s)
	racer.visual.pose(SkierVisual.lean_for(load_side), float(shot.get("tuck", 0.15)))
	var way := -racer.basis.z

	var camera := Camera3D.new()
	camera.fov = shot.fov
	camera.far = 6000.0
	add_child(camera)
	var from: Vector3 = shot.camera
	var side := signf(load_side) if shot.get("mirror", true) else 1.0
	var right := _track.right_at(s)
	var eye := _track.point_at(s + from.x, _track.lane_of(racer.position, s) + from.y * side)
	camera.position = eye + Vector3.UP * from.z
	var aim: Vector2 = shot.aim
	var sideways := (racer.position - camera.position).cross(Vector3.UP).normalized()
	camera.look_at(racer.position + sideways * aim.x + Vector3.UP * aim.y)
	camera.make_current()
	mood.follow(camera)
	if _track.data.floodlights:
		var lamp := SpotLight3D.new()
		lamp.light_energy = 7.0
		lamp.light_color = Color(1.0, 0.95, 0.86)
		lamp.spot_range = 30.0
		lamp.spot_angle = 34.0
		add_child(lamp)
		lamp.look_at_from_position(camera.position + Vector3.UP * 3.0, racer.position)
	get_viewport().disable_3d = false
	var blur: MotionBlur = race.get_node("SpeedBlur/Rect")
	# As if the camera flew along with the racer.
	blur.draw_for(_track, racer, camera, way * SPEED * float(shot.get("blur", 0.6)), Vector3.ZERO, 0.4)
	# Ski the last metres, so the snow hangs in the air behind the racer.
	const STEPS := 16
	for i in STEPS:
		_stand(racer, s - (STEPS - 1 - i) * SPEED * 0.05)
		racer.reset_physics_interpolation()
		racer.spray.throw(load_side * float(shot.get("spray", 0.45 if from.x < 0.0 else 0.8)), 0.0, SPEED, true)
		await get_tree().process_frame
	await RenderingServer.frame_post_draw


func _stand(racer: CpuSkier, s: float) -> void:
	racer.position = _track.point_at(s, _track.course.line_at(s))
	racer.look_at(_track.point_at(s + 3.0, _track.course.line_at(s + 3.0)))
