class_name StoryDirector
extends RefCounted
## Runs a story mission (StoryMission) on the server of a "story" match: finds its places on the
## city map, sends the enemies each step needs (team 1, bots, labelled as bots like every bot),
## keeps Rashid's section (two friendly bots) at the gate, puts the player back at the step's
## start after a fall (a checkpoint, as Call of Duty's campaign does), and tells the clients the
## mission's state and its radio lines. The mission's own rules stay in StoryMission.

## The player starts about this far (m) from the landmark; the car waits about EXTRACT_FROM off it.
const START_FROM := 130.0
const EXTRACT_FROM := 40.0
## Where the reach step ends: this far before the landmark along the way there.
const APPROACH_SHORT := 25.0
## Holding: a wave of HOLD_WAVE enemies every HOLD_EVERY seconds, from HOLD_FROM m off, with no more
## than HOLD_MAX alive at once.
const HOLD_EVERY := 18.0
const HOLD_WAVE := DifficultyLevels.HOLD_WAVE
const HOLD_FROM := Vector2(55.0, 85.0)
const HOLD_MAX := DifficultyLevels.HOLD_MAX
## A hold's last push: waves this often, and this many more alive at once.
const PUSH_EVERY := 9.0
const PUSH_MORE := 2
## What of a hit the one to keep alive takes in the last push and on the run to the car.
const ESCORT_DOWN := 0.3
## And before it.
const ESCORT_SHARE := 0.5
## Out of the fire this long, they patch themselves up, this much a second.
const ESCORT_BREATH := 4.0
const ESCORT_MEND := 7.0
## The chase to the way out: from this far behind the player, kept off the car, the second half later.
const CHASE_FROM := Vector2(38.0, 70.0)
const CHASE_OFF_CAR := 32.0
const CHASE_AGAIN := 12.0
## The level of the player who started the mission: sets the mercenaries' aim
## (StoryMission.enemy_skill).
var hero_level := 1
## The difficulty level the player asked for at Start, checked against DifficultyLevels (an unknown
## one is Normal). The mission carries it too (told to the clients).
var difficulty := "normal"
## The character the mission is played by (told at Start; checkpoints are signed for it) and the
## server's signing key (StoryCheckpoint). The step the run began from (0, or a resumed checkpoint's).
var hero_char := ""
var secret := PackedByteArray()
var started_at := 0
## How near a following companion keeps to the player (m).
const FOLLOW_NEAR := 3.0
const FOLLOW_REPLAN := 6.0
## Friendly bots kept at the landmark (Rashid's section).
const FRIENDS := 2
## Clearing: an enemy further off than this times the step's radius has fled (taken away).
const FLED_BEYOND := 1.5
## Seconds a fallen enemy lies before it is taken away.
const BODY_TIME := 6.0
## A stealth step: a sentry that has gone to look at where it heard the player, and that place lies
## within this many metres of them, has noticed them (the bots' own hearing, see spotted()).
const HEARD_NEAR := 12.0
## A sentry's post lies at least this far from where the player begins the step (they never begin
## the step under a sentry's nose).
const POST_APART := 30.0

var session: Node
var mission: StoryMission
var places := {}
## Bot ids sent by the mission (enemies) and Rashid's section, and the fallen to take away.
var enemies: Array[int] = []
var friends: Array[int] = []
var _fallen := {}
## Friends that fell in the step in play (the step's escort ally falling loses the mission).
var _friends_down := {}
var _wave_left := 0.0
var _pushing := false
## Those of the chase still to come, and when.
var _chase_left := 0
var _chase_wait := 0.0
var _chase_fell := false
## The one to keep alive: their health last seen, and how long since it fell.
var _ward_hp := 0.0
var _ward_safe := 0.0
## The points of the search in play (a "search" step): the server picks them when the step begins,
## clients are sent them (Range._rpc_story_points) to mark. Empty in other steps.
var search_points := PackedVector3Array()
## Mercenaries roam the search in play (they withdraw when it is done).
var _search_guards := false
## Sentries of a stealth ("unseen") step: bot id -> the post it stands at (they do not roam).
var _posts := {}
var _next_bot := -1
## The reward went out (once per run; the id makes a repeat harmless anyway).
var _paid := false
## The start of the step in play: where a fallen player comes back.
var checkpoint := Vector3.ZERO


