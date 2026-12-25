class_name CaseRun
extends RefCounted
## "الحقيبة" (Case Run), World of Warriors' own mode (the owner, Dec 12: "five modes is a bit few,
## add one of your own, your way"): one locked case waits at the district's landmark (the souq,
## the old gate, the square). Either side picks it up by walking over it and carries it home to
## its own end of the street; each case brought home is a point, the first to LIMIT wins. Whoever
## carries it is shown to everyone every PING_EVERY seconds, so the other side always knows where
## to cut them off; drop it (killed or knocked down) and it lies where it fell, for anyone, until
## it has lain untouched for IDLE_RETURN seconds and goes back to the landmark.
## Pure logic: decided by the server, sent to clients as a small array (to_array / from_array).

const LIMIT := 5
## Metres from the case that pick it up, and from a side's home that bring it in.
const REACH := 2.2
const HOME_RADIUS := 8.0
const IDLE_RETURN := 25.0
const PING_EVERY := 5.0
const CUT_OFF := 0.6
## A new case waits this much of the way from the landmark to the home of the side behind, for each
## case it is behind (the side that brought one home was back for the next before the others got
## there: 0 to 3 in 93 s in Baghdad, the mode probe, 2026-12-25).
const TOWARDS := 0.15
const UNFAIR := 1.4
## Points to the one who brings it home, and to the one who stops a carrier.
const RUN_POINTS := 300
const STOP_POINTS := 100

## The landmark (where it waits), and the two sides' homes, metres X/Z.
var start := Vector2.ZERO
var homes: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
## Who carries it (0: nobody), where it is (on the ground, or with them), and how long it has
## lain away from the landmark untouched.
var holder := 0
var pos := Vector3.ZERO
var idle := 0.0
var _ping := 0.0


func _init(start_at := Vector2.ZERO, home0 := Vector2.ZERO, home1 := Vector2.ZERO) -> void:
	start = start_at
	homes = [home0, home1]
	reset()


func reset() -> void:
	holder = 0
	pos = Vector3(start.x, 0.0, start.y)
	idle = 0.0
	_ping = 0.0


## One step. `bodies`: [id, team (0/1), position, standing (alive and not knocked)] each.
## What happened: {"picked": id} / {"dropped": id} / {"home": [id, team]} / {"back": true}, and
## "ping" when the carrier is due to be shown. Empty when nothing did.
func tick(dt: float, bodies: Array) -> Dictionary:
	var out := {}
	if holder != 0:
		var me: Array = []
		for b: Array in bodies:
			if int(b[0]) == holder:
				me = b
		if me.is_empty() or not bool(me[3]):
			out["dropped"] = holder
			holder = 0
			idle = 0.0
			return out
		pos = me[2]
		var team := int(me[1])
		if team >= 0 and team < 2 and Vector2(pos.x, pos.z).distance_to(homes[team]) < HOME_RADIUS:
			out["home"] = [holder, team]
			reset()
			return out
		_ping -= dt
		if _ping <= 0.0:
			_ping = PING_EVERY
			out["ping"] = true
		return out
	var away := Vector2(pos.x, pos.z).distance_to(start) > 0.5
	if away:
		idle += dt
		if idle >= IDLE_RETURN:
			reset()
			out["back"] = true
			return out
	for b: Array in bodies:
		var at: Vector3 = b[2]
		if bool(b[3]) and int(b[1]) >= 0 and Vector2(at.x - pos.x, at.z - pos.z).length() <= REACH and absf(at.y - pos.y) < 3.0:
			holder = int(b[0])
			idle = 0.0
			_ping = 0.0
			out["picked"] = holder
			break
	return out


## The new case's place, the landmark at `at` and the sides on `scores`.
func next_start(at: Vector2, scores: PackedInt32Array) -> Vector2:
	var gap := scores[0] - scores[1]
	return at.lerp(homes[1] if gap > 0 else homes[0], minf(absi(gap) * TOWARDS, 0.45))


## Whether a match whose time is up waits for the one who has it: carried for the side one behind,
## which would be level with it home.
func holds_time(team: int, scores: PackedInt32Array) -> bool:
	return holder != 0 and team in [0, 1] and scores[1 - team] - scores[team] == 1


## Where to cut a carrier off: on the way to their home, further along it the further there is to go.
static func cut_off(at: Vector3, way: Array, share := CUT_OFF) -> Vector3:
	var left := walk(at, way) * share
	var last := at
	for p: Vector3 in way:
		var step := last.distance_to(p)
		if step >= left:
			return last.lerp(p, left / maxf(step, 0.01))
		left -= step
		last = p
	return last


## The two sides' homes as good as each other: with one's walk (`way0`, `way1`: from the landmark at
## `at` to each) over UNFAIR times the other's, it is brought in along its way to the other's length.
static func fair_homes(at: Vector3, way0: Array, way1: Array) -> Array[Vector2]:
	var ways := [way0, way1]
	var w := [walk(at, way0), walk(at, way1)]
	var out: Array[Vector2] = []
	for side in 2:
		var home: Vector3 = (ways[side] as Array).back()
		if w[side] > w[1 - side] * UNFAIR:
			home = cut_off(at, ways[side], w[1 - side] / w[side])
		out.append(Vector2(home.x, home.z))
	return out


static func walk(from: Vector3, way: Array) -> float:
	var length := 0.0
	var last := from
	for p: Vector3 in way:
		length += last.distance_to(p)
		last = p
	return length


func to_array() -> Array:
	return [holder, pos.x, pos.y, pos.z, start.x, start.y, homes[0].x, homes[0].y, homes[1].x, homes[1].y]


static func from_array(a: Array) -> CaseRun:
	var c := CaseRun.new()
	if a.size() != 10:
		return c
	c.start = Vector2(a[4], a[5])
	c.homes = [Vector2(a[6], a[7]), Vector2(a[8], a[9])]
	c.holder = int(a[0])
	c.pos = Vector3(a[1], a[2], a[3])
	return c
