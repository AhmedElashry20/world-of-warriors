extends Node3D
## Online range: a small greybox map where players move with server authority.
##
## Modes:
##   server  dedicated, no local player (run with --headless -- --wow-server)
##   host    server plus a local player (listen server)
##   client  connects to a server
##
## Clients send only input frames (NetInput). The server simulates every body at a fixed tick and
## broadcasts snapshots. The owning client predicts its own body and replays unacknowledged
## inputs on top of each snapshot; other bodies are drawn INTERP_DELAY in the past, between two
## snapshots. Survival systems (needs, injury, saves) stay single-player for now.
##
## Shooting: the weapon is part of the same input-driven simulation (WeaponSim). The server alone
## decides hits: it rewinds the other players to the tick the shooter was looking at (lag
## compensation, at most MAX_REWIND_TICKS back), applies damage, and confirms hits to the shooter.
## The shooter's client predicts its own shots so recoil, sound and tracers are instant.
##
## Bots: opponents run by the server (BotBrain). Each is a body like a player's, with a negative
## id, fed one input frame per tick by its brain, so clients see and fight it like any player.

signal status_changed(key: String)
## Server-confirmed hit by the local player (for the hit marker).
signal hit_confirmed(head: bool, killed: bool)

const PROTOCOL := 3
const MAPS := ["range", "town"]
const DEFAULT_PORT := 7777
const MAX_PLAYERS := 16
const SNAPSHOT_EVERY := 2
const INTERP_DELAY := 0.1
## Inputs re-sent in each packet so one lost packet costs nothing.
const REDUNDANT_INPUTS := 3
const MAX_FRAMES_PER_PACKET := 8
const MAX_QUEUE := 30
## Input budget per player: one frame per tick, at most BURST_TICKS banked after a stall, so a
## modified client cannot move faster by sending more frames.
const BURST_TICKS := 15.0
const MAX_STEPS_PER_TICK := 4
const MAX_PENDING := 120
## ENet drops a peer that stays silent for timeout_min ms (5 s by default). A first launch on this
## Mac can freeze for seconds while shaders compile, which dropped clients right after joining.
const PEER_TIMEOUT_MIN_MS := 15000
const PEER_TIMEOUT_MAX_MS := 30000
const MAP_HALF := 75.0
const HDRI := "res://assets/hdri/goegap_2k.hdr"
## Brightest pixel of the HDRI (measured): the sun, at 46.8 degrees elevation.
const SUN_U := 0.607
const SUN_V := 0.240
const WEAPON := "res://data/weapons/rifle.tres"
const RESPAWN_TIME := 3.0
## Half a second: shots are checked against where targets were up to this far in the past.
const MAX_REWIND_TICKS := 30
## Practice targets: steel silhouettes with the same hitboxes as a standing player.
const TARGETS: Array[Vector3] = [Vector3(-3, 0, 6), Vector3(5, 0, -12), Vector3(0, 2.5, -31)]
## Bots on the range when nothing else is asked (--wow-bots=N); the town is peaceful by default.
const RANGE_BOTS := 5
## Range: bots start and come back near the fort in the north, and patrol between the cover.
const BOT_SPAWNS: Array[Vector3] = [Vector3(-20, 0.5, -48), Vector3(-8, 0.5, -50), Vector3(6, 0.5, -48),
	Vector3(18, 0.5, -46), Vector3(30, 0.5, -40), Vector3(-32, 0.5, -40)]
const RANGE_PATROL: Array[Vector3] = [Vector3(-13, 0, -8), Vector3(14, 0, -9), Vector3(17, 0, 5),
	Vector3(22, 0, -19), Vector3(-29, 0, -9), Vector3(32, 0, 13), Vector3(0, 0, -28), Vector3(-20, 0, 14),
	Vector3(27, 0, 24), Vector3(-26, 0, 26), Vector3(4, 0, -44), Vector3(-15, 0, -45), Vector3(-8, 0, 4),
	Vector3(9, 0, 3)]

## "server", "host" or "client". Empty means: read GameState.net_launch.
@export var mode := ""
## Which map the server runs: "range" or "town". Clients learn it from the server on connect.
@export var map_name := ""
@export var address := "127.0.0.1"
@export var port := DEFAULT_PORT
## Scripted runs and tests: returns a NetInput (seq ignored) instead of reading the keyboard.
var input_source: Callable
## Phones (or --wow-touch): on-screen controls instead of keyboard and mouse.
var touch: TouchControls
## False in tests: no HUD, no mouse capture, and no bots unless bot_count asks for them.
var ui_enabled := true
## Bots to run on the server; -1: --wow-bots, or the map's default.
var bot_count := -1

