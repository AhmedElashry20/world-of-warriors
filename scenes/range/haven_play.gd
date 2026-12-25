class_name HavenPlay
extends RefCounted
## A session's side of the guest houses (Havens): on the server who may knock, who is taken in and by
## which door he leaves, and the bots that make for one; on a client the room the local player sits in,
## what he hears there and his way out. The network calls are Range's (_rpc_haven_*).

## A bot without a bandage makes for an open house this near (m) once no one is in sight.
const BOT_REACH := 34.0
const BOT_HURT := 45.0
## The street from inside: everything past this is taken off the fight's sounds (Hz).
const DULL := 900.0

var session: Node
## Server: the guests: {house, door (-1 until he is on his way out)} by peer.
var guests := {}
## Client: the house the local player is in (-1: none), and its room.
var mine := -1
var room: HavenRoom
var _dull := -1


func _init(of: Node) -> void:
	session = of


func clear() -> void:
	guests.clear()
	_was_in = -1000000


## Server: `p` presses the use button hurt at a house still open: he knocks. False: nothing to knock at.
func knock(p: NetPlayer, reach := Havens.REACH) -> bool:
	var h: Havens = session.havens()
	if h == null or not can_be_guest(p) or not h.may_knock(p.peer_id):
		return false
	var i := h.near(p.global_position, reach)
	if i < 0 or not open_now(i):
		return false
	h.knock(p.peer_id, i)
	session.tell_haven("knock", i, 0, p.peer_id)
	# The bots down the street hear it.
	for id: int in session._bots:
		if session.tdm == null or session.tdm.enemies(id, p.peer_id):
			(session._bots[id] as BotBrain).hear_report(p.global_position, Havens.HEARD)
	return true


## Whether `p` is one a house takes in: hurt or down, on his feet in the street, no prize in his hands.
func can_be_guest(p: NetPlayer) -> bool:
	return p.alive and p.haven_left <= 0.0 and Havens.is_hurt(p.hp, p.knocked) and p.in_vehicle == 0 \
			and not (p.in_plane or p.freefall or p.chute) \
			and not (session.case_run != null and session.case_run.holder == p.peer_id)


## Whether house `i` stands, and inside the circle.
func open_now(i: int) -> bool:
	var h: Havens = session.havens()
	if h == null or h.used[i] or (session.map as CityMap).haven_down(i):
		return false
	return session.zone == null or (session.zone.contains(h.step_of(i, 0)) and session.zone.contains(h.step_of(i, 1)))


## Server: a guest asks to go (after the least of the stay).
func ask_out(p: NetPlayer) -> void:
	if guests.has(p.peer_id) and Havens.STAY - p.haven_left > Havens.LEAST and p.haven_left > Havens.AT_THE_DOOR:
		p.haven_left = Havens.AT_THE_DOOR


## Server, each tick.
func step(dt: float) -> void:
	var h: Havens = session.havens()
	if h == null:
		return
	for id: int in h.knocks.keys():
		var p: NetPlayer = session.players.get(id)
		var i: int = h.knocks[id][0]
		if p == null or not p.alive or p.in_vehicle != 0 \
				or Vector2(p.global_position.x, p.global_position.z).distance_to(h.step_of(i, 0)) > Havens.LET_GO:
			h.give_up(id)
	for o: Array in h.tick(dt):
		if open_now(o[1]):
			_take_in(session.players[o[0]], o[1])
	for id: int in guests.keys():
		var p: NetPlayer = session.players.get(id)
		if p == null or not p.alive or p.haven_left <= 0.0:
			guests.erase(id)
			continue
		var g: Dictionary = guests[id]
		if p.haven_left <= Havens.AT_THE_DOOR and int(g["door"]) < 0:
			g["door"] = _bot_door(p, g["house"]) if session._bots.has(id) else h.door_faced(g["house"], p.yaw)
			_stand_at(p, g["house"], g["door"])
			session.tell_haven("out", g["house"], g["door"], id)
		if p.haven_left <= 0.02:
			p.haven_left = 0.0
			guests.erase(id)


func _take_in(p: NetPlayer, i: int) -> void:
	var h: Havens = session.havens()
	h.take_in(p.peer_id, i)
	p.haven_left = Havens.STAY
	p.knocked = false
	p.revive = 0.0
	p.hp = maxf(p.hp, 1.0)
	p.leg_wound = false
	p.arm_wound = false
	p.bleed_rate = 0.0
	p.velocity = Vector3.ZERO
	guests[p.peer_id] = {"house": i, "door": -1}
	_stand_at(p, i, 0)
	session.tell_haven("in", i, 0, p.peer_id)


func _stand_at(p: NetPlayer, i: int, d: int) -> void:
	var h: Havens = session.havens()
	var at := h.step_of(i, d, 1.0)
	p.global_position = Vector3(at.x, 0.06, at.y)
	p.velocity = Vector3.ZERO


