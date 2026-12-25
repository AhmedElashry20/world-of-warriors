class_name WarFight
extends RefCounted
## Server, a chapter of the war (WarRules): the sides' extra bots, how long the Legion's fallen wait,
## and its marksmen's places on the roofs, looking down on the landmark.

const EVERY := 15
## How far from the landmark a marksman's roof is, and how high.
const NEAR := 20.0
const FAR := 75.0
const LOW := 3.5
const HIGH := 22.0
## Places tried (one roof in fifty looks down on the landmark), and roofs enough; tries a tick, most
## of them a ray or two, in the warm-up.
const TRIES := 3000
const ENOUGH := 8
const TRIES_A_TICK := 14
const QUIET := 25.0

var session: Node
var chapter := 0
var roofs: Array[Vector3] = []
## Marksman -> their roof.
var posts := {}
## Marksman -> the tick they last fought.
var _quiet := {}
var _tried := 0
var _next := 0


func _init(range_node: Node, chapter_n: int) -> void:
	session = range_node
	chapter = chapter_n


func step() -> void:
	if session.hardpoint == null and session.tdm.phase != TdmMatch.Phase.WARMUP:
		return
	if chapter == 2 and _tried < TRIES and roofs.size() < ENOUGH:
		for i in TRIES_A_TICK:
			_look_for_roof()
	var tick: int = session._tick
	if tick < _next:
		return
	_next = tick + EVERY
	var m: TdmMatch = session.tdm
	var want := WarRules.extra(chapter, m.in_stretch())
	if chapter == 2 and roofs.is_empty():
		want = [0, 0]
	if want != m.extra:
		m.extra = want
		session._balance_bots()
	_post_marksmen()


## One place at random round the landmark: a flat roof with the landmark in plain sight from it.
func _look_for_roof() -> void:
	_tried += 1
	var at: Vector2 = session.landmark().get("pos", Vector2.ZERO)
	var a := randf() * TAU
	var p := at + Vector2(cos(a), sin(a)) * randf_range(NEAR, FAR)
	for r in roofs:
		if Vector2(r.x, r.z).distance_to(p) < 12.0:
			return
	var space: PhysicsDirectSpaceState3D = session.get_world_3d().direct_space_state
	var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, 80.0, p.y), Vector3(p.x, 1.0, p.y), 1))
	if down.is_empty() or (down["normal"] as Vector3).y < 0.98:
		return
	var top: Vector3 = down["position"]
	if top.y < LOW or top.y > HIGH:
		return
	# (Seen from where a man's eyes are down there, not only the ground at the middle.)
	var seen := 0
	for off: Vector2 in [Vector2.ZERO, Vector2(5, 0), Vector2(-5, 0), Vector2(0, 5), Vector2(0, -5)]:
		var aim := Vector3(at.x + off.x, 1.4, at.y + off.y)
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(top + Vector3.UP * 1.5, aim, 1)).is_empty():
			seen += 1
	if seen == 0:
		return
	# (Room to stand, level ground a step round.)
	for k in 4:
		var side := top + Vector3(cos(TAU * k / 4.0), 0.0, sin(TAU * k / 4.0)) * 0.6
		var under := space.intersect_ray(PhysicsRayQueryParameters3D.create(side + Vector3.UP * 1.5, side - Vector3.UP * 0.4, 1))
		if under.is_empty() or absf((under["position"] as Vector3).y - top.y) > 0.15:
			return
	roofs.append(top)


func _post_marksmen() -> void:
	for id: int in posts.keys():
		if not session._bots.has(id):
			posts.erase(id)
			_quiet.erase(id)
			continue
		# (Nobody in sight for QUIET s: over to another roof, unless a player is near enough to see.)
		var man: NetPlayer = session.players[id]
		if not man.alive or session._bots[id].state == BotBrain.State.COMBAT:
			_quiet[id] = session._tick
		elif session._tick - int(_quiet.get(id, session._tick)) > QUIET * Engine.physics_ticks_per_second and not _watched(man.global_position):
			_quiet[id] = session._tick
			man.respawn(start(id, man.global_position))
	if chapter != 2:
		return
	var men := mini(WarRules.ROOF_MEN, roofs.size())
	if posts.size() >= men:
		return
	var legion: Array = session._bots.keys().filter(func(id: int) -> bool: return session.tdm.team_of(id) == WarRules.LEGION and not posts.has(id))
	legion.sort()
	for id: int in legion.slice(0, men - posts.size()):
		posts[id] = Vector3.INF
		var p: NetPlayer = session.players[id]
		if session.weapon_datas.size() > 2:
			p.loadout.choose_primary(2)
			p.loadout.refill()
		p.respawn(start(id, p.global_position))


func _watched(at: Vector3) -> bool:
	for id: int in session.players:
		if id > 0 and (session.players[id] as NetPlayer).global_position.distance_to(at) < 90.0:
			return true
	return false


## Where `id` comes back: a marksman on a roof no other has, another than the last; else `usual`.
func start(id: int, usual: Vector3) -> Vector3:
	if not posts.has(id) or roofs.is_empty():
		return usual
	var free := roofs.filter(func(r: Vector3) -> bool: return not r in posts.values())
	if free.is_empty():
		return posts[id] if posts[id] != Vector3.INF else roofs[0]
	posts[id] = free[randi() % free.size()]
	return posts[id] + Vector3.UP * 0.05


## The roof `id` keeps to; INF: free to go.
func post(id: int) -> Vector3:
	return posts.get(id, Vector3.INF)


## Seconds `id` waits to come back; under 0: as in any match.
func wait(id: int) -> float:
	if session.tdm.team_of(id) != WarRules.LEGION:
		return -1.0
	var hp: Hardpoint = session.hardpoint
	return WarRules.legion_wait(chapter, session.tdm.clock, hp.holder if hp else Hardpoint.NOBODY, posts.has(id))
