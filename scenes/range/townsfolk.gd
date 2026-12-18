class_name Townsfolk
extends Node3D
## Townspeople. The server runs their day: each person walks to a goal (a stall to shop at, a
## bench to sit on, someone to talk to, or a spot on the street to look around), does it for a
## while, then picks the next goal. Walking uses steering: they speed up and slow down
## gradually, round corners, keep their own pace and step around each other and the players.
## The server sends positions and actions ten times a second; clients draw them INTERP seconds
## in the past, interpolated. They do not take hits yet. Gunfire nearby sends them running
## into the nearest open house away from it, or along the streets away from it where there is
## none, until it has been quiet for a while (hear_shot).

const AVATARS := [["male_adult_02", false], ["female_adult_01", true], ["male_adult_03", false],
	["male_adult_05", false], ["female_adult_04", true], ["male_adult_08", false], ["male_adult_01", false],
	["female_adult_02", true], ["male_adult_04", false]]
## Thobe colours: mostly white, some in the off-whites, greys and browns of the winter cloth.
const THOBES := [Color(0.86, 0.86, 0.84), Color(0.86, 0.86, 0.84), Color(0.86, 0.86, 0.84), Color(0.8, 0.78, 0.72),
	Color(0.62, 0.57, 0.48), Color(0.5, 0.52, 0.55), Color(0.42, 0.33, 0.25)]
const ABAYA := Color(0.03, 0.03, 0.035)
## Bisht colours: black, dark brown, camel and cream.
const BISHTS := [Color(0.035, 0.03, 0.028), Color(0.22, 0.14, 0.08), Color(0.5, 0.37, 0.2), Color(0.76, 0.7, 0.58)]
## Galabiya colours (Cairo): greys, blues, browns and off-white.
const GALABIYAS := [Color(0.55, 0.56, 0.58), Color(0.3, 0.36, 0.48), Color(0.45, 0.36, 0.27), Color(0.8, 0.78, 0.72), Color(0.38, 0.4, 0.36)]
const COUNT := 14
const RING := 11.0
const ACCEL := 1.6
const TURN := 5.0
const SEND_EVERY := 6
const INTERP := 0.15
const FIELDS := 5
const PERSONAL_SPACE := 1.1
## People within this distance of a shot run from it, at about this speed (m/s).
const FEAR_RANGE := 45.0
const FLEE_SPEED := 3.4
## Shelter from gunfire: houses whose doorway is within this distance (m) and whose way in along
## the streets is no longer than SHELTER_WAY, at most this many people in each, the way to each
## of the nearest few weighed.
const SHELTER_REACH := 40.0
const SHELTER_WAY := 65.0
const SHELTER_PEOPLE := 5
const SHELTER_TRIED := 5

## How people dress: "gulf" (thobes, ghutras, abayas), "cairo" (galabiyas and everyday clothes),
## "levant" (mostly everyday clothes).
var wardrobe := "gulf"
## The way between two points (an Array of points ending at the goal); empty uses the town's ring.
var router: Callable
## Rooms people take shelter in from gunfire: [room, the way in (from a street point to outside
## the doorway and inside it)] (CityMap.shelters), reached along `router`'s way to its start.
var shelters: Array = []
## The town that remembers (DistrictMemory): a quarter's standing at a place (Callable(Vector3) ->
## float, the server's). People keep out of the quarters that have turned hostile, stay away from
## their stalls and benches, and walk where it is peaceful.
var standing_at := Callable()
## Whether the straight walk between two points is clear of buildings (CityMap.clear_walk): a
## doorway in sight is run to straight, not by the street graph's nearest corners.
var clear_walk: Callable
## How deep a point on the ground stands inside a footprint (CityMap.inside_depth): a way along the
## streets that runs into a building further than WAY_INTO_WALLS is not taken to a shelter (the old
## cities' lanes cut corners in the map's data: someone ran 1.2 m deep along one, Damascus).
var depth_at: Callable
const WALL_SKIN := 0.3
const SLIDE_TURNS := [20.0, -20.0, 45.0, -45.0, 70.0, -70.0]
## (As WALL_SKIN: a way allowed 0.9 m in had a corner its walker was then held out of, Damascus.)
const WAY_INTO_WALLS := WALL_SKIN
var _server := false
var _rng := RandomNumberGenerator.new()
var _streets: Array[Vector3] = []
var _stalls: Array = []
var _benches: Array = []
## Server: one dictionary per person.
var _people: Array = []
## Client (and host): one model per person, and the animation time each has not yet played.
var _models: Array[SoldierModel] = []
var _anim_debt: PackedFloat32Array = []
## Host: everyone as they were before the latest tick, to draw them between the two.
var _before_tick := PackedFloat32Array()
var _frame := 0
## Client: recent snapshots as [server_time, PackedFloat32Array].
var _samples: Array = []
var _render := 0.0