func _init(owner: Node, mission_id: String) -> void:
	session = owner
	mission = StoryMission.load_mission(mission_id)
	if mission == null:
		push_error("StoryDirector: no mission %s" % mission_id)
		return
	secret = StoryCheckpoint.load_secret()
	_find_places()
	checkpoint = places["start"]


## The mission's places on the map: the landmark (CityMap.landmark: Masmak's gate in Riyadh), the
## start START_FROM off it along the streets, the end of the approach, and the car west of it.
func _find_places() -> void:
	var map: Node = session.map
	var points: PackedVector3Array = map.waypoints if map is CityMap else PackedVector3Array([Vector3.ZERO])
	var lm := Vector3.ZERO
	if map is CityMap:
		var l: Dictionary = (map as CityMap).landmark()
		if not l.is_empty():
			var at: Variant = l["pos"]
			lm = at if at is Vector3 else Vector3((at as Vector2).x, 0.1, (at as Vector2).y)
		else:
			var c := (map as CityMap).play_centre()
			lm = Vector3(c.x, 0.1, c.y)
	places["landmark"] = lm
	places["start"] = _point_at(points, lm, START_FROM, 0.0)
	# By the walk, not the straight line: 96 m across the houses was a 400 m walk round them.
	if map is CityMap:
		var best := INF
		for p in points:
			var straight := p.distance_to(lm)
			if straight < START_FROM * 0.5 or straight > START_FROM:
				continue
			# Room for a body (Cairo's first start was 0.4 m from a wall, its way on straight into it).
			if not (map as CityMap)._room_for_body(Vector2(p.x, p.z)):
				continue
			var off := absf((map as CityMap).walk_length(p, lm) - START_FROM)
			if off < best:
				best = off
				places["start"] = p
	places["extract"] = _point_at(points, lm, EXTRACT_FROM, -1.0)
	# By the walk too (40 m across the square from Masmak's gate was a 200 m walk round to it).
	if map is CityMap:
		var best_x := INF
		for p in points:
			if p.distance_to(lm) < 20.0 or p.distance_to(lm) > EXTRACT_FROM * 2.0 or not (map as CityMap)._room_for_body(Vector2(p.x, p.z)):
				continue
			var off_x := absf((map as CityMap).walk_length(lm, p) - EXTRACT_FROM * 1.5)
			if off_x < best_x:
				best_x = off_x
				places["extract"] = p
	var approach: Vector3 = lm
	if map is CityMap:
		var way: Array = (map as CityMap).route(places["start"], lm)
		approach = _back_along(way, lm, APPROACH_SHORT)
	places["landmark_approach"] = approach
	# Halfway along the walk from the start to the landmark (where a search can begin in the open,
	# before the place itself).
	places["mid"] = approach
	if map is CityMap:
		var way2: Array = (map as CityMap).route(places["start"], lm)
		var pts2: Array = [places["start"]]
		pts2.append_array(way2)
		pts2.append(lm)
		var total := 0.0
		for i in range(1, pts2.size()):
			total += (pts2[i] as Vector3).distance_to(pts2[i - 1] as Vector3)
		places["mid"] = _back_along(way2, lm, total * 0.5)


## The street point nearest `dist` m from `from`; `west` < 0 prefers the most westerly of those
## within 10 m of that distance.
static func _point_at(points: PackedVector3Array, from: Vector3, dist: float, west: float) -> Vector3:
	var best := points[0] if not points.is_empty() else from
	var score := INF
	for p in points:
		var off := absf(p.distance_to(from) - dist)
		var s := off + (p.x * 0.5 if west < 0.0 and off < 10.0 else 0.0)
		if s < score:
			score = s
			best = p
	return best


## The point `short` m before the end of the way `way` (which ends at `end`).
static func _back_along(way: Array, end: Vector3, short: float) -> Vector3:
	var pts: Array = way.duplicate()
	pts.append(end)
	var left := short
	for i in range(pts.size() - 1, 0, -1):
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i - 1]
		var d := a.distance_to(b)
		if d >= left:
			return a.lerp(b, left / d)
		left -= d
	return pts[0]


## The human playing the mission: the host's own player, or on a server the first who joined.
func _hero() -> NetPlayer:
	if session.local_player:
		return session.local_player
	var best := 0
	for id: int in session.players:
		if id > 0 and (best == 0 or id < best):
			best = id
	return session.players[best] if best != 0 else null


