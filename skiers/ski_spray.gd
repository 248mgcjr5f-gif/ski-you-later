class_name SkiSpray
extends GPUParticles3D
## Snow thrown up by the skis. Hardly any when gliding, a tall plume to the
## outside of the turn when the edges are loaded or the skis slide.

const AT_REST := Vector3(0.0, 0.6, 1.0)


## side_load: m/s², positive when turning left. slip: m/s sideways.
func throw(side_load: float, slip: float, speed: float, on_snow: bool) -> void:
	var carving := clampf(absf(side_load) / SkiPhysics.HOLD_UPRIGHT, 0.0, 1.0) * clampf(speed / 24.0, 0.0, 1.0)
	var effort := maxf(carving * carving, clampf(slip / 6.0, 0.0, 1.0))
	amount_ratio = clampf(0.05 * minf(speed / 20.0, 1.0) + effort, 0.0, 1.0) if on_snow else 0.0
	var outside := signf(side_load) * effort
	position.x = outside * 0.35
	var material := process_material as ParticleProcessMaterial
	material.direction = AT_REST + Vector3(outside * 1.3, effort * 0.7, 0.0)
	material.initial_velocity_max = 3.0 + effort * 7.0
	material.scale_max = 1.2 + effort * 2.0
