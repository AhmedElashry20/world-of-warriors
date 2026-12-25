class_name CityLights
extends RefCounted
## "The city's light is in your hand" (نور المدينة في إيدك; Dec 25): by night every street lamp and wall
## lantern of a city can be shot out, and each quarter has a power box on a wall that puts the whole
## quarter in the dark, and back. The street really is dark then, for everyone: who stands there is seen
## from far less far by the bots (AiSenses.light_sight), who stands under a lamp from further.
##
## Rules only, the same on the server and on every client (the lamps' places come from the map's
## data): the server decides what a bullet or a blast breaks and who used a box, and says so; the map
## (CityMap) draws it. A new match starts with every light whole.

const STREET := 0
const LANTERN := 1
## How near its glass a round must pass (m).
const GLASS := [0.42, 0.26]
## How far a light reaches (NightLight's own, which paints it).
const REACH := [NightLight.LAMP_REACH, NightLight.LANTERN_REACH]
## A blast breaks what hangs this near.
const BLAST := 7.0
const CELL := 16.0
## Seconds a quarter stays dark before the town's own men put it back, and a box's rest between two
## uses.
const DARK_TIME := 75.0
const BOX_REST := 3.0
const BOX_REACH := 1.9

## Where each light's glass is, what it is, and whether it is broken.
var spots := PackedVector3Array()
var kinds := PackedByteArray()
var broken := PackedByteArray()
## The quarters: north-west, north-east, south-west, south-east of `centre` (north is -z), each lit
## or not, and the seconds until it is put back.
var centre := Vector2.ZERO
var power: Array[bool] = [true, true, true, true]
var left: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _rest: Array[float] = [0.0, 0.0, 0.0, 0.0]
## Each quarter's power box: [where, the way it faces], or [] where no wall would take one.
var boxes: Array = [[], [], [], []]
## The neon's and the strings' light, which no bullet puts out: [where, how bright] each.
var glows: Array = []

var _grid := {}
var _glow_grid := {}


func add(at: Vector3, kind: int) -> void:
	var c := Vector2i((Vector2(at.x, at.z) / CELL).floor())
	if not _grid.has(c):
		_grid[c] = PackedInt32Array()
	_grid[c].append(spots.size())
	spots.append(at)
	kinds.append(kind)
	broken.append(0)


func add_glow(at: Vector2, bright: float) -> void:
	var c := Vector2i((at / CELL).floor())
	if not _glow_grid.has(c):
		_glow_grid[c] = PackedInt32Array()
	_glow_grid[c].append(glows.size())
	glows.append([at, bright])


func quarter_of(at: Vector2) -> int:
	return (1 if at.x >= centre.x else 0) + (2 if at.y >= centre.y else 0)


func is_lit(i: int) -> bool:
	return broken[i] == 0 and power[quarter_of(Vector2(spots[i].x, spots[i].z))]


## The light a round from `from` along `dir`, stopped after `dist`, goes through first (-1: none).
func hit(from: Vector3, dir: Vector3, dist: float) -> int:
	var best := -1
	var best_t := dist + 0.6
	var seen := {}
	var flat := Vector2(dir.x, dir.z)
	var steps := int(minf(dist, 260.0) / (CELL * 0.5)) + 1
	for s in steps + 1:
		var c := Vector2i(((Vector2(from.x, from.z) + flat * CELL * 0.5 * s) / CELL).floor())
		if seen.has(c):
			continue
		seen[c] = true
		# (A light by the cell's edge is reached from the next one: its glass is under half a metre.)
		for i: int in _grid.get(c, PackedInt32Array()):
			if broken[i]:
				continue
			var t := (spots[i] - from).dot(dir)
			if t > 0.3 and t < best_t and (from + dir * t).distance_to(spots[i]) < GLASS[kinds[i]]:
				best = i
				best_t = t
	return best


## The unbroken lights within `r` of `at` (a blast).
func around(at: Vector3, r: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var c := Vector2i((Vector2(at.x, at.z) / CELL).floor())
	for y in range(-1, 2):
		for x in range(-1, 2):
			for i: int in _grid.get(c + Vector2i(x, y), PackedInt32Array()):
				if broken[i] == 0 and spots[i].distance_to(at) < r:
					out.append(i)
	return out


## How lit someone standing at `at` is: 0 in the dark, 1 under a lamp.
func light_at(at: Vector3) -> float:
	var here := Vector2(at.x, at.z)
	if not power[quarter_of(here)]:
		return 0.0
	var dark := 1.0
	var c := Vector2i((here / CELL).floor())
	for y in range(-1, 2):
		for x in range(-1, 2):
			var k := c + Vector2i(x, y)
			for i: int in _grid.get(k, PackedInt32Array()):
				if broken[i] == 0:
					dark *= 1.0 - fade(here.distance_to(Vector2(spots[i].x, spots[i].z)), REACH[kinds[i]])
			for i: int in _glow_grid.get(k, PackedInt32Array()):
				dark *= 1.0 - fade(here.distance_to(glows[i][0]), REACH[1]) * float(glows[i][1])
	return clampf(1.0 - dark, 0.0, 1.0)


## A light's strength `d` from under it (as NightLight paints it).
static func fade(d: float, reach: float) -> float:
	var k := 1.0 - d * d / (reach * reach)
	return (k * k * k * 0.75 + k * 0.25) * 0.8 if k > 0.0 else 0.0


## The quarter whose box is in reach of `at` (-1: none), its rest over.
func box_near(at: Vector3) -> int:
	for q in 4:
		if not (boxes[q] as Array).is_empty() and _rest[q] <= 0.0 and (boxes[q][0] as Vector3).distance_to(at + Vector3(0, 1.2, 0)) < BOX_REACH:
			return q
	return -1


func set_power(q: int, on: bool) -> void:
	power[q] = on
	left[q] = 0.0 if on else DARK_TIME
	_rest[q] = BOX_REST


## Time passing: the quarters whose power comes back by itself now.
func tick(dt: float) -> PackedInt32Array:
	var back := PackedInt32Array()
	for q in 4:
		_rest[q] = maxf(_rest[q] - dt, 0.0)
		if not power[q]:
			left[q] -= dt
			if left[q] <= 0.0:
				back.append(q)
	return back


## A new match: every light whole, every quarter lit.
func restore() -> void:
	broken.fill(0)
	power = [true, true, true, true]
	left = [0.0, 0.0, 0.0, 0.0]


## Whether nothing is broken and no quarter dark.
func is_whole() -> bool:
	return broken.count(0) == broken.size() and not power.has(false)


## As sent to one who joins: [the broken ones, the quarters that are dark].
func to_array() -> Array:
	var out := PackedInt32Array()
	for i in broken.size():
		if broken[i]:
			out.append(i)
	var dark := 0
	for q in 4:
		dark |= 0 if power[q] else 1 << q
	return [out, dark]


func from_array(a: Array) -> void:
	restore()
	for i: int in a[0]:
		if i >= 0 and i < broken.size():
			broken[i] = 1
	for q in 4:
		if int(a[1]) & (1 << q):
			set_power(q, false)