func setup(is_server: bool, show: bool, streets: Array[Vector3], stalls: Array, benches: Array, seed_value: int) -> void:
	_server = is_server
	_streets = streets
	_stalls = stalls
	_benches = benches
	_rng.seed = seed_value
	if _server and not streets.is_empty():
		for i in COUNT:
			var p: Vector3 = streets[_rng.randi() % streets.size()]
			_people.append({
				"pos": p, "vel": Vector3.ZERO, "yaw": _rng.randf() * TAU, "pace": _rng.randf_range(1.0, 1.4),
				"route": [], "goal": {}, "doing": "", "timer": 0.0, "face": 0.0,
				"partner": -1, "talking": false, "swap": 0.0, "fear": 0.0,
				# The shelter they are going to or are in (-1: none), and the route points of its
				# way in, walked through exactly (a corner cut there goes through a wall).
				"shelter": -1, "tight": [],
			})
	if show:
		for i in COUNT:
			var m := SoldierModel.new()
			var a: Array = AVATARS[i % AVATARS.size()]
			m.avatar_name = a[0]
			m.female = a[1]
			m.dress = look(i, a[1], wardrobe)
			m.armed = false
			m.variant = i / AVATARS.size() + i
			m.manual_animation = true
			m.visible = false
			m.set_meta("far", 70.0)
			add_child(m)
			_models.append(m)
			_anim_debt.append(0.0)


## What person `i` wears; the same on every client (it depends only on the index).
static func look(i: int, female: bool, style := "gulf") -> Dictionary:
	var h := hash(i * 7919 + 13)
	if style == "levant" and h % 5 != 0:
		return {}
	if style == "cairo":
		if female:
			return {"robe": GALABIYAS[(h / 3) % GALABIYAS.size()].darkened(0.5), "head": "tarha", "female": true} if h % 3 != 0 else {}
		# About half the men in a galabiya, bare-headed; the rest in everyday clothes.
		return {"robe": GALABIYAS[(h / 3) % GALABIYAS.size()], "head": "none"} if h % 2 == 0 else {}
	if female:
		return {"robe": ABAYA, "head": "tarha", "female": true}
	var out := {"robe": THOBES[h % THOBES.size()], "head": "shemagh" if (h / 7) % 9 < 4 else "ghutra"}
	# About one man in four wears a bisht over the thobe.
	if (h / 63) % 4 == 0:
		out["bisht"] = BISHTS[(h / 252) % BISHTS.size()]
	return out


# --- Server -----------------------------------------------------------------

## Advance everyone by one tick. `others` are positions to keep clear of (the players).
## The physics frame of the last step, and how many frames lay between the last two steps.
var _tick_at := 0
var _tick_gap := 1


func tick(dt: float, others: PackedVector3Array = PackedVector3Array()) -> void:
	if _server and not _models.is_empty():
		_before_tick = snapshot()
	var frame_now := Engine.get_physics_frames()
	_tick_gap = clampi(frame_now - _tick_at, 1, 8)
	_tick_at = frame_now
	for i in _people.size():
		var p: Dictionary = _people[i]
		p["fear"] = maxf(p["fear"] - dt, 0.0)
		if p["doing"] == "":
			_walk(i, p, dt, others)
		else:
			_activity(i, p, dt)


