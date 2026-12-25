class_name Domination
extends RefCounted
## Call of Duty's Domination: three flags (A, B, C) across the fighting area; standing by a flag
## with no enemy there captures it (faster with two), and every owned flag earns its team points
## over time; the team score is in TdmMatch.scores and the first to the limit wins. Pure logic,
## decided by the server and sent to clients as a small array.

## Metres from a flag that count as standing at it.
const RADIUS := 6.0
## Seconds for one player to take a neutral flag (twice that from the enemy: down, then up).
const CAPTURE_TIME := 8.0
## Points a second for each flag a team holds.
const POINTS_PER_SECOND := 1.0 / 3.0
const LETTERS := ["A", "B", "C"]

## Each flag: [x, z, owner (-1 nobody, 0, 1), progress (-1 team 0 .. +1 team 1)].
var flags: Array = []
var _points := [0.0, 0.0]


## Three flags along the fighting area's long axis: near each team's end and in the middle.
func _init(area := Rect2(-180, -180, 360, 360)) -> void:
	var long_x := area.size.x >= area.size.y
	for f in [0.2, 0.5, 0.8]:
		var c := area.get_center()
		var p := Vector2(area.position.x + area.size.x * f, c.y) if long_x else Vector2(c.x, area.position.y + area.size.y * f)
		flags.append([p.x, p.y, -1, 0.0])


## Moves each flag towards whichever team alone stands at it (`at_flags[i]` = [count team 0,
## count team 1]); returns the points each team earned this tick (whole points, the rest kept).
## `heavy`: the flag that pays double now (-1: none).
func tick(dt: float, at_flags: Array, heavy := -1) -> PackedInt32Array:
	for i in flags.size():
		var n0: int = at_flags[i][0]
		var n1: int = at_flags[i][1]
		var f: Array = flags[i]
		if (n0 > 0) != (n1 > 0):
			var dir := -1.0 if n0 > 0 else 1.0
			var rate := dt / CAPTURE_TIME * minf(float(maxi(n0, n1)), 2.0)
			f[3] = clampf(float(f[3]) + dir * rate, -1.0, 1.0)
			if float(f[3]) <= -1.0:
				f[2] = 0
			elif float(f[3]) >= 1.0:
				f[2] = 1
			elif int(f[2]) == 0 and float(f[3]) > 0.0 or int(f[2]) == 1 and float(f[3]) < 0.0:
				# Pulled past the middle: no longer anyone's.
				f[2] = -1
	var earned := PackedInt32Array([0, 0])
	for t in 2:
		for i in flags.size():
			if int(flags[i][2]) == t:
				_points[t] += POINTS_PER_SECOND * dt * (2.0 if i == heavy else 1.0)
		earned[t] = int(floor(_points[t]))
		_points[t] -= earned[t]
	return earned


## How many flags `team` holds.
func held(team: int) -> int:
	return flags.filter(func(f: Array) -> bool: return int(f[2]) == team).size()


## The flag in the middle, which pays double in the last stretch, and how many flags a side must
## hold to win: the last point waits for them, so the match is closed by taking ground.
const MIDDLE := 1
const TO_CLOSE := 2


## `earned` as it counts for sides on `scores` out of `limit`: a side short of TO_CLOSE flags stops a
## point before the end.
func closing(earned: PackedInt32Array, scores: PackedInt32Array, limit: int) -> PackedInt32Array:
	for t in 2:
		if held(t) < TO_CLOSE:
			earned[t] = clampi(earned[t], 0, maxi(limit - 1 - scores[t], 0))
	return earned


## Where the flags stand round `at`: along the line between the two sides' starts, `gap` apart.
static func line(at: Vector2, side0: Vector2, side1: Vector2, gap: float) -> Array[Vector2]:
	var dir := (side1 - side0).normalized() if side0.distance_to(side1) > 1.0 else Vector2.RIGHT
	return [at - dir * gap, at, at + dir * gap]


func position(i: int) -> Vector2:
	return Vector2(flags[i][0], flags[i][1])


func to_array() -> Array:
	return flags.duplicate(true)


static func from_array(a: Array) -> Domination:
	var d := Domination.new()
	if a.size() == 3:
		d.flags = a.duplicate(true)
	return d
