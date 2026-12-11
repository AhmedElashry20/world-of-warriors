extends SceneTree
## Domination (Call of Duty) over the network: a server and a client over ENet in one process, on
## the town (or `-- <map>`). When play starts both have three flags; the client's player alone at a
## flag takes it for its team in CAPTURE_TIME (seen on both sides); held flags earn the team points;
## kills do not; the enemy bots take a flag on their own.
##   godot --headless --path . --script res://tests/run_dom_tests.gd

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
	var playing := await _wait_until(func() -> bool:
		return server.dom != null and client.dom != null and client.local_player != null, 70.0)
	check(playing, "play starts with three flags on the server and the client")
	if not playing:
		_finish()
		return
	var m: TdmMatch = server.tdm
	var me: Node = server.players[client.multiplayer.get_unique_id()]
	var team := m.team_of(me.peer_id)
	var a: Vector2 = server.dom.position(0)
	var taken := await _wait_until(func() -> bool:
		me.global_position = Vector3(a.x, 0.1, a.y)
		return int(server.dom.flags[0][2]) == team, Domination.CAPTURE_TIME + 4.0)
	check(taken, "alone at flag A, the player takes it for its team")
	check(m.stats[me.peer_id][2] == TdmMatch.CAPTURE_POINTS, "taking it adds to the player's own score (%d)" % m.stats[me.peer_id][2])
	var seen := await _wait_until(func() -> bool: return int(client.dom.flags[0][2]) == team, 2.0)
	check(seen, "the client sees A held by its team")
	var before: int = m.scores[team]
	await _seconds(7.0)
	check(m.scores[team] >= before + 2, "the flag earns points (%d -> %d in 7 s)" % [before, m.scores[team]])
	var foe: int = server.players.keys().filter(func(i: int) -> bool: return m.team_of(i) != team)[0]
	var score_before: int = m.scores[team]
	server._damage(me.peer_id, me, server.players[foe], 999.0, false)
	check(m.scores[team] - score_before <= 1, "a kill does not score in Domination (only the flags do)")
	# The bots take flags on their own: the client's player stands aside, the bots move again
	# holding their fire (this measures where they go, not who wins the fight on the way).
	me.global_position = server._team_spawn(team)
	var start_owners: Array = server.dom.flags.map(func(f: Array) -> int: return int(f[2]))
	server.bots_passive = false
	server.bots_hold_fire = true
	# (Two held-fire teams that meet fight on and nobody dies: a bot with an objective runs for it
	# under fire, and breaks a close stand-off off after a few seconds, so they still get there.)
	var foe_team := 1 - team
	var foe_took := await _wait_until(func() -> bool:
		me.global_position = server._team_spawn(team)
		# (Held there each step: its speed down would otherwise grow to a lethal landing, since
		# falls hurt, as the story and net checks found.)
		me.velocity = Vector3.ZERO
		for i in 3:
			if int(server.dom.flags[i][2]) == foe_team and int(start_owners[i]) != foe_team:
				return true
		return false, 60.0)
	check(foe_took, "the enemy bots take a flag on their own (flags now %s)" % str(server.dom.flags.map(func(f: Array) -> int: return int(f[2]))))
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
	r.match_mode = "dom"
	r.ui_enabled = false
	# Quiet bots: the checks measure the flags, not a firefight.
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
	print("DOM TEST " + ("PASS" if _failures.is_empty() else "FAIL"))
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
