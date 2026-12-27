class_name Track
extends Node3D
## Builds a playable course from a TrackData resource and answers questions
## about it: how far along is this point, how high is the snow, what is ahead.
## The course always runs towards -Z, so "d" below means -z in metres.

const START_PAD := 40.0
const RUNOUT := 160.0
const ROW_STEP := 2.0
const CHUNK_ROWS := 60
const HILLSIDE := 80.0          ## Terrain beyond each piste edge.
const LAYER_TERRAIN := 1
const LAYER_HAZARD := 2
const SNOW_SHADER := preload("res://shaders/snow.gdshader")

var data: TrackData
var curve := Curve3D.new()      ## Centreline, lying on the snow.
var start_progress := 0.0
var finish_progress := 0.0
## Each hazard is {s: progress, lane: metres right of centre, radius: metres}.
var hazards: Array[Dictionary] = []

var jump_marks := PackedFloat32Array()  ## Progress of each jump lip.
var props: TrackProps
var landmarks: Landmarks

var _noise := FastNoiseLite.new()
var _base := PackedFloat32Array()  # Centreline height per metre of d.


func build(track_data: TrackData) -> void:
	data = track_data
	_noise.seed = data.terrain_seed
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 0.02
	_noise.fractal_octaves = 3
	_build_profile()
	_build_curve()
	_build_terrain()
	props = TrackProps.new()
	props.name = "Props"
	add_child(props)
	props.build(self)
	landmarks = Landmarks.new()
	landmarks.name = "Landmarks"
	add_child(landmarks)
	landmarks.build(self)


# --- Questions other systems ask -------------------------------------------

func progress_of(world_pos: Vector3) -> float:
	return curve.get_closest_offset(to_local(world_pos))


func direction_at(s: float) -> Vector3:
	var a := curve.sample_baked(clampf(s - 3.0, 0.0, curve.get_baked_length()))
	var b := curve.sample_baked(clampf(s + 3.0, 0.0, curve.get_baked_length()))
	return (b - a).normalized()


func right_at(s: float) -> Vector3:
	return direction_at(s).cross(Vector3.UP).normalized()


## Point on the snow, lane metres to the right of the centreline.
func point_at(s: float, lane := 0.0) -> Vector3:
	var p := curve.sample_baked(s) + right_at(s) * lane
	p.y = height_at(p.x, p.z)
	return p


func lane_of(world_pos: Vector3, s: float) -> float:
	return (to_local(world_pos) - curve.sample_baked(s)).dot(right_at(s))


## A lane near the centre with no hazard in the next 40 m. Used for resets.
func clear_lane(s: float) -> float:
	for lane: float in [0.0, 4.0, -4.0, 7.0, -7.0]:
		var blocked := hazards.any(func(h: Dictionary) -> bool:
			return h.s > s - 3.0 and h.s < s + 40.0 and absf(h.lane - lane) < h.radius + 1.5)
		if not blocked:
			return lane
	return 0.0


## Sine of the downhill angle. Positive means going down.
func grade_at(s: float) -> float:
	return -direction_at(s).y


## 1 / turn radius, looking a little ahead. Used by CPU skiers to pick a speed.
func curvature_at(s: float) -> float:
	var a := direction_at(s - 12.0)
	var b := direction_at(s + 12.0)
	return Vector2(a.x, a.z).angle_to(Vector2(b.x, b.z)) / 24.0


func normal_at(x: float, z: float) -> Vector3:
	const E := 1.0
	return Vector3(
		height_at(x - E, z) - height_at(x + E, z),
		2.0 * E,
		height_at(x, z - E) - height_at(x, z + E)).normalized()


## The one function that defines the terrain. Mesh, collision, props and CPU
## skiers all use it, so they can never disagree about where the snow is.
func height_at(x: float, z: float) -> float:
	var d := -z
	var u := x - center_x(d)
	var side := absf(u)
	var flat := smoothstep(data.length + 40.0, data.length - 20.0, d) * smoothstep(-5.0, 25.0, d)
	var h := _profile(d)
	h += _noise.get_noise_2d(x * 3.0, z * 3.0) * data.bump_height * flat
	var e := side - data.half_width
	if e > 0.0:
		var bank := data.bank_right if u > 0.0 else data.bank_left
		var rise := smoothstep(0.0, 55.0, e)
		h += bank * rise * 2.0
		h += _noise.get_noise_2d(x, z) * 9.0 * rise
		# Wind drifts: ridged noise, stretched along the slope.
		h += (1.0 - absf(_noise.get_noise_2d(x * 1.6 + 500.0, z * 0.5))) * 0.9 * smoothstep(2.0, 14.0, e)
		h += 0.35 * smoothstep(0.0, 3.0, e)  # Soft lip at the piste edge.
	return h


func center_x(d: float) -> float:
	var x := 0.0
	var fade := smoothstep(0.0, 120.0, d) * smoothstep(data.length + 60.0, data.length * 0.8, d)
	for i in data.bend_amplitudes.size():
		x += data.bend_amplitudes[i] * sin(TAU * d / data.bend_wavelengths[i] + i * 1.7)
	return x * fade


