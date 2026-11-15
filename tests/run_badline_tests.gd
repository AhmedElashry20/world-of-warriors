extends SceneTree
## The game on a bad line: one server and two clients over real ENet sockets on localhost, each
## side's incoming inputs or snapshots through NetConditions (100 ms one way, +-20 ms, 5 % lost:
## a round trip of about 200 ms, a far phone on mobile data).
##   godot --headless --path . --script res://tests/run_badline_tests.gd
## Exits with code 1 on any failure. (The harness is run_net_tests.gd's.)

const RANGE := "res://scenes/range/range.tscn"
const SLOW := "res://tests/support/slow_multiplayer.gd"
## (WOW_BADLINE_DELAY=<ms> in the environment tries another delay: 300 is past what the server
## rewinds for a shot, and its checks of a moving target are then expected to fail.)
var DELAY_MS := 100.0
const JITTER_MS := 20.0
const LOSS := 0.05

var _failures: PackedStringArray = []
var _checks := 0
var _server: Node
var _a: Node
var _b: Node
var _move_a := Vector2.ZERO
var _move_b := Vector2.ZERO
var _yaw_b := 0.0
var _aim_a: Callable
var _fire_ticks_a := 0
var _hits_a: Array = []
var _grenade_ticks_a := 0
## Overrides A's look while set: Vector2(yaw, pitch).
var _look_a := Vector2.INF


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if OS.get_environment("WOW_BADLINE_DELAY") != "":
		DELAY_MS = float(OS.get_environment("WOW_BADLINE_DELAY"))
		print("  (one way delay: %d ms)" % int(DELAY_MS))
	var port := 20000 + randi() % 20000
	_server = _make_side("Server", "server", port, Callable())
	await _frames(5)
	_a = _make_side("ClientA", "client", port, func() -> NetInput: return _bot_a())
	_b = _make_side("ClientB", "client", port, func() -> NetInput:
		var fb := NetInput.new()
		fb.move = _move_b
		fb.yaw = _yaw_b
		return fb)
	var joined := await _wait_until(func() -> bool:
		return _a.local_player != null and _b.local_player != null and _server.players.size() == 2, 20.0)
	check(joined, "both clients joined")
	if not joined:
		_finish()
		return
	_server.cfg.bleed_from = INF
	var seed := 11
	for side: Node in [_server, _a, _b]:
		side.net_conditions = NetConditions.new(LOSS, DELAY_MS, JITTER_MS, seed)
		# (And every other call, the events that must arrive, held the same delay by the sender.)
		side.multiplayer.delay_ms = DELAY_MS
		seed += 1
	await _seconds(1.5)
	var sa: Node3D = _server.players[_id(_a)]
	var sb: Node3D = _server.players[_id(_b)]

	# 1. Movement: A runs for two seconds and stops.
	var a0 := sa.global_position
	_a.max_correction = 0.0
	_move_a = Vector2(0, -1)
	await _seconds(2.0)
	_move_a = Vector2.ZERO
	await _seconds(1.5)
	var cfg := BalanceConfig.new()
	var da := (sa.global_position - a0).length()
	print("  server moved A %.2f m in 2 s of running (run speed %.2f m/s)" % [da, cfg.run_speed])
	check(da > cfg.run_speed * 2.0 * 0.75 and da < cfg.run_speed * 2.0 * 1.15, "the server moved A at run speed (%.2f m)" % da)
	var pred: float = (_a.local_player.global_position - sa.global_position).length()
	print("  A's prediction against the server once stopped: %.3f m; largest correction on the way: %.3f m" % [pred, _a.max_correction])
	check(pred < 0.15, "A's own view ends where the server has A (%.3f m)" % pred)
	check(_a.max_correction < 0.5, "no correction on the way moves A's view half a metre (%.3f m)" % _a.max_correction)
	var seen_a: Node3D = _b.players.get(_id(_a))
	check(seen_a != null, "B sees A")
	if seen_a:
		var off := (seen_a.global_position - sa.global_position).length()
		check(off < 0.2, "B sees A where the server has A, once stopped (%.3f m)" % off)

	# 2. Shooting what is seen: B strafes at run speed, A shoots where A sees B (now some 300 ms
	# in the past: the line there and back, and the view's own delay).
	_a.hit_confirmed.connect(func(head: bool, killed: bool) -> void: _hits_a.append([head, killed]))
	var view_b: Node3D = _a.players[_id(_b)]
	_aim_a = func() -> Vector3: return view_b.global_position + Vector3(0, 1.05, 0)
	# (B faces A, so its strafing is across A's line of fire: along it, a shot would hit wherever
	# on its way B was, and the check would show nothing.)
	var to_a: Vector3 = sa.global_position - sb.global_position
	_yaw_b = atan2(-to_a.x, -to_a.z)
	_move_b = Vector2(1, 0)
	await _seconds(0.9)
	var hp0: float = sb.hp
	var behind := 0.0
	for i in 3:
		# How far B now is from the line A fires along (flat), not just from where A sees B.
		var line: Vector3 = (view_b.global_position - sa.global_position) * Vector3(1, 0, 1)
		var off_line: Vector3 = (sb.global_position - view_b.global_position) * Vector3(1, 0, 1)
		behind = maxf(behind, absf(off_line.cross(line.normalized()).y))
		_fire_ticks_a = 1
		await _seconds(0.45)
		_move_b = -_move_b
		await _seconds(0.45)
	_move_b = Vector2.ZERO
	await _seconds(0.6)
	print("  B was up to %.2f m to the side of A's line of fire when A fired at where it saw B; %d of 3 shots confirmed; B lost %.0f" % [behind, _hits_a.size(), hp0 - sb.hp])
	check(behind > Hitscan.BODY_RADIUS * 2.0, "B was more than a body's width off the line A fired along (%.2f m)" % behind)
	check(_hits_a.size() == 3, "all 3 shots at the seen B hit (%d)" % _hits_a.size())
	check(is_equal_approx(_b.local_player.hp, sb.hp), "B's own client shows the server's health (%.0f, %.0f)" % [_b.local_player.hp, sb.hp])

	# 3. A second of nothing (a phone changing cell) while A runs: A's client says the line is weak,
	# nobody is dropped, and when the line is back A's view and the server's come together again.
	_aim_a = Callable()
	_a.max_correction = 0.0
	for side: Node in [_server, _a, _b]:
		(side.net_conditions as NetConditions).blackout(side._line_ms(), 1000.0)
	var s0 := sa.global_position
	_move_a = Vector2(0, -1)
	await _ticks(48)
	var silent: float = _a.line_silent()
	check(silent > _a.WEAK_LINE, "0.8 s in, A's client has heard nothing for over half a second (%.2f s)" % silent)
	await _ticks(42)
	var held := (sa.global_position - s0).length()
	var ahead: float = (_a.local_player.global_position - sa.global_position).length()
	check(_a.line_silent() < _a.WEAK_LINE, "the line back, A's client hears the server again (%.2f s)" % _a.line_silent())
	await _ticks(30)
	_move_a = Vector2.ZERO
	await _seconds(1.5)
	var back: float = (_a.local_player.global_position - sa.global_position).length()
	print("  1 s of nothing: at 1.5 s the server had moved A %.2f m and A's own view was %.2f m ahead; A's view was pulled back %.2f m; apart at the end %.3f m" % [held, ahead, _a.max_correction, back])
	check(_server.players.size() == 2 and _a.status == "range.connected" and _b.status == "range.connected", "nobody was dropped")
	check(back < 0.15, "A's view and the server's come together again (%.3f m)" % back)
	if seen_a:
		var off2 := (seen_a.global_position - sa.global_position).length()
		check(off2 < 0.2, "B sees A where the server has A (%.3f m)" % off2)

	await _event_checks(sa, sb, view_b)

	# 5. What the line did, and what reached the server.
	for side: Node in [_server, _a, _b]:
		var n: NetConditions = side.net_conditions
		print("  %s: %d packets, %d lost, %d late" % [side.get_parent().name, n.offered, n.lost, n.late])
		check(n.lost > 0, "%s's line lost packets (%d of %d)" % [side.get_parent().name, n.lost, n.offered])
	for side: Node in [_a, _b]:
		var ps: Variant = _server._peers[_id(side)]
		var sent: int = side._next_seq
		print("  %s: %d inputs sent, %d never reached the server, %d thrown from a full queue" % [side.get_parent().name, sent, ps.gaps, ps.dropped])
		# (The second of nothing took about 57 of each: 60 ticks, the last three sent again after it.)
		check(ps.gaps - 57 < sent / 100, "under 1 %% of inputs lost for good outside the second of nothing, each sent three times (%d of %d)" % [ps.gaps, sent])
	_finish()


