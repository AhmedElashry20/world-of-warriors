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

const LIMIT := 3
## Metres from the case that pick it up, and from a side's home that bring it in.
const REACH := 2.2
const HOME_RADIUS := 8.0
const IDLE_RETURN := 25.0
const PING_EVERY := 5.0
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
