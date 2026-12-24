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
var _use_ticks_b := 0
var _sprint_b := false
## Combat bot for client A: world point to aim at (Callable -> Vector3), hold ADS, tap the trigger.
var _aim_a: Callable
var _ads_a := false
var _fire_ticks_a := 0
var _hits_a: Array = []
var _pistol_a := false
var _grenade_ticks_a := 0
var _smoke_a := false
var _flash_a := false
var _use_ticks_a := 0
var _boost_ticks_a := 0
var _falcon_ticks_a := 0
var _reload_ticks_a := 0
## Client B's gun for the falcon check: where to aim (Callable -> Vector3), hold ADS, taps left.
var _aim_b: Callable
var _fire_ticks_b := 0
## Overrides A's look while set: Vector2(yaw, pitch).
var _look_a := Vector2.INF
## _frame_cap_checks: A's input seq -> the physics frame it was made in (set while _log_seqs).
var _log_seqs := false
var _seq_log := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# Every drop is laid out afresh by a match seed; 0 keeps the one fixed layout these checks count on.
	root.get_node("GameState").cli["seed"] = "0"
	var port := 20000 + randi() % 20000
	_server = _make_side("Server", "server", port, Callable())
	await _frames(5)
	_a = _make_side("ClientA", "client", port, func() -> NetInput: return _bot_a())
	_b = _make_side("ClientB", "client", port, func() -> NetInput:
		var fb := _bot_input(_move_b, _sprint_b)
		if _use_ticks_b > 0:
			fb.buttons |= NetInput.USE
			_use_ticks_b -= 1
		if _aim_b.is_valid() and _b.local_player:
			var d: Vector3 = (_aim_b.call() - _b.local_player.eye_position()).normalized()
			fb.yaw = atan2(-d.x, -d.z)
			fb.pitch = asin(d.y)
			fb.buttons |= NetInput.AIM
		if _fire_ticks_b > 0:
			fb.buttons |= NetInput.FIRE
			_fire_ticks_b -= 1
		return fb)

	var joined := await _wait_until(func() -> bool:
		return _a.local_player != null and _b.local_player != null and _server.players.size() == 2, 20.0)
	check(joined, "both clients joined and got their own body")
	if not joined:
		_finish()
		return
	# (Wounds do not bleed in these checks, which count health exactly; _bleed_checks turns it on.)
	_server.cfg.bleed_from = INF
	await _seconds(0.5)
	await _voice_checks()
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

	await _combat_checks()
	await _bullet_checks()

	await _fall_checks()
	await _pills_checks()
	await _bleed_checks()
	await _falcon_checks()
	await _haboob_checks()
	await _caravan_checks()
	await _district_checks()
	await _compass_checks()

	# Authority: malformed packets are ignored and a flood of frames cannot speed A up.
	_a._rpc_input.rpc_id(1, "garbage")
	_a._rpc_input.rpc_id(1, [["x"], null, [1, 2]])
	var flood_start: Vector3 = _server.players[_id(_a)].global_position
	var base_seq: int = _a._next_seq + 10
	for burst in 20:
		var frames := []
		for i in 8:
			frames.append([base_seq + burst * 8 + i, 1000.0, -1000.0, 0.0, 0.0, NetInput.SPRINT, 0.0])
		_a._rpc_input.rpc_id(1, frames)
	await _seconds(1.0)
	var flood: float = (_server.players[_id(_a)].global_position - flood_start).length()
	var limit := cfg.sprint_speed * (1.0 + 15.0 / 60.0) + 0.5
	print("  flood of 160 frames moved A %.2f m in 1 s (limit %.2f)" % [flood, limit])
	check(flood <= limit, "input flood cannot move faster than sprint (%.2f m)" % flood)
	check(_server.players.size() == 2, "server still running both players after bad packets")

	await _abuse_checks()
	await _frame_cap_checks(port)

	# Leaving removes the player everywhere.
	_b.multiplayer.multiplayer_peer.close()
	var gone := await _wait_until(func() -> bool: return _server.players.size() == 1 and _a.players.size() == 1, 3.0)
	check(gone, "a client that leaves disappears from the server and the other client")
	check(not (_server._voice_muted.get(_id(_a), {}) as Dictionary).has(_b_id), "someone who left is off the others' mute lists")
	_finish()


var _b_id := 0


## What a client can do to the server besides playing: a flood of calls, a mute list grown for ever,
## connections that never join.
func _abuse_checks() -> void:
	_b_id = _id(_b)
	# 1. A hundred calls at once: the allowance's burst is acted on, the rest dropped, A still in.
	await _seconds(2.5)
	var ps: Variant = _server._peers[_id(_a)]
	var refused0: int = ps.refused
	for i in 100:
		_a._rpc_drop.rpc_id(1, "nothing")
	await _seconds(0.5)
	var refused: int = ps.refused - refused0
	print("  100 calls at once: %d dropped by the server" % refused)
	check(refused >= 45 and refused <= 60, "a flood of calls: the burst of %d is acted on, the rest dropped (%d)" % [int(_server.CALLS_A_SECOND * 2.0), refused])
	check(_server.players.has(_id(_a)), "A is still in the match after it")
	# (The allowance comes back: a call two seconds later is taken.)
	await _seconds(2.0)
	var before: int = ps.refused
	_a._rpc_drop.rpc_id(1, "nothing")
	await _seconds(0.3)
	check(ps.refused == before, "two seconds later A's calls are taken again")
	# 2. Muting: only someone in the match is kept.
	_a.set_voice_muted(987654321, true)
	_a.set_voice_muted(_b_id, true)
	await _seconds(0.4)
	var muted: Dictionary = _server._voice_muted.get(_id(_a), {})
	check(muted.has(_b_id) and muted.size() == 1, "A's mute list holds B and not a number that is nobody (%s)" % [muted.keys()])
	# 3. A connection that never says hello is dropped after the wait.
	var port: int = _server.port
	_server.hello_wait = 1.0
	# (Bare connections, with the game's packet compression or the server does not hear them at all.)
	var idle := ENetMultiplayerPeer.new()
	idle.create_client("127.0.0.1", port)
	idle.host.compress(ENetConnection.COMPRESS_RANGE_CODER)
	var came := await _poll_until([idle], func() -> bool: return _server._peers.size() == 3, 3.0)
	var left := await _poll_until([idle], func() -> bool: return _server._peers.size() == 2, 4.0)
	check(came and left, "a connection that never says hello is dropped after the wait (came %s, dropped %s)" % [came, left])
	idle.close()
	_server.hello_wait = 120.0
	# 4. No more than waiting_per_address such connections from one address at a time.
	_server.waiting_per_address = 1
	var first := ENetMultiplayerPeer.new()
	first.create_client("127.0.0.1", port)
	first.host.compress(ENetConnection.COMPRESS_RANGE_CODER)
	await _poll_until([first], func() -> bool: return _server._peers.size() == 3, 3.0)
	var second := ENetMultiplayerPeer.new()
	second.create_client("127.0.0.1", port)
	second.host.compress(ENetConnection.COMPRESS_RANGE_CODER)
	await _poll_until([first, second], func() -> bool: return false, 1.0)
	check(_server._peers.size() == 3, "a second waiting connection from the same address is not kept (%d peers)" % _server._peers.size())
	first.close()
	second.close()
	_server.waiting_per_address = 4
	await _wait_until(func() -> bool: return _server._peers.size() == 2, 3.0)
	check(_server._peers.size() == 2 and _server.players.size() == 2, "both players still in after the idle connections")


