extends SceneTree
## Case Run (the sixth mode) over the network: a server and a client over ENet in one process, on
## the town (or `-- <map>`). Play starts with the case at the landmark, seen by the client; the
## client's player walks over it and carries it; dropped when knocked down, it lies there; carried
## to their own home it scores a point and the runner's score, and goes back to the landmark;
## bots go for it.
##   godot --headless --path . --script res://tests/run_case_tests.gd

const RANGE := "res://scenes/range/range.tscn"

var _failures: PackedStringArray = []
var _checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.get_node("GameState").cli["seed"] = "0"
	var port := 20000 + randi() % 20000
	var args := OS.get_cmdline_user_args()
	var map := args[0] if not args.is_empty() else "town"
	var server := _make_side("Server", "server", port, map)
	await _frames(5)
	var client := _make_side("Client", "client", port, map)
	var m: TdmMatch = server.tdm
	var playing := await _wait_until(func() -> bool:
		return client.local_player != null and m.phase == TdmMatch.Phase.PLAYING and server.case_run != null, 70.0)
	check(playing, "a Case Run match starts with the case out")
	if not playing:
		_finish()
		return
	var cr: CaseRun = server.case_run
	var synced := await _wait_until(func() -> bool: return client.case_run != null and client.case_run.pos.is_equal_approx(cr.pos), 3.0)
	check(synced and client.tdm.limit() == CaseRun.LIMIT, "the client sees the case and the limit (%d)" % client.tdm.limit())
	check(cr.homes[0].distance_to(cr.homes[1]) > 20.0, "the two homes are apart (%.0f m)" % cr.homes[0].distance_to(cr.homes[1]))
	var me: Node = server.players[client.multiplayer.get_unique_id()]
	var team := m.team_of(me.peer_id)
	var keep_away := func(at: Vector3) -> void:
		for id in server.players:
			if id != me.peer_id:
				var o: Node = server.players[id]
				if Vector2(o.global_position.x, o.global_position.z).distance_to(Vector2(at.x, at.z)) < 12.0:
					o.global_position = server._team_spawn(m.team_of(id))
	var spot := cr.pos
	var picked := await _wait_until(func() -> bool:
		keep_away.call(spot)
		me.global_position = spot + Vector3(0, 0.1, 0)
		return cr.holder == me.peer_id, 3.0)
	check(picked, "walking over it picks it up")
	var seen := await _wait_until(func() -> bool: return client.case_run.holder == me.peer_id, 3.0)
	check(seen, "the client sees who carries it")
	# Knocked down halfway: it drops where they are.
	var mid := spot.lerp(Vector3(cr.homes[team].x, spot.y, cr.homes[team].y), 0.4)
	await _wait_until(func() -> bool:
		keep_away.call(mid)
		me.global_position = mid + Vector3(0, 0.1, 0)
		return Vector2(cr.pos.x, cr.pos.z).distance_to(Vector2(mid.x, mid.z)) < 1.5, 2.0)
	me.knocked = true
	var dropped := await _wait_until(func() -> bool: return cr.holder == 0, 2.0)
	check(dropped and Vector2(cr.pos.x, cr.pos.z).distance_to(Vector2(mid.x, mid.z)) < 3.0, "knocked down, the carrier drops it where they are")
	me.knocked = false
	var start: int = m.scores[team]
	var score0: int = m.stats[me.peer_id][2]
	var home := Vector3(cr.homes[team].x, 0.1, cr.homes[team].y)
	var lie := cr.pos
	await _wait_until(func() -> bool:
		keep_away.call(lie)
		me.global_position = lie + Vector3(0, 0.1, 0)
		return cr.holder == me.peer_id, 3.0)
	var scored := await _wait_until(func() -> bool:
		keep_away.call(home)
		me.global_position = home
		return m.scores[team] == start + 1, 3.0)
	check(scored, "carried to their own home it scores a point (%d -> %d)" % [start, m.scores[team]])
	check(m.stats[me.peer_id][2] >= score0 + CaseRun.RUN_POINTS, "and the runner's own score (%d -> %d)" % [score0, m.stats[me.peer_id][2]])
	check(cr.holder == 0 and Vector2(cr.pos.x, cr.pos.z).distance_to(cr.start) < 0.6, "and it goes back to the landmark")
	# Bots go for it.
	me.global_position = server._team_spawn(team)
	server.bots_passive = false
	server.bots_hold_fire = true
	var tick := [0]
	var reached := await _wait_until(func() -> bool:
		tick[0] += 1
		if OS.has_environment("CASE_TRACE") and tick[0] % 300 == 0 and server._bots.has(-2):
			var b: Variant = server._bots[-2]
			var bp: Vector3 = server.players[-2].global_position
			print("TRACE t %d s: bot -2 at (%.1f, %.1f, %.1f) state %d route %d next %s target %s vel %s" % [tick[0] / 60, bp.x, bp.y, bp.z, b.state, b._route.size(), str(b._route[0]) if not b._route.is_empty() else "-", b.target != null, server.players[-2].velocity])
			if tick[0] == 300 and server.map is CityMap:
				var w: Array = (server.map as CityMap).route_open(bp, cr.pos)
				var txt := ""
				for q: Vector3 in w:
					txt += " (%.0f,%.0f)" % [q.x, q.z]
				print("TRACE route to case:" + txt)
		return cr.holder != 0 and cr.holder != me.peer_id, 60.0)
	var why := ""
	for id in server.players:
		if id < 0 and server._bots.has(id):
			var b: Variant = server._bots[id]
			var bp: Vector3 = server.players[id].global_position
			why += "\n      bot %d at (%.0f, %.0f) %.0f m off, goal (%.0f, %.0f), route %d, objective (%.0f, %.0f), state %d, alive %s" % [id, bp.x, bp.z, Vector2(bp.x - cr.pos.x, bp.z - cr.pos.z).length(), b._goal.x, b._goal.z, b._route.size(), b.objective.x, b.objective.z, b.state, server.players[id].alive]
	check(reached, "a bot goes and picks it up" + ("" if reached else why))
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
	r.match_mode = "case"
	r.ui_enabled = false
	# Quiet bots: the checks measure the case, not a firefight.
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
	print("CASE TEST " + ("PASS" if _failures.is_empty() else "FAIL"))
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