func place(name: String) -> Vector3:
	return places.get(name, places.get("landmark", Vector3.ZERO))


## Where a member of `team` comes back: the player and friends at the checkpoint, enemies (when
## one is sent) where the step needs them.
func spawn_for(team: int) -> Vector3:
	return checkpoint if team == 0 else place("landmark")


## The briefing read: play starts, Rashid's section takes the gate.
## `cp`: a checkpoint the player's side offers to resume from; honoured only if the server signed
## it for this character and mission (StoryCheckpoint.verify), else the mission starts at the
## beginning and the player's side is told to drop it. The player is moved to the checkpoint and
## given what they carried in.
func begin(level := 1, char_id := "", cp: Dictionary = {}, level_id := "normal") -> void:
	if mission == null or mission.state != StoryMission.State.BRIEFING:
		return
	hero_level = clampi(level, 1, 100)
	difficulty = DifficultyLevels.normalize(level_id)
	mission.difficulty = difficulty
	hero_char = char_id.left(64)
	var resume := false
	if not cp.is_empty():
		resume = StoryCheckpoint.verify(secret, hero_char, cp, mission)
		if not resume:
			push_warning("StoryDirector: refused a checkpoint for %s" % mission.id)
			_send_checkpoint({})
	started_at = int(cp["s"]) if resume else 0
	mission.begin(started_at)
	checkpoint = _checkpoint_for(mission.index)
	# Those who come along wait where the player meets them; Rashid's section is at the gate.
	var meet := place("landmark_approach") if mission.allies_follow else place("landmark")
	if resume and mission.allies_follow:
		meet = checkpoint
	for i in FRIENDS:
		var at_i := meet + Vector3(1.5 * i - 0.75, 0, 1.0)
		# A captive waits where it is held, not where the player meets the others.
		if i == mission.captive():
			at_i = place(_rescue_place())
		var id := _new_bot(0, at_i)
		friends.append(id)
	_enter_step()
	if resume:
		var me := _hero()
		if me:
			var carry := StoryCheckpoint.carry_of(cp)
			me.respawn(checkpoint)
			me.hp = minf(float(carry["hp"]), NetPlayer.MAX_HP)
			me.armor = float(carry["armor"])
			me.armor_level = int(carry["armor_level"]) if me.armor > 0.0 else 0
	_send()
	session._rpc_story_friends.rpc(friends)


func _checkpoint_for(index: int) -> Vector3:
	return place("start") if index == 0 else place(String(mission.steps[index - 1].get("at", "landmark")))


## A step is done and the next begun: a checkpoint for it, signed, goes to the player's side
## (which keeps it with the character), with what they carry now.
func _issue_checkpoint() -> void:
	var me := _hero()
	if me == null or hero_char.is_empty() or mission.index < 1 or mission.state != StoryMission.State.PLAYING:
		return
	var carry := {"hp": me.hp, "armor": me.armor if me.alive else 0.0, "armor_level": me.armor_level}
	_send_checkpoint(StoryCheckpoint.issue(secret, hero_char, mission, mission.index, carry))


## To the human playing it: a checkpoint to keep, or {} to drop the one they hold for this mission.
func _send_checkpoint(cp: Dictionary) -> void:
	var me := _hero()
	if me == null:
		return
	if me.peer_id == (session.my_id()):
		session._take_story_checkpoint(mission.id, cp)
	else:
		session._rpc_story_checkpoint.rpc_id(me.peer_id, mission.id, cp)


## The place name of the rescue step (where the captive is held): the first one from the step in play.
func _rescue_place() -> String:
	for j in range(mission.index, mission.steps.size()):
		if String(mission.steps[j].get("kind", "")) == "rescue":
			return String(mission.steps[j].get("at", "landmark"))
	return "landmark"


