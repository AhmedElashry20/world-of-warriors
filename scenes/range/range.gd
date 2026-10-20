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

signal status_changed(key: String)

const PROTOCOL := 1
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
const MAP_HALF := 75.0
const HDRI := "res://assets/hdri/goegap_2k.hdr"
## Brightest pixel of the HDRI (measured): the sun, at 46.8 degrees elevation.
const SUN_U := 0.607
const SUN_V := 0.240

## "server", "host" or "client". Empty means: read GameState.net_launch.
@export var mode := ""
@export var address := "127.0.0.1"
@export var port := DEFAULT_PORT
## Scripted runs and tests: returns a NetInput (seq ignored) instead of reading the keyboard.
var input_source: Callable
## False in tests: no HUD, no mouse capture.
var ui_enabled := true

var cfg: BalanceConfig
var status := "range.connecting"
## peer id -> NetPlayer, on every machine.
var players: Dictionary = {}
var local_player: NetPlayer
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
var _look_pitch := 0.0
## Client side interpolation: peer id -> Array of [server_time, state].
var _history: Dictionary = {}
var _latest_server_time := -1.0
var _render_time := 0.0
var _players_root: Node3D
var _sun: DirectionalLight3D
var _env: Environment
var _hud: RangeHud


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
	if mode == "":
		var l: Dictionary = GameState.net_launch
		mode = String(l.get("mode", "host"))
		address = String(l.get("address", address))
		port = int(l.get("port", port))
	_build_world()
	_players_root = Node3D.new()
	_players_root.name = "Players"
	add_child(_players_root)
	if ui_enabled and not is_server_only():
		_hud = RangeHud.new()
		_hud.session = self
		add_child(_hud)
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
	_set_status("range.connected")


func _on_peer_connected(id: int) -> void:
	if multiplayer.is_server():
		# The player body is created after the hello with a matching protocol.
		_peers[id] = _Peer.new()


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
			ps.player.simulate(f, dt)
			ps.last_done = f.seq
			ps.tokens -= 1.0
			steps += 1
	if mode == "host" and local_player:
		var f := _sample_input()
		f.seq = _next_seq
		_next_seq += 1
		local_player.simulate(f, dt)
	_tick += 1
	if _tick % SNAPSHOT_EVERY == 0:
		var states := []
		for id in _peers:
			var ps: _Peer = _peers[id]
			if ps.player:
				var s := ps.player.snapshot()
				s.append(ps.last_done)
				states.append(s)
		_rpc_snapshot.rpc(_tick, states)


func _spawn(id: int, local: bool) -> NetPlayer:
	var p := NetPlayer.new()
	p.setup(id, cfg, local)
	var i := players.size()
	var a := float(i) * 2.399
	p.position = Vector3(sin(a) * 4.0, 0.05, 20.0 + cos(a) * 4.0)
	_players_root.add_child(p)
	players[id] = p
	if local:
		local_player = p
	return p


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
	_rpc_hello.rpc_id(1, PROTOCOL)
	_set_status("range.connected")


@rpc("authority", "call_remote", "reliable")
func _rpc_rejected(reason: String) -> void:
	_set_status(reason)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_snapshot(tick: int, states: Array) -> void:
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


## Accept the server's state for our body, then replay the inputs it has not processed yet.
## Must run inside a physics tick.
func _reconcile(s: Array) -> void:
	var ack: int = s[11]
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
	local_player.simulate(f, dt)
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


func _online() -> bool:
	var peer := multiplayer.multiplayer_peer
	return peer is ENetMultiplayerPeer and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func _tick_dt() -> float:
	return 1.0 / Engine.physics_ticks_per_second


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var s := Settings.mouse_sensitivity * 0.01
		_look_yaw -= event.relative.x * s
		_look_pitch -= event.relative.y * s * (-1.0 if Settings.invert_y else 1.0)
		_look_pitch = clampf(_look_pitch, -NetInput.PITCH_LIMIT, NetInput.PITCH_LIMIT)


func _sample_input() -> NetInput:
	if input_source.is_valid():
		return input_source.call()
	var f := NetInput.new()
	var capturing := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if capturing:
		var look := Input.get_vector("look_left", "look_right", "look_up", "look_down")
		_look_yaw -= look.x * Settings.stick_sensitivity * _tick_dt()
		_look_pitch = clampf(_look_pitch - look.y * Settings.stick_sensitivity * _tick_dt() * (-1.0 if Settings.invert_y else 1.0), -NetInput.PITCH_LIMIT, NetInput.PITCH_LIMIT)
		f.move = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		f.buttons |= NetInput.JUMP if Input.is_action_just_pressed("jump") else 0
		f.buttons |= NetInput.SPRINT if Input.is_action_pressed("sprint") else 0
		f.buttons |= NetInput.CROUCH if Input.is_action_pressed("crouch") else 0
		f.buttons |= NetInput.WALK if Input.is_action_pressed("walk") else 0
	f.yaw = wrapf(_look_yaw, -PI, PI)
	f.pitch = _look_pitch
	return f


