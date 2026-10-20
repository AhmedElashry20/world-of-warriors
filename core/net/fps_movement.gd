class_name FpsMovement
extends RefCounted
## Movement rules for the online range, shared by the server simulation and client prediction.
## Pure functions: the same state and input give the same velocity on every machine, so the
## client's prediction matches the server until something else (a collision, lost input) differs.
## Survival effects (stamina, needs, injury, terrain, wind) are not applied here yet.

const ACCEL_GROUND := 12.0
const ACCEL_AIR := 2.5


static func wish_speed(input: NetInput, cfg: BalanceConfig) -> float:
	if input.has(NetInput.CROUCH):
		return cfg.crouch_speed
	if input.has(NetInput.WALK):
		return cfg.walk_speed
	# Sprint only counts while moving mostly forward, as in most shooters.
	if input.has(NetInput.SPRINT) and input.move.y < -0.5:
		return cfg.sprint_speed
	return cfg.run_speed


static func wish_dir(input: NetInput) -> Vector3:
	var d := Basis(Vector3.UP, input.yaw) * Vector3(input.move.x, 0.0, input.move.y)
	return d.limit_length(1.0)


static func step_velocity(vel: Vector3, input: NetInput, on_floor: bool, dt: float, cfg: BalanceConfig, gravity: float) -> Vector3:
	var target := wish_dir(input) * wish_speed(input, cfg)
	var k := 1.0 - exp(-(ACCEL_GROUND if on_floor else ACCEL_AIR) * dt)
	var out := Vector3(lerpf(vel.x, target.x, k), vel.y, lerpf(vel.z, target.z, k))
	if on_floor:
		out.y = cfg.jump_velocity if input.has(NetInput.JUMP) and not input.has(NetInput.CROUCH) else minf(out.y, 0.0)
	else:
		out.y -= gravity * dt
	return out
