extends Node3D
## Pictures of the mist along a course, seen from the height of the race camera:
## godot --path . res://tests/fog_view.tscn -- track=4 at=300,700 out=/tmp/fog
## Add mist=0 to leave out all volumetric fog and compare, low=1 for the version
## that the browser and Low quality draw.


func _ready() -> void:
	var args := {"out": "/tmp/fog", "track": "0", "at": "150,500,900", "mist": "1", "low": "0"}
	for a in OS.get_cmdline_user_args():
		args[a.get_slice("=", 0)] = a.get_slice("=", 1)
	RenderingServer.render_loop_enabled = false
	Settings.quality = Settings.Quality.LOW if args.low == "1" else Settings.Quality.MEDIUM
	Settings.apply()
	var mood: TrackMood = load("res://race/race.tscn").instantiate().get_node("Mood")
	mood.get_parent().remove_child(mood)
	mood.owner = null
	add_child(mood)
	var track := Track.new()
	add_child(track)
	var data: TrackData = load(Game.TRACK_PATHS[int(args.track)]).duplicate()
	if args.mist == "0":
		data.mist_density = 0.0
		data.volumetric_density = 0.0
	await track.build(data)
	mood.apply(data, track)
	var camera := Camera3D.new()
	camera.fov = 68.0
	camera.far = 6000.0
	add_child(camera)
	RenderingServer.render_loop_enabled = true
	for at: String in (args.at as String).split(","):
		var s := track.start_progress + float(at)
		var from := track.point_at(s, track.course.line_at(s)) + Vector3.UP * 2.2
		var to := track.point_at(s + 22.0, track.course.line_at(s + 22.0)) + Vector3.UP * 1.4
		camera.look_at_from_position(from, to)
		for i in 12:  # The fog settles over several frames.
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg("%s_%s_%s.jpg" % [args.out, args.track, at], 0.92)
	get_tree().quit()
