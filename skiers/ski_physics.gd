class_name SkiPhysics
## Shared by the player and the CPU skiers so both obey the same rules.

const GRAVITY := 9.81
const SNOW_FRICTION := 0.04
const DRAG_UPRIGHT := 0.0046  ## Terminal speed about 23 m/s on a 16 degree slope.
const DRAG_TUCK := 0.0024     ## Terminal speed about 31 m/s on the same slope.
const PUSH_ACCEL := 3.0       ## Skating push, only below PUSH_MAX_SPEED.
const PUSH_MAX_SPEED := 7.0
const BRAKE_DECEL := 7.0


## Deceleration (m/s²) from snow friction and air. tuck: 0 upright, 1 full tuck.
static func resistance(speed: float, tuck: float) -> float:
	var k := lerpf(DRAG_UPRIGHT, DRAG_TUCK, tuck)
	return SNOW_FRICTION * GRAVITY + k * speed * speed