var cfg: BalanceConfig
var weapon_data: WeaponData
## The built map (RangeMap or TownMap); null on a client until the server has said which.
var map: Node3D
## Townspeople on the town map (server-simulated).
var townsfolk: Townsfolk
var status := "range.connecting"
## peer id -> NetPlayer, on every machine.
var players: Dictionary = {}
var local_player: NetPlayer
## Client: where the last shot that ended on our own body came from, and when (msec), for the
## HUD's damage direction.
var hurt_from := Vector3.INF
var hurt_at := 0
## Largest prediction correction seen (metres). Near zero means prediction agrees with the server.
var max_correction := 0.0
## Server side, peer id -> _Peer.
var _peers: Dictionary = {}
var _tick := 0
var _next_seq := 1
var _pending: Array[NetInput] = []
## Latest server state for our own body, waiting for the next physics tick.
var _own_state: Array = []
var _sent: Array[NetInput] = []
var _look_yaw := 0.0
var _was_capturing := false
var _hold_fire := false
var _look_pitch := 0.0
## Client side interpolation: peer id -> Array of [server_time, state].
var _history: Dictionary = {}
var _latest_server_time := -1.0
var _render_time := 0.0
var _players_root: Node3D
var _sun: DirectionalLight3D
var _env: Environment
var _hud: RangeHud
var _fx: RangeFx
## Heat shimmer over the far desert (High tier only).
var _haze: HeatHaze
## Client footsteps: player id -> [last position, distance walked since the last step].
var _strides: Dictionary = {}
## Practice targets, the same on every machine: [feet, hp, alive, respawn_left, visual node].
var _targets: Array = []
## Server: bot id (negative) -> BotBrain.
var _bots: Dictionary = {}


class _Peer:
	var player: NetPlayer
	var queue: Array[NetInput] = []
	var last_queued := 0
	var last_done := 0
	var tokens := 0.0
	## Diagnostics: frames lost before reaching the server, and frames dropped from a full queue.
	var gaps := 0
	var dropped := 0


func _ready() -> void:
	cfg = GameState.config if GameState.config else BalanceConfig.new()
	weapon_data = load(WEAPON)
	if mode == "":
		var l: Dictionary = GameState.net_launch
		mode = String(l.get("mode", "host"))
		address = String(l.get("address", address))
		port = int(l.get("port", port))
		if map_name == "":
			map_name = String(l.get("map", "range"))
	if map_name == "":
		map_name = "range"
	# A client builds the world once the server has told it which map is running.
	if mode != "client":
		_build_world()
	if not is_server_only():
		_fx = RangeFx.new()
		add_child(_fx)
		add_child(AirFx.new())
		_haze = HeatHaze.new()
		add_child(_haze)
	_players_root = Node3D.new()
	_players_root.name = "Players"
	add_child(_players_root)
	if ui_enabled and not is_server_only():
		_hud = RangeHud.new()
		_hud.session = self
		add_child(_hud)
		if TouchControls.wanted():
			touch = TouchControls.new()
			_hud.add_child(touch)
			touch.pause_pressed.connect(func() -> void: _hud._set_paused(true))
	Settings.changed.connect(_apply_graphics)
	_apply_graphics()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(func() -> void: _set_status("range.failed"))
	multiplayer.server_disconnected.connect(func() -> void: _set_status("range.disconnected"))
	if mode == "client":
		_start_client()
	else:
		_start_server()


func is_server_only() -> bool:
	return mode == "server"


func leave() -> void:
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	GameState.net_launch = {}
	get_tree().change_scene_to_file(GameState.MAIN_MENU)


## Round-trip time to the server in milliseconds, or -1 when unknown.
func ping_ms() -> int:
	var peer := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if peer == null or mode != "client" or peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return -1
	return int(peer.get_peer(1).get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))


func ui_sound(sound: String, volume_db: float = 0.0) -> void:
	if _fx:
		_fx.play_2d(sound, volume_db)


func _set_status(key: String) -> void:
	status = key
	print("[range:%s] %s" % [mode, key])
	status_changed.emit(key)


# --- Server -----------------------------------------------------------------

func _start_server() -> void:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_PLAYERS)
	if err != OK:
		push_error("Range server could not listen on port %d (error %d)" % [port, err])
		_set_status("range.failed")
		return
	multiplayer.multiplayer_peer = peer
	print("[range:%s] listening on port %d" % [mode, port])
	if mode == "host":
		var p := _spawn(1, true)
		_peers[1] = _Peer.new()
		_peers[1].player = p
	if bot_count < 0:
		bot_count = int(GameState.cli.get("bots", RANGE_BOTS if map_name == "range" else 0)) if ui_enabled else 0
	for i in bot_count:
		_add_bot(-(i + 1))
	_set_status("range.connected")


func _add_bot(id: int) -> void:
	var p := _spawn(id, false)
	p.global_position = _bot_spawn(-id - 1)
	p.yaw = PI
	_peers[id] = _Peer.new()
	_peers[id].player = p
	_bots[id] = BotBrain.new(p, 9001 + id)


func _bot_spawn(i: int) -> Vector3:
	if map_name == "range":
		return BOT_SPAWNS[i % BOT_SPAWNS.size()]
	# Town: the four gates.
	var gates := [Vector3(0, 0.1, 70), Vector3(0, 0.1, -70), Vector3(70, 0.1, 0), Vector3(-70, 0.1, 0)]
	return gates[i % gates.size()] + Vector3(randf_range(-2, 2), 0, randf_range(-2, 2))


