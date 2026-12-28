extends SceneTree
## Turns the sculpted racer (json files written by tools/racer/bake.py) into a
## skinned mesh with levels of detail.
## godot --headless --path . -s tools/build_racer_mesh.gd -- <folder>


func _initialize() -> void:
	var folder: String = OS.get_cmdline_user_args()[0]
	var bones: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder + "/bones.json"))
	var mesh := ImporterMesh.new()
	for part: String in ["suit", "gear"]:
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("%s/%s.json" % [folder, part]))
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = _vec3(d.v)
		a[Mesh.ARRAY_NORMAL] = _vec3(d.n)
		a[Mesh.ARRAY_TANGENT] = PackedFloat32Array(d.tg)
		a[Mesh.ARRAY_TEX_UV] = _vec2(d.uv)
		if d.has("uv2"):
			a[Mesh.ARRAY_TEX_UV2] = _vec2(d.uv2)
		if d.has("face"):
			var colors := PackedColorArray()
			for f: float in d.face:
				colors.append(Color(f, 0, 0))
			a[Mesh.ARRAY_COLOR] = colors
		a[Mesh.ARRAY_BONES] = PackedInt32Array(d.bi)
		a[Mesh.ARRAY_WEIGHTS] = PackedFloat32Array(d.bw)
		a[Mesh.ARRAY_INDEX] = PackedInt32Array(d.t)
		mesh.add_surface(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, null, part)
	mesh.generate_lods(60.0, 25.0, [])
	for s in mesh.get_surface_count():
		var sizes := []
		for l in mesh.get_surface_lod_count(s):
			sizes.append(mesh.get_surface_lod_indices(s, l).size() / 3)
		print(mesh.get_surface_name(s), " lods ", sizes)
	print(ResourceSaver.save(mesh.get_mesh(), "res://assets/skier/racer.res", ResourceSaver.FLAG_COMPRESS))
	quit()


func _vec3(f: Array) -> PackedVector3Array:
	return PackedFloat32Array(f).to_byte_array().to_vector3_array()


func _vec2(f: Array) -> PackedVector2Array:
	return PackedFloat32Array(f).to_byte_array().to_vector2_array()