func _walk(i: int, p: Dictionary, dt: float, others: PackedVector3Array) -> void:
	var route: Array = p["route"]
	var desired := Vector3.ZERO
	var accel := ACCEL
	if route.is_empty():
		_arrive(i, p)
	else:
		var target: Vector3 = route[0]
		var to := target - (p["pos"] as Vector3)
		to.y = 0.0
		var dist := to.length()
		var last := route.size() == 1
		# Cut each corner a little before the turn (not by a doorway); ease in to the final spot
		# (a room is reached anywhere near its middle: whoever came first stands there).
		var tight := (p["tight"] as Array).has(target)
		if p["shelter"] >= 0 and route.size() <= 2 and (p["pos"] as Vector3).distance_to(route[-1]) < 1.3:
			# In the shelter's room, wherever the others standing in it let them get.
			route.clear()
		elif not last and (dist < 0.5 or (dist < 1.6 and not tight and _shortcut_clear(p["pos"], route[1]))):
			# (The same rule, asked only within reach of the corner: asked every step, the walk
			# along the whole next stretch, every half metre of it, was most of the townspeople's
			# cost: 3.4 ms of a server's tick for fourteen people.)
			# (Turning early only where the short way to the next point is clear: past a building's
			# corner it ran a metre into the building, Damascus.)
			route.pop_front()
		elif last and dist < (1.3 if p["shelter"] >= 0 else 0.12):
			route.pop_front()
		var speed: float = p["pace"]
		# Afraid, or on the way into a shelter (still running when the fear has worn off).
		if p["fear"] > 0.0 or p["shelter"] >= 0:
			speed = FLEE_SPEED + (p["pace"] - 1.2)
		if last:
			speed *= clampf(dist / 1.4, 0.12, 1.0)
		elif tight and dist < 3.0:
			# Slowing for a doorway, and turning short there (at a run they would circle it).
			speed *= clampf(dist / 2.0, 0.3, 1.0)
			accel *= 3.0
		if dist > 0.001:
			desired = to / dist * speed
	desired += _separation(i, p["pos"], others)
	p["vel"] = (p["vel"] as Vector3).move_toward(desired, accel * dt)
	var was: Vector3 = p["pos"]
	p["pos"] += p["vel"] * dt
	# Along the streets (the next point not inside a building), never more than WALL_SKIN into one:
	# swinging wide round a corner, or pushed by the crowd, they went a metre into it (Damascus).
	if depth_at.is_valid() and not route.is_empty():
		var next: Vector3 = route[0]
		var now := Vector2((p["pos"] as Vector3).x, (p["pos"] as Vector3).z)
		# (Only from out in the street: on the way out of a house the way may go deeper first.)
		if float(depth_at.call(Vector2(next.x, next.z))) <= 0.2 and float(depth_at.call(now)) > WALL_SKIN \
				and float(depth_at.call(Vector2(was.x, was.z))) <= WALL_SKIN:
			# Along the wall instead: the step turned as little as will keep it out (sent back to
			# the same spot each step, one stood at a corner for good; only the step's east-west or
			# north-south part, one stood at a slanting wall for good).
			var v: Vector3 = p["vel"]
			p["pos"] = was
			for turn: float in SLIDE_TURNS:
				var part := v.rotated(Vector3.UP, deg_to_rad(turn)) * cos(deg_to_rad(turn))
				var slid := was + part * dt
				if float(depth_at.call(Vector2(slid.x, slid.z))) <= WALL_SKIN:
					p["pos"] = slid
					p["vel"] = part
					break
	var v: Vector3 = p["vel"]
	if v.length() > 0.15:
		p["yaw"] = lerp_angle(p["yaw"], atan2(-v.x, -v.z), 1.0 - exp(-TURN * dt))