## One tick of every bot: its brain decides an input frame, simulated like a player's.
func _run_bots(dt: float) -> void:
	var humans := []
	for id in players:
		if id > 0:
			humans.append(players[id])
	var patrol := PackedVector3Array(RANGE_PATROL)
	var route := Callable()
	if map is TownMap:
		patrol = (map as TownMap).waypoints
		route = Townsfolk.route
	var clear := func(from: Vector3, to: Vector3) -> bool:
		var q := PhysicsRayQueryParameters3D.create(from, to, 1)
		return get_world_3d().direct_space_state.intersect_ray(q).is_empty()
	for id in _bots:
		var brain: BotBrain = _bots[id]
		var ps: _Peer = _peers[id]
		var f := brain.think(dt, humans, clear, patrol, route)
		f.seq = ps.last_done + 1
		_run_server_input(brain.body, f, dt, float(_tick))
		ps.last_done = f.seq


func _on_peer_connected(id: int) -> void:
	if multiplayer.is_server():
		# The player body is created after the hello with a matching protocol.
		_peers[id] = _Peer.new()
		_relax_timeout(id)
		_rpc_welcome.rpc_id(id, PROTOCOL, map_name)


func _relax_timeout(id: int) -> void:
	var peer := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if peer and peer.get_peer(id):
		peer.get_peer(id).set_timeout(32, PEER_TIMEOUT_MIN_MS, PEER_TIMEOUT_MAX_MS)


func _on_peer_disconnected(id: int) -> void:
	if not multiplayer.is_server():
		return
	_peers.erase(id)
	_despawn(id)
	print("[range:%s] peer %d left (%d players)" % [mode, id, players.size()])


@rpc("any_peer", "call_remote", "reliable")
func _rpc_hello(version: Variant) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	var ps: _Peer = _peers.get(id)
	if ps == null or ps.player != null:
		return
	if typeof(version) != TYPE_INT or version != PROTOCOL:
		_rpc_rejected.rpc_id(id, "range.version_mismatch")
		(multiplayer.multiplayer_peer as ENetMultiplayerPeer).disconnect_peer(id)
		return
	ps.player = _spawn(id, false)
	print("[range:%s] peer %d joined (%d players)" % [mode, id, players.size()])


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_input(frames: Variant) -> void:
	if not multiplayer.is_server():
		return
	var ps: _Peer = _peers.get(multiplayer.get_remote_sender_id())
	if ps == null or ps.player == null or not frames is Array or (frames as Array).size() > MAX_FRAMES_PER_PACKET:
		return
	for raw in frames:
		var f := NetInput.from_array(raw)
		if f == null or f.seq <= ps.last_queued:
			continue
		if ps.last_queued > 0 and f.seq > ps.last_queued + 1:
			ps.gaps += f.seq - ps.last_queued - 1
		ps.queue.append(f)
		ps.last_queued = f.seq
	while ps.queue.size() > MAX_QUEUE:
		ps.queue.pop_front()
		ps.dropped += 1


func _server_tick(dt: float) -> void:
	for id in _peers:
		var ps: _Peer = _peers[id]
		if ps.player == null or id == multiplayer.get_unique_id():
			continue
		ps.tokens = minf(ps.tokens + 1.0, BURST_TICKS)
		var steps := 0
		while ps.tokens >= 1.0 and not ps.queue.is_empty() and steps < MAX_STEPS_PER_TICK:
			var f: NetInput = ps.queue.pop_front()
			_run_server_input(ps.player, f, dt, f.view_tick)
			ps.last_done = f.seq
			ps.tokens -= 1.0
			steps += 1
	if mode == "host" and local_player:
		var f := _sample_input()
		f.seq = _next_seq
		_next_seq += 1
		_local_effects(_run_server_input(local_player, f, dt, float(_tick)))
	_run_bots(dt)
	_tick += 1
	for id in players:
		var p: NetPlayer = players[id]
		if not p.alive:
			p.respawn_left -= dt
			if p.respawn_left <= 0.0:
				p.respawn(_bot_spawn(randi() % 8) if id < 0 else _spawn_point(randi() % 8))
		p.history.record(_tick, p.global_position, p.crouching, p.alive)
	if townsfolk:
		var bodies := PackedVector3Array()
		for id in players:
			bodies.append((players[id] as Node3D).global_position)
		townsfolk.tick(dt, bodies)
		if _tick % Townsfolk.SEND_EVERY == 0:
			_rpc_npcs.rpc(_tick, townsfolk.snapshot())
	for t in _targets:
		if not t[2]:
			t[3] -= dt
			if t[3] <= 0.0:
				t[1] = NetPlayer.MAX_HP
				t[2] = true
	if _tick % SNAPSHOT_EVERY == 0:
		var states := []
		for id in _peers:
			var ps: _Peer = _peers[id]
			if ps.player:
				var s := ps.player.snapshot()
				s.append(ps.last_done)
				states.append(s)
		_rpc_snapshot.rpc(_tick, states, _target_states())
		_update_target_visuals()


## Simulates one input frame on the server and resolves any shots it fired.
func _run_server_input(p: NetPlayer, f: NetInput, dt: float, view_tick: float) -> Dictionary:
	var res := p.simulate(f, dt)
	for aim: Vector2 in res["shots"]:
		_server_shot(p, aim, view_tick)
	return res