## The door a bot leaves by: the one further from its nearest enemy.
func _bot_door(p: NetPlayer, i: int) -> int:
	var h: Havens = session.havens()
	var near := [INF, INF]
	for id: int in session.players:
		var o: NetPlayer = session.players[id]
		if o == p or not o.alive or (session.tdm and not session.tdm.enemies(id, p.peer_id)):
			continue
		for d in 2:
			near[d] = minf(near[d], h.step_of(i, d).distance_to(Vector2(o.global_position.x, o.global_position.z)))
	return 0 if near[0] > near[1] else 1


## Server: a hurt bot with nothing to bind itself with and no one in sight makes for an open house, and
## knocks. The place it goes to, or INF.
func bot_goal(brain: BotBrain) -> Vector3:
	var h: Havens = session.havens()
	var b := brain.body
	if h == null or b.hp > BOT_HURT or b.knocked or brain.is_seeing() or b.loadout.heal_choice() != "" or not can_be_guest(b) or h._rests.has(b.peer_id):
		return Vector3.INF
	var i := h.nearest(b.global_position, BOT_REACH)
	if i < 0 or not open_now(i):
		return Vector3.INF
	if h.may_knock(b.peer_id):
		knock(b, 2.3)
	var at := h.step_of(i, 0)
	return Vector3(at.x, 0.1, at.y)


# --- The local player ---------------------------------------------------------

## The house in reach that the local player could knock at now (-1: none).
func in_reach() -> int:
	var h: Havens = session.havens()
	var p: NetPlayer = session.local_player
	if h == null or p == null or not can_be_guest(p) or not rested():
		return -1
	var i := h.near(p.global_position)
	return i if i >= 0 and open_now(i) else -1


## The open house to show the hurt player the way to (-1: none). (Looked for a few times a second.)
var _marked := -1
var _mark_look := 0
func marked() -> int:
	var now := Time.get_ticks_msec()
	if now < _mark_look:
		return _marked
	_mark_look = now + 250
	_marked = -1
	var h: Havens = session.havens()
	var p: NetPlayer = session.local_player
	if h and p and can_be_guest(p) and rested():
		var i := h.nearest(p.global_position, RangeHud.HAVEN_SEEN)
		if i >= 0 and open_now(i):
			_marked = i
	return _marked


## Client: when the local player was last taken in, and when he began the knock under way (msec).
var _was_in := -1000000
var _knocked_at := -1000000
func rested() -> bool:
	return Time.get_ticks_msec() - _was_in > (Havens.STAY + Havens.REST) * 1000.0


## How far the local player's knock has come (0 none .. 1 opened).
func knock_share() -> float:
	var t := (Time.get_ticks_msec() - _knocked_at) / 1000.0 / Havens.KNOCK
	return t if t < 1.15 and in_reach() >= 0 else 0.0


## Client: what the server says of the local player at house `i`.
func told(what: String, i: int) -> void:
	if what == "knock":
		_knocked_at = Time.get_ticks_msec()
	elif what == "in":
		mine = i
		_was_in = Time.get_ticks_msec()


func is_guest() -> bool:
	var p: NetPlayer = session.local_player
	return p != null and p.alive and p.haven_left > 0.0 and mine >= 0


## Every frame of a client (or a host that plays): into the room, about in it, and out.
func show(yaw: float, pitch: float) -> void:
	var p: NetPlayer = session.local_player
	# (The last moment he is already at the door: the street is shown as it ends.)
	var inside := is_guest() and p.haven_left > 0.05
	if inside and room == null:
		var h: Havens = session.havens()
		if h == null:
			return
		room = HavenRoom.new()
		room.setup(h.houses[mine], (session.map as CityMap).night)
		session.add_child(room)
		room.enter()
		if session._fx:
			session._fx.ear_at = Vector3(h.houses[mine][0][0].x, 1.4, h.houses[mine][0][0].y)
		_muffle(true)
	elif not inside and room != null:
		room.queue_free()
		room = null
		if session._fx:
			session._fx.ear_at = Vector3.INF
		_muffle(false)
		if p and p.camera:
			p.camera.make_current()
	if room:
		var others := PackedVector3Array()
		for id: int in session.players:
			var o: NetPlayer = session.players[id]
			if o != p and o.alive and o.haven_left <= 0.0:
				others.append(o.global_position)
		room.show_from(yaw, pitch, others)


func _muffle(on: bool) -> void:
	var bus := AudioServer.get_bus_index(AudioSetup.SFX)
	if bus < 0:
		return
	if on and _dull < 0:
		var low := AudioEffectLowPassFilter.new()
		low.cutoff_hz = DULL
		_dull = AudioServer.get_bus_effect_count(bus)
		AudioServer.add_bus_effect(bus, low)
	elif not on and _dull >= 0:
		AudioServer.remove_bus_effect(bus, _dull)
		_dull = -1


## Leaving the match from inside.
func close() -> void:
	_muffle(false)