# --- World ------------------------------------------------------------------

## Static geometry must be identical on every machine, or prediction will disagree with the server.
## A dedicated server builds only the colliders.
func _build_world() -> void:
	var ground := _pbr_material("gravelly_sand", 2.5)
	var concrete := _pbr_material("concrete_wall_008", 3.0)
	_box(Vector3(0.0, -0.5, 0.0), Vector3(MAP_HALF * 2.0, 1.0, MAP_HALF * 2.0), ground)
	# Perimeter walls.
	for side: Vector3 in [Vector3(0, 0, -1), Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(1, 0, 0)]:
		var along_x := side.z != 0.0
		var size := Vector3(MAP_HALF * 2.0, 4.0, 1.0) if along_x else Vector3(1.0, 4.0, MAP_HALF * 2.0)
		_box(side * MAP_HALF + Vector3(0, 2.0, 0), size, concrete)
	# Cover: low walls, blocks and a raised platform with a ramp.
	var cover := [
		[Vector3(-8, 0.6, 6), Vector3(4, 1.2, 0.4)], [Vector3(8, 0.6, 6), Vector3(4, 1.2, 0.4)],
		[Vector3(0, 1.0, -4), Vector3(0.6, 2.0, 6)], [Vector3(-14, 0.75, -10), Vector3(1.5, 1.5, 1.5)],
		[Vector3(-12.4, 0.75, -10), Vector3(1.5, 1.5, 1.5)], [Vector3(-13.2, 2.25, -10), Vector3(1.5, 1.5, 1.5)],
		[Vector3(14, 0.75, -12), Vector3(1.5, 1.5, 1.5)], [Vector3(16, 0.5, 2), Vector3(3, 1.0, 3)],
		[Vector3(-20, 1.5, 12), Vector3(6, 3.0, 6)], [Vector3(22, 2.0, -24), Vector3(10, 4.0, 0.6)],
		[Vector3(0, 1.25, -30), Vector3(12, 2.5, 8)],
	]
	for c in cover:
		_box(c[0], c[1], concrete)
	# Ramp onto the platform at z = -30.
	var ramp := _box(Vector3(0, 1.25, -22.5), Vector3(4, 0.4, 7.4), concrete)
	ramp.rotation.x = atan2(2.5, 7.0)
	if is_server_only():
		return

	_sun = DirectionalLight3D.new()
	_sun.basis = Basis.looking_at(-sun_direction())
	_sun.light_energy = 1.1
	_sun.light_color = Color("fff0d8")
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(_sun)
	var sky_mat := PanoramaSkyMaterial.new()
	sky_mat.panorama = load(HDRI)
	# The ground is lit by the sun light at a good exposure; this lifts the sky (and the shade it
	# lights) to match the HDRI's reference render.
	sky_mat.energy_multiplier = 1.8
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.ambient_light_energy = 0.6
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.tonemap_exposure = 0.9
	_env.fog_enabled = true
	_env.fog_density = 0.0015
	_env.fog_light_color = Color("c8bfae")
	_env.fog_sky_affect = 0.0
	_env.glow_intensity = 0.3
	_env.glow_hdr_threshold = 1.2
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)


## Direction towards the sun in the HDRI, so the light and shadows match the sky picture.
static func sun_direction() -> Vector3:
	var az := SUN_U * TAU - PI
	var el := (0.5 - SUN_V) * PI
	# Matches Godot's panorama lookup; checked by aiming the camera at it (tools/range_probe.gd).
	return Vector3(-sin(az) * cos(el), sin(el), cos(az) * cos(el))


## Quality tiers. Low leaves the most frame-time headroom; see docs/PROGRESS.md for measurements.
func _apply_graphics() -> void:
	if is_server_only() or not is_inside_tree():
		return
	var q := Settings.graphics
	_sun.shadow_enabled = q >= 1
	_sun.directional_shadow_max_distance = 50.0 if q == 1 else 90.0
	get_viewport().msaa_3d = Viewport.MSAA_2X if q == 2 else Viewport.MSAA_DISABLED
	get_viewport().scaling_3d_scale = 0.75 if q == 0 else 1.0
	# Glow only matters for bright effects (muzzle flash later); it costs a full-screen pass.
	_env.glow_enabled = q == 2


func _box(pos: Vector3, size: Vector3, mat: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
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