func _server_shot(shooter: NetPlayer, aim: Vector2, view_tick: float) -> void:
	var data := shooter.weapon.data
	var origin := shooter.eye_position()
	var dir := Hitscan.direction(aim.x, aim.y)
	var world := _world_ray(origin, dir, data.max_range)
	var max_d: float = world["dist"]
	var vt := clampf(view_tick, float(_tick - MAX_REWIND_TICKS), float(_tick))
	var best := {}
	for id in players:
		var p: NetPlayer = players[id]
		# Bots do not shoot each other.
		if p == shooter or not p.alive or (shooter.peer_id < 0 and id < 0):
			continue
		var pose := p.history.sample(vt)
		if pose.is_empty() or not pose[2]:
			continue
		var h := Hitscan.hit_player(origin, dir, pose[0], pose[1], max_d)
		if not h.is_empty() and (best.is_empty() or h["dist"] < best["dist"]):
			best = h
			best["player"] = p
	for i in _targets.size():
		var t: Array = _targets[i]
		if not t[2]:
			continue
		var h := Hitscan.hit_player(origin, dir, t[0], false, max_d)
		if not h.is_empty() and (best.is_empty() or h["dist"] < best["dist"]):
			best = h
			best["target"] = i
	var surface: int = world["surface"]
	var normal: Vector3 = world["normal"]
	var dist := max_d
	if not best.is_empty():
		dist = best["dist"]
		normal = -dir
		var dmg := data.damage_at(dist, best["head"])
		var killed := false
		if best.has("player"):
			var v: NetPlayer = best["player"]
			v.hp = maxf(v.hp - dmg, 0.0)
			if _bots.has(v.peer_id):
				# A bot that is hit knows where it came from.
				_bots[v.peer_id].hear_shot(shooter.global_position, shooter)
			killed = v.hp <= 0.0
			if killed:
				v.alive = false
				v.respawn_left = RESPAWN_TIME
			surface = RangeFx.Surface.FLESH
		else:
			var t: Array = _targets[best["target"]]
			t[1] = maxf(t[1] - dmg, 0.0)
			killed = t[1] <= 0.0
			if killed:
				t[2] = false
				t[3] = RESPAWN_TIME
			surface = RangeFx.Surface.CONCRETE
		_notify_hit(shooter.peer_id, best["head"], killed)
	var end := origin + dir * dist
	if shooter.peer_id > 0:
		for id in _bots:
			_bots[id].hear_shot(shooter.global_position, shooter)
	if townsfolk:
		townsfolk.hear_shot(shooter.global_position)
	_rpc_shot_fx.rpc(shooter.peer_id, origin, end, surface, normal)
	if mode == "host" and shooter != local_player:
		_show_remote_shot(shooter.peer_id, origin, end, surface, normal)


## {"dist", "normal", "surface"} for the first static surface along the ray (or max range).
func _world_ray(origin: Vector3, dir: Vector3, max_range: float) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * max_range, 1)
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	if r.is_empty():
		return {"dist": max_range, "normal": -dir, "surface": RangeFx.Surface.NONE}
	var col: Object = r["collider"]
	return {"dist": origin.distance_to(r["position"]), "normal": r["normal"],
		"surface": col.get_meta("surface", RangeFx.Surface.CONCRETE) if col else RangeFx.Surface.NONE}


func _notify_hit(peer: int, head: bool, killed: bool) -> void:
	if peer < 0:
		return
	if peer == multiplayer.get_unique_id():
		hit_confirmed.emit(head, killed)
	else:
		_rpc_hit.rpc_id(peer, head, killed)


func _target_states() -> Array:
	var out := []
	for t in _targets:
		out.append([t[1], 1 if t[2] else 0])
	return out


func _spawn(id: int, local: bool) -> NetPlayer:
	var p := NetPlayer.new()
	p.setup(id, cfg, weapon_data, local)
	p.position = _spawn_point(players.size())
	_players_root.add_child(p)
	players[id] = p
	if local:
		local_player = p
		if _fx and p.camera:
			_fx.warm_up.call_deferred(p.camera)
	return p


func _spawn_point(i: int) -> Vector3:
	if map and map.has_method("spawn_point"):
		return map.spawn_point(i)
	var a := float(i) * 2.399
	return Vector3(sin(a) * 4.0, 0.05, 20.0 + cos(a) * 4.0)


func _despawn(id: int) -> void:
	var p: NetPlayer = players.get(id)
	if p:
		players.erase(id)
		_history.erase(id)
		p.queue_free()


# --- Client -----------------------------------------------------------------

func _start_client() -> void:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, port)
	if err != OK:
		push_error("Range client could not start (error %d)" % err)
		_set_status("range.failed")
		return
	multiplayer.multiplayer_peer = peer
	_set_status("range.connecting")


func _on_connected() -> void:
	_relax_timeout(1)
	_set_status("range.loading")


## The server's first message: which map to build. The hello goes out once it is built.
@rpc("authority", "call_remote", "reliable")
func _rpc_welcome(version: int, server_map: String) -> void:
	if version != PROTOCOL or not server_map in MAPS:
		_set_status("range.version_mismatch")
		multiplayer.multiplayer_peer.close()
		return
	if map == null:
		map_name = server_map
		_build_world()
		_apply_graphics()
	_rpc_hello.rpc_id(1, PROTOCOL)
	_set_status("range.connected")


