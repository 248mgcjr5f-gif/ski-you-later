extends Node3D
## Close-ups of the racer for checking the model:
## godot --path . res://tests/racer_view.tscn -- out=/tmp/racer


func _ready() -> void:
	var out := "/tmp/racer"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.trim_prefix("out=")
	var mood: TrackMood = load("res://race/race.tscn").instantiate().get_node("Mood")
	mood.get_parent().remove_child(mood)
	mood.owner = null
	add_child(mood)
	mood.apply(Game.TRACKS[0] if "TRACKS" in Game else load("res://data/tracks/01_larkspur_valley.tres"))
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	plane.material = TrackProps._material(Color(0.86, 0.9, 0.96), 0.85)
	ground.mesh = plane
	add_child(ground)
	var camera := Camera3D.new()
	camera.fov = 26.0
	add_child(camera)
	var racer := SkierVisual.new()
	add_child(racer)
	racer.build(Color("ff5a1f"), 7)
	# Name: lean, tuck, camera offset, look-at point.
	var shots := {
		"back": [0.0, 0.3, Vector3(1.4, 1.6, 4.6), Vector3(0, 0.78, 0)],
		"front": [0.0, 0.0, Vector3(-2.0, 1.2, -4.4), Vector3(0, 0.8, 0)],
		"tuck": [0.0, 1.0, Vector3(4.0, 1.0, -1.6), Vector3(0, 0.55, 0)],
		"carve": [0.6, 0.35, Vector3(1.0, 1.4, 4.6), Vector3(-0.2, 0.55, 0)],
		"head": [0.0, 0.2, Vector3(-0.55, 1.35, -1.25), Vector3(0, 1.16, -0.3)],
		"boot": [0.0, 0.2, Vector3(1.05, 0.42, -0.75), Vector3(0.12, 0.2, 0)],
		"glove": [0.0, 0.2, Vector3(1.0, 1.15, -1.1), Vector3(0.36, 0.92, -0.42)],
		"number": [0.0, 0.6, Vector3(0.35, 1.9, 1.35), Vector3(0, 0.95, 0.05)],
	}
	for shot: String in shots:
		var s: Array = shots[shot]
		racer.pose(s[0], s[1])
		camera.position = s[2]
		camera.look_at(s[3])
		for i in 3:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg("%s_%s.jpg" % [out, shot], 0.92)
	get_tree().quit()
