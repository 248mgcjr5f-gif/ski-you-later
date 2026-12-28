class_name SpeedFlecks
extends GPUParticles3D
## Loose snow hanging in the air that rushes past the camera. It does not move
## itself: the skier flies through it, which is what makes speed readable.

const AHEAD := 24.0


func _ready() -> void:
	amount = 220
	lifetime = 1.3
	local_coords = false
	amount_ratio = 0.0
	visibility_aabb = AABB(Vector3(-40, -40, -60), Vector3(80, 80, 120))
	var drift := ParticleProcessMaterial.new()
	drift.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	drift.emission_box_extents = Vector3(9.0, 3.2, 14.0)
	drift.direction = Vector3(0.3, 0.2, 0.0)
	drift.initial_velocity_max = 0.8
	drift.gravity = Vector3.ZERO
	drift.scale_min = 0.5
	drift.scale_max = 1.6
	process_material = drift
	var snow := StandardMaterial3D.new()
	snow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	snow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	snow.albedo_color = Color(0.96, 0.98, 1.0, 0.5)
	var streak := BoxMesh.new()  # Long along the direction of travel.
	streak.size = Vector3(0.014, 0.014, 0.5)
	streak.material = snow
	draw_pass_1 = streak


## rush: 0..1 from the chase camera.
func follow(skier: PlayerSkier, rush: float) -> void:
	amount_ratio = rush * rush
	var way := skier.velocity.normalized() if skier.speed > 3.0 else -skier.basis.z
	if absf(way.y) < 0.95:
		global_transform = Transform3D(Basis.looking_at(way), skier.global_position + way * AHEAD + Vector3.UP * 2.0)