@rpc("authority", "call_remote", "reliable")
func _rpc_rejected(reason: String) -> void:
	_set_status(reason)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_npcs(tick: int, data: PackedFloat32Array) -> void:
	if townsfolk:
		townsfolk.apply(float(tick) / Engine.physics_ticks_per_second, data)


@rpc("authority", "call_remote", "reliable")
func _rpc_hit(head: bool, killed: bool) -> void:
	hit_confirmed.emit(head, killed)


@rpc("authority", "call_remote", "unreliable")
func _rpc_shot_fx(shooter: int, origin: Vector3, end: Vector3, surface: int, normal: Vector3) -> void:
	if shooter != multiplayer.get_unique_id():
		_show_remote_shot(shooter, origin, end, surface, normal)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_snapshot(tick: int, states: Array, targets: Array) -> void:
	var server_time := float(tick) / Engine.physics_ticks_per_second
	if server_time <= _latest_server_time:
		return
	if _latest_server_time < 0.0:
		_render_time = server_time - INTERP_DELAY
	_latest_server_time = server_time
	var me := multiplayer.get_unique_id()
	var seen := {}
	for s in states:
		var id: int = s[0]
		seen[id] = true
		var p: NetPlayer = players.get(id)
		if p == null:
			p = _spawn(id, id == me)
			p.set_state(s)
		if id == me:
			# Applied in the next physics tick: move_and_slide() outside a physics frame uses the
			# variable render delta, and the replay would no longer match the server.
			_own_state = s
		else:
			if not _history.has(id):
				_history[id] = []
			_history[id].append([server_time, s])
	for id in players.keys():
		if not seen.has(id):
			_despawn(id)
	for i in mini(targets.size(), _targets.size()):
		_targets[i][1] = targets[i][0]
		_targets[i][2] = targets[i][1] == 1
	_update_target_visuals()


## Effects of our own freshly predicted step (never of replays): shots, reload and dry-fire sounds.
func _local_effects(res: Dictionary) -> void:
	if _fx == null or local_player == null:
		return
	var w := local_player.weapon
	if res.get("reload_started", false):
		_fx.play_2d("mag_out", -4.0)
		var total := w.reload_left
		get_tree().create_timer(total * 0.55).timeout.connect(func() -> void: _fx.play_2d("mag_in", -3.0))
		if w.ammo == 0:
			get_tree().create_timer(total * 0.85).timeout.connect(func() -> void: _fx.play_2d("bolt", -3.0))
	if res.get("dry", false):
		_fx.play_2d("dry_fire", -6.0)
	for aim: Vector2 in res["shots"]:
		var origin := local_player.eye_position()
		var dir := Hitscan.direction(aim.x, aim.y)
		var world := _world_ray(origin, dir, weapon_data.max_range)
		var dist: float = world["dist"]
		var surface: int = world["surface"]
		var normal: Vector3 = world["normal"]
		# Predicted against what we see; the server's answer decides damage and the hit marker.
		for id in players:
			var p: NetPlayer = players[id]
			if p == local_player or not p.alive:
				continue
			var h := Hitscan.hit_player(origin, dir, p.global_position, p.crouching, dist)
			if not h.is_empty():
				dist = h["dist"]
				surface = RangeFx.Surface.FLESH
				normal = -dir
				p.hit_dir = dir
				p.hit_at = Time.get_ticks_msec()
		for t in _targets:
			if t[2]:
				var h := Hitscan.hit_player(origin, dir, t[0], false, dist)
				if not h.is_empty():
					dist = h["dist"]
					surface = RangeFx.Surface.CONCRETE
					normal = -dir
		var vm := local_player.viewmodel
		_fx.shot(vm.muzzle_global() if vm else origin, origin + dir * dist, surface, normal)
		_fx.light_pool(vm.muzzle_global() if vm else origin)
		_fx.play_2d("rifle_shot_%d" % (randi() % 4 + 1), -2.0, 0.04)
		if vm:
			vm.fire(weapon_data, w.ads)
		local_player.kick(deg_to_rad(weapon_data.camera_punch))


func _show_remote_shot(shooter: int, origin: Vector3, end: Vector3, surface: int, normal: Vector3) -> void:
	if _fx == null:
		return
	var p: NetPlayer = players.get(shooter)
	var muzzle := p.muzzle_position() if p else origin
	for id in players:
		var hit: NetPlayer = players[id]
		if hit != p and end.distance_to(hit.global_position + Vector3(0, 1.0, 0)) < 1.2:
			hit.hit_dir = (end - origin).normalized()
			hit.hit_at = Time.get_ticks_msec()
	if local_player and end.distance_to(local_player.global_position + Vector3(0, 1.0, 0)) < 1.5:
		hurt_from = origin
		hurt_at = Time.get_ticks_msec()
		# Hit on our own body: the red at the screen edges says it, not a blood puff in our face.
		surface = RangeFx.Surface.NONE
	elif local_player and local_player.alive:
		# A near miss cracks past our head.
		var eye := local_player.eye_position()
		var seg := end - origin
		var t := clampf((eye - origin).dot(seg) / maxf(seg.length_squared(), 0.001), 0.0, 1.0)
		var closest := origin + seg * t
		if t > 0.05 and t < 0.999 and closest.distance_to(eye) < 2.5:
			_fx.play_3d("crack_%d" % (randi() % 3 + 1), closest, 0.0, 0.08)
	_fx.muzzle_flash(muzzle, (end - origin).normalized())
	_fx.shot(muzzle, end, surface, normal)
	_fx.play_3d("rifle_shot_%d" % (randi() % 4 + 1), muzzle, 2.0)


