class_name SkiPhysics
## Shared by the player and the CPU skiers so both obey the same rules.

const GRAVITY := 9.81
const SNOW_FRICTION := 0.04
const DRAG_UPRIGHT := 0.0046  ## Terminal speed about 23 m/s on a 16 degree slope.
const DRAG_TUCK := 0.0024     ## Terminal speed about 31 m/s on the same slope.
const PUSH_ACCEL := 3.0       ## Skating push, only below PUSH_MAX_SPEED.
const PUSH_MAX_SPEED := 7.0
const LAUNCH_SPEED := 5.0     ## m/s from the jump out of the start hut.
const LAUNCH_ACCEL := 6.0     ## Skating flat out in the first seconds.
const LAUNCH_MAX_SPEED := 13.5
const LAUNCH_TIME := 3.2      ## Seconds of skating after the jump.
const BRAKE_DECEL := 7.0

const HOLD_UPRIGHT := 14.0    ## Sideways m/s² the edges carry on packed snow.
const HOLD_TUCK := 9.5        ## Crouched low you can't press the edges as hard.
const CARVE_COST := 0.9       ## m/s² lost in a clean turn at the limit.
const SKID_COST := 11.0       ## m/s² lost with the skis fully sideways.
const SKID_GRIP := 0.55       ## Share of the grip left once the skis slide.


## Deceleration (m/s²) from snow friction and air. tuck: 0 upright, 1 full tuck.
static func resistance(speed: float, tuck: float) -> float:
	var k := lerpf(DRAG_UPRIGHT, DRAG_TUCK, tuck)
	return SNOW_FRICTION * GRAVITY + k * speed * speed


## Push from skating and poling. since_start: seconds after GO.
static func push(speed: float, since_start: float) -> float:
	if since_start < LAUNCH_TIME and speed < LAUNCH_MAX_SPEED:
		return LAUNCH_ACCEL
	return PUSH_ACCEL if speed < PUSH_MAX_SPEED else 0.0


## Most sideways grip available. Past this the skis skid instead of carving.
static func hold(tuck: float, snow_grip: float) -> float:
	return lerpf(HOLD_UPRIGHT, HOLD_TUCK, tuck) * bite_of(snow_grip)


## Ice holds an edge less well than packed snow.
static func bite_of(snow_grip: float) -> float:
	return 0.4 + 0.6 * snow_grip


## Sliding skis hold less than carving ones. skid: radians between skis and path.
static func sliding(skid: float) -> float:
	return lerpf(1.0, SKID_GRIP, smoothstep(0.08, 0.4, absf(skid)))
