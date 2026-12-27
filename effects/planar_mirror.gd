class_name PlanarMirror
extends MeshInstance3D
## Planar reflection for ONE flat, horizontal surface (the frozen lake).
## A second camera, mirrored through the plane, renders into a SubViewport and
## the ice shader samples that image. This renders the scene a second time, so
## it only runs while the lake is near and on screen.

const MIRROR_SHADER := preload("res://shaders/ice_mirror.gdshader")

@export_range(0.1, 1.0) var resolution_scale := 0.5
@export var active_distance := 260.0
## Render layers the mirror camera draws. Layer 20 is reserved for "never
## reflect me" objects, including the mirror itself.
@export_flags_3d_render var reflected_layers := 0x7FFFF

var _viewport: SubViewport
var _camera: Camera3D
var _material: ShaderMaterial


func setup(size: Vector2) -> void:
	var plane := PlaneMesh.new()
	plane.size = size
	mesh = plane
	layers = 1 << 19
	_viewport = SubViewport.new()
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_viewport.positional_shadow_atlas_size = 0
	_viewport.msaa_3d = Viewport.MSAA_DISABLED
	add_child(_viewport)
	_camera = Camera3D.new()
	_camera.cull_mask = reflected_layers
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_viewport.add_child(_camera)
	_camera.make_current()
	_material = ShaderMaterial.new()
	_material.shader = MIRROR_SHADER
	_material.set_shader_parameter(&"reflection", _viewport.get_texture())
	_material.set_shader_parameter(&"detail_normal", Track._noise_texture(0.02, true))
	material_override = _material
	# Run after the chase camera has moved this frame.
	process_priority = 100


func _process(_delta: float) -> void:
	var main := get_viewport().get_camera_3d()
	if main == null or _viewport == null:
		return
	var from := main.global_position
	var height := from.y - global_position.y
	var near := from.distance_to(global_position) < active_distance and height > 0.05
	_viewport.render_target_update_mode = \
			SubViewport.UPDATE_ALWAYS if near else SubViewport.UPDATE_DISABLED
	_material.set_shader_parameter(&"mirror_on", 1.0 if near else 0.0)
	if not near:
		return
	var target_size := Vector2i(Vector2(get_viewport().get_visible_rect().size) * resolution_scale)
	if _viewport.size != target_size:
		_viewport.size = target_size
	# Mirror the camera position, forward and up through the horizontal plane.
	var b := main.global_transform.basis
	var forward := _flip(-b.z)
	var up := _flip(b.y)
	var eye := Vector3(from.x, from.y - 2.0 * height, from.z)
	_camera.look_at_from_position(eye, eye + forward, up)
	_camera.fov = main.fov
	_camera.near = main.near
	_camera.far = 1500.0


static func _flip(v: Vector3) -> Vector3:
	return Vector3(v.x, -v.y, v.z)