func _update_target_visuals() -> void:
	for t in _targets:
		var n: Node3D = t[4]
		if n:
			n.set_meta("down", not t[2])


## Accept the server's state for our body, then replay the inputs it has not processed yet.
## Must run inside a physics tick.
func _reconcile(s: Array) -> void:
	var ack: int = s[NetPlayer.S_ACK]
	while not _pending.is_empty() and _pending[0].seq <= ack:
		_pending.pop_front()
	var before := local_player.global_position
	local_player.set_state(s)
	for f in _pending:
		local_player.simulate(f, _tick_dt())
	max_correction = maxf(max_correction, (before - local_player.global_position).length())
	local_player.settle_from(before)


func _client_tick(dt: float) -> void:
	if local_player == null:
		return
	if not _own_state.is_empty():
		_reconcile(_own_state)
		_own_state = []
	var f := _sample_input()
	f.seq = _next_seq
	_next_seq += 1
	f.view_tick = _render_time * Engine.physics_ticks_per_second
	_local_effects(local_player.simulate(f, dt))
	_pending.append(f)
	if _pending.size() > MAX_PENDING:
		_pending.pop_front()
	_sent.append(f)
	while _sent.size() > REDUNDANT_INPUTS:
		_sent.pop_front()
	var frames := []
	for x in _sent:
		frames.append(x.to_array())
	_rpc_input.rpc_id(1, frames)


func _interpolate_remotes(dt: float) -> void:
	if _latest_server_time < 0.0:
		return
	_render_time += dt
	var target := _latest_server_time - INTERP_DELAY
	if absf(_render_time - target) > 0.25:
		_render_time = target
	else:
		_render_time = lerpf(_render_time, target, 1.0 - exp(-2.0 * dt))
	for id in _history:
		var h: Array = _history[id]
		while h.size() > 2 and h[1][0] <= _render_time:
			h.pop_front()
		var p: NetPlayer = players.get(id)
		if p == null or h.is_empty():
			continue
		var a: Array = h[0]
		var b: Array = h[1] if h.size() > 1 else a
		var t := 0.0 if b[0] == a[0] else clampf((_render_time - a[0]) / (b[0] - a[0]), 0.0, 1.0)
		var sa: Array = a[1]
		var sb: Array = b[1]
		p.global_position = Vector3(sa[1], sa[2], sa[3]).lerp(Vector3(sb[1], sb[2], sb[3]), t)
		p.yaw = lerp_angle(sa[7], sb[7], t)
		p.pitch = lerpf(sa[8], sb[8], t)
		p.crouching = (sb if t > 0.5 else sa)[10] == 1
		p.alive = sb[NetPlayer.S_ALIVE] == 1
		p.hp = sb[NetPlayer.S_HP]


# --- Shared -----------------------------------------------------------------

func _physics_process(_dt: float) -> void:
	if not _online():
		return
	if multiplayer.is_server():
		_server_tick(_tick_dt())
	elif status == "range.connected":
		_client_tick(_tick_dt())


func _process(dt: float) -> void:
	if _online() and not multiplayer.is_server():
		_interpolate_remotes(dt)
	if _fx:
		_footsteps()
	for t in _targets:
		var n: Node3D = t[4]
		if n:
			n.rotation.x = lerpf(n.rotation.x, -1.45 if n.get_meta("down", false) else 0.0, 1.0 - exp(-12.0 * dt))


## A step sound each stride for everyone on the ground: sand or stone from the ground under
## them, quieter crouched or walking, louder sprinting; our own steps quieter still.
func _footsteps() -> void:
	for id in players:
		var p: NetPlayer = players[id]
		var pos := p.global_position
		var s: Array = _strides.get_or_add(id, [pos, 0.0])
		var moved := Vector2(pos.x - s[0].x, pos.z - s[0].z).length()
		s[0] = pos
		if not p.alive or not p.grounded or moved > 2.0:
			continue
		s[1] += moved
		var speed := Vector2(p.velocity.x, p.velocity.z).length()
		var stride := 0.7 + 0.08 * speed
		if s[1] < stride:
			continue
		s[1] -= stride
		var q := PhysicsRayQueryParameters3D.create(pos + Vector3(0, 0.3, 0), pos + Vector3(0, -0.5, 0), 1)
		var r := get_world_3d().direct_space_state.intersect_ray(q)
		var hard: bool = not r.is_empty() and r["collider"] and r["collider"].get_meta("surface", 1) == RangeFx.Surface.CONCRETE
		var db := -8.0 if p.crouching else (2.0 if p.sprinting else -3.0)
		if p == local_player:
			db -= 8.0
		_fx.step(pos, hard, db)


