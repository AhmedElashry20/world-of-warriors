class_name Terrain
extends RefCounted
## Ground surfaces and slopes. Soft sand is slow and tiring, gravel tracks and paved road are
## easier, and climbing costs more than descending.

const SAND := "sand"
const GRAVEL := "gravel"
const GRASS := "grass"
const ROAD := "road"
const ROCK := "rock"
const WATER := "water"


static func spec(surface: String, cfg: BalanceConfig) -> Dictionary:
	var s: Variant = cfg.surfaces.get(surface, cfg.surfaces.get(SAND, {}))
	return s if s is Dictionary else {"speed": 1.0, "stamina": 1.0}


## Rise over run along the movement direction: positive uphill, negative downhill.
static func grade(move_dir: Vector3, floor_normal: Vector3) -> float:
	var d := Vector3(move_dir.x, 0.0, move_dir.z)
	if d.length() < 0.01 or floor_normal.y < 0.05:
		return 0.0
	var nh := Vector3(floor_normal.x, 0.0, floor_normal.z)
	return -d.normalized().dot(nh) / floor_normal.y


static func speed_factor(surface: String, g: float, cfg: BalanceConfig) -> float:
	var f := float(spec(surface, cfg).get("speed", 1.0))
	if g > 0.0:
		f *= 1.0 - minf(cfg.max_uphill_penalty, g * cfg.uphill_speed_penalty)
	else:
		f *= 1.0 + minf(cfg.downhill_speed_bonus, -g * cfg.downhill_speed_per_grade)
	return f


static func effort(surface: String, g: float, cfg: BalanceConfig) -> float:
	return float(spec(surface, cfg).get("stamina", 1.0)) * (1.0 + clampf(g * cfg.uphill_stamina, 0.0, cfg.max_uphill_effort))