# --- Construction ----------------------------------------------------------

func _build_profile() -> void:
	var count := int(START_PAD + data.length + RUNOUT) + 2
	_base.resize(count)
	var y := 0.0
	var steep := tan(deg_to_rad(data.slope_deg))
	for i in count:
		var d := i - START_PAD
		var g := steep * (1.0 + data.slope_variation * sin(TAU * d / 380.0))
		g *= smoothstep(-6.0, 25.0, d) * smoothstep(data.length + 70.0, data.length - 30.0, d)
		_base[i] = y
		y -= g


func _profile(d: float) -> float:
	var f := clampf(d + START_PAD, 0.0, _base.size() - 1.001)
	var i := int(f)
	var h := lerpf(_base[i], _base[i + 1], f - i)
	for j in data.jumps:
		var t := d - j
		if t > -18.0 and t <= 0.0:
			h += data.jump_height * smoothstep(-18.0, 0.0, t)
		elif t > 0.0 and t < 6.0:
			h += data.jump_height * (1.0 - t / 6.0)
	return h


func _build_curve() -> void:
	curve.bake_interval = 1.0
	var d := -START_PAD
	while d <= data.length + RUNOUT:
		var x := center_x(d)
		curve.add_point(Vector3(x, _profile(d), -d))
		d += 6.0
	start_progress = curve.get_closest_offset(_on_center(0.0))
	finish_progress = curve.get_closest_offset(_on_center(data.length))
	# Progress follows the curve, so it is a little longer than d.
	for j in data.jumps:
		jump_marks.append(curve.get_closest_offset(_on_center(j)))


func _on_center(d: float) -> Vector3:
	return Vector3(center_x(d), _profile(d), -d)


func _build_terrain() -> void:
	var columns := _columns()
	var rows := int((START_PAD + data.length + RUNOUT) / ROW_STEP)
	var material := snow_material(data)
	material.set_shader_parameter(&"piste_half_width", data.half_width)
	material.set_shader_parameter(&"ice", clampf((1.0 - data.grip) * 2.0, 0.0, 1.0))
	material.set_shader_parameter(&"spindrift", data.spindrift)
	var row := 0
	while row < rows:
		var last := mini(row + CHUNK_ROWS, rows)
		_build_chunk(row, last, columns, material)
		row = last


## Fine columns on the piste, coarse ones on the hillside.
func _columns() -> PackedFloat32Array:
	var c := PackedFloat32Array()
	var hw := data.half_width
	var u := -hw - HILLSIDE
	while u < -hw - 0.01:
		c.append(u)
		u += 5.0
	u = -hw
	while u < hw - 0.01:
		c.append(u)
		u += 1.75
	u = hw
	while u <= hw + HILLSIDE + 0.01:
		c.append(u)
		u += 5.0
	return c


func _build_chunk(first: int, last: int, columns: PackedFloat32Array, material: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := columns.size()
	for r in range(first, last + 1):
		var d := r * ROW_STEP - START_PAD
		var cx := center_x(d)
		for u in columns:
			var x := cx + u
			var p := Vector3(x, height_at(x, -d), -d)
			st.set_normal(normal_at(p.x, p.z))
			st.set_uv(Vector2(u, d))
			# Red channel marks the groomed piste for the snow shader.
			st.set_color(Color(smoothstep(1.5, -0.5, absf(u) - data.half_width), 0, 0))
			st.add_vertex(p)
	for r in last - first:
		for c in w - 1:
			var a := r * w + c
			for i: int in [a, a + w, a + 1, a + 1, a + w, a + w + 1]:
				st.add_index(i)
	st.generate_tangents()
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.name = "Terrain%d" % first
	add_child(mi)
	var body := StaticBody3D.new()
	body.collision_layer = LAYER_TERRAIN
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	shape.shape = mesh.create_trimesh_shape()
	body.add_child(shape)
	mi.add_child(body)


## Snow over rock, for the ground and for anything made of stone.
static func snow_material(d: TrackData) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SNOW_SHADER
	m.set_shader_parameter(&"snow_tint", d.snow_tint)
	m.set_shader_parameter(&"rock_color", d.rock_color)
	m.set_shader_parameter(&"snow_detail", preload("res://assets/tex/snow.png"))
	m.set_shader_parameter(&"rock_detail_map", rock_texture(d))
	m.set_shader_parameter(&"variation", _noise_texture(0.008, false))
	return m


static func rock_texture(d: TrackData) -> Texture2D:
	return preload("res://assets/tex/strata.png") if d.layered_rock else preload("res://assets/tex/rock.png")


static func _noise_texture(frequency: float, as_normal: bool) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.frequency = frequency
	n.fractal_octaves = 4
	var t := NoiseTexture2D.new()
	t.width = 512
	t.height = 512
	t.seamless = true
	t.generate_mipmaps = true
	t.as_normal_map = as_normal
	t.bump_strength = 3.0
	t.noise = n
	return t