func _enter_step() -> void:
	_friends_down.clear()
	_pushing = false
	_chase_fell = false
	var s := mission.step()
	# A search that ended: the guards that roamed it withdraw.
	if _search_guards:
		_search_guards = false
		for id in enemies.duplicate():
			session._remove_bot(id)
		enemies.clear()
		_posts.clear()
	search_points = PackedVector3Array()
	# Back after a fall: at the start for the first step, else at the place the last step led to
	# (where the player stood when it ended; their own spot left them 80 m from the gate to hold).
	# (The place itself: the nearest street point to Masmak's courtyard is 48 m off it.)
	checkpoint = _checkpoint_for(mission.index)
	match String(s.get("kind", "")):
		"clear":
			var spots := _spots_around(place(String(s["at"])), 12.0, float(s.get("radius", 30.0)) * 0.8, _scaled(int(s["count"])))
			for p in spots:
				enemies.append(_new_bot(1, p))
		"hold":
			_wave_left = 3.0
			_pushing = false
		"extract":
			# (Those left of the hold are part of it.)
			_chase_left = maxi(_scaled(mission.chase()) - _alive_enemies().size(), 1) if mission.chase() > 0 else 0
			_chase_wait = 0.0
		"search":
			search_points = _search_points(place(String(s["at"])), float(s.get("radius", 60.0)), int(s.get("count", 1)))
			if mission.unseen():
				# Stealth: sentries at posts round the points (none within POST_APART of the player).
				var rad := float(s.get("radius", 60.0))
				_post_sentries(s, float(s.get("guard_near", rad * 0.3)), rad * 1.6)
			else:
				for p in _spots_around(place(String(s["at"])), float(s.get("radius", 60.0)) * 0.5, float(s.get("radius", 60.0)), _scaled(int(s.get("guards", 0)))):
					enemies.append(_new_bot(1, p))
					_search_guards = true
		"goto", "plant":
			# Sentries of a stealth reach or charge: posted in a ring round the place.
			if mission.unseen():
				_post_sentries(s, float(s.get("guard_near", 12.0)), float(s.get("guard_radius", 40.0)) * 0.8)
		"rescue":
			var gr := float(s.get("guard_radius", 30.0))
			for p in _spots_around(place(String(s["at"])), 12.0, gr * 0.8, _scaled(int(s.get("count", 0)))):
				enemies.append(_new_bot(1, p))
	_send()
	_send_points()


## The sentries of the stealth step `s`: `guards` (at the level) bots posted between `near` and `far`
## metres of the step's place and at least POST_APART from where the player begins it. They stand
## at their posts (steer) and are withdrawn when the step ends.
func _post_sentries(s: Dictionary, near: float, far: float) -> void:
	var at := place(String(s["at"]))
	# What a post must keep clear of: a sentry notices anyone within AiSenses.NOTICE_RANGE in any light,
	# facing them or not, so no post lies within that (and the reach to collect a point, and a little
	# more) of a search point, or of the place a reach or a charge is to be done at: the step could not
	# be won unseen otherwise.
	var clear: Array = []
	var keep := AiSenses.NOTICE_RANGE + 3.0
	if String(s.get("kind", "")) == "search":
		for pt in search_points:
			clear.append([pt, keep + StoryMission.SEARCH_REACH])
	else:
		clear.append([at, keep + float(s.get("radius", 6.0))])
		near = maxf(near, keep + float(s.get("radius", 6.0)))
	for p in _spots_around(at, near, far, _scaled(int(s.get("guards", 0))), checkpoint, POST_APART, clear):
		var id := _new_bot(1, p)
		enemies.append(id)
		_posts[id] = p
		_search_guards = true


## True while the step in play is a stealth step (Range: the sentries see only the player, and the
## allies hold their fire).
func is_stealth() -> bool:
	return mission != null and mission.state == StoryMission.State.PLAYING and mission.unseen()


## A sentry has taken the player in, by the bots' own senses (BotBrain._perceive, not a second
## perception): it is fighting them (it saw them, and by sight BotBrain targets them), or it has gone
## to look where it heard them (state INVESTIGATE with the place within HEARD_NEAR of them).
func spotted() -> bool:
	var me := _hero()
	if me == null or not me.alive:
		return false
	for id in enemies:
		var p: NetPlayer = session.players.get(id)
		var brain: BotBrain = session._bots.get(id)
		if p == null or brain == null or not p.alive:
			continue
		if brain.state == BotBrain.State.COMBAT and brain.target == me:
			return true
		if brain.state == BotBrain.State.INVESTIGATE and brain.last_known.distance_to(me.global_position) <= HEARD_NEAR:
			return true
	return false


