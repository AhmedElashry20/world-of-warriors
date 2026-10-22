class_name PoseHistory
extends RefCounted
## Recent server positions of one player, one entry per server tick, for lag compensation: a
## shot is tested against where the shooter saw the target, not where it is now.

const MAX_TICKS := 60

var _ticks: PackedInt32Array = []
var _poses: Array = []


## `stance`: FpsMovement.STAND/CROUCH/PRONE (a bool counts as crouching or not).
func record(tick: int, feet: Vector3, stance: Variant, alive: bool, yaw := 0.0, lean := 0.0) -> void:
	_ticks.append(tick)
	_poses.append([feet, int(stance), alive, yaw, lean])
	if _ticks.size() > MAX_TICKS:
		_ticks.remove_at(0)
		_poses.remove_at(0)


func clear() -> void:
	_ticks.clear()
	_poses.clear()


## [feet, stance, alive, yaw, lean] at a fractional tick, interpolated; clamped to the stored range.
## Empty when nothing is stored.
func sample(at_tick: float) -> Array:
	var n := _ticks.size()
	if n == 0:
		return []
	if at_tick <= _ticks[0]:
		return _poses[0]
	if at_tick >= _ticks[n - 1]:
		return _poses[n - 1]
	var i := n - 1
	while i > 0 and _ticks[i - 1] > at_tick:
		i -= 1
	var a: Array = _poses[i - 1]
	var b: Array = _poses[i]
	var t := (at_tick - _ticks[i - 1]) / float(_ticks[i] - _ticks[i - 1])
	return [(a[0] as Vector3).lerp(b[0], t), b[1] if t > 0.5 else a[1], a[2] and b[2],
		lerp_angle(a[3], b[3], t), lerpf(a[4], b[4], t)]


func oldest_tick() -> int:
	return _ticks[0] if not _ticks.is_empty() else -1
