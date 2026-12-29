extends Node3D
## Every surface with a depth map, up close, for checking and tuning:
## godot --path . res://tests/depth_view.tscn -- out=/tmp/depth
## Add steps=0 to switch the depth off and compare, track=0..6 for another rock
## and sky, and only=snow,wall to take fewer pictures.


func _ready() -> void:
	var args := {"out": "/tmp/depth", "steps": "14", "track": "0", "only": ""}
	for a in OS.get_cmdline_user_args():
		args[a.get_slice("=", 0)] = a.get_slice("=", 1)
	var mood: TrackMood = load("res://race/race.tscn").instantiate().get_node("Mood")
	mood.get_parent().remove_child(mood)
	mood.owner = null
	add_child(mood)
	var data: TrackData = load(Game.TRACK_PATHS[int(args.track)])
	mood.apply(data)
	RenderingServer.global_shader_parameter_set(&"relief_steps", int(args.steps))

	var piste := PlaneMesh.new()
	piste.size = Vector2(80, 80)
	piste.subdivide_width = 1
	_show(piste, Track.snow_material(data), Vector3.ZERO)
	var wild := Track.snow_material(data)
	wild.set_shader_parameter(&"use_piste_mask", 0.0)
	var field := PlaneMesh.new()
	field.size = Vector2(40, 30)
	_show(field, wild, Vector3(-24, 0.02, 14))
	var cliff := BoxMesh.new()
	cliff.size = Vector3(9, 6, 1)
	_show(cliff, wild, Vector3(-12, 3, 0))
	var boards := BoxMesh.new()
	boards.size = Vector3(4, 4, 4)
	_show(boards, TrackProps._building(TrackProps.Pattern.BOARDS, Color(0.36, 0.21, 0.11), 0.07), Vector3(8, 2, 0))
	_show(boards, TrackProps._building(TrackProps.Pattern.STONE, Color(0.72, 0.7, 0.66), 0.09), Vector3(14, 2, 0))
	var roof := PrismMesh.new()
	roof.size = Vector3(5, 2, 5)
	_show(roof, TrackProps._building(TrackProps.Pattern.SHINGLES, Color(0.24, 0.26, 0.31), 0.05), Vector3(14, 5, 0))
	var post := CylinderMesh.new()
	post.top_radius = 0.3
	post.bottom_radius = 0.3
	post.height = 5.0
	_show(post, TrackProps._building(TrackProps.Pattern.BOARDS, Color(0.2, 0.12, 0.09), 0.04, 0.3), Vector3(5, 2.5, 1))
	_show(TrackProps._fir_mesh(0), null, Vector3(22, 0, 0))
	_show(TrackProps._birch_mesh(3), null, Vector3(27, 0, 0))

	var camera := Camera3D.new()
	camera.fov = 45.0
	add_child(camera)
	# Name: camera, look-at point.
	var shots := {
		"snow": [Vector3(0, 1.5, 16), Vector3(0, 0, 12)],
		"wild": [Vector3(-14, 1.8, 18), Vector3(-15, 0, 12)],
		"cliff": [Vector3(-8.5, 1.8, 5), Vector3(-11.5, 2.4, 0.5)],
		"wall": [Vector3(5.6, 2.0, 5), Vector3(8, 1.9, 2)],
		"stone": [Vector3(11.5, 2.0, 5.5), Vector3(14, 3.4, 2)],
		"fir": [Vector3(19, 2.5, 9), Vector3(22, 3.8, 0)],
		"birch": [Vector3(26, 1.6, 3), Vector3(27, 1.8, 0)],
	}
	for shot: String in shots:
		if args.only != "" and not shot in (args.only as String).split(","):
			continue
		camera.look_at_from_position(shots[shot][0], shots[shot][1])
		for i in 6:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg("%s_%s.jpg" % [args.out, shot], 0.92)
	get_tree().quit()


func _show(mesh: Mesh, material: Material, at: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = at
	add_child(mi)