## Server tick: the mission's clock and rules, waves, the fallen taken away.
func tick(dt: float) -> void:
	if mission == null:
		return
	# On the briefing (and after the end), the state now and then, for whoever has just joined.
	if mission.state != StoryMission.State.PLAYING:
		if Engine.get_physics_frames() % 30 == 0:
			_send()
		return
	var me: NetPlayer = _hero()
	var at := place(String(mission.step().get("at", "landmark")))
	var dist := me.global_position.distance_to(at) if me and me.alive else INF
	# Enemies alive within the step's radius of its place (a square is clear when none is left in
	# it); in a square to clear, one that wandered off past FLED_BEYOND of the radius has fled.
	var alive := 0
	var r_step := mission.radius()
	# (A rescue's guards are counted round the captive, a wider ring than its join distance.)
	if String(mission.step()["kind"]) == "rescue":
		r_step = float(mission.step().get("guard_radius", 30.0))
	for id in enemies.duplicate():
		var p: NetPlayer = session.players.get(id)
		if p == null or not p.alive:
			continue
		var d := p.global_position.distance_to(at)
		if String(mission.step()["kind"]) == "clear" and d > r_step * FLED_BEYOND:
			enemies.erase(id)
			session._remove_bot(id)
			continue
		if d <= r_step:
			alive += 1
	if String(mission.step()["kind"]) == "hold":
		_wave_left -= dt
		var last := mission.last_push()
		if last and not _pushing:
			_pushing = true
			_wave_left = 0.0
		if _wave_left <= 0.0:
			_wave_left = PUSH_EVERY if last else HOLD_EVERY
			var room := DifficultyLevels.hold_max(difficulty) + (PUSH_MORE if last else 0) - _alive_enemies().size()
			var wave := DifficultyLevels.hold_wave(difficulty)
			for p in _spots_around(at, HOLD_FROM.x, HOLD_FROM.y, mini(wave, room)):
				enemies.append(_new_bot(1, p))
	# The way out, with some after the player.
	if String(mission.step()["kind"]) == "extract" and me != null:
		if _chase_fell and me.alive:
			_regroup(me)
		_chase_fell = not me.alive
	if _chase_left > 0 and String(mission.step()["kind"]) == "extract" and me != null and me.alive:
		_chase_wait -= dt
		if _chase_wait <= 0.0:
			_chase_wait = CHASE_AGAIN
			var n := ceili(_chase_left * 0.5) if mission.step_time < 1.0 else _chase_left
			_chase_left -= n
			for p in _spots_around(me.global_position, CHASE_FROM.x, CHASE_FROM.y, n, at, CHASE_OFF_CAR):
				enemies.append(_new_bot(1, p))
	# The last few, a minute into clearing and still not down, have fled (one stuck behind a wall
	# 4 m from the player held the mission for minutes).
	if String(mission.step()["kind"]) == "clear" and mission.step_time > STRAGGLERS_FLEE and alive <= STRAGGLERS:
		for e in _alive_enemies():
			enemies.erase(e.peer_id)
			session._remove_bot(e.peer_id)
		alive = 0
	# A rescue's guards, called and still not come: those the player cannot see have fled (some are
	# shut in by the walls: Jeddah's rescue could not be finished, Algiers' waited on one for ever).
	if String(mission.step()["kind"]) == "rescue" and mission.step_time > GUARDS_FLEE and me != null and me.alive:
		for e in _alive_enemies():
			if not session._clear_way(me.eye_position(), e.eye_position()):
				enemies.erase(e.peer_id)
				session._remove_bot(e.peer_id)
				alive = maxi(alive - 1, 0)
	# A search: a point reached is collected (at once to the clients).
	if String(mission.step()["kind"]) == "search" and me != null and me.alive:
		var got := false
		for i in search_points.size():
			if Vector2(me.global_position.x - search_points[i].x, me.global_position.z - search_points[i].z).length() <= StoryMission.SEARCH_REACH and mission.mark_found(i):
				got = true
		if got:
			_send()
	var ally := mission.escort_ally()
	var ward: NetPlayer = session.players.get(friends[ally]) if ally >= 0 and ally < friends.size() else null
	if ward != null and ward.alive:
		_ward_safe = _ward_safe + dt if ward.hp >= _ward_hp else 0.0
		if _ward_safe > ESCORT_BREATH:
			ward.hp = minf(ward.hp + ESCORT_MEND * dt, NetPlayer.MAX_HP)
		_ward_hp = ward.hp
	var escort_down := ally >= 0 and ally < friends.size() and _friends_down.has(friends[ally])
	var r := mission.tick(dt, dist, alive, me != null and me.get_meta("use_held", false), escort_down, mission.unseen() and spotted())
	if mission.state == StoryMission.State.FAILED:
		# Lost on this tick (spotted, time up, the ally fell): the clients are told at once.
		_send()
		return
	for line: Dictionary in r["lines"]:
		session._rpc_story_line.rpc(String(line["who"]), String(line["say"]))
	if r["done"]:
		if mission.state == StoryMission.State.WON:
			_send()
			_pay()
			_send_checkpoint({})
			# What was planted goes up as the car pulls away.
			for st: Dictionary in mission.steps:
				if String(st["kind"]) == "plant" and bool(st.get("blast", true)):
					var blast := place(String(st["at"]))
					session._rpc_explode.rpc(-1, blast)
					session._explode_fx(-1, blast)
		else:
			_enter_step()
			_issue_checkpoint()
	elif Engine.get_physics_frames() % 15 == 0:
		_send()
		if Engine.get_physics_frames() % 150 == 0:
			_send_points()
	for id: int in _fallen.keys():
		_fallen[id] = float(_fallen[id]) - dt
		if float(_fallen[id]) <= 0.0:
			_fallen.erase(id)
			enemies.erase(id)
			session._remove_bot(id)


