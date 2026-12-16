extends RefCounted
## Local presentation only. Pass the result through the existing collision sweep.
static func update(previous: float, falling: bool, canopy: bool, exit_fraction: float, dt: float) -> float:
	var t := clampf(exit_fraction,0.0,1.0)
	var target := 1.0
	var response := 10.0
	if canopy:
		target = 2.6
		response = 6.5
	elif falling:
		target = 2.0 + 2.0 * t * t * (3.0 - 2.0 * t)
		response = 9.0
	var value := lerpf(previous,target,1.0-exp(-response*clampf(dt,0.0,0.1)))
	return target if absf(value-target)<0.0001 else value
