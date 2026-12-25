class_name TrailPlay
extends RefCounted
## A session's side of the prints in the sand (Trail): on the server and on every client, the prints left by
## whoever walks or drives where the ground is sand; on the server the bots that come on an enemy's and
## go after him; for the local player the tracker's reading: crouched and looking at them, he is told
## what went by, how long ago and which way, and sees that one's prints plainly for a while.
##
## No message is sent for it: each works the prints out from the players it sees move. Whoever walks
## backwards leaves prints that point the way he came.

## Seconds of looking before the prints are read, how far off, and how wide a patch of ground.
const LOOK := 0.6
const LOOK_FAR := 5.0
const PATCH := 1.3
## Seconds the prints read are shown plainly after.
const SHOWN := 14.0
## Whose number a car's prints carry: past any player's or bot's.
const CARS := 1 << 40
## Bots: they notice prints this near, this fresh, look this often (s), and go on this far ahead.
const BOT_NEAR := 4.5
const BOT_FRESH := 35.0
const BOT_LOOKS := 1.5
const BOT_RESTS := 12.0
const BOT_AHEAD := 14.0

var session: Node
var trail := Trail.new()
var view: TrailView
## By player and by car: [last place, how far since the last print, the last print's side].
var _steps := {}
## What the local player reads now ({} nothing): Trail.read's.
var reading := {}
var _looked := 0.0
var _look_left := 0.0
var _followed := 0
var _follow_left := 0.0
var _bot_next := {}
var _phase := -1


func _init(of: Node) -> void:
	session = of


func clear() -> void:
	trail.clear()
	_steps.clear()
	_bot_next.clear()
	reading = {}
	_followed = 0
	if view:
		view.clear()


func on() -> bool:
	return session.map != null and not GameState.cli.has("no-trails") and (session.tdm == null or session.tdm.rules.trails)


## Every tick of the server, every frame of a client.
func step(dt: float) -> void:
	if not on():
		return
	# (A new match: the sand as it lay.)
	var phase: int = session.tdm.phase if session.tdm else 1
	if phase == TdmMatch.Phase.WARMUP and _phase != phase:
		clear()
	_phase = phase
	var storm := 0.0
	if session.haboob:
		var here: Vector3 = session.local_player.global_position if session.local_player else Vector3.ZERO
		storm = session.haboob.density_at(here, session.haboob.t)
	var gone := trail.tick(dt, (session._wind_now as Vector2).length(), storm)
	for id: int in session.players:
		_walk(session.players[id])
	for vid: int in session.vehicles:
		_drive(vid, session.vehicles[vid])
	if session.is_server_only():
		return
	if view == null:
		view = TrailView.new()
		view.setup(trail, Settings.graphics)
		session.add_child(view)
	for c in gone:
		view.thin(c)
	var cam: Camera3D = session.get_viewport().get_camera_3d()
	if cam:
		view.step(dt, cam.global_position)
	_read(dt)


func _walk(p: NetPlayer) -> void:
	var at := p.global_position
	var s: Array = _steps.get_or_add(p.peer_id, [at, 0.0, 1])
	var by := Vector2(at.x - s[0].x, at.z - s[0].z)
	s[0] = at
	var moved := by.length()
	if not p.alive or not p.grounded or p.in_vehicle != 0 or p.haven_left > 0.0 or p.in_plane or moved > 4.0:
		s[1] = 0.0
		return
	s[1] += moved
	var speed := Vector2(p.velocity.x, p.velocity.z).length()
	var gait := Trail.gait_of(speed, p.sprinting, p.crouching, p.prone or p.knocked)
	var stride: float = 0.75 if gait == Trail.Gait.CRAWL else (0.55 if gait == Trail.Gait.SNEAK else 0.62 + 0.11 * speed)
	if s[1] < stride or moved < 0.0005:
		return
	s[1] = minf(s[1] - stride, stride)
	var ground := _sand_under(at)
	if ground == Vector3.INF:
		return
	# (The boots point where he goes, or, walking backwards, away from it.)
	var way := by / moved
	var facing := Vector2(-sin(p.yaw), -cos(p.yaw))
	var back := way.dot(facing) < -0.3
	if back:
		way = -way
	s[2] = -int(s[2])
	var right := Vector2(-way.y, way.x)
	var out := 0.0 if gait == Trail.Gait.CRAWL else (0.07 if gait == Trail.Gait.RUN else 0.1) * int(s[2])
	# (Toes a little out.)
	_leave(ground + Vector3(right.x * out, 0.0, right.y * out), atan2(-way.x, -way.y) - 0.1 * int(s[2]), gait, p.peer_id, int(s[2]))


