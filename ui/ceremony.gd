extends Node3D
## The end of a competition: the first three on the podium in the finish area,
## the cup you won, and the final standings.

signal loading(share: float)
signal built

const BLOCKS: Array[Vector3] = [Vector3(0.0, 0.85, 0.0), Vector3(-1.75, 0.55, 0.0), Vector3(1.75, 0.35, 0.0)]
const PAST_FINISH := 13.0         ## Metres beyond the finish line.

@onready var track: Track = $Track
@onready var mood: TrackMood = $Mood

var _camera := Camera3D.new()
var _cup: MeshInstance3D
var _stage := Node3D.new()
var _racers: Array[SkierVisual] = []
var _motion := SkierVisual.Motion.new()
var _time := 0.0
var _place := 0


func _ready() -> void:
	set_process(false)
	_place = Game.session.player_place()
	get_viewport().disable_3d = true
	await track.build(Game.current_track(), func(share: float) -> void: loading.emit(share))
	mood.apply(track.data, track)
	_build_stage()
	mood.follow(_camera)
	get_viewport().disable_3d = false
	for i in 3:
		await get_tree().process_frame
	set_process(true)
	_build_screen()
	if _place >= 1 and _place <= 3:
		var cheer := RaceAudio.new()
		add_child(cheer)
		cheer.play_finish()
	built.emit()


func _build_stage() -> void:
	var s := track.finish_progress + PAST_FINISH
	add_child(_stage)
	_stage.position = track.point_at(s)
	# Everybody looks down the valley, into the camera.
	var ahead := track.point_at(s + 5.0) - _stage.position
	_stage.rotation.y = atan2(-ahead.x, -ahead.z)
	var table := Game.session.standings()
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.93, 0.95, 0.97)
	white.roughness = 0.5
	for i in 3:
		var block := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(1.7, BLOCKS[i].y + 0.6, 1.5)
		block.mesh = box
		block.material_override = white
		block.position = BLOCKS[i] * Vector3(1, 0, 1) + Vector3.UP * (BLOCKS[i].y - box.size.y * 0.5)
		_stage.add_child(block)
		var number := Label3D.new()
		number.text = str(i + 1)
		number.font = Look.TITLE_FONT
		number.font_size = 160
		number.pixel_size = 0.0032
		number.outline_size = 0
		number.modulate = Cup.METALS[i].darkened(0.1)
		number.position = Vector3(BLOCKS[i].x, BLOCKS[i].y - 0.24, -0.76)
		number.rotation.y = PI
		_stage.add_child(number)
		var row := table[i]
		var visual := SkierVisual.new()
		# A racer moves itself about its parent, so the parent stands on the block.
		var place := Node3D.new()
		place.position = BLOCKS[i]
		_stage.add_child(place)
		place.add_child(visual)
		visual.build(_suit_of(row), row.bib)
		if row.is_player:
			visual.dress(Game.player_colors)
		_racers.append(visual)
	if _place >= 1 and _place <= 3:
		_cup = Cup.build_mesh(_place)
		add_child(_cup)
		_stage.add_child(_confetti())
	# The low sun is behind them, so light their faces from the front.
	var lamp := SpotLight3D.new()
	lamp.light_color = Color(1.0, 0.95, 0.86)
	lamp.light_energy = 5.0
	lamp.spot_range = 16.0
	lamp.spot_angle = 40.0
	lamp.position = Vector3(2.5, 3.2, -6.5)
	_stage.add_child(lamp)
	lamp.look_at(_stage.to_global(Vector3(0.0, 1.4, 0.0)))
	_camera.fov = 48.0
	_camera.far = 6000.0
	add_child(_camera)
	_camera.make_current()
	_move_camera()


func _suit_of(row: Dictionary) -> Color:
	if row.is_player:
		return Game.player_colors[&"suit"]
	for r in Competitors.ROSTER:
		if r.name == row.name:
			return r.color
	return Color.WHITE


