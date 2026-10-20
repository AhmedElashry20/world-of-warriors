extends SceneTree
## Network integration test: one server and two clients over real ENet sockets on localhost,
## inside one process. Each side gets its own SceneMultiplayer and its own physics world.
##   godot --headless --path . --script res://tests/run_net_tests.gd
## Exits with code 1 on any failure. Range scripts are only referenced at run time: this script is
## compiled before the autoloads exist, and NetPlayer depends on them.

const RANGE := "res://scenes/range/range.tscn"

var _failures: PackedStringArray = []
var _checks := 0
var _server: Node
var _a: Node
var _b: Node
var _move_a := Vector2.ZERO
var _move_b := Vector2.ZERO
var _sprint_b := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var port := 20000 + randi() % 20000
	_server = _make_side("Server", "server", port, Callable())
	await _frames(5)
	_a = _make_side("ClientA", "client", port, func() -> NetInput: return _bot_input(_move_a, false))
	_b = _make_side("ClientB", "client", port, func() -> NetInput: return _bot_input(_move_b, _sprint_b))

	var joined := await _wait_until(func() -> bool:
		return _a.local_player != null and _b.local_player != null and _server.players.size() == 2, 5.0)
	check(joined, "both clients joined and got their own body")
	if not joined:
		_finish()
		return
	await _seconds(0.5)
	var a0: Vector3 = _server.players[_id(_a)].global_position
	var b0: Vector3 = _server.players[_id(_b)].global_position

	# A runs forward, B sprints forward, for two seconds; then both stop.
	_move_a = Vector2(0, -1)
	_move_b = Vector2(0, -1)
	_sprint_b = true
	await _seconds(2.0)
	_move_a = Vector2.ZERO
	_move_b = Vector2.ZERO
	_sprint_b = false
	await _seconds(1.0)

	var sa: Vector3 = _server.players[_id(_a)].global_position
	var sb: Vector3 = _server.players[_id(_b)].global_position
	var cfg := BalanceConfig.new()
	var da := (sa - a0).length()
	var db := (sb - b0).length()
	print("  server: A moved %.2f m, B moved %.2f m" % [da, db])
	check(da > cfg.run_speed * 2.0 * 0.75 and da < cfg.run_speed * 2.0 * 1.15, "server moved A at run speed (%.2f m)" % da)
	check(db > cfg.sprint_speed * 2.0 * 0.75 and db < cfg.sprint_speed * 2.0 * 1.15, "server moved B at sprint speed (%.2f m)" % db)

	for side in [_a, _b]:
		var ps: Variant = _server._peers[_id(side)]
		print("  server input stats: lost %d, dropped %d, queue %d, pending on client %d" % [ps.gaps, ps.dropped, ps.queue.size(), side._pending.size()])
	print("  largest prediction correction while moving: A %.3f m, B %.3f m" % [_a.max_correction, _b.max_correction])
	check(_a.max_correction < 0.02 and _b.max_correction < 0.02, "client prediction agrees with the server while moving")
	var pred_err: float = (_a.local_player.global_position - sa).length()
	print("  A prediction vs server: %.3f m" % pred_err)
	check(pred_err < 0.15, "A's own prediction matches the server (%.3f m)" % pred_err)
	var remote_b: Node3D = _a.players.get(_id(_b))
	var remote_a: Node3D = _b.players.get(_id(_a))
	check(remote_b != null and remote_a != null, "each client sees the other player")
	if remote_b and remote_a:
		var eb := (remote_b.global_position - sb).length()
		var ea := (remote_a.global_position - sa).length()
		print("  A sees B off by %.3f m, B sees A off by %.3f m" % [eb, ea])
		check(eb < 0.2, "A sees B where the server has B (%.3f m)" % eb)
		check(ea < 0.2, "B sees A where the server has A (%.3f m)" % ea)

	# Authority: malformed packets are ignored and a flood of frames cannot speed A up.
	_a._rpc_input.rpc_id(1, "garbage")
	_a._rpc_input.rpc_id(1, [["x"], null, [1, 2]])
	var flood_start: Vector3 = _server.players[_id(_a)].global_position
	var base_seq: int = _a._next_seq + 10
	for burst in 20:
		var frames := []
		for i in 8:
			frames.append([base_seq + burst * 8 + i, 1000.0, -1000.0, 0.0, 0.0, NetInput.SPRINT])
		_a._rpc_input.rpc_id(1, frames)
	await _seconds(1.0)
	var flood: float = (_server.players[_id(_a)].global_position - flood_start).length()
	var limit := cfg.sprint_speed * (1.0 + 15.0 / 60.0) + 0.5
	print("  flood of 160 frames moved A %.2f m in 1 s (limit %.2f)" % [flood, limit])
	check(flood <= limit, "input flood cannot move faster than sprint (%.2f m)" % flood)
	check(_server.players.size() == 2, "server still running both players after bad packets")

	# Leaving removes the player everywhere.
	_b.multiplayer.multiplayer_peer.close()
	var gone := await _wait_until(func() -> bool: return _server.players.size() == 1 and _a.players.size() == 1, 3.0)
	check(gone, "a client that leaves disappears from the server and the other client")
	_finish()


func _bot_input(move: Vector2, sprint: bool) -> NetInput:
	var f := NetInput.new()
	f.move = move
	f.buttons = NetInput.SPRINT if sprint else 0
	return f


func _make_side(side_name: String, mode: String, port: int, source: Callable) -> Node:
	var vp := SubViewport.new()
	vp.name = side_name
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(vp)
	set_multiplayer(SceneMultiplayer.new(), vp.get_path())
	var r: Node = load(RANGE).instantiate()
	r.mode = mode
	r.port = port
	r.ui_enabled = false
	r.input_source = source
	vp.add_child(r)
	return r


func _id(side: Node) -> int:
	return side.multiplayer.get_unique_id()


func check(cond: bool, msg: String) -> void:
	_checks += 1
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond:
		_failures.append(msg)


func _finish() -> void:
	print("")
	print("%d checks, %d failed" % [_checks, _failures.size()])
	print("NET TEST " + ("PASS" if _failures.is_empty() else "FAIL"))
	quit(0 if _failures.is_empty() else 1)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _seconds(s: float) -> void:
	await create_timer(s).timeout


func _wait_until(cond: Callable, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if cond.call():
			return true
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
	return cond.call()