func _drive(vid: int, car: Vehicle) -> void:
	var at := car.global_position
	var s: Array = _steps.get_or_add(CARS + vid, [at, 0.0, 1])
	var moved := Vector2(at.x - s[0].x, at.z - s[0].z).length()
	s[0] = at
	if moved > 8.0:
		return
	s[1] += moved
	if s[1] < TrailView.SIZES[Trail.Gait.TYRE].y:
		return
	s[1] = 0.0
	var ahead := -car.global_basis.z
	var yaw := atan2(-ahead.x, -ahead.z)
	var right := car.global_basis.x.normalized() * (car.half_width() - 0.2)
	for side: int in [-1, 1]:
		var ground := _sand_under(at + right * side)
		if ground != Vector3.INF:
			_leave(ground, yaw, Trail.Gait.TYRE, CARS + vid, side)


func _leave(at: Vector3, yaw: float, gait: Trail.Gait, who: int, side: int) -> void:
	var p := trail.add(at, yaw, gait, who, side)
	if view:
		view.put(p)


## The ground under `at` where it is sand, else INF.
func _sand_under(at: Vector3) -> Vector3:
	var roads: RoadGrid = session.roads
	if roads != null and roads.surface_at(at.x, at.z) != "sand":
		return Vector3.INF
	var q := PhysicsRayQueryParameters3D.create(at + Vector3(0, 0.4, 0), at + Vector3(0, -0.8, 0), 1)
	var r: Dictionary = session.get_world_3d().direct_space_state.intersect_ray(q)
	if r.is_empty() or r["collider"] == null or int(r["collider"].get_meta("surface", 1)) != RangeFx.Surface.SAND:
		return Vector3.INF
	return r["position"]


# --- The local player reads ---------------------------------------------------

## Whether `who`'s prints say something to the local player: not his own nor his side's.
func _tells(who: int) -> bool:
	var me: int = session.my_id()
	if who >= CARS:
		return true
	return who != me and (session.tdm == null or session.tdm.enemies(me, who))


func _read(dt: float) -> void:
	_follow_left = maxf(_follow_left - dt, 0.0)
	view.show_followed(_followed if _follow_left > 0.0 else 0, clampf(_follow_left / 3.0, 0.0, 1.0))
	_look_left -= dt
	if _look_left > 0.0:
		return
	_look_left = 0.15
	var p: NetPlayer = session.local_player
	var found := {}
	if p and p.alive and p.crouching and p.grounded and not p.knocked and p.in_vehicle == 0 and Vector2(p.velocity.x, p.velocity.z).length() < 2.0:
		found = trail.read(looked_at(p), PATCH, _tells)
	if found.is_empty():
		_looked = 0.0
		reading = {}
		return
	_looked += 0.15
	if _looked >= LOOK:
		reading = found
		_followed = found["who"]
		_follow_left = SHOWN


## The ground `p` looks at, or just before his feet.
static func looked_at(p: NetPlayer) -> Vector3:
	var ahead := Vector3(-sin(p.yaw), 0.0, -cos(p.yaw))
	var far := 1.0
	if p.pitch < -0.12:
		far = clampf(p.eye_height() / tan(-p.pitch), 0.4, LOOK_FAR)
	return p.global_position + ahead * far


# --- The bots read ------------------------------------------------------------

## Server: a bot at ease that comes on an enemy's fresh prints goes the way they went.
func bot_reads(id: int, brain: BotBrain) -> void:
	if not on() or brain.state == BotBrain.State.COMBAT or brain.state == BotBrain.State.INVESTIGATE or not brain.body.alive or brain.body.knocked:
		return
	var tps := Engine.physics_ticks_per_second
	if session._tick < int(_bot_next.get(id, 0)):
		return
	_bot_next[id] = session._tick + int(BOT_LOOKS * tps)
	# (In the dark there is nothing to read.)
	if session.city_lights() and session.city_lights().light_at(brain.body.global_position) < 0.25:
		return
	var r := trail.read(brain.body.global_position, BOT_NEAR, func(who: int) -> bool: return who < CARS and (session.tdm == null or session.tdm.enemies(id, who)))
	if r.is_empty() or float(r["age"]) > BOT_FRESH:
		return
	_bot_next[id] = session._tick + int(BOT_RESTS * tps)
	# (The better ones read them; the others walk over them.)
	if brain._rng.randf() > 0.25 + 0.5 * brain.skill:
		return
	brain.hunt((r["at"] as Vector3) + Vector3(-sin(r["way"]), 0.0, -cos(r["way"])) * BOT_AHEAD)
