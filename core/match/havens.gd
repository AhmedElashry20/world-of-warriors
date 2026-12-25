class_name Havens
extends RefCounted
## "The one under protection" (الدخيل; docs/IDEAS.md 9, Dec 26): the old law of the land, that whoever is
## chased and hurt and reaches a tent or a house is its guest, and no one may touch him under its roof.
## A few houses of a city keep a lantern lit and a woven band by the door. A wounded player who knocks
## there is taken in: a moment later he is out of the street, bandaged and out of anyone's reach, and he
## goes on by the door he turns to, the one he came by or the one on the house's other side. The lantern
## is out then: each house takes one guest a match.
##
## What it costs him: the knock is heard down the street, the lantern going out tells whoever chases him
## which house it was, and there are two doors to watch.
##
## Rules only, the same on the server and every client (the houses come from the map's data); the server
## decides who knocks and when he leaves.

## The most health someone may have left to be taken in, and what he leaves with after a full stay.
const HURT := 60.0
const HEALED := 85.0
## How near the door one stands to knock, and how far from it the knock is given up (m).
const REACH := 1.7
const LET_GO := 2.6
## Seconds: the knock until the door is opened, the stay, the least of it before he may go, and before
## the same player may knock anywhere again.
const KNOCK := 1.6
const STAY := 9.0
const LEAST := 2.0
const REST := 60.0
## The last of the stay, when he is already standing at the door he leaves by (so that no one sees him
## slide there).
const AT_THE_DOOR := 0.35
## The knock is heard this far, by players and bots.
const HEARD := 40.0
## How far apart two such houses are, how many a city has at most, and one for each this many square
## metres of the fighting area.
const APART := 45.0
const MOST := 12
const AREA_EACH := 5200.0

## Each house: [[the front door's middle on the wall (Vector2), the way it faces], [the other door's, the same]].
var houses: Array = []
## Whether each has had its guest.
var used := PackedByteArray()
## Server: who is knocking: [house, seconds left]; who rests: seconds left; both by peer.
var knocks := {}
var _rests := {}


func add(front: Vector2, front_out: Vector2, back: Vector2, back_out: Vector2) -> void:
	houses.append([[front, front_out], [back, back_out]])
	used.append(0)


## The street in front of house `i`'s door `d` (0 the front, 1 the other).
func step_of(i: int, d: int, off := 0.95) -> Vector2:
	return (houses[i][d][0] as Vector2) + (houses[i][d][1] as Vector2) * off


## The house someone at `at` could knock at (-1: none in reach, or its lantern is out). Its front door only.
func near(at: Vector3, reach := REACH) -> int:
	var here := Vector2(at.x, at.z)
	for i in houses.size():
		if used[i] == 0 and here.distance_to(step_of(i, 0)) < reach and at.y < 2.0:
			return i
	return -1


## The nearest house still open to someone at `at`, within `reach` (-1: none).
func nearest(at: Vector3, reach: float) -> int:
	var best := -1
	var here := Vector2(at.x, at.z)
	for i in houses.size():
		if used[i]:
			continue
		var d := here.distance_to(step_of(i, 0))
		if d < reach:
			reach = d
			best = i
	return best


static func is_hurt(hp: float, knocked: bool) -> bool:
	return knocked or hp <= HURT


## Whether `id` may knock now (rested since the last time).
func may_knock(id: int) -> bool:
	return not _rests.has(id) and not knocks.has(id)


func knock(id: int, house: int) -> void:
	knocks[id] = [house, KNOCK]


func give_up(id: int) -> void:
	knocks.erase(id)


## Time passing: those whose knock is answered now ([id, house] each).
func tick(dt: float) -> Array:
	var open := []
	for id: int in knocks.keys():
		knocks[id][1] = float(knocks[id][1]) - dt
		if float(knocks[id][1]) <= 0.0:
			open.append([id, knocks[id][0]])
			knocks.erase(id)
	for id: int in _rests.keys():
		_rests[id] = float(_rests[id]) - dt
		if float(_rests[id]) <= 0.0:
			_rests.erase(id)
	return open