## Polls bare connections (no game behind them) each frame until `cond` or `timeout`.
func _poll_until(peers: Array, cond: Callable, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		for p: ENetMultiplayerPeer in peers:
			# (One the server has dropped is no longer polled: the engine reports an error each time.)
			if p.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED:
				p.poll()
		if cond.call():
			return true
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
	return cond.call()


## Bleeding (Wow::Wounds's numbers): a 20-point hit on the body opens a wound that bleeds 0.25 a
## second (the server's); A's own client knows it is bleeding; a bandage used stops it.
func _bleed_checks() -> void:
	_server.cfg.bleed_from = BalanceConfig.new().bleed_from
	var sa: Node3D = _server.players[_id(_a)]
	sa.hp = 100.0
	sa.armor = 0.0
	sa.bleed_rate = 0.0
	_server._damage(_id(_b), null, sa, 20.0, false, "rifle")
	check(is_equal_approx(sa.bleed_rate, 0.25), "a 20-point hit on the body bleeds 0.25 a second (%.2f)" % sa.bleed_rate)
	var hp0: float = sa.hp
	await _seconds(2.0)
	var lost: float = hp0 - sa.hp
	check(lost > 0.3 and lost < 0.8, "2 s later about 0.5 more is lost (%.2f)" % lost)
	var known := await _wait_until(func() -> bool: return float(_a.local_player.bleed_rate) > 0.0, 2.0)
	check(known, "A's client knows it is bleeding (the note on its screen)")
	sa.loadout.bandages = 1
	sa.loadout.heal_left = 0.01
	sa.loadout.heal_kind = "bandage"
	var bound := await _wait_until(func() -> bool: return sa.bleed_rate == 0.0, 2.0)
	check(bound, "a bandage used stops it")
	sa.hp = 100.0
	# A hard hit on the arm: the aim shakes (the cone wound_arm_aim times as wide, the kick harder)
	# until a kit; A knows it.
	_server._damage(_id(_b), null, sa, 20.0, false, "rifle", false, true)
	check(sa.arm_wound, "a 20-point hit on the arm hurts it")
	var shaky := await _wait_until(func() -> bool: return bool(_a.local_player.arm_wound) and is_equal_approx(float(_a.local_player.loadout.aim_factor), sa.cfg.wound_arm_aim) \
			and is_equal_approx(float(_a.local_player.loadout.kick_factor), sa.cfg.wound_arm_kick), 2.0)
	check(shaky, "A's own aim shakes (its client's cone wound_arm_aim times as wide, the kick harder)")
	sa.arm_wound = false
	sa.bleed_rate = 0.0
	sa.hp = 100.0
	_server.cfg.bleed_from = INF


## Pills (the owner: "boosters he takes any time"): A presses BOOST with a bottle carried; the server
## gives the energy when they are swallowed, A's own client holds it, and B sees A taking them (the
## arms' "pills") and hears the bottle (its own 3D sound).
func _pills_checks() -> void:
	var sa: Node3D = _server.players[_id(_a)]
	sa.loadout.pills = 1
	sa.loadout.boost = 0.0
	var a_on_b: Node3D = _b.players.get(_id(_a))
	var heard_before := int(_b._fx.played.get("pills_shake", 0)) if _b._fx else 0
	var seen := [false]
	_boost_ticks_a = 20
	var took := await _wait_until(func() -> bool:
		if a_on_b and a_on_b.loadout.heal_kind == "pills" and a_on_b.call("_arm_action") == "pills":
			seen[0] = true
		return sa.loadout.boost > 0.0, 5.0)
	check(took and sa.loadout.pills == 0 and absf(sa.loadout.boost - 40.0) < 1.0, "BOOST: the pills are swallowed, energy %.0f on the server" % sa.loadout.boost)
	check(seen[0], "B sees A taking them (its arms)")
	if _b._fx:
		check(int(_b._fx.played.get("pills_shake", 0)) > heard_before, "B hears the bottle")
	var held := await _wait_until(func() -> bool: return float(_a.local_player.loadout.boost) > 30.0, 2.0)
	check(held, "A's own client holds the energy")
	sa.loadout.boost = 0.0


## The falcon (FalconSim, docs/IDEAS.md 1): A releases it at B's feet; every client sees it fly
## out and circle; round its circle it shows B, in the open under it, on A's map and not on B's
## own; a second press inside COOLDOWN releases nothing; B shoots it down and it is gone everywhere.
func _falcon_checks() -> void:
	var sa: Node3D = _server.players[_id(_a)]
	var sb: Node3D = _server.players[_id(_b)]
	print("  falcon: A and B %.1f m apart" % sa.global_position.distance_to(sb.global_position))
	_aim_a = func() -> Vector3: return sb.global_position + Vector3(0.0, 0.05, 0.0)
	await _seconds(0.3)
	_falcon_ticks_a = 2
	var up := await _wait_until(func() -> bool: return _server.falcons.size() == 1 and _a.falcons.size() == 1 and _b.falcons.size() == 1, 3.0)
	check(up, "FALCON: one falcon up on the server and on both clients")
	if not up:
		_aim_a = Callable()
		return
	var fid: int = _server.falcons.keys()[0]
	var bird: Variant = _server.falcons[fid]
	print("  falcon: circles %.1f m from B, %.1f s out" % [Vector2(bird.target.x - sb.global_position.x, bird.target.z - sb.global_position.z).length(), bird.out_time()])
	check(bird.owner_id == _id(_a), "it is A's")
	check(_b.get_node_or_null("Falcon%d" % fid) != null, "B sees it (its bird drawn)")
	var seen := await _wait_until(func() -> bool: return not _a.falcon_marks.is_empty(), bird.out_time() + 3.0)
	check(seen, "round its circle it shows B on A's map (%d reports)" % _server.falcon_reports)
	if seen:
		var m: Vector3 = _a.falcon_marks[-1][0]
		check(m.distance_to(sb.global_position) < 1.0, "where B stands (%.2f m off)" % m.distance_to(sb.global_position))
	check(_b.falcon_marks.is_empty(), "B is not sent his own place")
	# (A client shows the others as they were INTERP_DELAY ago, and the bird with them: where the
	# server has it at that time, which is where a shot is judged.)
	var ca: Vector3 = _a.falcons[fid].position_at(_a.falcons[fid].t)
	var cs: Vector3 = bird.position_at(_a._render_time - bird.tick / float(Engine.physics_ticks_per_second))
	check(ca.distance_to(cs) < 0.6, "A's client flies it where the server had it at A's view time, a frame or two (%.2f m; %.2f m behind its now)" % [ca.distance_to(cs), ca.distance_to(bird.position_at(bird.t))])
	_falcon_ticks_a = 2
	await _seconds(0.3)
	check(_server.falcons.size() == 1, "a second press inside COOLDOWN releases nothing")
	_aim_a = Callable()
	# B brings it down: aimed where his own client sees it, a tap at a time.
	_aim_b = func() -> Vector3:
		var fb: Variant = _b.falcons.get(fid)
		return fb.position_at(fb.t) if fb else _b.local_player.eye_position() + Vector3.FORWARD
	await _seconds(0.4)
	# (A tap every 0.3 s: held, the rifle's climb walked the shots off it.)
	var shot := [0, 0]
	var down := await _wait_until(func() -> bool:
		if _fire_ticks_b == 0 and _server.falcons.has(fid) and Time.get_ticks_msec() > shot[1]:
			_fire_ticks_b = 1
			shot[0] += 1
			shot[1] = Time.get_ticks_msec() + 300
		return not _server.falcons.has(fid), 8.0)
	check(down and bird.t < bird.out_time() + FalconSim.CIRCLE_TIME, "B shoots it down (%d shots)" % shot[0])
	var gone := await _wait_until(func() -> bool: return _a.falcons.is_empty() and _b.falcons.is_empty() and _a.get_node_or_null("Falcon%d" % fid) == null, 2.0)
	check(gone, "and it is gone on both clients")
	_aim_b = Callable()
	_fire_ticks_b = 0
	_server.falcon_ready.clear()
	await _seconds(0.3)


## A compass to find (navigating by the stars): placed by the server, A takes one with USE: gone on
## the server and both clients, A's client has it; a second he leaves for someone else.
func _compass_checks() -> void:
	var gs: Node = root.get_node("GameState")
	gs.cli["compass"] = "1"
	var before: int = _server._pickups.size()
	_server._place_compasses()
	gs.cli.erase("compass")
	var ids: Array = _server._pickups.keys().filter(func(k: int) -> bool: return _server._pickups[k]["kind"] == _server.KIND_COMPASS)
	var seen := await _wait_until(func() -> bool: return ids.all(func(k: int) -> bool: return _a._pickups.has(k) and _b._pickups.has(k)), 3.0)
	check(ids.size() == _server.COMPASSES and seen, "COMPASS: %d compasses placed, both clients see them" % ids.size())
	var sa: Node3D = _server.players[_id(_a)]
	var first: int = ids[0]
	var at: Vector3 = _server._pickups[first]["pos"]
	sa.global_position = Vector3(at.x, _server._ground_y(at.x, at.z) + 0.1, at.z)
	await _seconds(0.3)
	_use_ticks_a = 3
	var taken := await _wait_until(func() -> bool: return not _server._pickups.has(first) and _a.compass_carried, 3.0)
	await _seconds(0.3)
	check(taken and not _b._pickups.has(first) and not _a._pickups.has(first), "A takes one: gone everywhere, his client has it")
	check(not _b.compass_carried, "B has none")
	var second: int = ids[1]
	var at2: Vector3 = _server._pickups[second]["pos"]
	sa.global_position = Vector3(at2.x, _server._ground_y(at2.x, at2.z) + 0.1, at2.z)
	await _seconds(0.3)
	_use_ticks_a = 3
	await _seconds(0.6)
	check(_server._pickups.has(second), "a second one he leaves for someone else")
	for k: int in ids:
		if _server._pickups.has(k):
			_server._remove_pickup(k)
			_server._rpc_pickup_remove.rpc(k)


## The town that remembers (DistrictMemory, docs/IDEAS.md 6): A's shots lower his quarter's
## standing on the server, and both clients are told; a killing lowers it more.
func _district_checks() -> void:
	var gs: Node = root.get_node("GameState")
	gs.cli["districts"] = "1"
	var sa: Node3D = _server.players[_id(_a)]
	var sb: Node3D = _server.players[_id(_b)]
	var at: Vector3 = sa.global_position
	var before: float = _server.districts.standing_at(at)
	_aim_a = func() -> Vector3: return sa.global_position + Vector3(0, -1.0, -6.0)
	for i in 8:
		await _tap()
	_aim_a = Callable()
	var after: float = _server.districts.standing_at(at)
	check(after < before - 2.0, "DISTRICTS: A's shots lower his quarter's standing on the server (%.1f -> %.1f)" % [before, after])
	var told := await _wait_until(func() -> bool: return is_equal_approx(_a.districts.standing_at(at), _server.districts.standing_at(at)) and is_equal_approx(_b.districts.standing_at(at), _server.districts.standing_at(at)), 3.0)
	check(told, "both clients are told (A %.1f, B %.1f)" % [_a.districts.standing_at(at), _b.districts.standing_at(at)])
	var b_at: Vector3 = sb.global_position
	var b_before: float = _server.districts.standing_at(b_at)
	_server._damage(_id(_a), sa, sb, 999.0, false)
	check(absf(_server.districts.standing_at(b_at) - (b_before + DistrictMemory.KILL)) < 0.01, "a killing there lowers it by %.0f more" % -DistrictMemory.KILL)
	gs.cli.erase("districts")
	await _wait_until(func() -> bool: return sb.alive, 6.0)


## The caravan (CaravanSim, docs/IDEAS.md 5): none in a test world by itself; one set out on the
## server walks on both clients with its three guards; A walking with it to its end is paid once,
## B far off nothing; then B downs the guards of the next one and reaches its lead camel: it is
## his, he is paid, and A's map has him hunted.
func _caravan_checks() -> void:
	check(_server.caravan == null and _server._caravan_due < 0, "CARAVAN: none comes in a test world by itself")
	var sa: Node3D = _server.players[_id(_a)]
	var sb: Node3D = _server.players[_id(_b)]
	var paid_a := []
	var paid_b := []
	_a.caravan_paid_here.connect(func(kind: String, xp: int) -> void: paid_a.append([kind, xp]))
	_b.caravan_paid_here.connect(func(kind: String, xp: int) -> void: paid_b.append([kind, xp]))
	var before: int = _server.players.size()
	_server.start_caravan([Vector3(-50, 0, 12), Vector3(50, 0, 12)])
	var out := await _wait_until(func() -> bool: return _a.caravan != null and _b.caravan != null, 3.0)
	check(out and _server.players.size() == before + 3, "a caravan set out reaches both clients, with its three guards (%d players)" % _server.players.size())
	if not out:
		return
	await _seconds(2.5)
	var lead_s: Vector3 = _server.caravan.lead()
	var lead_a: Vector3 = _a.caravan.lead()
	check(lead_s.x > -50.0 + 3.0 * CaravanSim.SPACING and lead_a.distance_to(lead_s) < 1.0, "it walks, and A's client has it where the server does (%.2f m)" % lead_a.distance_to(lead_s))
	var view: Node = _a.get_children().filter(func(n: Node) -> bool: return n.get("_camels") != null)[0]
	check(view.get("_camels").size() == CaravanSim.CAMELS, "A sees its %d camels" % CaravanSim.CAMELS)
	var bodies_s: Array = _server.get("_camel_bodies")
	var bodies_a: Array = _a.get("_camel_bodies")
	check(bodies_s.size() == CaravanSim.CAMELS and bodies_a.size() == CaravanSim.CAMELS and bodies_a[1].global_position.distance_to(bodies_s[1].global_position) < 1.0,
		"each camel solid on the server and on A's client, in the same place")
	# A runs at a camel from its side: stopped by its body.
	var cam1: Array = _server.caravan.camel(1)
	var across: Vector3 = Basis(Vector3.UP, float(cam1[1])) * Vector3.RIGHT
	# (Ahead of it by as far as it walks while he runs the 3.5 m: he meets its middle.)
	sa.global_position = (cam1[0] as Vector3) + across * 3.5 + Basis(Vector3.UP, float(cam1[1])) * Vector3.FORWARD * 1.5 + Vector3(0, 0.6, 0)
	sa.velocity = Vector3.ZERO
	_look_a = Vector2(atan2(across.x, across.z), 0.0)
	_move_a = Vector2(0, -1)
	await _seconds(1.5)
	_move_a = Vector2.ZERO
	_look_a = Vector2.INF
	# (Measured across the road: run through, he would be on its far side.)
	var c_now: Vector3 = _server.caravan.camel(1)[0]
	var side_off := (sa.global_position - c_now).dot(across)
	check(side_off > 0.7 and side_off < 2.0, "A running at a camel is stopped against its side (%.2f m from its middle line)" % side_off)
	# Its guards keep their posts beside their camels as it walks.
	await _seconds(4.0)
	var worst := 0.0
	for g: int in _server._caravan_guards:
		if _server.players[g].alive:
			worst = maxf(worst, _server.players[g].global_position.distance_to(_server._guard_post(g)))
	check(worst < 6.0, "its guards keep their posts beside the camels (the furthest %.1f m off)" % worst)
	# A walks with it to its end; B stays far off.
	var cid: int = _server.caravan.id
	_server.caravan.distance = _server.caravan.length() - 0.5
	var end: Vector3 = _server.caravan.point_at(_server.caravan.length())
	sa.global_position = end + Vector3(0, 0.5, 6.0)
	# (On the ground there: at his old height he was under the range's rise and fell for ever.)
	sb.global_position = Vector3(-60, _server._ground_y(-60, -60) + 0.3, -60)
	var arrived := await _wait_until(func() -> bool: return not paid_a.is_empty(), 3.0)
	check(arrived and paid_a[0] == ["escort", CaravanSim.ESCORT_XP] and paid_b.is_empty(), "arrived: A who walked with it is paid (%s), B far off not" % [paid_a])
	_server._caravan_pay(_id(_a), "escort", CaravanSim.ESCORT_XP)
	await _seconds(0.5)
	check(paid_a.size() == 1 and _server.caravan_paid.has(CaravanSim.txn(cid, _id(_a), "escort")), "paid once (its transaction id)")
	_server._end_caravan()
	var gone := await _wait_until(func() -> bool: return _a.caravan == null and _b.caravan == null and _server.players.size() == before, 3.0)
	check(gone, "taken off the road, its guards with it")
	# The next one: B downs its guards and reaches its lead camel.
	_server.start_caravan([Vector3(-50, 0, -12), Vector3(50, 0, -12)])
	await _wait_until(func() -> bool: return _a.caravan != null, 3.0)
	for g: int in _server._caravan_guards:
		_server._damage(_id(_b), sb, _server.players[g], 999.0, false)
	await _seconds(0.3)
	var downed: bool = _server._caravan_guards.all(func(g: int) -> bool: return not _server.players[g].alive and _server.players[g].respawn_left == INF)
	check(downed and _server._caravan_hostile.has(_id(_b)), "B downs its guards (they stay down) and is its enemy")
	sa.global_position = Vector3(60, _server._ground_y(60, 60) + 0.3, 60)
	var lead_cam: Array = _server.caravan.camel(0)
	sb.global_position = (lead_cam[0] as Vector3) + Basis(Vector3.UP, float(lead_cam[1])) * Vector3(1.6, 0.5, -1.0)
	var raided := await _wait_until(func() -> bool: return not paid_b.is_empty(), 3.0)
	check(raided and paid_b[0] == ["raid", CaravanSim.RAID_XP] and _server.caravan.state == CaravanSim.State.RAIDED, "at its lead camel, its guards down: it is B's (%s)" % [paid_b])
	var marked := await _wait_until(func() -> bool: return _a.hunted_marks.has(_id(_b)), 3.0)
	check(marked and (_a.hunted_marks[_id(_b)][0] as Vector3).distance_to(sb.global_position) < 2.0, "and A's map has him, hunted")
	_server._end_caravan()
	_server.hunted.clear()
	await _seconds(0.5)


## The haboob (HaboobSim, docs/IDEAS.md 2): none in a test world by itself; one started on the
## server reaches both clients, which place it as the server does; caught in it, a client's air is
## dust (fog 15 m) and its sounds muffled; one coming shows its front, not yet the dust; and when it
## is over, it is gone everywhere and the air as it was.
func _haboob_checks() -> void:
	check(_server.haboob == null and _server._haboob_due < 0, "HABOOB: none comes in a test world by itself")
	var fog0: float = _a._env.fog_density
	var sa: Node3D = _server.players[_id(_a)]
	# Started long enough ago that its front has crossed the whole range.
	var h0 := HaboobSim.across(Vector2.ZERO, _server.MAP_HALF, Vector2(1, 0))
	_server.start_haboob(Vector2(1, 0), h0.span / HaboobSim.SPEED + 5.0)
	var got := await _wait_until(func() -> bool: return _a.haboob != null and _b.haboob != null, 3.0)
	check(got, "a haboob started on the server reaches both clients")
	if not got:
		return
	await _seconds(0.5)
	var ds: float = _server.haboob.density_at(sa.global_position, _server.haboob.t)
	var dc: float = _a.haboob.density_at(_a.local_player.global_position, _a.haboob.t)
	print("  haboob: dust at A %.2f on the server, %.2f on A's client; A's fog %.4f -> %.4f" % [ds, dc, fog0, _a._env.fog_density])
	check(ds > 0.59 and dc > 0.59 and absf(ds - dc) < 0.05, "A is in the thick of it on the server and on his client, the same gust")
	check(absf(_a.haboob.t - _server.haboob.t) < 0.5, "A's client times it as the server (%.2f s apart)" % absf(_a.haboob.t - _server.haboob.t))
	check(_a._env.fog_density > 0.11, "A's air is dust: 15-35 m of sight as the gusts go (fog %.3f)" % _a._env.fog_density)
	var low := AudioServer.get_bus_effect(AudioServer.get_bus_index(AudioSetup.SFX), AudioSetup.SFX_DUST) as AudioEffectLowPassFilter
	check(low.cutoff_hz < 3000.0, "the world's sounds muffled (%.0f Hz)" % low.cutoff_hz)
	# One just coming: 30 s from the range's edge. The front shows, the air not yet dust.
	_server.start_haboob(Vector2(1, 0), HaboobSim.WARN - 30.0)
	await _seconds(0.5)
	var view: Node = _a.get_children().filter(func(n: Node) -> bool: return n is HaboobView)[0]
	check(view.here == 0.0 and view.get("_wall").visible and _a._env.fog_density < 0.1, "one coming: its front in view, the air still clear (fog %.3f)" % _a._env.fog_density)
	# Over: gone on the clients, the air as it was.
	_server.haboob.t = _server.haboob.duration()
	var over := await _wait_until(func() -> bool: return _a.haboob == null and _b.haboob == null, 3.0)
	await _seconds(0.3)
	check(over and absf(_a._env.fog_density - fog0) < 0.0001 and low.cutoff_hz > 19000.0, "over: gone on both clients, the air and the sounds as they were")


## A hard landing hurts (BalanceConfig.fall_damage, the Unreal rules' numbers): A dropped from 10 m
## on the server lands at about 14 m/s and loses (v - 8) x 12 health, past any armour; a drop of 2 m
## costs nothing; A's own client sees its health go down.
func _fall_checks() -> void:
	# (Untyped: NetPlayer named here would compile before the autoloads. 100: its MAX_HP.)
	var cfg := BalanceConfig.new()
	var full := 100.0
	var sa: Node3D = _server.players[_id(_a)]
	sa.hp = full
	sa.armor = 100.0
	var ground: Vector3 = sa.global_position
	sa.global_position = ground + Vector3(0, 2.0, 0)
	sa.velocity = Vector3.ZERO
	await _wait_until(func() -> bool: return sa.grounded and sa.global_position.y < ground.y + 0.3, 3.0)
	await _seconds(0.2)
	check(sa.hp == full, "a 2 m drop costs nothing (%.0f)" % sa.hp)
	var hits := [0.0]
	sa.last_landing = 0.0
	sa.global_position = ground + Vector3(0, 10.0, 0)
	sa.velocity = Vector3.ZERO
	sa.grounded = false
	await _wait_until(func() -> bool: return sa.grounded and sa.global_position.y < ground.y + 0.3, 4.0)
	await _seconds(0.1)
	# (Its landing's speed as kept: landed_at lasts one step, and a frame can pass over it.)
	hits[0] = sa.last_landing
	var want: float = (float(hits[0]) - cfg.fall_safe_speed) * cfg.fall_damage_per_mps
	print("  a 10 m drop landed at %.1f m/s: %.1f health lost (want %.1f)" % [hits[0], full - sa.hp, want])
	check(hits[0] > 12.0 and absf((full - sa.hp) - want) < 0.5 and sa.armor == 100.0, "a 10 m drop hurts by the landing's speed, past the vest (%.0f left, vest %.0f)" % [sa.hp, sa.armor])
	var seen := await _wait_until(func() -> bool: return absf(float(_a.local_player.hp) - sa.hp) < 0.5, 2.0)
	check(seen, "A sees its own health go down")
	# Past 10 m/s the leg breaks (Wow::Wounds::Fall): a limp, slower, until a kit mends it.
	check(sa.leg_wound and sa.limping(), "landing at 14 m/s breaks the leg")
	var leg_seen := await _wait_until(func() -> bool: return bool(_a.local_player.leg_wound), 2.0)
	check(leg_seen, "A knows its leg is hurt (the note on its screen)")
	sa.leg_wound = false
	sa.hp = full
	sa.armor = 0.0


## A weapon whose bullet flies (the DMR): fired by the server along a clear 60 m lane at B standing
## still, slowed to 100 m/s for the check (0.6 s of flight, 1.8 m of drop): the hit comes after the
## flight, not at once; aimed at the chest it falls short; aimed above by the drop it hits.
func _bullet_checks() -> void:
	var sa: Node3D = _server.players[_id(_a)]
	var sb: Node3D = _server.players[_id(_b)]
	var ground := func(x: float, z: float) -> Vector3: return Vector3(x, RangeMap.height_at(x, z) + 0.05, z)
	var lane := INF
	for x in [-50.0, -60.0, -40.0, -70.0, -30.0, -80.0, 10.0, 30.0]:
		var from: Vector3 = ground.call(x, 45.0) + Vector3(0, 1.62, 0)
		var to: Vector3 = ground.call(x, -15.0) + Vector3(0, 1.0, 0)
		var dir := (to - from).normalized()
		# (Clear low down too, where the slow bullet falls: the technicals are parked somewhere else
		# every match, and once one stood in the lane under the line of sight; the tracer came down
		# on its roof 35 m out, not on the ground.)
		var low_from: Vector3 = ground.call(x, 45.0) + Vector3(0, 0.5, 0)
		var low_to: Vector3 = ground.call(x, -15.0) + Vector3(0, 0.5, 0)
		if _server._world_ray(from, dir, from.distance_to(to))["dist"] >= from.distance_to(to) - 0.1 \
				and _server._world_ray(from + Vector3(0, 3, 0), dir, from.distance_to(to))["dist"] >= from.distance_to(to) - 0.1 \
				and _server._world_ray(low_from, (low_to - low_from).normalized(), low_from.distance_to(low_to))["dist"] >= low_from.distance_to(low_to) - 0.1:
			lane = x
			break
	check(lane != INF, "a clear 60 m lane on the range (x %.0f)" % lane)
	if lane == INF:
		return
	var held: Variant = sa.weapon
	var kept: WeaponData = held.data
	var slow: WeaponData = (_server.weapon_datas.filter(func(d: WeaponData) -> bool: return d.id == "dmr")[0] as WeaponData).duplicate()
	slow.bullet_speed = 100.0
	held.data = slow
	_move_b = Vector2.ZERO
	# (B may still be down from the combat checks before: back up first, or it reads 0 and is hit
	# only after its respawn, seconds late; seen in 2 runs of 6.)
	await _wait_until(func() -> bool: return sb.alive, 8.0)
	sa.global_position = ground.call(lane, 45.0)
	sb.global_position = ground.call(lane, -15.0)
	# (Put down, not dropped: just respawned, B could still be falling, and kept that speed down
	# its landing here killed it, since falls hurt; the shot then found no one, 2 runs of 3.)
	sa.velocity = Vector3.ZERO
	sb.velocity = Vector3.ZERO
	sb.hp = sb.MAX_HP
	await _seconds(0.5)
	var eye: Vector3 = sa.eye_position()
	var chest := sb.global_position + Vector3(0, 1.05, 0)
	var to := chest - eye
	var straight := Vector2(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
	# Aimed at the chest: nothing at once; nothing when it gets there either (it falls short).
	var hp0: float = sb.hp
	_server._server_shot(sa, straight, float(_server._tick))
	await physics_frame
	check(is_equal_approx(sb.hp, hp0), "the shot does nothing at once: it is still flying")
	await _seconds(1.0)
	check(is_equal_approx(sb.hp, hp0), "aimed at the chest 60 m off, it falls short (1.8 m of drop): B still %.0f" % sb.hp)
	# Its tracer's path (bullet_path, the same fall) comes down on the ground short of B.
	var path: Dictionary = _server.bullet_path(eye, Hitscan.direction(straight.x, straight.y), slow)
	var landed: Vector3 = path["end"]
	var short := Vector2(landed.x - eye.x, landed.z - eye.z).length()
	check(short < Vector2(to.x, to.z).length() - 3.0 and absf(landed.y - RangeMap.height_at(landed.x, landed.z)) < 0.5,
		"its tracer comes down on the ground %.1f m out, short of B (%.1f m)" % [short, Vector2(to.x, to.z).length()])
	# Aimed above by the drop (flight 0.6 s, drop g t^2 / 2): it hits, about 0.6 s later.
	var flight: float = to.length() / slow.bullet_speed
	var lifted := Vector2(straight.x, straight.y + atan(0.5 * 9.8 * flight * flight / Vector2(to.x, to.z).length()))
	var fired_at := Time.get_ticks_msec()
	_server._server_shot(sa, lifted, float(_server._tick))
	var hit := await _wait_until(func() -> bool: return sb.hp < hp0, 2.0)
	var took := (Time.get_ticks_msec() - fired_at) / 1000.0
	check(hit and took > flight * 0.7, "aimed above by the drop it hits B, %.2f s after the shot (flight %.2f s)" % [took, flight])
	held.data = kept
	sb.hp = sb.MAX_HP


func _combat_checks() -> void:
	_a.hit_confirmed.connect(func(head: bool, killed: bool) -> void: _hits_a.append([head, killed]))
	var sa: Node3D = _server.players[_id(_a)]
	var sb: Node3D = _server.players[_id(_b)]

	# 1. Practice target: four aimed body shots knock it down; the server confirms each hit.
	_aim_a = func() -> Vector3: return _server.TARGETS[0] + Vector3(0, 0.9, 0)
	_ads_a = true
	await _seconds(0.5)
	for i in 4:
		await _tap()
	await _seconds(0.3)
	check(_hits_a.size() == 4, "4 shots at the target, 4 confirmed hits (%d)" % _hits_a.size())
	check(not _hits_a.is_empty() and _hits_a[-1][1], "the fourth hit knocks the target down")
	check(not _server._targets[0][2], "server has the target down")
	check(not _a._targets[0][2], "client A sees the target down")
	var target_shots: int = 30 - sa.weapon.ammo
	check(target_shots == 4, "server counted 4 rounds fired (%d)" % target_shots)

	# 2. Lag compensation: B strafes at run speed while A shoots where A *sees* B (100 ms in
	# the past). Without rewinding, B's body would already be out of the line of fire.
	_hits_a.clear()
	var view_b: Node3D = _a.players[_id(_b)]
	# (At the chest: 0.8 m over the feet is the legs since leg hits do less, Hitscan.LEGS_TOP_STAND.)
	_aim_a = func() -> Vector3: return view_b.global_position + Vector3(0, 1.05, 0)
	_move_b = Vector2(1, 0)
	await _seconds(0.6)
	var max_lag := 0.0
	var off_line := 0.0
	for i in 3:
		max_lag = maxf(max_lag, (view_b.global_position - sb.global_position).length())
		# (And across A's line of fire: along it, a shot hits wherever on its way B is.)
		var line: Vector3 = (view_b.global_position - sa.global_position) * Vector3(1, 0, 1)
		off_line = maxf(off_line, absf(((sb.global_position - view_b.global_position) * Vector3(1, 0, 1)).cross(line.normalized()).y))
		await _tap()
		await _seconds(0.25)
		_move_b = -_move_b
		await _seconds(0.2)
	_move_b = Vector2.ZERO
	await _seconds(0.3)
	print("  moving target: A saw B up to %.2f m behind the server; %d of 3 shots hit" % [max_lag, _hits_a.size()])
	check(max_lag > Hitscan.BODY_RADIUS, "B moved further than its body width within the view delay (%.2f m)" % max_lag)
	print("  ... of it %.2f m across A's line of fire (a body's radius: %.2f m)" % [off_line, Hitscan.BODY_RADIUS])
	check(off_line > Hitscan.BODY_RADIUS, "B was off A's line of fire by more than its body's radius: only the rewinding hits (%.2f m)" % off_line)
	check(_hits_a.size() == 3, "lag compensation: all 3 shots at the seen position hit (%d)" % _hits_a.size())
	check(is_equal_approx(sb.hp, sb.MAX_HP - 75.0), "B lost 3 x 25 HP on the server (%.0f)" % sb.hp)
	await _seconds(0.2)
	check(is_equal_approx(_b.local_player.hp, sb.hp), "B's own client shows the same health")

	# 3. A headshot finishes B; B respawns with full health and ammo after RESPAWN_TIME.
	_hits_a.clear()
	await _seconds(0.5)
	_aim_a = func() -> Vector3: return view_b.global_position + Vector3(0, Hitscan.HEAD_STAND, 0)
	await _seconds(0.3)
	await _tap()
	await _seconds(0.3)
	check(_hits_a.size() == 1 and _hits_a[0][0] and _hits_a[0][1], "headshot confirmed as a kill")
	check(not sb.alive, "server has B down")
	check(not _b.local_player.alive, "B's client shows B down")
	await _seconds(_server.RESPAWN_TIME + 0.5)
	check(sb.alive and is_equal_approx(sb.hp, sb.MAX_HP), "B respawned with full health")
	check(sb.weapon.ammo == sb.weapon.data.magazine, "B respawned with a full magazine")
	check(_server._targets[0][2], "the practice target stood back up")

	# 3b. A draws the pistol: the server and B see it; it fires once per press for pistol damage.
	_hits_a.clear()
	_pistol_a = true
	await _seconds(0.1)
	check(sa.loadout.slot == 1 and sa.loadout.is_equipping(), "A's switch reaches the server, which starts the draw")
	await _seconds(0.5)
	var remote_a: Node3D = _b.players[_id(_a)]
	check(remote_a.loadout.slot == 1 and not sa.loadout.is_equipping(), "B sees A holding the pistol, drawn")
	var hp_before: float = sb.hp
	# (At the chest, as the lag check above: 0.8 m is the legs.)
	_aim_a = func() -> Vector3: return view_b.global_position + Vector3(0, 1.05, 0)
	await _seconds(0.3)
	_fire_ticks_a = 20
	await _seconds(0.5)
	check(_hits_a.size() == 1 and sa.loadout.weapons[1].ammo == 14, "a held trigger fires the pistol once (%d hits, %d left)" % [_hits_a.size(), sa.loadout.weapons[1].ammo])
	# The pistol's damage at the range it was shot from (21 up close, a little less past its
	# falloff start: with the bodies drifting a little under load it once took 20.6, shown as 79).
	var pistol: WeaponData = sa.loadout.weapons[1].data
	var range_m: float = sa.eye_position().distance_to(sb.global_position + Vector3(0, 1.05, 0))
	var expect: float = pistol.damage_at(range_m, false)
	check(absf((hp_before - sb.hp) - expect) < 0.5 and expect > 18.0, "the pistol hit takes its damage at %.1f m (%.2f; %.2f -> %.2f)" % [range_m, expect, hp_before, sb.hp])
	check(_a.local_player.loadout.weapons[1].ammo == 14 and _a.local_player.loadout.slot == 1, "A's prediction agrees on the pistol's ammo")
	_pistol_a = false
	await _seconds(0.8)
	check(sa.loadout.slot == 0 and sa.weapon.data.id == "rifle", "A puts the rifle back in the hands")

	# 3b'. A reloads with B 7 m away: B hears A's magazine come out and go in, where A stands
	# (Range._remote_reload_sounds, from the reload A's state carries).
	var on_ground := func(x: float, z: float) -> Vector3: return Vector3(x, RangeMap.height_at(x, z) + 0.05, z)
	sa.global_position = on_ground.call(-50.0, 45.0)
	sb.global_position = on_ground.call(-50.0, 38.0)
	await _seconds(0.4)
	await _tap()
	_b.remote_reload_heard.clear()
	_reload_ticks_a = 3
	var a_rl: int = _a.local_player.peer_id
	var heard_in := await _wait_until(func() -> bool:
		return _b.remote_reload_heard.has([a_rl, "mag_in"]), 6.0)
	check(heard_in and _b.remote_reload_heard.has([a_rl, "mag_out"]),
		"B hears A's magazine come out and go in (%s)" % [_b.remote_reload_heard])
	await _wait_until(func() -> bool: return not sa.weapon.is_reloading(), 5.0)
	# 3c. A grenade: A, on open ground, cooks one for 2.7 s and lobs it at B 7 m away. Both
	# clients draw it; it goes off where the server says; B is hurt by the blast. With the shouts
	# recorded (a silent stand-in for each), A shouts it and B hears A shout it, in A's voice.
	var quiet := AudioStreamWAV.new()
	quiet.format = AudioStreamWAV.FORMAT_16_BITS
	quiet.mix_rate = 16000
	var quiet_pcm := PackedByteArray()
	quiet_pcm.resize(16000)
	quiet.data = quiet_pcm
	for sv: Variant in VoiceLines.data()["soldiers"]:
		for key: Variant in VoiceLines.data()["callouts"]:
			VoiceLines.override[VoiceLines.path(String(sv), String(key))] = quiet
	_a.shouts.clear()
	_b.shouts.clear()
	_hits_a.clear()
	_aim_a = Callable()
	var ground := func(x: float, z: float) -> Vector3: return Vector3(x, RangeMap.height_at(x, z) + 0.05, z)
	sa.global_position = ground.call(-50.0, 45.0)
	sb.global_position = ground.call(-50.0, 38.0)
	sa.hp = sa.MAX_HP
	sb.hp = sb.MAX_HP
	_look_a = Vector2(0.0, -0.35)
	await _seconds(0.5)
	var start_grenades: int = sa.loadout.grenades
	_grenade_ticks_a = int(2.7 * Engine.physics_ticks_per_second)
	# A's own throw flies at once on A (predicted), then becomes the server's grenade.
	await _wait_until(func() -> bool: return not _a._grenades.is_empty(), 4.0)
	var predicted_first: bool = not _a._grenades.is_empty() and (_a._grenades.keys()[0] as int) < 0
	var adopted := await _wait_until(func() -> bool: return _a._grenades.size() == 1 and (_a._grenades.keys()[0] as int) >= 0, 2.0)
	check(predicted_first and adopted, "A sees the own throw at once; the server's grenade takes its place (one grenade, %.3f m apart)" % _a.predicted_gap)
	check(_a.predicted_gap < 0.15, "the predicted throw matches the server's (%.3f m)" % _a.predicted_gap)
	var flying := await _wait_until(func() -> bool: return not _b._grenades.is_empty() and not _a._grenades.is_empty(), 4.0)
	check(flying and sa.loadout.grenades == start_grenades - 1, "the thrown grenade reaches both clients (%d left)" % sa.loadout.grenades)
	var a_id: int = _a.local_player.peer_id
	var thrown := [a_id, VoiceLines.GRENADE]
	check(_a.shouts.count(thrown) == 1 and _b.shouts.count(thrown) == 1,
		"A shouts it once (the predicted throw and the server's, %s), B hears A shout it (%s)" % [_a.shouts, _b.shouts])
	VoiceLines.override.clear()
	var gone := await _wait_until(func() -> bool: return _b._grenades.is_empty() and _server._grenades.is_empty(), 3.0)
	await _seconds(0.3)
	check(gone, "it goes off within its remaining fuse, on the server and on B")
	print("  grenade: B hp %.0f, A hp %.0f, hits confirmed to A %d" % [sb.hp, sa.hp, _hits_a.size()])
	check(sb.hp < sb.MAX_HP and not _hits_a.is_empty(), "the blast hurts B and A gets the hit marker (B hp %.0f)" % sb.hp)
	check(is_equal_approx(_b.local_player.hp, sb.hp), "B's client shows the same health after the blast")
	# 3c'. A smoke grenade: thrown from A's own count, it goes off as a cloud on the server and both
	# clients, hurts nobody, and stands between two points either side of it (a bot cannot see
	# through), not between two points clear of it.
	sb.hp = sb.MAX_HP
	var smokes_before: int = sa.loadout.smokes
	var frags_before: int = sa.loadout.grenades
	_smoke_a = true
	_grenade_ticks_a = int(0.3 * Engine.physics_ticks_per_second)
	var clouded := await _wait_until(func() -> bool: return not _server.smokes.is_empty() and not _a.smokes.is_empty() and not _b.smokes.is_empty(), GrenadeSim.FUSE + 3.0)
	_smoke_a = false
	check(clouded and sa.loadout.smokes == smokes_before - 1 and sa.loadout.grenades == frags_before, "a smoke thrown from A's own count (%d left, %d frags) clouds on the server and both clients" % [sa.loadout.smokes, sa.loadout.grenades])
	check(is_equal_approx(sb.hp, sb.MAX_HP), "the smoke hurts nobody (B %.0f)" % sb.hp)
	if clouded:
		await _seconds(_server.SMOKE_SPREAD + 0.2)
		var c: Vector3 = _server.smokes[0][0]
		var across: bool = _server.smoke_between(c + Vector3(-8, 1.2, 0), c + Vector3(8, 1.2, 0))
		var beside: bool = _server.smoke_between(c + Vector3(-8, 1.2, 9), c + Vector3(8, 1.2, 9))
		check(across and not beside, "it stands between two points either side of it, not between two clear of it")
		_server.smokes[0][1] = Time.get_ticks_msec() - 1
		check(not _server.smoke_between(c + Vector3(-8, 1.2, 0), c + Vector3(8, 1.2, 0)) and _server.smokes.is_empty(), "once it clears it stands nowhere")
	# 3c''. A stun grenade, thrown the same way from A's own count: it hurts nobody, and B (in
	# sight of it) is blinded on B's own client.
	var flashes_before: int = sa.loadout.flashes
	_b.flash_strength = 0.0
	_flash_a = true
	_grenade_ticks_a = int(0.3 * Engine.physics_ticks_per_second)
	var blinded := await _wait_until(func() -> bool: return _b.flash_strength > 0.0, GrenadeSim.FUSE + 3.0)
	_flash_a = false
	check(blinded and sa.loadout.flashes == flashes_before - 1 and _b.flash_for > 0.4, "a stun grenade from A's own count blinds B on B's client (strength %.2f, %.1f s)" % [_b.flash_strength, _b.flash_for])
	check(is_equal_approx(sb.hp, sb.MAX_HP) and _b._fx.played.get("flashbang", 0) > 0, "it hurts nobody, and B saw and heard it go off (B %.0f)" % sb.hp)
	_look_a = Vector2.INF

	# 3c''. A car (PUBG's vehicles): A walks up to it and gets in with USE; held forward it drives
	# off on the server and B sees it there; USE gets A out beside it; left, it rolls to a stop.
	var car_ok := await _wait_until(func() -> bool: return not _server.vehicles.is_empty() and not _b.vehicles.is_empty(), 3.0)
	check(car_ok, "a car is placed on the range, and B has it too")
	var a_before_car: Vector3 = sa.global_position
	if car_ok:
		var car: Node3D = _server.vehicles.values()[0]
		var car_b: Node3D = _b.vehicles[car.id]
		# (The technicals are parked somewhere else every match: one parked ahead of the car would
		# stop it, and this checks the car, not them. Moved well off; the passenger's drive moved
		# 0.1-0.2 m twice in a day, the car otherwise free.)
		for other: Node3D in _server.vehicles.values():
			if other != car and other.global_position.distance_to(car.global_position) < 60.0:
				other.global_position += (other.global_position - car.global_position).normalized() * 150.0 + Vector3(0, 0.5, 0)
		_look_a = Vector2(car.yaw, 0.0)
		sa.global_position = car.global_transform * Vector3(-2.0, 0.1, 0.0)
		sa.velocity = Vector3.ZERO
		await _seconds(0.3)
		_use_ticks_a = 2
		var in_car := await _wait_until(func() -> bool: return sa.in_vehicle == car.id and _a.local_player.in_vehicle == car.id, 2.0)
		check(in_car and car.driver == _id(_a), "USE by the car: A drives it, on the server and on A")
		var start: Vector3 = car.global_position
		await _seconds(0.3)
		_move_a = Vector2(0, -1)
		await _seconds(2.0)
		_move_a = Vector2.ZERO
		var went: float = car.global_position.distance_to(start)
		var seat_gap: float = sa.global_position.distance_to(car.seat_position())
		check(went > 6.0 and car.speed > 3.0 and seat_gap < 0.3, "held forward, the car drives off (%.1f m in 2 s, %.1f m/s), A in its seat" % [went, car.speed])
		# B stands in its way: A, still driving, runs B over (hurt by the speed, thrown aside).
		var sb_hp: float = sb.hp
		sb.global_position = car.global_transform * Vector3(0.0, 0.1, -9.0)
		sb.velocity = Vector3.ZERO
		_move_a = Vector2(0, -1)
		var hit_b := await _wait_until(func() -> bool: return sb.hp < sb_hp or not sb.alive, 2.0)
		_move_a = Vector2.ZERO
		check(hit_b and not car.in_way(sb.global_position), "driving into B runs B over (%.0f -> %.0f, thrown clear)" % [sb_hp, sb.hp])
		# (Killed by it: the game brings B back by itself after its respawn time; a respawn by hand
		# here was undone by that one later, which moved B 30 m off.)
		await _wait_until(func() -> bool: return sb.alive, 8.0)
		sb.hp = sb.MAX_HP
		var b_sees := await _wait_until(func() -> bool: return car_b.global_position.distance_to(car.global_position) < 2.0, 1.0)
		check(b_sees, "B sees the car where the server has it (%.1f m off)" % car_b.global_position.distance_to(car.global_position))
		# B rides along: USE by the car, with A at the wheel, takes the seat beside A; it goes where
		# the car goes; B's USE gets B out on the right.
		sb.global_position = car.global_transform * Vector3(2.2, 0.1, 0.0)
		sb.velocity = Vector3.ZERO
		# (B's own rifle, dropped when the car ran B over, may lie here: USE takes a weapon in reach
		# before a seat, as a player picking it up would. Cleared: this is about the seat.)
		for pid in _server._pickups.keys():
			_server._remove_pickup(pid)
			_server._rpc_pickup_remove.rpc(pid)
		await _seconds(0.3)
		_use_ticks_b = 2
		var riding := await _wait_until(func() -> bool: return sb.in_vehicle == car.id and car.seats[1] == _id(_b) and _b.local_player.in_vehicle == car.id and _b.local_player.seat == 1, 2.0)
		check(riding and car.driver == _id(_a), "USE by the car with A driving: B takes the passenger's seat (seats %s)" % str(car.seats))
		var b_from: Vector3 = sb.global_position
		_move_a = Vector2(0, -1)
		await _seconds(1.0)
		_move_a = Vector2.ZERO
		var fwd: Vector3 = -car.global_transform.basis.z
		var ahead := car.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(car.global_position + Vector3(0, 0.8, 0), car.global_position + Vector3(0, 0.8, 0) + fwd * 5.0, 0xFFFFFFFF, [car.get_rid()] if car is CollisionObject3D else []))
		check(sb.global_position.distance_to(car.seat_position(1)) < 0.3 and sb.global_position.distance_to(b_from) > 2.0, "the passenger goes where the car goes (%.1f m; car at %s, %.1f m/s, ahead: %s)" % [sb.global_position.distance_to(b_from), car.global_position.snapped(Vector3.ONE * 0.1), car.speed, (str(ahead["collider"].name) + " at " + str(snappedf((ahead["position"] as Vector3).distance_to(car.global_position), 0.1)) + " m") if not ahead.is_empty() else "clear"])
		await _wait_until(func() -> bool: return absf(car.speed) < 0.5, 6.0)
		_use_ticks_b = 2
		var b_out := await _wait_until(func() -> bool: return sb.in_vehicle == 0 and car.seats[1] == 0, 2.0)
		var b_local: Vector3 = car.global_transform.affine_inverse() * sb.global_position
		check(b_out and b_local.x > 1.0 and car.driver == _id(_a), "B's USE gets B out on the right, A still driving (%.1f m to the side)" % b_local.x)
		await _seconds(0.3)
		_use_ticks_a = 2
		var out := await _wait_until(func() -> bool: return sa.in_vehicle == 0 and _a.local_player.in_vehicle == 0, 2.0)
		var beside: float = Vector2(sa.global_position.x - car.global_position.x, sa.global_position.z - car.global_position.z).length()
		check(out and car.driver == 0 and beside > 1.2 and beside < 4.0, "USE again: A gets out beside it (%.1f m from its middle)" % beside)
		var stopped := await _wait_until(func() -> bool: return absf(car.speed) < 0.01, 8.0)
		check(stopped, "left alone, the car rolls to a stop")
		_look_a = Vector2.INF
		# A back where A stood before (the car, solid, would stand between A and B in the checks
		# after: it stopped a shotgun's pellets once).
		sa.global_position = a_before_car
		sa.velocity = Vector3.ZERO

	# 3d. A chooses the marksman rifle: the server keeps it for A's next life; after a respawn A
	# holds it, A's client predicts with it, and B sees it.
	_a.choose_primary(2)
	await _seconds(0.3)
	check(sa.loadout.next_primary == 2 or sa.loadout.primary == 2, "A's choice reaches the server")
	sa.respawn(sa.global_position)
	await _seconds(0.4)
	var remote_a2: Node3D = _b.players[_id(_a)]
	check(sa.weapon.data.id == "dmr" and _a.local_player.loadout.held_index() == 2 and remote_a2.loadout.held_index() == 2, "after a respawn A holds the marksman rifle on the server, A and B")
	_a.choose_primary(0)
	await _seconds(0.3)
	check(sa.weapon.data.id == "rifle", "chosen again just after the respawn, it changes at once")

	# 3e. A shotgun blast at B from 5 m: eight pellets, one hit marker, most of B's health.
	_a.choose_primary(3)
	await _seconds(0.3)
	sb.hp = sb.MAX_HP
	sb.global_position = sa.global_position + Vector3(0, 0, -5)
	await _seconds(0.5)
	_hits_a.clear()
	_aim_a = func() -> Vector3: return view_b.global_position + Vector3(0, 1.0, 0)
	await _seconds(0.3)
	await _tap()
	await _seconds(0.3)
	print("  shotgun at 5 m: B hp %.0f, hit markers %d" % [sb.hp, _hits_a.size()])
	check(sa.weapon.data.id == "shotgun" and _hits_a.size() == 1 and sb.hp <= sb.MAX_HP - 60.0, "a shotgun blast at 5 m: one hit marker, B down to %.0f" % sb.hp)
	_aim_a = Callable()
	_a.choose_primary(0)
	await _seconds(0.3)
	# (B's own rifle, dropped when the car ran B over, was cleared by the car's seat: one put down
	# here, 12 m from both, as it would lie, so the clients' list of the ground can be checked.)
	if _server._pickups.is_empty():
		_server._drop_pickup(0, 30, 60, sa.global_position + Vector3(12, 0, 0))
	await _seconds(0.3)
	check(not _server._pickups.is_empty() and not _a._pickups.is_empty(), "B's weapon lies on the ground for everyone (%d on the server)" % _server._pickups.size())

	# 3f. A marksman rifle with 7 rounds lies at A's feet: A presses F and takes it as a second long
	# gun (PUBG's two primaries), keeping the rifle; then a shotgun: both full, it takes the place of
	# the marksman rifle in the hands, which is left on the ground; B sees the swap.
	for pid in _server._pickups.keys():
		_server._remove_pickup(pid)
		_server._rpc_pickup_remove.rpc(pid)
	# (Past the walk-over reach, so it is still there when the clients are asked; then A walks onto it.)
	_server._drop_pickup(2, 7, 20, sa.global_position + Vector3(1.8, 0, 0))
	# Wait for this weapon itself (an old one still listed would also make a count of one).
	var only_kind := func(side: Node, kind: int) -> bool:
		return side._pickups.size() == 1 and side._pickups.values()[0]["kind"] == kind
	var seen := await _wait_until(func() -> bool: return only_kind.call(_a, 2) and only_kind.call(_b, 2), 3.0)
	check(seen, "A's client shows the weapon on the ground")
	# Walking over it with a free slot takes it (PUBG's auto pick-up), no key.
	var taken := await _wait_until(func() -> bool:
		sa.global_position = _server._pickups.values()[0]["pos"] if not _server._pickups.is_empty() else sa.global_position
		# (Held there each step: its speed down would otherwise grow to a lethal landing.)
		sa.velocity = Vector3.ZERO
		return sa.loadout.primary2 == 2, 3.0)
	await _seconds(0.4)
	check(taken and sa.loadout.primary == 0 and sa.weapon.data.id == "dmr" and sa.weapon.ammo == 7 and sa.weapon.reserve == 20,
		"walked over, it is taken by itself as the second long gun, in the hands, with its 7 + 20 rounds; the rifle kept")
	check(_a.local_player.loadout.primary2 == 2 and _a.local_player.loadout.held_index() == 2 and _server._pickups.is_empty(), "A's own client holds it too; nothing was dropped")
	_server._drop_pickup(3, 2, 10, sa.global_position + Vector3(0.5, 0, 0))
	seen = await _wait_until(func() -> bool: return only_kind.call(_a, 3) and only_kind.call(_b, 3), 3.0)
	await _seconds(0.6)
	check(sa.loadout.primary2 == 2 and _server._pickups.size() == 1, "both slots full: walking by does not take it")
	check(not _a.pickup_in_reach().is_empty(), "it is in reach for F")
	_use_ticks_a = 2
	taken = await _wait_until(func() -> bool: return sa.loadout.primary2 == 3, 3.0)
	await _seconds(0.4)
	var left: Array = _server._pickups.values()
	check(taken and left.size() == 1 and left[0]["kind"] == 2 and _b._pickups.size() == 1, "both full: the shotgun takes the marksman rifle's place, which is left on the ground, and B sees the swap")
	# (The ground cleared first: the marksman rifle at A's feet would be walked over into the free
	# slot at once.)
	for pid in _server._pickups.keys():
		_server._remove_pickup(pid)
		_server._rpc_pickup_remove.rpc(pid)
	sa.respawn(sa.global_position)
	await _seconds(0.3)
	check(sa.loadout.primary == 0 and sa.loadout.primary2 == -1, "a respawn hands back the chosen kit")
	_ads_a = false
	_aim_a = Callable()

	# 4. A flood of fire frames cannot raise the rate of fire.
	var before: int = sa.weapon.ammo + sa.weapon.reserve
	var base_seq: int = _a._next_seq + 10
	for burst in 20:
		var frames := []
		for i in 8:
			frames.append([base_seq + burst * 8 + i, 0.0, 0.0, 0.0, 0.0, NetInput.FIRE, 0.0])
		_a._rpc_input.rpc_id(1, frames)
	await _seconds(1.0)
	var fired: int = before - (sa.weapon.ammo + sa.weapon.reserve)
	print("  flood of 160 fire frames: %d rounds fired in 1 s" % fired)
	check(fired <= 16, "rate of fire stays at 750 rpm plus the stall allowance (%d rounds)" % fired)
	# A's later normal inputs carry older sequence numbers now; resync the bot.
	_a._next_seq = base_seq + 200


## Voice chat over the sockets: the server passes A's voice to B "to everyone", nobody "to the
## team" with no teams here, not to one who muted A, and keeps a flood to VOICE_PER_SECOND.
func _voice_checks() -> void:
	var codec: GDScript = load("res://core/net/voice_codec.gd")
	var tone := PackedFloat32Array()
	for i in codec.FRAME:
		tone.append(0.5 * sin(TAU * 300.0 * i / codec.RATE))
	var pkt: PackedByteArray = codec.encode(tone)
	var heard: Array = []
	_b.voice_received.connect(func(sender: int, channel: int, bytes: PackedByteArray) -> void: heard.append([sender, channel, bytes.size()]))
	# (As a voice comes, packet after packet. One packet alone, unreliable, may be lost: this check
	# failed about one run in twenty with the machine loaded, "B hears A ... ([])". Taken to be
	# ENet dropping an unreliable packet when the line's timing wavers; not proven.)
	var got := false
	for k in 8:
		_a.send_voice(codec.ALL, pkt)
		got = await _wait_until(func() -> bool: return not heard.is_empty(), 0.25)
		if got:
			break
	check(got and heard[0][0] == _id(_a) and heard[0][1] == codec.ALL and heard[0][2] == codec.FRAME,
		"voice to everyone: B hears A, the sender stamped by the server (%s)" % [heard])
	check(_b.voice != null and _b.voice.speakers() == 1, "B plays A's voice on a stream of its own")
	heard.clear()
	_a.send_voice(codec.TEAM, pkt)
	await _seconds(0.5)
	check(heard.is_empty(), "voice to the team: nobody hears it where there are no teams")
	_b.set_voice_muted(_id(_a), true)
	await _seconds(0.3)
	_a.send_voice(codec.ALL, pkt)
	await _seconds(0.5)
	check(heard.is_empty(), "B muted A: A's voice no longer comes to B")
	_b.set_voice_muted(_id(_a), false)
	await _seconds(1.1)
	for k in 100:
		_a.send_voice(codec.ALL, pkt)
	await _seconds(0.8)
	check(heard.size() > 0 and heard.size() <= _server.VOICE_PER_SECOND, "a flood of 100 packets: at most %d pass in a second (%d did)" % [_server.VOICE_PER_SECOND, heard.size()])
	var bad := PackedByteArray()
	bad.resize(codec.FRAME * 4)
	heard.clear()
	await _seconds(1.1)
	_a.send_voice(codec.ALL, bad)
	await _seconds(0.5)
	check(heard.is_empty(), "an over-long packet is dropped by the server")
	# A report: kept once by the server, and the reported person silenced for who reported them.
	_server.reports.dir = "user://net_test_reports"
	DirAccess.remove_absolute(_server.reports.path())
	_b.report_player(_id(_a), "voice")
	_b.report_player(_id(_a), "cheat")
	_b._rpc_report.rpc_id(1, _id(_a), "voice")
	_b._rpc_report.rpc_id(1, 424242, "voice")
	_b._rpc_report.rpc_id(1, _id(_a), 5)
	await _seconds(0.5)
	var kept := FileAccess.get_file_as_string(_server.reports.path()).strip_edges().split("\n", false)
	check(kept.size() == 1 and kept[0].contains("\"reason\":\"voice\""), "B reports A: the server keeps it once, and nothing made up (%s)" % [kept])
	heard.clear()
	_a.send_voice(codec.ALL, pkt)
	await _seconds(0.5)
	check(heard.is_empty() and _b.is_voice_muted(_id(_a)), "and B no longer hears A")
	_b.set_voice_muted(_id(_a), false)


func _tap() -> void:
	_fire_ticks_a = 1
	await physics_frame
	await physics_frame
	await _seconds(0.15)


func _bot_a() -> NetInput:
	if _log_seqs:
		_seq_log[_a._next_seq] = Engine.get_physics_frames()
	var f := _bot_input(_move_a, false)
	if _ads_a:
		f.buttons |= NetInput.AIM
	if _pistol_a:
		f.buttons |= NetInput.SECONDARY
	if _grenade_ticks_a > 0:
		f.buttons |= NetInput.GRENADE
		_grenade_ticks_a -= 1
	if _smoke_a:
		f.buttons |= NetInput.SMOKE
	if _flash_a:
		f.buttons |= NetInput.FLASH
	if _use_ticks_a > 0:
		f.buttons |= NetInput.USE
		_use_ticks_a -= 1
	if _boost_ticks_a > 0:
		f.buttons |= NetInput.BOOST
		_boost_ticks_a -= 1
	if _falcon_ticks_a > 0:
		f.buttons |= NetInput.FALCON
		_falcon_ticks_a -= 1
	if _fire_ticks_a > 0:
		f.buttons |= NetInput.FIRE
		_fire_ticks_a -= 1
	if _reload_ticks_a > 0:
		f.buttons |= NetInput.RELOAD
		_reload_ticks_a -= 1
	if _aim_a.is_valid() and _a.local_player:
		var d: Vector3 = (_aim_a.call() - _a.local_player.eye_position()).normalized()
		f.yaw = atan2(-d.x, -d.z)
		f.pitch = asin(d.y)
	if _look_a != Vector2.INF:
		f.yaw = _look_a.x
		f.pitch = _look_a.y
	return f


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


## A dedicated server holds its idle frames to its tick rate (Engine.max_fps, never a host's or a
## client's), and that does not slow down when its inputs are taken: A's frames are timed from the
## physics step they were made in to the one the server ran them in, with the engine's own idle sleep
## (no cap) and then with the server's cap. This process runs all three sides, so the cap here is the
## server's alone (a cap is process-wide); the host and client below must leave it alone.
func _frame_cap_checks(port: int) -> void:
	var rng_script: Script = load("res://scenes/range/range.gd")
	var tick := Engine.physics_ticks_per_second
	var cap := int(rng_script.server_frame_cap(tick, _server.cfg.server_frame_cap_ratio, ""))
	check(cap == tick and Engine.max_fps == cap, "the dedicated server held the engine to its %d Hz tick (max_fps %d)" % [tick, Engine.max_fps])
	# A host and a client, each on its own, leave the cap as it finds it (37: not any value the game sets).
	Engine.max_fps = 37
	var host := _make_side("CapHost", "host", port + 1, Callable())
	var lone := _make_side("CapClient", "client", port + 2, Callable())
	await _frames(10)
	check(Engine.max_fps == 37, "a host and a client do not set a frame cap (max_fps %d, was 37)" % Engine.max_fps)
	host.get_parent().queue_free()
	lone.get_parent().queue_free()
	await _frames(3)
	var a_peer = _server._peers[_id(_a)]
	var results := {}
	for label: String in ["uncapped", "capped"]:
		Engine.max_fps = 0 if label == "uncapped" else cap
		await _seconds(0.5)
		_seq_log.clear()
		_log_seqs = true
		var state := {"seen": a_peer.last_done, "delays": []}
		var watch := func() -> void:
			var now := Engine.get_physics_frames()
			var done: int = a_peer.last_done
			while state["seen"] < done:
				state["seen"] += 1
				if _seq_log.has(state["seen"]):
					state["delays"].append(now - 1 - int(_seq_log[state["seen"]]))
		physics_frame.connect(watch)
		var f0 := Engine.get_process_frames()
		var t0 := Time.get_ticks_msec()
		await _seconds(4.0)
		physics_frame.disconnect(watch)
		_log_seqs = false
		var fps := (Engine.get_process_frames() - f0) * 1000.0 / maxf(Time.get_ticks_msec() - t0, 1.0)
		var d: Array = state["delays"]
		var sum := 0
		var worst := 0
		for x: int in d:
			sum += x
			worst = maxi(worst, x)
		results[label] = {"n": d.size(), "mean": float(sum) / maxf(d.size(), 1.0), "max": worst, "fps": fps}
		print("  input to server step, %s: %d frames, mean %.2f ticks, worst %d (%.0f process frames a second)" % [label, d.size(), results[label]["mean"], worst, fps])
	Engine.max_fps = cap
	var u: Dictionary = results["uncapped"]
	var c: Dictionary = results["capped"]
	check(u["n"] > 100 and c["n"] > 100, "enough of A's frames timed (%d and %d)" % [u["n"], c["n"]])
	check(c["max"] <= u["max"] + 1, "the cap adds at most one tick to the worst input delay (%d against %d)" % [c["max"], u["max"]])
	check(c["mean"] <= u["mean"] + 1.0, "the cap adds at most one tick to the mean input delay (%.2f against %.2f)" % [c["mean"], u["mean"]])