## Server: a shot fired at `from`. People near it drop what they are doing and run into the
## nearest open house away from it (take_shelter), staying in until it has been quiet for a
## while; where there is none, to the street spot furthest from it (of a few), to stand and
## look round until the fear wears off.
func hear_shot(from: Vector3) -> void:
	for i in _people.size():
		var p: Dictionary = _people[i]
		var pos: Vector3 = p["pos"]
		if pos.distance_to(from) > FEAR_RANGE:
			continue
		var running: bool = p["fear"] > 0.0
		p["fear"] = _rng.randf_range(12.0, 20.0)
		if p["shelter"] >= 0:
			# Inside, or on the way in: another shot keeps them in longer.
			var stay: float = p["fear"] + _rng.randf_range(6.0, 12.0)
			if p["doing"] != "":
				p["timer"] = maxf(p["timer"], stay)
			elif not (p["goal"] as Dictionary).is_empty():
				p["goal"]["time"] = maxf(p["goal"]["time"], stay)
			continue
		if running:
			continue
		_finish(i, p)
		if _take_shelter(p, from):
			continue
		# Far from the shot, by a way that never leads back past it (the closest the way comes
		# to the shot counts most).
		var best := pos
		var best_route := [pos]
		var best_score := -INF
		var here := pos.distance_to(from)
		for spot: Vector3 in _flee_spots(from):
			var way := _route(pos, spot)
			if way.is_empty():
				continue
			var closest := here
			for q: Vector3 in way:
				closest = minf(closest, q.distance_to(from))
			var score := spot.distance_to(from) + 4.0 * (closest - here) + _rng.randf() * 3.0
			if score > best_score:
				best = spot
				best_route = way
				best_score = score
		var away := best - from
		p["goal"] = {"kind": "look", "pos": best, "face": atan2(-away.x, -away.z), "time": p["fear"]}
		p["route"] = best_route


## The street spots worth a way out from a shot at `from`: the FLEE_TRIED furthest from it (the
## score's main part), a way made to each. (A way to every spot of a city's street graph was made
## for each person who ran: in Riyadh one shot took 34 ms here, a stall of a third of a second on
## a phone, each time someone fired near the townspeople.)
const FLEE_TRIED := 8
func _flee_spots(from: Vector3) -> Array[Vector3]:
	if _streets.size() <= FLEE_TRIED:
		return _streets
	var picked: Array[Vector3] = []
	var dist := PackedFloat32Array()
	for spot: Vector3 in _streets:
		var d := spot.distance_to(from)
		if dist.size() == FLEE_TRIED and d <= dist[FLEE_TRIED - 1]:
			continue
		var at := dist.size()
		while at > 0 and dist[at - 1] < d:
			at -= 1
		picked.insert(at, spot)
		dist.insert(at, d)
		if dist.size() > FLEE_TRIED:
			picked.resize(FLEE_TRIED)
			dist.resize(FLEE_TRIED)
	return picked


