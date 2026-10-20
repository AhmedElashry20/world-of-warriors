class_name FpsMovement
extends RefCounted
## Movement rules for the online range, shared by the server simulation and client prediction.
## Pure functions: the same state and input give the same velocity on every machine, so the
## client's prediction matches the server until something else (a collision, lost input) differs.
## Survival effects (stamina, needs, injury, terrain, wind) are not applied here yet.

const ACCEL_GROUND := 12.0
const ACCEL_AIR := 2.5


## Sprint only counts while moving mostly forward and not shooting or aiming, as in most shooters.
static func is_sprinting(input: NetInput) -> bool:
	return input.has(NetInput.SPRINT) and input.move.y < -0.5 and not input.has(NetInput.CROUCH) \
		and not input.has(NetInput.FIRE) and not input.has(NetInput.AIM)


## `ads_factor` slows the player while aiming down sights (from the held weapon).
static func wish_speed(input: NetInput, cfg: BalanceConfig, ads_factor: float = 1.0) -> float:
	var aim := ads_factor if input.has(NetInput.AIM) else 1.0
	if input.has(NetInput.CROUCH):
		return cfg.crouch_speed * aim
	if input.has(NetInput.WALK):
		return cfg.walk_speed * aim
	if is_sprinting(input):
		return cfg.sprint_speed
	return cfg.run_speed * aim


static func wish_dir(input: NetInput) -> Vector3:
	var d := Basis(Vector3.UP, input.yaw) * Vector3(input.move.x, 0.0, input.move.y)
	return d.limit_length(1.0)


static func step_velocity(vel: Vector3, input: NetInput, on_floor: bool, dt: float, cfg: BalanceConfig, gravity: float, ads_factor: float = 1.0) -> Vector3:
	var target := wish_dir(input) * wish_speed(input, cfg, ads_factor)
	var k := 1.0 - exp(-(ACCEL_GROUND if on_floor else ACCEL_AIR) * dt)
	var out := Vector3(lerpf(vel.x, target.x, k), vel.y, lerpf(vel.z, target.z, k))
	if on_floor:
		out.y = cfg.jump_velocity if input.has(NetInput.JUMP) and not input.has(NetInput.CROUCH) else minf(out.y, 0.0)
	else:
		out.y -= gravity * dt
	return out
