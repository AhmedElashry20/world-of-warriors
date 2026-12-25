class_name SquadPlay
extends RefCounted
## Server, combat operation: a squad's bots play as a squad. They leave the plane together (a
## player's mates run out with the player), glide down to one place, and keep by whoever leads
## them (BattleDrop.leader: the player, else the first bot up) when they have nobody to fight and
## nothing to pick up. The range holds one and calls it; the rules are BattleDrop's.

## Metres from the leader a bot at ease goes back from, how near it then looks for a place to be,
## and how often it looks (ticks at 60 a second).
const KEEP := 24.0
const NEAR := 16.0
const LOOK_EVERY := 90

var session: Node
## Squad -> the share of the plane's path it jumps at, and where it comes down (X/Z).
var jump := {}
var land := {}
## Squad -> the tick its player started down the hold.
var _out := {}
## Bot -> [tick to look again, place, the leader's spot then]: where it keeps by its leader.
var _by := {}
## Squad -> the ids in it, worked out once a second.
var _squads := {}
var _squads_until := -1


func _init(range_node: Node) -> void:
	session = range_node


## A new flight: nobody has a place yet.
func clear() -> void:
	jump.clear()
	land.clear()
	_out.clear()
	_by.clear()
	_squads_until = -1


func _ids(team: int) -> Array:
	var tick: int = session._tick
	if tick >= _squads_until:
		_squads_until = tick + Engine.physics_ticks_per_second
		_squads.clear()
		for id: int in session.tdm.teams:
			var t: int = session.tdm.teams[id]
			if not _squads.has(t):
				_squads[t] = []
			(_squads[t] as Array).append(id)
		for t: int in _squads:
			(_squads[t] as Array).sort_custom(func(a: int, b: int) -> bool: return absi(a) < absi(b))
	return _squads.get(team, [])


## The ids of `team` on their feet.
func up(team: int) -> Array:
	return _ids(team).filter(func(id: int) -> bool:
		var p: NetPlayer = session.players.get(id)
		return p != null and p.alive and not p.knocked)


## The player of `team` (0: bots only).
func _human(team: int) -> int:
	for id: int in _ids(team):
		if id > 0 and session.players.has(id):
			return id
	return 0


## Whether bot `id` should start down the hold, the plane `share` of its path along: with its
## player, or with its squad at the squad's own point.
func jumps(id: int, share: float) -> bool:
	if share < 0.0:
		return false
	var team: int = session.tdm.team_of(id)
	var mates := _ids(team)
	var place := maxi(mates.find(id), 0)
	var tps := Engine.physics_ticks_per_second
	var man := _human(team)
	if man != 0:
		var lead: NetPlayer = session.players[man]
		if not _out.has(team):
			if lead.in_plane and lead.plane_run <= 0.0:
				return false
			_out[team] = session._tick
		return session._tick >= int(_out[team]) + int(place * BattleDrop.GAP * tps)
	if not jump.has(team):
		_plan(team)
	return share >= float(jump[team]) + place * BattleDrop.GAP * session.PLANE_SPEED / maxf(session._plane_path, 1.0)


## A bots' squad given its point of the path and its landing, away from the squads placed before.
func _plan(team: int) -> void:
	var rng: RandomNumberGenerator = session._plane_rng
	var last: float = session._plane_last_out(session._plane_path)
	var share: float = rng.randf_range(0.08, 0.92) * last
	jump[team] = share
	var over: Vector3 = (session.plane[0] as Vector3) + (session.plane[1] as Vector3).normalized() * share * float(session._plane_path)
	var taken: Array[Vector2] = []
	for t: int in land:
		taken.append(land[t])
	land[team] = BattleDrop.landing(rng, Vector2(over.x, over.z), session.squad_places(), taken)


## A bot in the air: its stick and heading towards its squad's place (the player's own spot while
## the player leads). Falling free it glides sideways on (the stick forward dives, NetPlayer), and
## dives after a player already far below.
func steer(id: int, body: NetPlayer, f: NetInput) -> void:
	var team: int = session.tdm.team_of(id)
	var man := _human(team)
	var goal := Vector2.INF
	var below := 0.0
	if man != 0 and (session.players[man] as NetPlayer).alive and not (session.players[man] as NetPlayer).in_plane:
		var at: Vector3 = (session.players[man] as NetPlayer).global_position
		goal = Vector2(at.x, at.z)
		below = body.global_position.y - at.y
	elif land.has(team):
		goal = land[team]
	if goal == Vector2.INF:
		return
	goal += Vector2.from_angle(float(id) * 2.4) * BattleDrop.SPREAD * 0.6
	var to := goal - Vector2(body.global_position.x, body.global_position.z)
	if to.length() < 5.0:
		f.move = Vector2.ZERO
		return
	if body.chute or below > 25.0:
		f.yaw = atan2(-to.x, -to.y)
		f.move = Vector2(0.0, -1.0) if body.freefall or to.length() < 60.0 else Vector2(0.0, -0.6)
	else:
		f.yaw = atan2(-to.y, to.x)
		f.move = Vector2(1.0, 0.0)


## Where bot `id` goes to keep by its leader: INF when it leads, when it is near enough and has
## somewhere to be, or when the leader stands outside the circle (it then goes with the circle).
func keep_by(id: int, body: NetPlayer) -> Vector3:
	var team: int = session.tdm.team_of(id)
	var lead := BattleDrop.leader(up(team))
	if lead == 0 or lead == id:
		return Vector3.INF
	var him: NetPlayer = session.players[lead]
	var at := him.global_position
	if session.zone and not session.zone.contains(Vector2(at.x, at.z)):
		return Vector3.INF
	var kept: Array = _by.get(id, [])
	if not kept.is_empty() and session._tick < int(kept[0]) and (kept[2] as Vector3).distance_to(at) < NEAR:
		return kept[1]
	# (Each to their own side of the leader, on a street point there, else the leader's own spot.)
	var want := at + Vector3(cos(id * 2.4), 0.0, sin(id * 2.4)) * NEAR * 0.6
	var best := at
	var best_d := NEAR
	for q: Vector3 in session.squad_places():
		if absf(q.x - at.x) > NEAR or absf(q.z - at.z) > NEAR or absf(q.y - at.y) > 3.0:
			continue
		var d := q.distance_to(want)
		if d < best_d:
			best_d = d
			best = q
	_by[id] = [session._tick + LOOK_EVERY + posmod(id * 7, 40), best, at]
	return best