## Sends person `p` into the open house that is quickest to get into without going towards the
## shot (of the SHELTER_TRIED nearest within SHELTER_REACH that are not full); false when there
## is none.
func _take_shelter(p: Dictionary, from: Vector3) -> bool:
	var pos: Vector3 = p["pos"]
	var here := pos.distance_to(from)
	var near: Array = []
	for k in shelters.size():
		var door: Vector3 = shelters[k][1][0]
		var d := Vector2(door.x - pos.x, door.z - pos.z).length()
		if d < SHELTER_REACH and _sheltering(k) < SHELTER_PEOPLE:
			near.append([d, k])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var best := -1
	var best_way: Array = []
	var best_score := -INF
	for n: Array in near.slice(0, SHELTER_TRIED):
		var way_in: Array = shelters[n[1]][1]
		# Along the streets to the way in (straight there when it is in sight), in and to the room.
		var way: Array = [way_in[0]] if clear_walk.is_valid() and clear_walk.call(pos, way_in[0]) else _route(pos, way_in[0])
		# (Standing between two street points, the way began at the nearer one even when it lay
		# behind them: five metres the wrong way, a turn, and back past where they stood. Straight
		# to the second when nothing is in between. Tripoli's old city, eight seconds lost of 25.)
		if depth_at.is_valid() and way.size() >= 2 and _shortcut_clear(pos, way[1]):
			way.pop_front()
		var street_part := way.duplicate()
		way = way + way_in.slice(1) + [shelters[n[1]][0]]
		if way.is_empty():
			continue
		if depth_at.is_valid() and _cuts_walls(pos, street_part):
			continue
		var length := 0.0
		var closest := here
		var prev := pos
		for q: Vector3 in way:
			length += prev.distance_to(q)
			closest = minf(closest, q.distance_to(from))
			prev = q
		if length > SHELTER_WAY:
			continue
		# Every metre nearer the shot the way comes counts as five more to run.
		var score := -length - 5.0 * (here - closest)
		if score > best_score:
			best = n[1]
			best_way = way
			best_score = score
	if best < 0:
		return false
	var room: Vector3 = shelters[best][0]
	var via: Array = shelters[best][1]
	var inward: Vector3 = (via[-1] as Vector3) - (via[-2] as Vector3)
	p["shelter"] = best
	p["tight"] = via.duplicate()
	p["goal"] = {"kind": "wait", "pos": room, "face": atan2(-inward.x, -inward.z), "time": p["fear"] + _rng.randf_range(6.0, 12.0)}
	p["route"] = best_way
	return true


## How many people are in shelter `k` or on their way in.
func _sheltering(k: int) -> int:
	var n := 0
	for p: Dictionary in _people:
		n += 1 if p["shelter"] == k else 0
	return n


## Others closer than PERSONAL_SPACE push this person aside, more the closer they are.
func _separation(i: int, pos: Vector3, others: PackedVector3Array) -> Vector3:
	var push := Vector3.ZERO
	var sheltering: int = _people[i]["shelter"] if (_people[i]["route"] as Array).size() <= 2 else -1
	for j in _people.size():
		# (Not those in the same room: the room is small, and they would hold each other in the
		# doorway.)
		if j != i and (sheltering < 0 or _people[j]["shelter"] != sheltering):
			push += _away(pos, _people[j]["pos"])
	for o in others:
		push += _away(pos, o) * 1.5
	return push


func _away(pos: Vector3, from: Vector3) -> Vector3:
	var d := pos - from
	d.y = 0.0
	var l := d.length()
	if l < 0.01 or l > PERSONAL_SPACE:
		return Vector3.ZERO
	return d / l * (PERSONAL_SPACE - l) * 1.8


func _arrive(i: int, p: Dictionary) -> void:
	var g: Dictionary = p["goal"]
	if g.is_empty():
		_choose(i, p)
		return
	p["doing"] = g["kind"]
	p["timer"] = g["time"]
	p["face"] = g["face"]
	if g["kind"] == "talk":
		var other: Dictionary = _people[g["partner"]]
		var to_me: Vector3 = (p["pos"] as Vector3) - (other["pos"] as Vector3)
		other["face"] = atan2(-to_me.x, -to_me.z)
		other["timer"] = g["time"]
		other["swap"] = 0.0
		p["swap"] = 0.0
		p["talking"] = true
		other["talking"] = false