## The mission is won: the human playing it is told the experience, with the mission's transaction
## id (the player's own side takes it once, see Range._take_story_xp).
func _pay() -> void:
	if _paid or mission == null:
		return
	_paid = true
	var me := _hero()
	if me == null:
		return
	# The level's own id and amount: the player's side credits what exceeds the best level it has been
	# paid for (StoryMission.reward_due), so no level pays twice and a harder one pays the difference.
	# A won mission counts towards challenges, with its level.
	session._challenge(me.peer_id, "story_won", {"difficulty": difficulty})
	var txn := StoryMission.reward_txn(mission.id, difficulty)
	var xp := StoryMission.reward_xp(mission.xp, difficulty)
	if me.peer_id == (session.my_id()):
		session._take_story_xp(xp, txn)
	else:
		session._rpc_story_xp.rpc_id(me.peer_id, xp, txn)


## An enemy fell: it stays down (no respawn) and is taken away a little later.
func on_down(id: int) -> void:
	if id in enemies:
		_fallen[id] = BODY_TIME


## A friendly soldier of the mission fell.
func on_friend_down(id: int) -> void:
	if id in friends:
		_friends_down[id] = true


## A captive not yet reached cannot be hurt (its guards would shoot it before the player came).
func is_shielded(id: int) -> bool:
	if mission == null or mission.state != StoryMission.State.PLAYING:
		return false
	var i := friends.find(id)
	return i >= 0 and i == mission.captive()


func is_enemy(id: int) -> bool:
	return id in enemies


## What a hit from `attacker_id` on `victim_id` is multiplied by: the level's `damage` when a mercenary
## hurts the player, else 1.
func damage_factor(attacker_id: int, victim_id: int) -> float:
	if mission == null or mission.state != StoryMission.State.PLAYING or not attacker_id in enemies:
		return 1.0
	var me := _hero()
	# The one to keep alive keeps their head down in the last attack and on the run to the car: a
	# mission is not lost to a bullet its player could do nothing about.
	if mission != null and friends.find(victim_id) >= 0 and friends.find(victim_id) == mission.escort_ally():
		return ESCORT_DOWN if _pushing or _chasing() else ESCORT_SHARE
	return DifficultyLevels.mult(difficulty, "damage") if me != null and me.peer_id == victim_id else 1.0


## Back on their feet after falling on the way to the car: those standing over the place they came
## back to have moved off, and half of the rest have given up, those nearest the car first (four at
## the checkpoint killed the same player twelve times over in Cairo; six between it and the car, six
## times in Algiers). A few come again.
func _regroup(me: NetPlayer) -> void:
	var car := place(String(mission.step().get("at", "extract")))
	var left := _alive_enemies()
	left.sort_custom(func(a: NetPlayer, b: NetPlayer) -> bool:
		return a.global_position.distance_squared_to(car) < b.global_position.distance_squared_to(car))
	var going := ceili(left.size() * 0.5)
	for i in left.size():
		if i < going or left[i].global_position.distance_to(me.global_position) < CHASE_FROM.x:
			enemies.erase(left[i].peer_id)
			session._remove_bot(left[i].peer_id)
	_chase_left = mini(_chase_left, 1) if left.size() > 1 else 0
	_chase_wait = CHASE_AGAIN * 0.5


