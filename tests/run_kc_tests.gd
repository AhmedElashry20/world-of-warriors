extends SceneTree
## Kill Confirmed (Call of Duty) over the network: a server and a client over ENet in one process,
## on the town (or `-- <map>`). A kill alone does not score; the fallen drop a tag (seen by the
## client); an enemy walking over it confirms the kill (a point); a teammate picking it up denies
## it (no point).
##   godot --headless --path . --script res://tests/run_kc_tests.gd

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
	check(playing, "a Kill Confirmed match starts")
	if not playing:
		_finish()
		return
	check(client.tdm.limit() == server.KC_LIMIT and not client.tdm.kills_score, "the client has the mode's rules too (first to %d, kills alone do not score)" % client.tdm.limit())
	# The start of play deals everyone a place: the town has six points a team and eight play a
	# side here, and no two start on one (SpawnDeal: they stood inside each other, 0.0 m apart).
	server._deal_start_places()
	var nearest := INF
	var everyone: Array = server.players.keys()
	for i in everyone.size():
		for j in range(i + 1, everyone.size()):
			nearest = minf(nearest, (server.players[everyone[i]] as Node3D).global_position.distance_to((server.players[everyone[j]] as Node3D).global_position))
	check(everyone.size() == 16 and nearest >= 1.4, "sixteen dealt their places, no two within a tag's reach of each other (nearest pair %.2f m)" % nearest)
	var me: Node = server.players[client.multiplayer.get_unique_id()]
	var team := m.team_of(me.peer_id)
	var foe_id: int = server.players.keys().filter(func(i: int) -> bool: return m.team_of(i) != team)[0]
	var foe: Node = server.players[foe_id]
	var start: int = m.scores[team]
	# The foe apart from everyone before they fall: at the start of play a team stands at its end
	# of the map (two on one point where it has fewer points than members), and a teammate within
	# TAG_REACH of the fallen takes the tag back in the next step, before the client ever has it.
	# (So it went wherever the client was in before play started: on a slow machine, every run.)
	var apart := func(at: Vector3) -> bool:
		for pid: int in server.players:
			var q: Node = server.players[pid]
			if pid != foe_id and q.alive and q.global_position.distance_to(at) < 8.0:
				return false
		return true
	var towards_me: Vector3 = (me.global_position - foe.global_position).normalized()
	for step in 12:
		if apart.call(foe.global_position):
			break
		foe.global_position += towards_me * 5.0
	server._damage(me.peer_id, me, foe, 999.0, false)
	check(m.scores[team] == start, "a kill alone does not score")
	var tags: Array = server._pickups.keys().filter(func(i: int) -> bool: return int(server._pickups[i]["kind"]) == server.KIND_TAG0 + m.team_of(foe_id))
	check(tags.size() == 1, "the fallen enemy drops a tag")
	var seen := await _wait_until(func() -> bool: return client._pickups.has(tags[0]) if not tags.is_empty() else false, 2.0)
	check(seen, "the client sees the tag")
	if not tags.is_empty() and not server._pickups.has(tags[0]):
		# (A failure, not a script error that leaves the run hanging.)
		check(false, "the tag is still on the ground for the player to walk over")
	elif not tags.is_empty():
		var at: Vector3 = server._pickups[tags[0]]["pos"]
		var confirmed := await _wait_until(func() -> bool:
			me.global_position = Vector3(at.x, 0.1, at.z)
			return m.scores[team] == start + 1, 2.0)
		check(confirmed and not server._pickups.has(tags[0]), "walking over it confirms the kill: a point")
		check(m.stats[me.peer_id][2] == TdmMatch.KILL_POINTS + TdmMatch.TAG_POINTS, "the kill and the tag add to the player's own score (%d)" % m.stats[me.peer_id][2])
		# (The table goes out every ROSTER_EVERY snapshots, 2 s of play: waited for by the game's
		# clock, not 30 frames, which are 0.2 s where the two sides run at 145 frames a second.)
		var same := await _wait_until(func() -> bool:
			return client.tdm.stats.get(me.peer_id, [0, 0, 0])[2] == m.stats[me.peer_id][2], 3.0)
		check(same, "the client's scoreboard has the same score")
	# A teammate's tag picked up by the team denies the kill: no point.
	var mate_id: int = server.players.keys().filter(func(i: int) -> bool: return i != me.peer_id and m.team_of(i) == team)[0]
	server._damage(foe_id, null, server.players[mate_id], 999.0, false)
	var own: Array = server._pickups.keys().filter(func(i: int) -> bool: return int(server._pickups[i]["kind"]) == server.KIND_TAG0 + team)
	var before: int = m.scores[team]
	var their: int = m.scores[1 - team]
	if not own.is_empty():
		var at2: Vector3 = server._pickups[own[0]]["pos"]
		var denied := await _wait_until(func() -> bool:
			me.global_position = Vector3(at2.x, 0.1, at2.z)
			return not server._pickups.has(own[0]), 2.0)
		check(denied and m.scores[team] == before and m.scores[1 - team] == their, "picking up a teammate's tag denies it: no point to anyone")
	else:
		check(false, "the fallen teammate drops a tag")
	# A tag dropped in the last seconds of a match must not come into the next one (it lives 90 s,
	# the results and the warm-up are 15): the new match starts with none on the ground.
	server._damage(me.peer_id, me, foe, 999.0, false)
	var late_tags := func(side: Node) -> int:
		return side._pickups.keys().filter(func(i: int) -> bool: return int(side._pickups[i]["kind"]) in [side.KIND_TAG0, side.KIND_TAG1]).size()
	check(late_tags.call(server) >= 1, "a late kill leaves a tag on the ground")
	m.clock = 0.01
	var results := await _wait_until(func() -> bool: return m.phase == TdmMatch.Phase.RESULTS, 2.0)
	check(results and late_tags.call(server) >= 1, "it is still there on the results screen")
	m.clock = 0.01
	var warmup := await _wait_until(func() -> bool: return m.phase == TdmMatch.Phase.WARMUP, 2.0)
	check(warmup and late_tags.call(server) == 0, "the next match starts with no tag on the ground (%d)" % late_tags.call(server))
	var gone := await _wait_until(func() -> bool: return late_tags.call(client) == 0, 2.0)
	check(gone, "and the client's ground is clear too")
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
	r.match_mode = "kc"
	r.ui_enabled = false
	# Quiet bots: the checks measure the tags, not a firefight.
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
	print("KC TEST " + ("PASS" if _failures.is_empty() else "FAIL"))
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