func take_in(id: int, house: int) -> void:
	used[house] = 1
	_rests[id] = REST + STAY


## The health after `dt` more under the roof: in even steps, so that who leaves early has less.
static func mend(hp: float, dt: float) -> float:
	return maxf(hp, minf(hp + HEALED / (STAY - 1.0) * dt, HEALED))


## The door of house `i` that someone turned `yaw` faces: 0 the front, 1 the other.
func door_faced(i: int, yaw: float) -> int:
	var look := Vector2(-sin(yaw), -cos(yaw))
	return 0 if look.dot(houses[i][0][1]) > look.dot(houses[i][1][1]) else 1


## A new match: every lantern lit.
func restore() -> void:
	used.fill(0)
	knocks.clear()
	_rests.clear()


func is_whole() -> bool:
	return used.count(1) == 0


## The houses of a city that take a guest in: among those whose walls stand free on two sides
## (`faces`: NightLight.walls) with both doors on open ground by a street, the ones that lie furthest
## from each other over `area`. `fits` says whether a door may be at a place, `reached` whether one
## can walk from it to a street (CityMap).
static func choose(faces: Array, area: Rect2, fits: Callable, reached: Callable) -> Havens:
	var h := Havens.new()
	# (The houses by their own doors first. A new quarter of blocks has few of those, an old one's stand
	# open: then on any wall of theirs, then the houses one walks into, on a wall without their way in,
	# then its lower blocks.)
	var could := []
	for from: Array in [["house", true], ["house", false], ["entered", false], ["commercial", false]]:
		if could.size() < 6:
			could.append_array(_with_two_doors(faces, area, fits, from[0], from[1], could))
	var want := clampi(roundi(area.get_area() / AREA_EACH), 3, MOST)
	var middle := area.get_center()
	while h.houses.size() < want and not could.is_empty():
		var best := -1
		var best_d := -1.0
		for i in could.size():
			var at: Vector2 = could[i][0]["at"]
			# (The first one near the middle; each after as far as can be from those there.)
			var d := 1.0 / (1.0 + at.distance_to(middle)) if h.houses.is_empty() else INF
			for o: Array in h.houses:
				d = minf(d, at.distance_to(o[0][0]))
			if d > best_d:
				best_d = d
				best = i
		if not h.houses.is_empty() and best_d < APART:
			break
		var c: Array = could[best]
		if not reached.call(c[0]["at"] + c[0]["out"] * 1.2) or not reached.call(c[1]["at"] + c[1]["out"] * 1.2):
			could.remove_at(best)
			continue
		h.add(c[0]["at"], c[0]["out"], c[1]["at"], c[1]["out"])
		could.remove_at(best)
	return h


## The buildings of `kind` that could be one: [the front door's wall, the other's] each; the front one
## where the house's door is drawn (`own_door`) or on any wall. Those of `had` are there already.
static func _with_two_doors(faces: Array, area: Rect2, fits: Callable, kind: String, own_door: bool, had: Array) -> Array:
	var there := {}
	for o: Array in had:
		there[o[0]["house"]] = true
	var by_house := {}
	for w: Dictionary in faces:
		if w["kind"] == kind and float(w["height"]) < 32.0 and not there.has(w["house"]):
			by_house.get_or_add(w["house"], []).append(w)
	var could := []
	for id: int in by_house:
		var front := {}
		for w: Dictionary in by_house[id]:
			if front.is_empty() and (w["door"] or not own_door) and area.has_point(w["at"]) and fits.call(w["at"], w["out"]):
				front = w
		if front.is_empty():
			continue
		# (The other door: on the wall that faces most away from the first, round a corner at the least.)
		var back := {}
		var most := -0.3
		for w: Dictionary in by_house[id]:
			var turned := -(w["out"] as Vector2).dot(front["out"])
			if turned > most and (w["at"] as Vector2).distance_to(front["at"]) > 5.0 and fits.call(w["at"], w["out"]):
				most = turned
				back = w
		if not back.is_empty():
			could.append([front, back])
	return could
