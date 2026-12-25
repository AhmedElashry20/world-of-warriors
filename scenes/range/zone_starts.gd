class_name ZoneStarts
extends RefCounted
## Server, Hardpoint and Landmark: how far each start place is from the zone on foot, for sending
## the fallen back to the fight. The start furthest from any enemy, the rule elsewhere, was here
## the one furthest from the zone the enemy stood in: in Baghdad the side that lost the landmark
## walked 180 to 300 m back to it at every fall and never took it (0 to 149, 2026-12-25).

## No nearer an enemy than this if another start will do; past it the walk decides.
const SAFE := 45.0
## A metre of the way to the zone against a metre of distance from the nearest enemy.
const WALK := 0.35
## A side well behind also comes back on the streets round the zone, NEAR to FAR m off it, whichever
## of them is clear of enemies: a side dug in at the landmark held it all match against another
## walking up the same street each time (Khartoum, Deira, Jeddah's Hamra: 0 to 149).
const NEAR := 42.0
const FAR := 75.0
const CLOSE_STARTS := 20

## Zone place -> {start place: metres on foot}.
var _far := {}
var _todo: Array = []


## Zone place -> the street points round it to come back on.
var _close := {}


## The street points a side well behind may come back on; `streets`: the map's.
func close_to(at: Vector2, streets: PackedVector3Array) -> Array:
	if not _close.has(at):
		var near: Array = []
		for q in streets:
			var d := Vector2(q.x, q.z).distance_to(at)
			if d > NEAR and d < FAR:
				near.append(q)
		near.shuffle()
		near.resize(mini(near.size(), CLOSE_STARTS))
		_close[at] = near
		_todo.append_array(near)
	# (Only those known to have a short way in: a point behind a block of houses is no help.)
	var known: Dictionary = _far.get(at, {})
	return (_close[at] as Array).filter(func(q: Vector3) -> bool: return known.get(q, INF) < FAR * 1.6)


## Whether `mine`, a side's start places, are a far longer walk from the zone at `at` than `theirs`
## (Damascus: 210 to 250 m against 73 to 140): that side comes back on the streets round it too.
const UNFAIR := 1.4
func worse_off(at: Vector2, mine: Array, theirs: Array) -> bool:
	var a := _middle_walk(at, mine)
	var b := _middle_walk(at, theirs)
	return a > 0.0 and b > 0.0 and a > b * UNFAIR


func _middle_walk(at: Vector2, starts: Array) -> float:
	var known: Dictionary = _far.get(at, {})
	var walks: Array = starts.filter(func(p: Vector3) -> bool: return known.has(p)).map(func(p: Vector3) -> float: return known[p])
	walks.sort()
	return walks[walks.size() / 2] if walks.size() * 2 >= starts.size() and not walks.is_empty() else 0.0


## Weighs one more start of the zone at `at` (a way a tick: the map's search is a millisecond on a
## phone); `starts`: both sides' places, `way`: the bots' way from one place to another.
func step(at: Vector2, starts: Array, way: Callable) -> void:
	if not _far.has(at):
		_far[at] = {}
		_todo = starts.duplicate()
	if _todo.is_empty():
		return
	var from: Vector3 = _todo.pop_back()
	var length := 0.0
	var last := from
	for p: Vector3 in way.call(from, Vector3(at.x, 0.1, at.y)):
		length += last.distance_to(p)
		last = p
	_far[at][from] = length


## What start `from` is worth to one going to the zone at `at`, its nearest enemy `nearest` m off.
func score(at: Vector2, from: Vector3, nearest: float) -> float:
	var known: Dictionary = _far.get(at, {})
	# (Not weighed yet: as the crow flies, and half as far again for the streets.)
	var walk: float = known.get(from, Vector2(from.x, from.z).distance_to(at) * 1.5)
	return minf(nearest, SAFE) - walk * WALK
