class_name Hardpoint
extends RefCounted
## Call of Duty's Hardpoint: one zone at a time, moving to the next place every ROTATE_TIME
## seconds in a fixed order; while players of only one team stand in it, that team earns a point a
## second (both teams in it: contested, nobody earns). The team score is in TdmMatch.scores and the
## first to the limit wins. Pure logic, decided by the server and sent to clients as a small array.

## Metres from the zone's centre that count as in it.
const RADIUS := 7.0
## Seconds the zone stays in one place.
const ROTATE_TIME := 60.0
const POINTS_PER_SECOND := 1.0
## Who holds the zone right now (besides team 0 / 1).
const NOBODY := -1
const CONTESTED := 2

## The places, visited in order and then again from the first.
var places: Array[Vector2] = []
var index := 0
## Seconds left before the zone moves on.
var clock := ROTATE_TIME
var holder := NOBODY
var _points := [0.0, 0.0]


## Four places spread over the fighting area: the middle first, then out towards each end and
## off the centre line, so the fight moves about.
func _init(area := Rect2(-180, -180, 360, 360)) -> void:
	var long_x := area.size.x >= area.size.y
	for f: Vector2 in [Vector2(0.5, 0.5), Vector2(0.25, 0.35), Vector2(0.75, 0.65), Vector2(0.45, 0.72)]:
		var along := f.x if long_x else f.y
		var across := f.y if long_x else f.x
		places.append(area.position + area.size * (Vector2(along, across) if long_x else Vector2(across, along)))


func position() -> Vector2:
	return places[index] if not places.is_empty() else Vector2.ZERO


## The next place the zone will move to.
func next_position() -> Vector2:
	return places[(index + 1) % places.size()] if not places.is_empty() else Vector2.ZERO


## The place after this one chosen: of those neither here nor the one before, the nearest to `near`
## (the start of the side behind), put next in the order. (In a fixed order a side that held the
## first places ran away with it: 149 to 3 in Cairo, the mode probe, 2026-12-25.)
func choose_next(near: Vector2) -> void:
	if places.size() < 4:
		return
	var next := (index + 1) % places.size()
	var before := (index - 1 + places.size()) % places.size()
	var best := next
	for i in places.size():
		if i != index and i != before and places[i].distance_to(near) < places[best].distance_to(near):
			best = i
	var swap := places[next]
	places[next] = places[best]
	places[best] = swap


## `n0` / `n1`: how many of each team stand in the zone. Moves it on when its time is up; returns
## the points each team earned this tick (whole points, the rest kept).
func tick(dt: float, n0: int, n1: int) -> PackedInt32Array:
	clock -= dt
	if clock <= 0.0:
		index = (index + 1) % maxi(places.size(), 1)
		clock += ROTATE_TIME
		_points = [0.0, 0.0]
	holder = CONTESTED if n0 > 0 and n1 > 0 else (0 if n0 > 0 else (1 if n1 > 0 else NOBODY))
	var earned := PackedInt32Array([0, 0])
	if holder == 0 or holder == 1:
		_points[holder] += POINTS_PER_SECOND * dt
		earned[holder] = int(floor(_points[holder]))
		_points[holder] -= earned[holder]
	return earned


## [index, clock, holder, x0, z0, x1, z1, ...]
func to_array() -> Array:
	var a := [index, clock, holder]
	for p in places:
		a.append(p.x)
		a.append(p.y)
	return a


static func from_array(a: Array) -> Hardpoint:
	var h := Hardpoint.new()
	if a.size() >= 5 and (a.size() - 3) % 2 == 0:
		h.index = a[0]
		h.clock = a[1]
		h.holder = a[2]
		h.places.clear()
		for i in range(3, a.size(), 2):
			h.places.append(Vector2(a[i], a[i + 1]))
	return h
