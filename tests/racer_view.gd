extends Node3D
## Close-ups of the racer for checking the model:
## godot --path . res://tests/racer_view.tscn -- out=/tmp/racer
## Add off=ao,soft,scatter,hdr to switch effects off and compare, only=head,boot
## to take fewer pictures, and track=0..6 for another sky.


func _ready() -> void:
	var out := "/tmp/racer"
	var off := ""
	var only := ""
	var track := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.trim_prefix("out=")
		elif a.begins_with("off="):
			off = a.trim_prefix("off=")
		elif a.begins_with("only="):
			only = a.trim_prefix("only=")
		elif a.begins_with("track="):
			track = int(a.trim_prefix("track="))
	var mood: TrackMood = load("res://race/race.tscn").instantiate().get_node("Mood")
	mood.get_parent().remove_child(mood)
	mood.owner = null
	add_child(mood)
	var data: TrackData = load(Game.TRACK_PATHS[track])
	mood.apply(data)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	plane.material = Track.snow_material(data)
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
		"deep": [0.95, 0.2, Vector3(1.0, 1.1, 5.0), Vector3(-0.35, 0.5, 0)],
		"deepfront": [0.95, 0.2, Vector3(-2.2, 0.8, -4.6), Vector3(-0.35, 0.5, 0)],
		"head": [0.0, 0.2, Vector3(-0.55, 1.35, -1.25), Vector3(0, 1.16, -0.3)],
		"boot": [0.0, 0.2, Vector3(1.05, 0.42, -0.75), Vector3(0.12, 0.2, 0)],
		"glove": [0.0, 0.2, Vector3(1.0, 1.15, -1.1), Vector3(0.36, 0.92, -0.42)],
		"number": [0.0, 0.6, Vector3(0.35, 1.9, 1.35), Vector3(0, 0.95, 0.05)],
		"sky": [0.0, 0.3, Vector3(0.0, 1.2, -4.0), Vector3(0, 2.6, 0)],
	}
	if off.contains("ao"):
		mood.world.environment.ssao_enabled = false
	if off.contains("soft"):
		mood.sun.light_angular_distance = 0.0
		mood.sun.shadow_blur = 0.0
	if off.contains("scatter"):
		(plane.material as ShaderMaterial).set_shader_parameter(&"scatter", 0.0)
		for body: MeshInstance3D in racer.find_children("*", "MeshInstance3D", true, false):
			(body.get_surface_override_material(1) as ShaderMaterial).set_shader_parameter(&"scatter", 0.0)
	if off.contains("hdr"):
		(mood.world.environment.sky.sky_material as ShaderMaterial).set_shader_parameter(&"highlights", 0.0)
	for i in 8:
		await get_tree().process_frame  # Noise textures are made on another thread.
	for shot: String in shots:
		if only and not shot in only.split(","):
			continue
		var s: Array = shots[shot]
		racer.pose(s[0], s[1])
		camera.position = s[2]
		camera.look_at(s[3])
		for i in 3:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg("%s_%s.jpg" % [out, shot], 0.92)
	get_tree().quit()
