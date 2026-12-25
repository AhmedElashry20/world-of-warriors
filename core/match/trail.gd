class_name Trail
extends RefCounted
## "The tracker" (قصّاص الأثر; docs/IDEAS.md 10, Dec 25): everyone who walks on sand leaves his prints there, and a
## car its wheels', and who can read them knows how many went by, which way, how long ago, and whether
## they ran. The wind takes them, the harder it blows the sooner; the haboob takes them all.
##
## Rules only: what was printed and when, by CELL squares; the same on the server (its bots read them)
## and on each client, which works them out from the players it sees move. TrailView draws them.

## Seconds a print is seen in still air, and the wind's share: so much sooner for each m/s past a breeze.
const LIFE := 120.0
const BREEZE := 3.0
const WIND_WEAR := 0.12
## In the haboob they go at this many times the pace.
const STORM_WEAR := 30.0
const CELL := 12.0
## At most so many kept (the oldest go).
const MOST := 14000

enum Gait { WALK, RUN, SNEAK, CRAWL, TYRE }

## A print's places in its array.
enum { AT, YAW, GAIT, WHO, BORN, WORN, SIDE }

## Seconds since the start, and the wear so far (LIFE of it takes a print away).
var clock := 0.0
var wear := 0.0
## Vector2i -> its prints, the oldest first.
var cells := {}
var count := 0
var _swept := 0.0


static func cell_of(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x / CELL), floori(at.z / CELL))


## How fast prints wear with the wind at `wind` m/s, a storm's dust over it (0..1).
static func pace(wind: float, storm: float) -> float:
	return 1.0 + maxf(wind - BREEZE, 0.0) * WIND_WEAR + STORM_WEAR * clampf(storm, 0.0, 1.0)


## Time passing; the cells some of whose prints are gone now (looked at every two seconds).
func tick(dt: float, wind: float, storm: float) -> Array[Vector2i]:
	clock += dt
	wear += dt * pace(wind, storm)
	_swept += dt
	var changed: Array[Vector2i] = []
	if _swept < 2.0:
		return changed
	_swept = 0.0
	# (Too many: the oldest a little before their time.)
	var life := LIFE * minf(1.0, float(MOST) / maxf(count, 1))
	for c: Vector2i in cells.keys():
		var prints: Array = cells[c]
		var gone := 0
		while gone < prints.size() and wear - float(prints[gone][WORN]) > life:
			gone += 1
		if gone == 0:
			continue
		count -= gone
		changed.append(c)
		if gone == prints.size():
			cells.erase(c)
		else:
			cells[c] = prints.slice(gone)
	return changed


func add(at: Vector3, yaw: float, gait: Gait, who: int, side: int) -> Array:
	var p := [at, yaw, gait, who, clock, wear, side]
	(cells.get_or_add(cell_of(at), []) as Array).append(p)
	count += 1
	return p


func clear() -> void:
	cells.clear()
	count = 0


## How worn a print is: 0 just made .. 1 gone.
func worn(p: Array) -> float:
	return clampf((wear - float(p[WORN])) / LIFE, 0.0, 1.0)


## The prints within `reach` of `at` that `counts` (the one who left them) lets through.
func around(at: Vector3, reach: float, counts: Callable) -> Array:
	var out := []
	var c := cell_of(at)
	var r := ceili(reach / CELL)
	for y in range(-r, r + 1):
		for x in range(-r, r + 1):
			for p: Array in cells.get(c + Vector2i(x, y), []):
				if (p[AT] as Vector3).distance_to(at) < reach and wear - float(p[WORN]) < LIFE and counts.call(p[WHO]):
					out.append(p)
	return out


## What a tracker reads in the prints within `reach` of `at`: {"who" (whose are the freshest), "gait",
## "age" (seconds), "way" (the heading they went, a yaw), "many" (how many went the same way within half a
## minute of it)}; empty where there is nothing to read.
func read(at: Vector3, reach: float, counts: Callable) -> Dictionary:
	var prints := around(at, reach, counts)
	if prints.is_empty():
		return {}
	var last: Array = prints[0]
	for p: Array in prints:
		if float(p[BORN]) > float(last[BORN]):
			last = p
	# (His way over his last few, not one step's.)
	var way := Vector2.ZERO
	var with := {}
	for p: Array in prints:
		var ahead := Vector2(-sin(p[YAW]), -cos(p[YAW]))
		if p[WHO] == last[WHO] and float(last[BORN]) - float(p[BORN]) < 6.0:
			way += ahead
		if float(last[BORN]) - float(p[BORN]) < 30.0 and ahead.dot(Vector2(-sin(last[YAW]), -cos(last[YAW]))) > 0.3:
			with[p[WHO]] = true
	return {"who": last[WHO], "gait": last[GAIT], "age": clock - float(last[BORN]), "way": atan2(-way.x, -way.y) if way.length() > 0.01 else float(last[YAW]),
		"many": with.size(), "at": last[AT]}


## The gait of someone moving `speed` m/s.
static func gait_of(speed: float, sprinting: bool, crouching: bool, prone: bool) -> Gait:
	if prone:
		return Gait.CRAWL
	if crouching:
		return Gait.SNEAK
	return Gait.RUN if sprinting or speed > 4.3 else Gait.WALK