func _chasing() -> bool:
	return mission.chase() > 0


## `n` enemies the mission sends, at this level.
func _scaled(n: int) -> int:
	return DifficultyLevels.scaled(n, DifficultyLevels.mult(difficulty, "enemies"))


## What a bot of the mission heads for: enemies the step's place (fighting on the way), Rashid's
## section the gate.
func steer(id: int, brain: BotBrain) -> PackedVector3Array:
	# A sentry of a stealth step stands at its post (it looks about there, and walks no further).
	if _posts.has(id):
		brain.objective = Vector3.INF
		brain.hurry = false
		return PackedVector3Array([_posts[id]])
	var goal := place(String(mission.step().get("at", "landmark"))) if id in enemies else place("landmark")
	# Companions who come along: with the player, a few metres off, until there is a place to hold.
	# A captive stays where it is held until it is reached.
	if id in friends and friends.find(id) == mission.captive():
		goal = place(_rescue_place())
		brain.objective = goal
		brain.objective_radius = 2.0
		brain.hurry = false
		return PackedVector3Array([goal])
	if id in friends and mission.allies_follow and _hero() and String(mission.step().get("kind", "")) in ["goto", "clear", "extract", "search", "rescue"]:
		var me := _hero().global_position
		var side := Vector3(1.6 if friends.find(id) == 0 else -1.6, 0.0, 1.8)
		goal = me + Basis(Vector3.UP, _hero().yaw) * side
		brain.objective = goal
		brain.objective_radius = FOLLOW_NEAR
		brain.hurry = me.distance_to(brain.body.global_position) > FOLLOW_NEAR * 3.0
		# A new way once the player has moved on (it kept walking its first way to where the
		# player had been, and fell 100 m behind); not every tick, the way costs a route.
		if brain._goal.distance_to(goal) > FOLLOW_REPLAN:
			brain._route = []
			brain._goal = goal
		return PackedVector3Array([goal])
	# The last of a square to clear come for the player (one hid in a house for minutes).
	if id in enemies and _stragglers() and _hero():
		goal = _hero().global_position
	# (On the way out they are after the player, not the car.)
	if id in enemies and String(mission.step().get("kind", "")) == "extract" and _hero():
		goal = _hero().global_position
	brain.objective = goal
	brain.objective_radius = 6.0
	brain.hurry = true
	return PackedVector3Array([goal])


## Clearing, a while in, with STRAGGLERS or fewer left: they come for the player, and the marker
## shows the nearest of them.
const STRAGGLERS := 2
const STRAGGLE_AFTER := 25.0
const STRAGGLERS_FLEE := 60.0
## A rescue's guards all come, once they have been waited for long enough: Jeddah's stood three walls
## off while the time ran out.
const GUARDS_COME := 35.0
const GUARDS_FLEE := 65.0
func _stragglers() -> bool:
	if String(mission.step().get("kind", "")) == "rescue":
		return mission.step_time > GUARDS_COME and not _alive_enemies().is_empty()
	return String(mission.step().get("kind", "")) == "clear" and mission.step_time > STRAGGLE_AFTER and _alive_enemies().size() <= STRAGGLERS


func _alive_enemies() -> Array[NetPlayer]:
	var out: Array[NetPlayer] = []
	for id in enemies:
		var p: NetPlayer = session.players.get(id)
		if p and p.alive:
			out.append(p)
	return out


func _send() -> void:
	var target := place(String(mission.step().get("at", "landmark")))
	if _stragglers() and _hero():
		var best := INF
		for e in _alive_enemies():
			var d := e.global_position.distance_to(_hero().global_position)
			if d < best:
				best = d
				target = e.global_position
	# A search: the nearest point not yet collected.
	if String(mission.step().get("kind", "")) == "search" and _hero() and mission.state == StoryMission.State.PLAYING:
		var near := INF
		for i in search_points.size():
			if mission.found & (1 << i) == 0 and search_points[i].distance_to(_hero().global_position) < near:
				near = search_points[i].distance_to(_hero().global_position)
				target = search_points[i]
	session._rpc_story.rpc(mission.id, mission.to_array(), target)
	# The places once in a while (they never change): the briefing's map draws them.
	if mission.state == StoryMission.State.BRIEFING or Engine.get_physics_frames() % 300 == 0:
		session._rpc_story_places.rpc(places)


