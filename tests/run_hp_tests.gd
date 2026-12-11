extends SceneTree
## Hardpoint (Call of Duty) over the network: a server and a client over ENet in one process, on
## the town (or `-- <map>`). Play starts with a zone, seen by the client with the mode's limit; the
## client's player alone in it earns the team a point a second and its own score; the client sees
## it held; an enemy in it too contests it (nobody earns); when its time is up it moves on; bots
## make their way to it.
##   godot --headless --path . --script res://tests/run_hp_tests.gd

const RANGE := "res://scenes/range/range.tscn"

var _failures: PackedStringArray = []
var _checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# Every drop is laid out afresh by a match seed; 0 keeps the one fixed layout these checks count on.
	root.get_node("GameState").cli["seed"] = "0"
	var port := 20000 + randi() % 20000
	var args := OS.get_cmdline_user_args()
	var map := args[0] if not args.is_empty() else "town"
	var server := _make_side("Server", "server", port, map)
	await _frames(5)
	var client := _make_side("Client", "client", port, map)
	var m: TdmMatch = server.tdm
	var playing := await _wait_until(func() -> bool:
		return client.local_player != null and m.phase == TdmMatch.Phase.PLAYING and server.hardpoint != null, 70.0)
	check(playing, "a Hardpoint match starts with a zone")
	if not playing:
		_finish()
		return
	var synced := await _wait_until(func() -> bool: return client.hardpoint != null and client.hardpoint.position().is_equal_approx(server.hardpoint.position()), 2.0)
	check(synced and client.tdm.limit() == server.HP_LIMIT, "the client has the zone and the mode's limit (%d)" % client.tdm.limit())
	# Keep everyone else out of the zone: the checks measure one player holding it.
	var me: Node = server.players[client.multiplayer.get_unique_id()]
	var team := m.team_of(me.peer_id)
	var zone: Vector2 = server.hardpoint.position()
	var keep_out := func() -> void:
		for id in server.players:
			if id != me.peer_id:
				var o: Node = server.players[id]
				if Vector2(o.global_position.x, o.global_position.z).distance_to(zone) < Hardpoint.RADIUS + 2.0:
					o.global_position = server._team_spawn(m.team_of(id))
	var start: int = m.scores[team]
	var held := await _wait_until(func() -> bool:
		keep_out.call()
		me.global_position = Vector3(zone.x, 0.1, zone.y)
		return m.scores[team] >= start + 4, 7.0)
	check(held, "alone in the zone, the team earns a point a second (%d -> %d)" % [start, m.scores[team]])
	check(m.stats[me.peer_id][2] >= 4 * TdmMatch.HOLD_POINTS, "and the player's own score grows (%d)" % m.stats[me.peer_id][2])
	var seen := await _wait_until(func() -> bool: return client.hardpoint.holder == team, 2.0)
	check(seen, "the client sees the zone held by its team")
	# An enemy steps in: contested, nobody earns.
	var foe_id: int = server.players.keys().filter(func(i: int) -> bool: return m.team_of(i) != team)[0]
	var foe: Node = server.players[foe_id]
	if not foe.alive:
		foe.respawn(server._team_spawn(m.team_of(foe_id)))
	await _wait_until(func() -> bool:
		me.global_position = Vector3(zone.x, 0.1, zone.y)
		foe.global_position = Vector3(zone.x + 1.0, 0.1, zone.y)
		return server.hardpoint.holder == Hardpoint.CONTESTED, 2.0)
	var frozen: int = m.scores[team]
	var their: int = m.scores[1 - team]
	await _wait_until(func() -> bool:
		me.global_position = Vector3(zone.x, 0.1, zone.y)
		foe.global_position = Vector3(zone.x + 1.0, 0.1, zone.y)
		return false, 3.0)
	check(server.hardpoint.holder == Hardpoint.CONTESTED and m.scores[team] == frozen and m.scores[1 - team] == their, "with an enemy in it too it is contested: nobody earns")
	# Its time runs out: it moves to the next place, on both sides.
	var next: Vector2 = server.hardpoint.next_position()
	server.hardpoint.clock = 0.05
	var moved := await _wait_until(func() -> bool: return server.hardpoint.position().is_equal_approx(next) and client.hardpoint.position().is_equal_approx(next), 2.0)
	check(moved, "when its time is up the zone moves on, on the client too")
	# The bots go for it (moving again, but holding their fire: this measures where they go, not
	# who wins the firefight on the way).
	server.bots_passive = false
	server.bots_hold_fire = true
	# (Two held-fire teams that meet fight on and nobody dies: a bot with an objective runs for it
	# under fire, and breaks a close stand-off off after a few seconds, so they still get there.)
	var reached := await _wait_until(func() -> bool:
		for id in server.players:
			var o: Node = server.players[id]
			if id < 0 and o.alive and Vector2(o.global_position.x, o.global_position.z).distance_to(next) < Hardpoint.RADIUS:
				return true
		return false, 60.0)
	var nearest := INF
	for id in server.players:
		if id < 0:
			nearest = minf(nearest, Vector2(server.players[id].global_position.x, server.players[id].global_position.z).distance_to(next))
	check(reached, "bots make their way to the new zone (nearest bot %.0f m)" % nearest)
	_finish()


func _make_side(side_name: String, mode: String, port: int, map: String) -> Node:
	var vp := SubViewport.new()
	vp.name = side_name
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(vp)
	set_multiplayer(SceneMultiplayer.new(), vp.get_path())
	var r: Node = load(RANGE).instantiate()
	r.mode = mode
	r.port = port
	r.map_name = map
	r.match_mode = "hp"
	r.ui_enabled = false
	# Quiet bots: the checks measure the zone, not a firefight.
	r.bots_passive = true
	r.input_source = func() -> NetInput: return NetInput.new()
	vp.add_child(r)
	return r


func check(cond: bool, msg: String) -> void:
	_checks += 1
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond:
		_failures.append(msg)


func _finish() -> void:
	print("")
	print("%d checks, %d failed" % [_checks, _failures.size()])
	print("HP TEST " + ("PASS" if _failures.is_empty() else "FAIL"))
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
