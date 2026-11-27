class_name CaravanSim
extends RefCounted
## The caravan (docs/IDEAS.md 5; the owner, Nov 27: "a game of imagination with something new"):
## a string of loaded camels walking a road between two places, guarded. Players who walk with it
## to its end are paid (ESCORT_XP); whoever stops it (its guards down, then at the lead camel)
## takes its cargo (RAID_XP) and is hunted: everyone sees him on the map for HUNTED seconds.
##
## Engine-neutral rules: the server walks it (distance along its route) and decides who is paid,
## once each (a transaction id per caravan, player and kind); clients are told its route once and
## where it is now and then, and walk it on between (SPEED).

enum State { MOVING, RAIDED, ARRIVED }

## A loaded camel's walk (m/s), and the rope between one and the next (m).
const SPEED := 1.6
const SPACING := 4.5
const CAMELS := 4
## How close an escort keeps to the lead camel to be paid when it arrives (m); how close a raider
## gets to it, its guards down (m).
const ESCORT_RANGE := 30.0
const RAID_REACH := 3.0
const ESCORT_XP := 150
const RAID_XP := 250
const HUNTED := 60.0
## Route points every this many metres (each on the ground).
const STEP := 4.0

var id := 0
var route := PackedVector3Array()
var _cum := PackedFloat32Array()
## Metres the lead camel has walked from the route's start.
var distance := 0.0
var state := State.MOVING
## The server's tick it was last placed at (clients walk it on from there).
var tick := 0


static func make(cid: int, points: PackedVector3Array) -> CaravanSim:
	var c := CaravanSim.new()
	c.id = cid
	c.set_route(points)
	# The camels behind the lead all on the road at the start.
	c.distance = minf((CAMELS - 1) * SPACING, c.length())
	return c


func set_route(points: PackedVector3Array) -> void:
	route = points
	_cum = PackedFloat32Array()
	var total := 0.0
	for i in route.size():
		if i > 0:
			total += route[i].distance_to(route[i - 1])
		_cum.append(total)


func length() -> float:
	return _cum[_cum.size() - 1] if not _cum.is_empty() else 0.0


## The point `d` metres along the route (held at its ends).
func point_at(d: float) -> Vector3:
	if route.is_empty():
		return Vector3.ZERO
	if d <= 0.0:
		return route[0]
	if d >= length():
		return route[route.size() - 1]
	var lo := 0
	var hi := _cum.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) / 2
		if _cum[mid] <= d:
			lo = mid
		else:
			hi = mid
	var seg := _cum[hi] - _cum[lo]
	return route[lo].lerp(route[hi], (d - _cum[lo]) / seg if seg > 0.0001 else 0.0)


## The way the route faces `d` metres along it (radians about up, as a player's yaw).
func heading_at(d: float) -> float:
	var a := point_at(d - 1.0)
	var b := point_at(d + 1.0)
	if a.distance_to(b) < 0.01:
		return 0.0
	return atan2(-(b.x - a.x), -(b.z - a.z))


func lead() -> Vector3:
	return point_at(distance)


## Where camel `i` (0 the lead) is, and the way it faces.
func camel(i: int) -> Array:
	var d := maxf(distance - i * SPACING, 0.0)
	return [point_at(d), heading_at(d)]


## Walks it on `dt` seconds; true when it has just arrived.
func step(dt: float) -> bool:
	if state != State.MOVING:
		return false
	distance = minf(distance + SPEED * dt, length())
	if distance >= length():
		state = State.ARRIVED
		return true
	return false


## The transaction id of a payment: one per caravan, player and kind, so it is paid once.
static func txn(cid: int, peer: int, kind: String) -> String:
	return "caravan:%d:%s:%d" % [cid, kind, peer]


## A route through `points`, a point every STEP metres, each on the ground (`ground` a
## callable(x, z) -> y).
static func densify(points: Array, ground: Callable) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in points.size():
		var p: Vector3 = points[i]
		if i == 0:
			out.append(Vector3(p.x, ground.call(p.x, p.z), p.z))
			continue
		var a: Vector3 = points[i - 1]
		var n := maxi(1, ceili(Vector2(p.x - a.x, p.z - a.z).length() / STEP))
		for k in range(1, n + 1):
			var q := a.lerp(p, float(k) / n)
			out.append(Vector3(q.x, ground.call(q.x, q.z), q.z))
	return out


func to_array() -> Array:
	return [id, route, distance, state, tick]


static func from_array(a: Array) -> CaravanSim:
	if a.size() < 5 or not a[1] is PackedVector3Array or (a[1] as PackedVector3Array).size() < 2:
		return null
	var c := CaravanSim.new()
	c.id = int(a[0])
	c.set_route(a[1])
	c.distance = clampf(float(a[2]), 0.0, c.length())
	c.state = clampi(int(a[3]), 0, 2)
	c.tick = int(a[4])
	return c