func _activity(i: int, p: Dictionary, dt: float) -> void:
	p["vel"] = (p["vel"] as Vector3).move_toward(Vector3.ZERO, ACCEL * 2.0 * dt)
	p["pos"] += p["vel"] * dt
	p["yaw"] = lerp_angle(p["yaw"], p["face"], 1.0 - exp(-3.0 * dt))
	if p["doing"] in ["talk", "listen"] and p["partner"] >= 0:
		# Partners take turns: one talks, the other listens, swapping every few seconds.
		p["swap"] -= dt
		var other: Dictionary = _people[p["partner"]]
		if p["swap"] <= 0.0 and p["talking"]:
			p["swap"] = _rng.randf_range(2.5, 5.0)
			other["swap"] = p["swap"]
			p["talking"] = false
			other["talking"] = true
		p["doing"] = "talk" if p["talking"] else "listen"
	p["timer"] -= dt
	# Standing about in a quarter that has turned hostile: not for long.
	if p["shelter"] < 0 and p["timer"] > 2.0 and _shunned(p["pos"]):
		p["timer"] = 2.0
	if p["timer"] <= 0.0:
		_finish(i, p)


func _finish(i: int, p: Dictionary) -> void:
	var partner: int = p["partner"]
	if partner >= 0:
		var other: Dictionary = _people[partner]
		other["partner"] = -1
		other["doing"] = ""
		other["goal"] = {}
		other["route"] = []
	p["partner"] = -1
	p["doing"] = ""
	p["goal"] = {}
	p["route"] = []


## Picks the next goal: shopping, sitting, talking with someone, or a stroll and a pause. Someone
## in a shelter first goes back out through its doorway.
func _choose(i: int, p: Dictionary) -> void:
	var r := _rng.randf()
	var pos: Vector3 = p["pos"]
	var out_by: Array = []
	if p["shelter"] >= 0:
		var via: Array = shelters[p["shelter"]][1]
		out_by = via.duplicate()
		out_by.reverse()
		p["tight"] = via.duplicate()
		p["shelter"] = -1
		pos = via[0]
	var goal := {}
	if r < 0.3 and not _stalls.is_empty():
		var s: Array = _stalls[_rng.randi() % _stalls.size()]
		if not _taken(s[0]) and not _shunned(s[0]):
			goal = {"kind": "shop", "pos": s[0], "face": s[1], "time": _rng.randf_range(6.0, 14.0)}
	elif r < 0.45 and not _benches.is_empty():
		var b: Array = _benches[_rng.randi() % _benches.size()]
		if not _taken(b[0]) and not _shunned(b[0]):
			goal = {"kind": "sit", "pos": b[0], "face": b[1], "time": _rng.randf_range(15.0, 35.0)}
	elif r < 0.65:
		# Talk to the nearest free person within 25 m, standing or walking; a walker stops and
		# waits, as when you run into someone you know.
		var j := -1
		var best := 25.0
		for k in _people.size():
			var q: Dictionary = _people[k]
			var d := (q["pos"] as Vector3).distance_to(pos)
			if k != i and q["partner"] < 0 and q["shelter"] < 0 and not _by_doorway(q) and q["doing"] in ["", "look", "wait", "idle"] and d < best:
				best = d
				j = k
		var other: Dictionary = _people[j] if j >= 0 else {}
		if j >= 0:
			other["route"] = []
			other["goal"] = {}
			# Stand 1.3 m in front of them; they turn to face us when we arrive.
			var ahead := Vector3(-sin(other["yaw"]), 0.0, -cos(other["yaw"]))
			var at: Vector3 = (other["pos"] as Vector3) + ahead * 1.3
			goal = {"kind": "talk", "pos": at, "face": atan2(ahead.x, ahead.z), "time": _rng.randf_range(12.0, 25.0), "partner": j}
			p["partner"] = j
			other["partner"] = i
			other["doing"] = "listen"
			other["timer"] = 60.0
	if goal.is_empty():
		var kinds := ["look", "wait", "idle"]
		goal = {"kind": kinds[_rng.randi() % kinds.size()], "pos": _stroll_to(),
			"face": _rng.randf() * TAU, "time": _rng.randf_range(3.0, 10.0)}
	p["goal"] = goal
	p["route"] = out_by + _route(pos, goal["pos"])


## True while person `q` still has a doorway to go through (coming out of a shelter): stopped
## there to talk, they would stand in the house and their partner walk through its wall.
func _by_doorway(q: Dictionary) -> bool:
	for t: Vector3 in q["tight"]:
		if (q["route"] as Array).has(t):
			return true
	return false