## 4. The events that must arrive (a thing on the ground, a grenade, a kill), each 100 ms late on
## top of the bad line: everyone ends with the same world.
func _event_checks(sa: Node3D, sb: Node3D, view_b: Node3D) -> void:
	sa.hp = sa.MAX_HP
	sb.hp = sb.MAX_HP
	# A thing put down: both clients show it; A walks onto it and takes it; it is gone for everyone.
	for pid in _server._pickups.keys():
		_server._pickups.erase(pid)
		_server._rpc_pickup_remove.rpc(pid)
	await _seconds(0.5)
	var t0 := Time.get_ticks_msec()
	# (On A's far side from B: a weapon in B's reach is B's by walking over it.)
	var away: Vector3 = (sa.global_position - sb.global_position) * Vector3(1, 0, 1)
	away = away.normalized() if away.length() > 0.5 else Vector3(1, 0, 0)
	print("  B stands %.1f m from A" % sa.global_position.distance_to(sb.global_position))
	_server._drop_pickup(2, 7, 20, sa.global_position + away * 1.8)
	var only := func(side: Node) -> bool: return side._pickups.size() == 1 and side._pickups.values()[0]["kind"] == 2
	var seen := await _wait_until(func() -> bool: return only.call(_a) and only.call(_b), 3.0)
	print("  a weapon put down was on both clients %d ms later" % (Time.get_ticks_msec() - t0))
	check(seen, "a weapon put down by the server lies on the ground for both clients")
	var taken := await _wait_until(func() -> bool:
		sa.global_position = _server._pickups.values()[0]["pos"] if not _server._pickups.is_empty() else sa.global_position
		sa.velocity = Vector3.ZERO
		return sa.loadout.primary2 == 2, 3.0)
	var cleared := await _wait_until(func() -> bool:
		return _a._pickups.is_empty() and _b._pickups.is_empty() and _a.local_player.loadout.primary2 == 2, 3.0)
	check(taken and _server._pickups.is_empty(), "A walks onto it and has it on the server, once")
	check(cleared, "it is gone from both clients' ground and A's own client holds it (%d, %d left)" % [_a._pickups.size(), _b._pickups.size()])

	# A grenade: A's own throw flies at once (predicted), the server's takes its place, B sees it,
	# and it goes off for everyone.
	_look_a = Vector2(0.0, -0.35)
	await _seconds(0.5)
	var had: int = sa.loadout.grenades
	_grenade_ticks_a = int(2.7 * Engine.physics_ticks_per_second)
	await _wait_until(func() -> bool: return not _a._grenades.is_empty(), 4.0)
	var predicted: bool = not _a._grenades.is_empty() and (_a._grenades.keys()[0] as int) < 0
	var adopted := await _wait_until(func() -> bool: return _a._grenades.size() == 1 and (_a._grenades.keys()[0] as int) >= 0, 3.0)
	check(predicted and adopted, "A's throw flies at once on A and the server's grenade takes its place (one grenade, %.3f m apart)" % _a.predicted_gap)
	var at_b := await _wait_until(func() -> bool: return not _b._grenades.is_empty(), 3.0)
	check(at_b and sa.loadout.grenades == had - 1, "B sees the grenade; A has one fewer (%d)" % sa.loadout.grenades)
	var gone := await _wait_until(func() -> bool: return _a._grenades.is_empty() and _b._grenades.is_empty() and _server._grenades.is_empty(), 5.0)
	check(gone, "it goes off and is gone on the server and both clients")
	_look_a = Vector2.INF

	# A kill: one headshot on a hurt B. A is told, B's own client goes down, and B is back after
	# the respawn wait with full health.
	await _seconds(0.5)
	sa.hp = sa.MAX_HP
	sb.hp = 25.0
	_hits_a.clear()
	_aim_a = func() -> Vector3: return view_b.global_position + Vector3(0, Hitscan.HEAD_STAND, 0)
	await _seconds(0.6)
	_fire_ticks_a = 1
	var told := await _wait_until(func() -> bool: return not _hits_a.is_empty(), 2.0)
	check(told and _hits_a[0][0] and _hits_a[0][1], "A's headshot is confirmed to A as a kill (%s)" % [_hits_a])
	var down := await _wait_until(func() -> bool: return not _b.local_player.alive, 2.0)
	check(not sb.alive and down, "the server has B down and B's own client shows it")
	_aim_a = Callable()
	var up := await _wait_until(func() -> bool: return _b.local_player.alive and is_equal_approx(_b.local_player.hp, sb.MAX_HP), _server.RESPAWN_TIME + 3.0)
	check(sb.alive and up, "B is back after the respawn wait, with full health on B's own client")
	var n_held := 0
	for side: Node in [_server, _a, _b]:
		n_held += side.multiplayer.held_count
	print("  %d calls were held %d ms each before being sent" % [n_held, int(DELAY_MS)])
	check(n_held > 0, "the events did go the slow way (%d calls held)" % n_held)


func _bot_a() -> NetInput:
	var f := NetInput.new()
	f.move = _move_a
	if _aim_a.is_valid() and _a.local_player:
		f.buttons |= NetInput.AIM
		var d: Vector3 = (_aim_a.call() - _a.local_player.eye_position()).normalized()
		f.yaw = atan2(-d.x, -d.z)
		f.pitch = asin(d.y)
	if _fire_ticks_a > 0:
		f.buttons |= NetInput.FIRE
		_fire_ticks_a -= 1
	if _grenade_ticks_a > 0:
		f.buttons |= NetInput.GRENADE
		_grenade_ticks_a -= 1
	if _look_a != Vector2.INF:
		f.yaw = _look_a.x
		f.pitch = _look_a.y
	return f


func _make_side(side_name: String, mode: String, port: int, source: Callable) -> Node:
	var vp := SubViewport.new()
	vp.name = side_name
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(vp)
	set_multiplayer(load(SLOW).new(), vp.get_path())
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
	print("BAD LINE TEST " + ("PASS" if _failures.is_empty() else "FAIL"))
	quit(0 if _failures.is_empty() else 1)


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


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
