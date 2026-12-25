class_name FlockPlay
extends RefCounted
## A session's side of the pigeons (Flocks): on the server who puts a flock up and which bots see it; on a
## client their flight, their wings and the cooing of the nearest. The network call is Range's (_rpc_flock).

const LOOKS := 0.15
## Seconds between two looks of one bot at the birds.
const BOT_RESTS := 9.0

var session: Node
var view: FlockView
var _left := 0.0
var _bot_next := {}
var _coo_left := 3.0


func _init(of: Node) -> void:
	session = of


## The flocks of this match, or null: by night they roost, in the rain too; not in the desert.
func flocks() -> Flocks:
	if not session.map is CityMap or GameState.cli.has("no-flocks") or (session.tdm and not session.tdm.rules.flocks):
		return null
	if TimeOfDay.is_night(session.time_of_day) or TimeOfDay.rain_of(session.time_of_day) > 0.0:
		return null
	var f: Flocks = (session.map as CityMap).flocks()
	return null if f.places.is_empty() else f


func clear() -> void:
	_bot_next.clear()
	if session.map is CityMap and (session.map as CityMap).has_flocks():
		(session.map as CityMap).flocks().settle()
	if view:
		view.settle()


## Server, each tick.
func step(dt: float) -> void:
	var f := flocks()
	if f == null:
		return
	if session.is_server_only():
		f.tick(dt)
	_left -= dt
	if _left > 0.0:
		return
	_left = LOOKS
	for id: int in session.players:
		var p: NetPlayer = session.players[id]
		if not p.alive or p.haven_left > 0.0 or p.in_plane or p.in_vehicle != 0 or not p.grounded or p.global_position.y > 2.5:
			continue
		var reach := Flocks.reach_of(Vector2(p.velocity.x, p.velocity.z).length(), p.sprinting, p.crouching, p.prone or p.knocked)
		if reach > 0.0:
			put_up(f.startled(p.global_position, reach), id)
	for vid: int in session.vehicles:
		var car: Vehicle = session.vehicles[vid]
		if absf(car.speed) > 2.0:
			put_up(f.startled(car.global_position, Flocks.CAR), 0)


## Server: something loud at `at`.
func bang(at: Vector3, reach: float) -> void:
	var f := flocks()
	if f:
		put_up(f.startled(at, reach), 0)


## Server: these go up; `by` ran into them (0: a noise did it, which the bots have heard for themselves).
func put_up(which: PackedInt32Array, by: int) -> void:
	if which.is_empty():
		return
	session.tell_flocks(which)
	if by == 0:
		return
	var f := flocks()
	var tps := Engine.physics_ticks_per_second
	for id: int in session._bots:
		var brain: BotBrain = session._bots[id]
		if id == by or (session.tdm and not session.tdm.enemies(id, by)) or session._tick < int(_bot_next.get(id, 0)):
			continue
		var at: Vector2 = f.places[which[0]][0]
		if Vector2(brain.body.global_position.x, brain.body.global_position.z).distance_to(at) > Flocks.SEEN:
			continue
		_bot_next[id] = session._tick + int(BOT_RESTS * tps)
		# (The better ones know what it means.)
		if brain._rng.randf() < 0.15 + 0.5 * brain.skill:
			brain.hear_report(Vector3(at.x, 0.0, at.y), Flocks.SEEN)


# --- A client -----------------------------------------------------------------

func told(which: PackedInt32Array) -> void:
	var f := flocks()
	if f == null:
		return
	for i in which:
		if i < 0 or i >= f.places.size():
			continue
		f.rise(i)
		if view:
			view.rise(i)
		if session._fx:
			var at: Vector2 = f.places[i][0]
			session._fx.play_3d("flock_rise", Vector3(at.x, 2.5, at.y), 5.0, 0.06)


## Client, each frame.
func show(dt: float) -> void:
	var f := flocks()
	if f == null:
		if view:
			view.visible = false
		return
	if view == null:
		view = FlockView.new()
		session.add_child(view)
		view.build(f, Settings.graphics)
	view.visible = true
	f.tick(dt)
	view.step(f, session._sun)
	_coo_left -= dt
	if _coo_left > 0.0 or session._fx == null:
		return
	_coo_left = randf_range(3.5, 8.0)
	var cam: Camera3D = session.get_viewport().get_camera_3d()
	if cam == null:
		return
	var here := Vector2(cam.global_position.x, cam.global_position.z)
	var best := -1
	for i in f.places.size():
		if f.down(i) and here.distance_to(f.places[i][0]) < 22.0 and (best < 0 or here.distance_to(f.places[i][0]) < here.distance_to(f.places[best][0])):
			best = i
	if best >= 0:
		var at: Vector2 = f.places[best][0]
		session._fx.play_3d("coo", Vector3(at.x, 0.3, at.y), -6.0, 0.1)