## Whether the quarter at `spot` has turned hostile (DistrictMemory.HOSTILE): people keep out.
func _shunned(spot: Vector3) -> bool:
	return standing_at.is_valid() and float(standing_at.call(spot)) <= DistrictMemory.HOSTILE


## Where a stroll goes: of a few street points, the one in the most peaceful quarter (a little
## chance in it), never a hostile one while there is another.
func _stroll_to() -> Vector3:
	var best: Vector3 = _streets[_rng.randi() % _streets.size()]
	if not standing_at.is_valid():
		return best
	var best_score := -INF
	for k in 5:
		var spot: Vector3 = _streets[_rng.randi() % _streets.size()]
		var score := float(standing_at.call(spot)) + _rng.randf() * 30.0
		if score > best_score:
			best_score = score
			best = spot
	return best


func _taken(spot: Vector3) -> bool:
	for p: Dictionary in _people:
		var g: Dictionary = p["goal"]
		if not g.is_empty() and (g["pos"] as Vector3).distance_to(spot) < 0.5:
			return true
	return false


## Server: [x, z, yaw, speed, action] per person. "idle" plays the standing part of the walk
## blend (action 0, speed 0).
func snapshot() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for p: Dictionary in _people:
		var pos: Vector3 = p["pos"]
		var action := maxi(SoldierModel.ACTIONS.find(p["doing"]), 0)
		out.append_array([pos.x, pos.z, p["yaw"], (p["vel"] as Vector3).length(), action])
	return out


# --- Client -----------------------------------------------------------------

func apply(server_time: float, data: PackedFloat32Array) -> void:
	if not _samples.is_empty() and server_time <= _samples[-1][0]:
		return
	if _samples.is_empty():
		_render = server_time - INTERP
	_samples.append([server_time, data])
	while _samples.size() > 4:
		_samples.pop_front()


func _process(dt: float) -> void:
	var frame_t0 := Time.get_ticks_usec()
	_process_timed(dt)
	FrameCost.add("townsfolk", frame_t0)


func _process_timed(dt: float) -> void:
	if _models.is_empty():
		return
	_frame += 1
	if _server:
		# Between the last two ticks, by how far the frame is into the next one: drawn straight
		# from the latest tick, a body steps once or twice a frame, or not at all, as the frame
		# and tick rates drift apart (judder).
		# (How far from the last step to the next one, which may be more than one physics tick
		# away: the range steps the townspeople every other tick. Taken as one tick's share, each
		# body covered its two ticks' way in one and stood still the next: a sudden longer step in
		# 15.8 % of their walking frames on the owner's phone, against the players' 0.9 %.)
		var since := float(Engine.get_physics_frames() - _tick_at) + Engine.get_physics_interpolation_fraction()
		_show(_before_tick if _before_tick.size() == _people.size() * FIELDS else snapshot(), snapshot(), clampf(since / maxf(float(_tick_gap), 1.0), 0.0, 1.0), dt)
		return
	if _samples.is_empty():
		return
	var latest: float = _samples[-1][0]
	_render += dt
	if absf(_render - (latest - INTERP)) > 0.3:
		_render = latest - INTERP
	else:
		_render = lerpf(_render, latest - INTERP, 1.0 - exp(-2.0 * dt))
	var a: Array = _samples[0]
	var b: Array = _samples[-1]
	for i in range(_samples.size() - 1):
		if _samples[i + 1][0] >= _render:
			a = _samples[i]
			b = _samples[i + 1]
			break
	var t := 0.0 if b[0] == a[0] else clampf((_render - a[0]) / (b[0] - a[0]), 0.0, 1.0)
	_show(a[1], b[1], t, dt)


