extends SceneTree
## Kill streaks over the network: a server and a client over ENet in one process, on the town (or
## `-- <map>`). The fifth kill in a row calls a mortar barrage; the client is told where the shells
## land; an enemy standing on a mark is hurt; every shell lands and the marks clear; an enemy
## under a roof is not hurt by a shell coming down on it; the client hears the whistle and sees a
## shell falling.
##   godot --headless --path . --script res://tests/run_streak_tests.gd

const RANGE := "res://scenes/range/range.tscn"

var _failures: PackedStringArray = []
var _checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var port := 20000 + randi() % 20000
	var args := OS.get_cmdline_user_args()
	var map := args[0] if not args.is_empty() else "town"
	var server := _make_side("Server", "server", port, map)
	await _frames(5)
	var client := _make_side("Client", "client", port, map)
	var m: TdmMatch = server.tdm
	var playing := await _wait_until(func() -> bool:
		return client.local_player != null and m.phase == TdmMatch.Phase.PLAYING, 70.0)
	check(playing, "a team match starts")
	if not playing:
		_finish()
		return
	var me: Node = server.players[client.multiplayer.get_unique_id()]
	var team := m.team_of(me.peer_id)
	var foes: Array = server.players.keys().filter(func(i: int) -> bool: return m.team_of(i) != team)
	# Four kills in a row already; the fifth calls the mortar.
	server._streaks[me.peer_id] = server.MORTAR_STREAK - 1
	server._damage(me.peer_id, me, server.players[foes[0]], 999.0, false)
	check(not server._shells.is_empty(), "the fifth kill in a row calls a mortar barrage (%d shells)" % server._shells.size())
	var told := await _wait_until(func() -> bool: return client.strikes.size() == server._shells.size(), 2.0)
	check(told and not client.strikes.is_empty(), "the client is told where the shells will land")
	if server._shells.is_empty():
		_finish()
		return
	# An enemy kept standing in the open on the first shell's mark is hurt when it lands.
	var target: Node = server.players[foes[1]]
	if not target.alive:
		target.respawn(target.global_position)
	var mark: Vector3 = server._shells[0][0]
	var hp0: float = target.hp
	var hurt := await _wait_until(func() -> bool:
		target.global_position = Vector3(mark.x, target.global_position.y, mark.z)
		return target.hp < hp0 or not target.alive, server.MORTAR_WARN + 2.0)
	check(hurt, "an enemy standing on the mark is hit when the shell lands (hp %.0f -> %.0f)" % [hp0, target.hp])
	check(not target.alive and int(server._streaks.get(me.peer_id, 0)) == server.MORTAR_STREAK, "a kill by the mortar does not add to the caller's streak (still %d), as in Call of Duty" % int(server._streaks.get(me.peer_id, 0)))
	var whistled := await _wait_until(func() -> bool: return int(client._fx.played.get("mortar_whistle", 0)) > 0, server.MORTAR_WARN + 1.0)
	check(whistled, "the client hears the shells whistle in")
	var seen_falling := await _wait_until(func() -> bool:
		return client.strikes.any(func(x: Array) -> bool: return x[4] != null and (x[4] as Node3D).global_position.y > (x[0] as Vector3).y + 1.0), server.MORTAR_SHELLS * server.MORTAR_GAP + 1.0)
	check(seen_falling, "and sees one falling above its mark")
	var gone := await _wait_until(func() -> bool: return server._shells.is_empty() and client.strikes.is_empty(), server.MORTAR_SHELLS * server.MORTAR_GAP + 2.0)
	check(gone, "every shell lands and the marks clear on both sides")

	# A roof keeps the people under it safe: find a roofed spot (the first thing straight down is
	# well above the floor under it), stand an enemy on that floor and bring a shell down on it.
	var under := Vector3.INF
	for x in range(-60, 61, 3):
		for z in range(-60, 61, 3):
			var top: Dictionary = server._grenade_ray(Vector3(x, 40, z), Vector3(x, -2, z))
			if top.is_empty() or (top["position"] as Vector3).y < 2.5:
				continue
			var floor_hit: Dictionary = server._grenade_ray((top["position"] as Vector3) + Vector3.DOWN * 0.4, Vector3(x, -2, z))
			# (A roof, not the top of a wall: the same height a step away on every side.)
			var roofed := true
			for d: Vector3 in [Vector3(1.5, 0, 0), Vector3(-1.5, 0, 0), Vector3(0, 0, 1.5), Vector3(0, 0, -1.5)]:
				var n: Dictionary = server._grenade_ray(Vector3(x, 40, z) + d, Vector3(x, -2, z) + d)
				roofed = roofed and not n.is_empty() and absf((n["position"] as Vector3).y - (top["position"] as Vector3).y) < 0.3
			if roofed and not floor_hit.is_empty() and (top["position"] as Vector3).y - (floor_hit["position"] as Vector3).y > 2.2:
				under = floor_hit["position"]
				break
		if under != Vector3.INF:
			break
	check(under != Vector3.INF, "the town has a roofed room to test with")
	if under != Vector3.INF:
		var sheltered: Node = server.players[foes[2]]
		if not sheltered.alive:
			sheltered.respawn(under)
		sheltered.hp = sheltered.MAX_HP
		sheltered.armor = 0.0
		var hp1: float = sheltered.hp
		# (Landed here and now, so a bot's own step cannot move it off the spot first.)
		server._shells.append([Vector3(under.x, under.y, under.z), 0.0, me.peer_id])
		sheltered.global_position = under
		server._tick_shells(0.01)
		check(sheltered.alive and sheltered.hp == hp1, "an enemy under a roof is not hurt by a shell on it (hp %.0f -> %.0f)" % [hp1, sheltered.hp])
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
	r.match_mode = "tdm"
	r.ui_enabled = false
	# Quiet bots: the checks measure the shells, not a firefight.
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
	print("STREAK TEST " + ("PASS" if _failures.is_empty() else "FAIL"))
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
