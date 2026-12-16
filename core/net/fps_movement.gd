class_name FpsMovement
extends RefCounted
## Movement rules for the online range, shared by the server simulation and client prediction.
## Pure functions: the same state and input give the same velocity on every machine, so the
## client's prediction matches the server until something else (a collision, lost input) differs.
## The ground's surface and slope and an injury slow it (shares passed in by the body: surface_speed,
## slope_speed, BalanceConfig's injury); the body's stamina reads surface_stamina and slope_effort;
## the wind's share is wind_share (applied by the body when it is out in the open); needs are not.

const ACCEL_GROUND := 12.0
const ACCEL_AIR := 2.5
## Stances, as sent in snapshots and kept in the lag-compensation history.
const STAND := 0
const CROUCH := 1
const PRONE := 2
## Sliding from a sprint (a stance for the hit boxes only: the body lies back, feet first; the
## movement itself is the crouch's slide).
const SLIDE := 3
const PRONE_SPEED := 0.9
## Slide (crouch while sprinting): a short burst that bleeds off, then a crouch.
const SLIDE_TIME := 0.8
const SLIDE_BOOST := 1.15
## Exponential slowdown per second while sliding, and the speed where a slide ends.
const SLIDE_FRICTION := 1.6
const SLIDE_MIN_SPEED := 2.6
## Lean (Q/E): how fast the lean comes in and goes out, and how far the eye moves sideways.
const LEAN_RATE := 6.0
const LEAN_OFFSET := 0.35
## Vault/mantle: obstacle heights that can be climbed, and the time it takes.
const VAULT_MIN := 0.45
const VAULT_MAX := 1.35
const VAULT_TIME := 0.42
## Higher than VAULT_MAX and up to CLIMB_MAX, a jump catches the edge with the hands and pulls up
## onto it, slower.
const CLIMB_MAX := 2.2
const CLIMB_TIME := 0.85
## Over a low wall with nothing to stand on beyond (a roof's parapet): hands on the edge, the legs
## swung over, about as long as PUBG's vault (it was VAULT_TIME, 0.42 s: "the jump has no realism",
## the owner, Nov 1).
const VAULT_OVER_TIME := 0.75
## Diving through a window: how long it takes, the sill heights it works for, and the least
## head room over the sill.
const WINDOW_TIME := 0.75
const WINDOW_SILL_MIN := 0.7
const WINDOW_SILL_MAX := 1.4
const WINDOW_ROOM := 0.7
## How far ahead of the body centre an obstacle can be grabbed.
const VAULT_REACH := 1.2


## Sprint only counts while moving mostly forward and not shooting or aiming, as in most shooters.
static func is_sprinting(input: NetInput) -> bool:
	return input.has(NetInput.SPRINT) and input.move.y < -0.5 and not input.has(NetInput.CROUCH) \
		and not input.has(NetInput.PRONE) and not input.has(NetInput.FIRE) and not input.has(NetInput.AIM)


## `ads_factor` slows the player while aiming down sights (from the held weapon).
static func wish_speed(input: NetInput, cfg: BalanceConfig, ads_factor: float = 1.0) -> float:
	var aim := ads_factor if input.has(NetInput.AIM) else 1.0
	if input.has(NetInput.PRONE):
		return PRONE_SPEED
	if input.has(NetInput.CROUCH):
		return cfg.crouch_speed * aim
	if input.has(NetInput.WALK):
		return cfg.walk_speed * aim
	if is_sprinting(input):
		return cfg.sprint_speed
	return cfg.run_speed * aim


## The speed share of ground named `surface` ("road", "sand", ...; PROJECT_NOTES.md's numbers, in
## BalanceConfig.surfaces); 1 for one it does not know.
static func surface_speed(cfg: BalanceConfig, surface: String) -> float:
	return float((cfg.surfaces.get(surface, {}) as Dictionary).get("speed", 1.0))


## The speed share on ground of normal `n` going along `dir` (flat, any length; PROJECT_NOTES.md's slope
## rule, BalanceConfig): uphill -(grade x uphill_speed_penalty) down to -max_uphill_penalty,
## downhill +(grade x downhill_speed_per_grade) up to +downhill_speed_bonus; 1 standing or flat.
static func slope_speed(cfg: BalanceConfig, n: Vector3, dir: Vector3) -> float:
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length() < 0.01 or n.y < 0.2:
		return 1.0
	flat = flat.normalized()
	var grade := -(n.x * flat.x + n.z * flat.z) / n.y
	if grade > 0.0:
		return 1.0 - minf(grade * cfg.uphill_speed_penalty, cfg.max_uphill_penalty)
	return 1.0 + minf(-grade * cfg.downhill_speed_per_grade, cfg.downhill_speed_bonus)