func _online() -> bool:
	var peer := multiplayer.multiplayer_peer
	return peer is ENetMultiplayerPeer and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func _tick_dt() -> float:
	return 1.0 / Engine.physics_ticks_per_second


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var s := Settings.mouse_sensitivity * 0.01
		if local_player:
			# Zoomed in, the same hand movement turns the view less (matches the FOV change).
			s *= lerpf(1.0, weapon_data.ads_fov_factor, local_player.weapon.ads)
		var d := Vector2(-event.relative.x * s, -event.relative.y * s * (-1.0 if Settings.invert_y else 1.0))
		_look_yaw += d.x
		_look_pitch = clampf(_look_pitch + d.y, -NetInput.PITCH_LIMIT, NetInput.PITCH_LIMIT)
		if local_player and local_player.viewmodel:
			local_player.viewmodel.add_look(d)


func _sample_input() -> NetInput:
	if input_source.is_valid():
		return input_source.call()
	var f := NetInput.new()
	if touch:
		if touch.visible:
			var look := touch.take_look()
			_look_yaw += look.x
			_look_pitch = clampf(_look_pitch + look.y, -NetInput.PITCH_LIMIT, NetInput.PITCH_LIMIT)
			if local_player and local_player.viewmodel:
				local_player.viewmodel.add_look(look)
			f.move = touch.move
			f.buttons = touch.buttons()
		f.yaw = wrapf(_look_yaw, -PI, PI)
		f.pitch = _look_pitch
		return f
	var capturing := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	# The click that captures the mouse (or closes the pause panel) is not a shot: the trigger
	# counts again only once it has been released.
	if capturing and not _was_capturing and Input.is_action_pressed("attack"):
		_hold_fire = true
	if not Input.is_action_pressed("attack"):
		_hold_fire = false
	_was_capturing = capturing
	if capturing:
		var look := Input.get_vector("look_left", "look_right", "look_up", "look_down")
		_look_yaw -= look.x * Settings.stick_sensitivity * _tick_dt()
		_look_pitch = clampf(_look_pitch - look.y * Settings.stick_sensitivity * _tick_dt() * (-1.0 if Settings.invert_y else 1.0), -NetInput.PITCH_LIMIT, NetInput.PITCH_LIMIT)
		f.move = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		f.buttons |= NetInput.JUMP if Input.is_action_just_pressed("jump") else 0
		f.buttons |= NetInput.SPRINT if Input.is_action_pressed("sprint") else 0
		f.buttons |= NetInput.CROUCH if Input.is_action_pressed("crouch") else 0
		f.buttons |= NetInput.WALK if Input.is_action_pressed("walk") else 0
		f.buttons |= NetInput.FIRE if Input.is_action_pressed("attack") and not _hold_fire else 0
		f.buttons |= NetInput.AIM if Input.is_action_pressed("aim") else 0
		f.buttons |= NetInput.RELOAD if Input.is_action_pressed("reload") else 0
	f.yaw = wrapf(_look_yaw, -PI, PI)
	f.pitch = _look_pitch
	return f


# --- World ------------------------------------------------------------------

## Static geometry must be identical on every machine, or prediction will disagree with the server.
## A dedicated server builds only the colliders.
func _build_world() -> void:
	if map_name == "town":
		var town := TownMap.new()
		town.name = "Map"
		add_child(town)
		town.build(is_server_only())
		map = town
		townsfolk = Townsfolk.new()
		townsfolk.name = "Townsfolk"
		add_child(townsfolk)
		var spots: Array[Vector3] = []
		spots.assign(town.waypoints)
		townsfolk.setup(mode != "client", not is_server_only(), spots, town.stall_spots, town.bench_spots, 99)
	else:
		_build_range()
	if not is_server_only():
		_build_lighting()


func _build_range() -> void:
	var range_map := RangeMap.new()
	range_map.name = "Map"
	add_child(range_map)
	range_map.build(is_server_only())
	map = range_map
	# Raised platform with a ramp (target 3 stands on it). Its base reaches below the ground.
	var concrete := _pbr_material("concrete_wall_008", 3.0)
	_box(Vector3(0, 0.75, -30), Vector3(12, 3.5, 8), concrete)
	var ramp := _box(Vector3(0, 1.25, -22.5), Vector3(4, 0.4, 7.4), concrete)
	ramp.rotation.x = atan2(2.5, 7.0)
	for pos in TARGETS:
		_targets.append([pos, NetPlayer.MAX_HP, true, 0.0, null])
	if is_server_only():
		return
	for t in _targets:
		t[4] = _target_visual(t[0])


