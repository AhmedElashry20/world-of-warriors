class_name Wind
extends RefCounted
## Deterministic wind field: a slowly wandering prevailing direction plus gusts. The same time
## value always gives the same wind, so a server and its clients can agree without syncing.
## vector() points the way the wind blows TO, in the XZ plane, with length in m/s.

var time: float = 0.0
var seed: float = 0.37
var _override := false
var _fixed := Vector2.ZERO


func advance(dt: float) -> void:
	time += maxf(0.0, dt)


## Pins the wind (tests, scripted events such as sandstorms). Call release() to resume.
func set_fixed(blowing_to: Vector2) -> void:
	_override = true
	_fixed = blowing_to


func release() -> void:
	_override = false


func angle(cfg: BalanceConfig) -> float:
	if _override:
		return _fixed.angle()
	return seed * TAU + 0.9 * sin(time * cfg.wind_direction_drift) + 0.35 * sin(time * cfg.wind_direction_drift * 3.7 + 1.1)


## 0..1 strength of the current gust.
func gust(cfg: BalanceConfig) -> float:
	var p := TAU / maxf(0.1, cfg.wind_gust_period)
	var g := 0.6 * sin(time * p + seed * 10.0) + 0.4 * sin(time * p * 2.7 + 1.3)
	return clampf(g, 0.0, 1.0)


func speed(cfg: BalanceConfig) -> float:
	if _override:
		return _fixed.length()
	var strength := clampf(cfg.wind_calm_strength + cfg.wind_gust_strength * gust(cfg), 0.0, 1.0)
	return lerpf(cfg.wind_min_speed, cfg.wind_max_speed, strength)


func vector(cfg: BalanceConfig) -> Vector2:
	if _override:
		return _fixed
	return Vector2.from_angle(angle(cfg)) * speed(cfg)


## Component of the wind along the movement direction in m/s: negative is headwind, positive tailwind.
static func along(move_dir: Vector3, wind: Vector2) -> float:
	var d := Vector2(move_dir.x, move_dir.z)
	if d.length() < 0.01:
		return 0.0
	return d.normalized().dot(wind)


## Wind strength 0..1 (min speed and below is 0, max speed is 1).
static func strength(wind: Vector2, cfg: BalanceConfig) -> float:
	return clampf(inverse_lerp(cfg.wind_min_speed, cfg.wind_max_speed, wind.length()), 0.0, 1.0)


## Signed strength along the movement direction, -1 (full headwind) .. 1 (full tailwind).
static func along_strength(move_dir: Vector3, wind: Vector2, cfg: BalanceConfig) -> float:
	if wind.length() < 0.001:
		return 0.0
	return along(move_dir, wind) / wind.length() * strength(wind, cfg)


static func move_factor(move_dir: Vector3, wind: Vector2, cfg: BalanceConfig) -> float:
	var a := along_strength(move_dir, wind, cfg)
	if a < 0.0:
		return 1.0 + a * cfg.wind_headwind_max_penalty
	return 1.0 + a * cfg.wind_tailwind_max_bonus


static func effort(move_dir: Vector3, wind: Vector2, cfg: BalanceConfig) -> float:
	return 1.0 + maxf(0.0, -along_strength(move_dir, wind, cfg)) * cfg.wind_max_effort