## The search's points to the clients (they never change within a step).
func _send_points() -> void:
	session._rpc_story_points.rpc(search_points)


## `n` street points spread round `at` between 0.35 and 1.0 of `radius` m off, at least
## SEARCH_APART m from each other where the streets allow: the same on every run of a map (the
## points of a search). Always `n` of them (a ring when the map has too few street points).
const SEARCH_APART := 14.0
func _search_points(at: Vector3, radius: float, n: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	var spots := _spots_around(at, radius * 0.35, radius, n * 3)
	# Round the circle first (the spots are sorted by angle), then any that fit.
	var order: Array[int] = []
	for i in n:
		order.append((i * spots.size()) / n)
	for k in spots.size():
		order.append(k)
	for gap: float in [SEARCH_APART, 1.0]:
		for k in order:
			if out.size() >= n:
				break
			var ok := true
			for q in out:
				if q.distance_to(spots[k]) < gap:
					ok = false
			if ok:
				out.append(spots[k])
	var i := 0
	while out.size() < n:
		out.append(at + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / n) * radius * 0.6)
		i += 1
	return out


func _new_bot(team: int, at: Vector3) -> int:
	while session.players.has(_next_bot) or session.tdm.teams.has(_next_bot):
		_next_bot -= 1
	var id := _next_bot
	_next_bot -= 1
	session.tdm.teams[id] = team
	session.tdm.stats[id] = [0, 0, 0]
	session._add_bot(id)
	var p: NetPlayer = session.players[id]
	p.global_position = at + Vector3(0, 0.1, 0)
	if team == 1 and session._bots.has(id):
		(session._bots[id] as BotBrain).skill = StoryMission.skill_for(hero_level, mission.tier, difficulty)
	return id


## `n` street points between `near` and `far` m from `at`, spread round it.
## `avoid_from`/`avoid_r`: points within `avoid_r` m of it are left out (when that leaves none, they
## are not).
## `clear`: [point, radius] pairs the same way (each applied in turn, while it leaves some).
func _spots_around(at: Vector3, near: float, far: float, n: int, avoid_from := Vector3.INF, avoid_r := 0.0, clear: Array = []) -> Array[Vector3]:
	var out: Array[Vector3] = []
	if n <= 0:
		return out
	var map: Node = session.map
	var pool: Array[Vector3] = []
	if map is CityMap:
		for p in (map as CityMap).waypoints:
			var d := p.distance_to(at)
			if d >= near and d <= far:
				pool.append(p)
		if avoid_from != Vector3.INF and avoid_r > 0.0:
			var kept: Array[Vector3] = []
			for p in pool:
				if p.distance_to(avoid_from) >= avoid_r:
					kept.append(p)
			if not kept.is_empty():
				pool = kept
		if not clear.is_empty() and not pool.is_empty():
			# Clearance of each spot: the least of its distance to each point, less that point's radius.
			var room := {}
			var kept2: Array[Vector3] = []
			for p in pool:
				var least := INF
				for c: Array in clear:
					least = minf(least, p.distance_to(c[0] as Vector3) - float(c[1]))
				room[p] = least
				if least >= 0.0:
					kept2.append(p)
			if kept2.size() >= n:
				pool = kept2
			else:
				# Too few clear of them all: the most clear ones (the best the map gives).
				pool.sort_custom(func(a: Vector3, b: Vector3) -> bool: return float(room[a]) > float(room[b]))
				pool = pool.slice(0, maxi(n, 6))
	if pool.is_empty():
		for i in n:
			out.append(at + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / n) * (near + far) * 0.5)
		return out
	pool.sort_custom(func(a: Vector3, b: Vector3) -> bool: return atan2(a.z - at.z, a.x - at.x) < atan2(b.z - at.z, b.x - at.x))
	for i in n:
		out.append(pool[(i * pool.size()) / n])
	return out