func _build_lighting() -> void:
	_sun = DirectionalLight3D.new()
	_sun.basis = Basis.looking_at(-sun_direction())
	_sun.light_energy = 1.55
	_sun.light_color = Color("fff0dc")
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	# More shadow resolution near the player; soft edges; less acne on the scanned rocks.
	_sun.directional_shadow_split_1 = 0.18
	_sun.shadow_blur = 1.3
	_sun.shadow_normal_bias = 1.4
	_sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(_sun)
	var sky_mat := PanoramaSkyMaterial.new()
	sky_mat.panorama = load(HDRI)
	sky_mat.energy_multiplier = 1.6
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.ambient_light_energy = 0.7
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	# AgX rolls off highlights like film and keeps the desert from turning orange.
	_env.tonemap_mode = Environment.TONE_MAPPER_AGX
	_env.tonemap_exposure = 0.95
	_env.tonemap_agx_contrast = 1.3
	# Distance haze takes the sky colour (aerial perspective) and glows towards the sun; a thin
	# dusty layer hugs the ground.
	_env.fog_enabled = true
	_env.fog_density = 0.0042
	_env.fog_light_color = Color("d9ccb5")
	_env.fog_sun_scatter = 0.35
	_env.fog_aerial_perspective = 0.55
	_env.fog_sky_affect = 0.2
	_env.fog_height = 1.5
	_env.fog_height_density = 0.025
	# Grade: slightly less saturation, a touch more contrast, cool shadows and warm highlights.
	_env.adjustment_enabled = true
	_env.adjustment_contrast = 1.08
	_env.adjustment_saturation = 1.0
	_env.adjustment_color_correction = _grade_curve()
	_env.glow_intensity = 0.3
	_env.glow_hdr_threshold = 1.2
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)


## Per-channel curve: red lifted in the highlights, blue lifted in the shadows (teal and amber).
func _grade_curve() -> GradientTexture1D:
	var g := Gradient.new()
	g.set_offset(0, 0.0)
	g.set_color(0, Color(0.0, 0.012, 0.03))
	g.set_offset(1, 1.0)
	g.set_color(1, Color(1.0, 0.985, 0.94))
	g.add_point(0.5, Color(0.51, 0.495, 0.47))
	var t := GradientTexture1D.new()
	t.gradient = g
	t.width = 256
	return t


## Direction towards the sun in the HDRI, so the light and shadows match the sky picture.
static func sun_direction() -> Vector3:
	var az := SUN_U * TAU - PI
	var el := (0.5 - SUN_V) * PI
	# Matches Godot's panorama lookup; checked by aiming the camera at it (tools/range_probe.gd).
	return Vector3(-sin(az) * cos(el), sin(el), cos(az) * cos(el))


## Quality tiers. Low leaves the most frame-time headroom; see docs/PROGRESS.md for measurements.
func _apply_graphics() -> void:
	if is_server_only() or not is_inside_tree() or _sun == null:
		return
	var q := Settings.graphics
	_sun.shadow_enabled = q >= 1
	_sun.directional_shadow_max_distance = 60.0 if q == 1 else 100.0
	_sun.directional_shadow_blend_splits = q == 2
	get_viewport().msaa_3d = Viewport.MSAA_2X if q == 2 else Viewport.MSAA_DISABLED
	get_viewport().scaling_3d_scale = 0.75 if q == 0 else 1.0
	# Switch the scanned rocks and plants to simpler LODs sooner on the lower tiers.
	get_viewport().mesh_lod_threshold = [8.0, 4.0, 1.5][q]
	# Glow only matters for bright effects (muzzle flash later); it costs a full-screen pass.
	_env.glow_enabled = q == 2
	if _haze:
		_haze.visible = q == 2


func _box(pos: Vector3, size: Vector3, mat: Material, surface: int = RangeFx.Surface.CONCRETE) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	body.set_meta("surface", surface)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	add_child(body)
	if mat == null:
		return body
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	body.add_child(mi)
	return body


## Steel silhouette on a stand, shaped like the player hitboxes; it tips back when knocked down.
func _target_visual(feet: Vector3) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = feet
	add_child(pivot)
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color("c4692f")
	steel.metallic = 0.4
	steel.roughness = 0.55
	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = Hitscan.BODY_RADIUS
	cap.height = Hitscan.BODY_TOP_STAND - Hitscan.BODY_BOTTOM + Hitscan.BODY_RADIUS * 2.0
	body.mesh = cap
	body.position.y = (Hitscan.BODY_TOP_STAND + Hitscan.BODY_BOTTOM) * 0.5
	body.scale.z = 0.35
	body.material_override = steel
	pivot.add_child(body)
	var head := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = Hitscan.HEAD_RADIUS
	sph.height = Hitscan.HEAD_RADIUS * 2.0
	head.mesh = sph
	head.position.y = Hitscan.HEAD_STAND
	head.material_override = steel
	pivot.add_child(head)
	var base := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.6, 0.08, 0.4)
	base.mesh = bm
	base.position.y = 0.04
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color("2b2b2b")
	base.material_override = dark
	add_child(base)
	base.global_position = feet + Vector3(0, 0.04, 0)
	return pivot


## Poly Haven PBR set (albedo, OpenGL normal, roughness), world-aligned so the scale is true on
## every surface. Null on a dedicated server, which has nothing to draw.
func _pbr_material(set_name: String, metres: float) -> StandardMaterial3D:
	if is_server_only():
		return null
	var path := "res://assets/textures/%s/%s_%%s_2k.jpg" % [set_name, set_name]
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(path % "diff")
	m.normal_enabled = true
	m.normal_texture = load(path % "nor_gl")
	m.roughness_texture = load(path % "rough")
	m.roughness = 1.0
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / metres
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m