func _confetti() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var flake := QuadMesh.new()
	flake.size = Vector2(0.07, 0.11)
	var paper := StandardMaterial3D.new()
	paper.cull_mode = BaseMaterial3D.CULL_DISABLED
	paper.vertex_color_use_as_albedo = true
	flake.material = paper
	p.mesh = flake
	p.amount = 260
	p.lifetime = 6.0
	p.preprocess = 3.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(6.0, 0.4, 3.0)
	p.position = Vector3(0, 6.5, -1.0)
	p.direction = Vector3.DOWN
	p.spread = 40.0
	p.gravity = Vector3(0.0, -0.9, 0.0)
	p.damping_min = 0.4
	p.damping_max = 1.0
	p.particle_flag_rotate_y = true
	p.angular_velocity_min = -300.0
	p.angular_velocity_max = 300.0
	p.angle_max = 360.0
	var colors := Gradient.new()
	colors.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	colors.offsets = PackedFloat32Array([0.0, 0.3, 0.6, 0.8])
	colors.colors = PackedColorArray([Look.GATE, Cup.METALS[_place - 1], Look.SNOW, Look.DYE])
	p.color_initial_ramp = colors
	return p


func _process(delta: float) -> void:
	_time += delta
	track.props.update_crowds(PackedFloat32Array([track.finish_progress]), delta)
	for i in _racers.size():
		# The winner cannot stand still.
		var bounce := absf(sin(_time * 3.4)) if i == 0 else absf(sin(_time * 2.2 + i)) * 0.4
		_motion.tuck = -0.05
		_motion.crouch = 0.35 * (1.0 - bounce)
		_motion.lean = 0.05 * sin(_time * 1.7 + i * 2.0)
		_motion.cheer = 1.0 if i == 0 else smoothstep(-0.2, 0.5, sin(_time * 0.8 + i * 2.0))
		_motion.look = 0.25 * sin(_time * 0.9 + i)
		_racers[i].animate(delta, _motion)
	_move_camera()


func _move_camera() -> void:
	var angle := sin(_time * 0.18) * 0.16 + 0.12
	var narrow := Settings.narrow
	var far := 14.0 if narrow else 7.2
	# The text needs the left side, or the lower half on a phone held upright.
	var from := Vector3(sin(angle) * far, 1.5, -cos(angle) * far)
	_camera.position = _stage.to_global(from)
	var ground := track.height_at(_camera.position.x, _camera.position.z)
	_camera.position.y = maxf(_camera.position.y, ground + 0.7)
	_camera.look_at(_stage.to_global(Vector3(0.0, -2.1, 0.0) if narrow else Vector3(2.4, 1.35, 0.0)))
	if _cup:
		var spot := Vector3(0.36, -0.24, -3.0) if narrow else Vector3(0.10, -1.14, -3.0)
		_cup.global_position = _camera.to_global(spot)
		_cup.scale = Vector3.ONE * (0.42 if narrow else 0.66)
		_cup.rotation = Vector3(0.0, _time * 0.9, 0.0)


func _build_screen() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(root)
	_fill_screen(root)
	Settings.layout_changed.connect(_fill_screen.bind(root))


func _fill_screen(root: Control) -> void:
	for child in root.get_children():
		root.remove_child(child)
		child.queue_free()
	root.add_child(Look.shade(0.92))
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	var height := root.get_viewport_rect().size.y
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 26 if height < 800.0 or Settings.narrow else 48)
	root.add_child(margin)
	var rows := Look.rows(8)
	rows.alignment = BoxContainer.ALIGNMENT_END if Settings.narrow else BoxContainer.ALIGNMENT_CENTER
	rows.size_flags_horizontal = Control.SIZE_FILL if Settings.narrow else Control.SIZE_SHRINK_BEGIN
	rows.custom_minimum_size.x = 0.0 if Settings.narrow else 680.0
	margin.add_child(rows)
	var winner: Dictionary = Game.session.standings()[0]
	var line := "%s takes the cup with %d points" % [winner.name, winner.points]
	var heading := "%s overall" % Look.ordinal(_place)
	match _place:
		1:
			heading = "Champion"
			line = "The gold cup is yours, with %d points" % winner.points
		2: line = "The silver cup is yours. " + line
		3: line = "The bronze cup is yours. " + line
	var top := Look.rows(-8)
	rows.add_child(top)
	top.add_child(Look.title(heading, 68 if height < 800.0 else 110, Cup.METALS[_place - 1] if _place <= 3 else Look.SNOW))
	top.add_child(Look.body(line, 26, Look.SNOW))
	ResultsPanel.points_table(rows, clampf((height - 330.0) / 12.0 - 3.0, 29.0, 38.0))
	rows.add_child(Look.gap(6.0))
	var buttons := Look.columns(10)
	rows.add_child(buttons)
	var menu := Look.button("Main menu", Game.go_to_menu, true, 30)
	buttons.add_child(menu)
	buttons.add_child(Look.button("New competition", Game.play_competition, false, 26))
	Look.focus(menu)
