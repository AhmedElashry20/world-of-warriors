class_name ShrinkingZone
extends RefCounted
## The safe circle of a combat operation (as in PUBG): it starts round the whole fighting area,
## then in phases waits, shows where the next, smaller circle will be, and closes to it; outside
## it a player loses health every second, more in later phases. Decided by the server and sent to
## clients as a small array (to_array / from_array). Pure logic, no nodes; the same seed gives the
## same circles on every machine.

enum State { WAITING, SHRINKING, DONE }

## Each phase: seconds waiting (the next circle shown), seconds closing to it, the next circle's
## radius as a share of the current one, and the health lost per second outside during it.
## (The first wait 40 → 150 s on Oct 31: the drop slowed to 21-38 s and the plane takes its own
## time across, so the first circle was closing on players still in the air, as PUBG's does not.
## Then on Nov 7, with 48 players and a 640 m area, the owner: "the zone is small and fast": a
## wait of 15-30 s and a close of 15-30 s after the first, about 4 minutes in all. Now about 14,
## as PUBG Mobile's are long, a phase more and each closing slower. Dec 12: the first wait counts
## from the last landing (`hold`). Then the owner, the same evening: "after 3 minutes, spread the
## game over 25 minutes until the zone closes completely, like PUBG": eight phases, the first wait
## 3 minutes and the last circle gone 25 minutes after the last landing (sum of the waits and
## closes: 1500 s), the early circles slow and gentle, the late ones quick and hard.)
const PHASES := [
	[180.0, 240.0, 0.55, 0.4],
	[150.0, 150.0, 0.6, 1.0],
	[120.0, 110.0, 0.55, 2.0],
	[100.0, 80.0, 0.55, 4.0],
	[90.0, 60.0, 0.5, 6.0],
	[70.0, 45.0, 0.5, 9.0],
	[45.0, 30.0, 0.5, 12.0],
	[15.0, 15.0, 0.0, 16.0],
]

var state := State.WAITING
var phase := 0
## While true the first wait does not count down: set by the server while anyone is still aboard
## the plane, falling or under a canopy (the owner, Dec 12: "why does the circle close before I
## jump, why not as PUBG"). The first circle is shown from the start; its wait runs from the
## landing of the last one down.
var hold := false
## Seconds left in the current wait or close.
var clock := 0.0
## The circle now (it moves while closing), where it was when this close began, and the next one.
var centre := Vector2.ZERO
var radius := 0.0
var _from_centre := Vector2.ZERO
var _from_radius := 0.0
var next_centre := Vector2.ZERO
var next_radius := 0.0
var _area := Rect2()
var _rng := RandomNumberGenerator.new()
## How crowded the match still is for this phase (set by the server each tick, `pace`): 1 as many
## standing as a full match has by now; fewer, and the waits and closes are cut (WAIT_LEAST and
## CLOSE_LEAST of their length at the least), so a match that lost most of its people early is not
## 20 minutes of nobody. A full match keeps the owner's 25 minutes (PHASES).
var crowd := 1.0
const WAIT_LEAST := 0.33
const CLOSE_LEAST := 0.5
## The share of a match's people a full one still has standing in each phase (a big mobile
## battle's usual curve: about half gone by the second circle).
const STANDING := [1.0, 0.6, 0.42, 0.3, 0.2, 0.13, 0.08, 0.05]
## How long the close under way takes in all (PHASES's, or less: `crowd`).
var _close_total := 0.0


## A zone over `area` (the fighting area, metres in X/Z): the first circle holds all of it.
func _init(area := Rect2(-180, -180, 360, 360), seed_value := 1) -> void:
	_area = area
	_rng.seed = seed_value
	centre = area.get_center()
	radius = area.size.length() * 0.5
	_from_centre = centre
	_from_radius = radius
	clock = PHASES[0][0]
	_pick_next()


## Server, each tick: `up` of the `lobby` who started are still standing. A wait longer than the
## crowd earns is cut there and then (every side sees the clock drop and says so, MatchCalls).
func pace(up: int, lobby: int) -> void:
	crowd = crowd_at(phase, up, lobby)
	if state == State.WAITING and not (hold and phase == 0):
		clock = minf(clock, float(PHASES[mini(phase, PHASES.size() - 1)][0]) * maxf(crowd, WAIT_LEAST))


## How crowded phase `p` is with `up` of `lobby` standing: 1 as a full match or more, down to 0.
static func crowd_at(p: int, up: int, lobby: int) -> float:
	var due := float(lobby) * float(STANDING[clampi(p, 0, STANDING.size() - 1)])
	return clampf(float(up) / maxf(due, 1.0), 0.0, 1.0)


func tick(dt: float) -> void:
	if state == State.DONE:
		return
	if hold and phase == 0 and state == State.WAITING:
		return
	clock -= dt
	if state == State.SHRINKING:
		var total: float = _close_total if _close_total > 0.0 else float(PHASES[phase][1])
		var t := clampf(1.0 - clock / total, 0.0, 1.0)
		centre = _from_centre.lerp(next_centre, t)
		radius = lerpf(_from_radius, next_radius, t)
	if clock > 0.0:
		return
	if state == State.WAITING:
		state = State.SHRINKING
		_close_total = float(PHASES[phase][1]) * maxf(crowd, CLOSE_LEAST)
		clock = _close_total
		_from_centre = centre
		_from_radius = radius
		return
	# Closed: the next phase waits, or it is over.
	centre = next_centre
	radius = next_radius
	phase += 1
	if phase >= PHASES.size():
		state = State.DONE
		clock = 0.0
		return
	state = State.WAITING
	clock = PHASES[phase][0]
	_pick_next()


## True when `p` (X/Z) is inside the safe circle.
func contains(p: Vector2) -> bool:
	return p.distance_to(centre) <= radius


## Health lost per second outside the circle now (the last phase's once it is over).
func damage_per_second() -> float:
	return PHASES[mini(phase, PHASES.size() - 1)][3]


## The next circle: its radius a share of this one's, its centre anywhere that keeps it inside
## this circle and (as far as it fits) inside the fighting area.
func _pick_next() -> void:
	var share: float = PHASES[phase][2]
	next_radius = radius * share
	var room := maxf(radius - next_radius, 0.0)
	var c := centre + Vector2.from_angle(_rng.randf() * TAU) * room * sqrt(_rng.randf())
	var lo := _area.position + Vector2.ONE * minf(next_radius, _area.size.x * 0.5)
	var hi := _area.end - Vector2.ONE * minf(next_radius, _area.size.x * 0.5)
	c = c.clamp(lo, hi)
	# Clamping into the area must not push it out of the current circle.
	if c.distance_to(centre) > room:
		c = centre + (c - centre).normalized() * room
	next_centre = c


func to_array() -> Array:
	return [state, phase, clock, centre.x, centre.y, radius, next_centre.x, next_centre.y, next_radius, _from_centre.x, _from_centre.y, _from_radius]


## A zone as the server sent it (clients only draw it; the server decides the damage).
static func from_array(a: Array) -> ShrinkingZone:
	var z := ShrinkingZone.new()
	if a.size() != 12:
		return z
	z.state = int(a[0]) as State
	z.phase = int(a[1])
	z.clock = float(a[2])
	z.centre = Vector2(a[3], a[4])
	z.radius = float(a[5])
	z.next_centre = Vector2(a[6], a[7])
	z.next_radius = float(a[8])
	z._from_centre = Vector2(a[9], a[10])
	z._from_radius = float(a[11])
	return z