## The stamina share of ground named `surface` (BalanceConfig.surfaces "stamina": sand costs 1.25 x
## the effort of a road, rock 1.15); 1 for one it does not know.
static func surface_stamina(cfg: BalanceConfig, surface: String) -> float:
	return float((cfg.surfaces.get(surface, {}) as Dictionary).get("stamina", 1.0))


## The extra effort of a climb on ground of normal `n` going along `dir` (PROJECT_NOTES.md's slope rule,
## Terrain.effort's): 1 + grade x uphill_stamina, at most 1 + max_uphill_effort; 1 level or downhill.
static func slope_effort(cfg: BalanceConfig, n: Vector3, dir: Vector3) -> float:
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length() < 0.01 or n.y < 0.2:
		return 1.0
	flat = flat.normalized()
	var grade := -(n.x * flat.x + n.z * flat.z) / n.y
	return 1.0 + clampf(grade * cfg.uphill_stamina, 0.0, cfg.max_uphill_effort)


## The wind's share of the speed for a body going along `dir` in `wind` (m/s, the way it blows to;
## Wind.move_factor, PROJECT_NOTES.md: up to -32% into it, up to +6% with it) and the extra effort it costs
## (Wind.effort). A sheltered body (indoors, under a roof) has none: [1.0, 1.0].
static func wind_share(cfg: BalanceConfig, wind: Vector2, dir: Vector3) -> Array:
	if wind == Vector2.ZERO or Vector2(dir.x, dir.z).length() < 0.01:
		return [1.0, 1.0]
	return [Wind.move_factor(dir, wind, cfg), Wind.effort(dir, wind, cfg)]


static func wish_dir(input: NetInput) -> Vector3:
	var d := Basis(Vector3.UP, input.yaw) * Vector3(input.move.x, 0.0, input.move.y)
	return d.limit_length(1.0)


## `ground`: the ground's speed share (BalanceConfig.surfaces, see surface_speed): sand is slower.
## `tactical`: a tactical sprint's share of the sprint (1 when there is none).
static func step_velocity(vel: Vector3, input: NetInput, on_floor: bool, dt: float, cfg: BalanceConfig, gravity: float, ads_factor: float = 1.0, ground: float = 1.0, tactical: float = 1.0) -> Vector3:
	var target := wish_dir(input) * wish_speed(input, cfg, ads_factor) * ground * (tactical if is_sprinting(input) else 1.0)
	var k := 1.0 - exp(-(ACCEL_GROUND if on_floor else ACCEL_AIR) * dt)
	var out := Vector3(lerpf(vel.x, target.x, k), vel.y, lerpf(vel.z, target.z, k))
	if on_floor:
		var can_jump := input.has(NetInput.JUMP) and not input.has(NetInput.CROUCH) and not input.has(NetInput.PRONE)
		out.y = cfg.jump_velocity if can_jump else minf(out.y, 0.0)
	else:
		out.y -= gravity * dt
	return out


## Sliding: the input steers nothing, the ground slows the body down.
static func slide_velocity(vel: Vector3, on_floor: bool, dt: float, gravity: float) -> Vector3:
	var k := exp(-SLIDE_FRICTION * dt)
	return Vector3(vel.x * k, minf(vel.y, 0.0) if on_floor else vel.y - gravity * dt, vel.z * k)


## Lean amount (-1 left .. 1 right) after one tick towards what the input holds.
static func lean_toward(lean: float, input: NetInput, dt: float, allowed: bool) -> float:
	var want := 0.0
	if allowed:
		want = (1.0 if input.has(NetInput.LEAN_RIGHT) else 0.0) - (1.0 if input.has(NetInput.LEAN_LEFT) else 0.0)
	return move_toward(lean, want, LEAN_RATE * dt)


## Sideways offset of the eye (and head) for a lean, in world space for a body facing `yaw`.
static func lean_offset(yaw: float, lean: float) -> Vector3:
	return Basis(Vector3.UP, yaw) * Vector3(LEAN_OFFSET * lean, -0.08 * absf(lean), 0.0)