## Places and animates the models. Animation is stepped every frame within 30 m, every 2nd
## frame to 60 m and every 4th beyond (with the skipped time), which keeps a crowd affordable.
func _show(a: PackedFloat32Array, b: PackedFloat32Array, t: float, dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	for i in mini(_models.size(), a.size() / FIELDS):
		var k := i * FIELDS
		var x := a[k]
		var z := a[k + 1]
		var yaw := a[k + 2]
		var speed := a[k + 3]
		var action := int(a[k + 4])
		if b.size() == a.size():
			x = lerpf(x, b[k], t)
			z = lerpf(z, b[k + 1], t)
			yaw = lerp_angle(yaw, b[k + 2], t)
			speed = lerpf(speed, b[k + 3], t)
			action = int(b[k + 4]) if t > 0.5 else action
		var m := _models[i]
		m.visible = true
		m.position = Vector3(x, 0.0, z)
		m.rotation.y = yaw
		m.act(speed, SoldierModel.ACTIONS[clampi(action, 0, SoldierModel.ACTIONS.size() - 1)])
		_anim_debt[i] += dt
		var dist := cam.global_position.distance_to(m.position) if cam else 0.0
		var every := 1 if dist < 30.0 else (2 if dist < 60.0 else 4)
		if (_frame + i) % every == 0:
			m.step_animation(_anim_debt[i])
			_anim_debt[i] = 0.0


# --- Routes -----------------------------------------------------------------

## Walk along the streets: out to the square's ring, round it, and out to the destination.
## Whether the straight way from `a` to `b` keeps out of every footprint (no depth_at: yes).
func _shortcut_clear(a: Vector3, b: Vector3) -> bool:
	if not depth_at.is_valid():
		return true
	var n := maxi(int(a.distance_to(b) / 0.5), 1)
	for k in n + 1:
		var at := a.lerp(b, float(k) / n)
		if float(depth_at.call(Vector2(at.x, at.z))) > 0.2:
			return false
	return true


## Whether a way from `pos` through `points` runs deeper than WAY_INTO_WALLS into a footprint
## (looked at every half metre).
func _cuts_walls(pos: Vector3, points: Array) -> bool:
	var prev := pos
	for q: Vector3 in points:
		var n := maxi(int(prev.distance_to(q) / 0.5), 1)
		for k in n + 1:
			var at := prev.lerp(q, float(k) / n)
			if float(depth_at.call(Vector2(at.x, at.z))) > WAY_INTO_WALLS:
				return true
		prev = q
	return false


func _route(from: Vector3, to: Vector3) -> Array:
	return router.call(from, to) if router.is_valid() else route(from, to)


static func route(from: Vector3, to: Vector3) -> Array:
	if _on_axis(from) and _on_axis(to) and _same_arm(from, to):
		return [to]
	var out := []
	var i0 := _ring_index(from)
	var i1 := _ring_index(to)
	if Vector2(from.x, from.z).length() > RING + 0.5:
		out.append(_ring_point(i0))
	var step := 1 if wrapi(i1 - i0, 0, 12) <= 6 else -1
	var i := i0
	while i != i1:
		i = wrapi(i + step, 0, 12)
		out.append(_ring_point(i))
	out.append(to)
	return out


static func _ring_point(i: int) -> Vector3:
	var a := float(i) / 12.0 * TAU
	return Vector3(sin(a) * RING, 0.0, cos(a) * RING)


static func _ring_index(p: Vector3) -> int:
	return wrapi(roundi(atan2(p.x, p.z) / (TAU / 12.0)), 0, 12)


static func _on_axis(p: Vector3) -> bool:
	return (absf(p.x) < 0.5 or absf(p.z) < 0.5) and Vector2(p.x, p.z).length() > RING + 1.0


static func _same_arm(a: Vector3, b: Vector3) -> bool:
	if absf(a.x) < 0.5 and absf(b.x) < 0.5:
		return signf(a.z) == signf(b.z)
	if absf(a.z) < 0.5 and absf(b.z) < 0.5:
		return signf(a.x) == signf(b.x)
	return false
