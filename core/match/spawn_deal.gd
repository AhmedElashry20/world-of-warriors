class_name SpawnDeal
extends RefCounted
## Dealing a team's places at the start of play: one of the team's points each, in the order
## dealt, and where a team has more members than points the rest stand beside the points, never
## two on one place. (Before 2026-11-27 the dealing went round the points again: in the town, six
## points and eight a side, two bots started inside each other, and a tag dropped there was taken
## back at once by the one standing in the fallen.) Engine-neutral: the map's own test of a place
## comes in as a Callable.

## Metres between two who share a point: more than a tag's reach (Range.TAG_REACH, 1.4 m), room
## for two bodies.
const BESIDE := 1.6
## Places tried round a point in each ring, and how many rings (BESIDE away, then twice it).
const DIRECTIONS := 8
const RINGS := 2


## The place of the team's member number `index` (0, 1, 2, ... as dealt). `points`: the team's
## start points, in the order to deal them (shuffled by the caller); `taken`: the places already
## dealt to the team; `usable`: Callable(point: Vector3, place: Vector3) -> bool, whether someone
## can stand at `place` beside `point` (nothing solid between, ground under it); none: any place.
## The first `points.size()` members get a point each. Later ones the first usable place round
## their point that is BESIDE clear of every point and of every place taken, starting on a
## different side for each; with nowhere usable, the point itself, as before.
static func place_for(points: Array, index: int, taken: Array, usable: Callable = Callable()) -> Vector3:
	var pt: Vector3 = points[index % points.size()]
	if index < points.size():
		return pt
	for ring in range(1, RINGS + 1):
		for k in DIRECTIONS:
			var a := TAU * float((k + index) % DIRECTIONS) / float(DIRECTIONS)
			var at := pt + Vector3(cos(a), 0.0, sin(a)) * (BESIDE * ring)
			if _apart(at, points) and _apart(at, taken) and (not usable.is_valid() or usable.call(pt, at)):
				return at
	return pt


## The places of `count` members, dealt one after another (place_for).
static func places(points: Array, count: int, usable: Callable = Callable()) -> Array[Vector3]:
	var out: Array[Vector3] = []
	if points.is_empty():
		return out
	for i in count:
		out.append(place_for(points, i, out, usable))
	return out


## Whether `at` is BESIDE or more (over the ground) from every one of `others`.
static func _apart(at: Vector3, others: Array) -> bool:
	for o: Vector3 in others:
		if Vector2(o.x - at.x, o.z - at.z).length() < BESIDE - 0.01:
			return false
	return true
