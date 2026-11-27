extends SceneTree
## The killcam over the network: a server and a client over ENet in one process, on the town (or
## `-- <map>`). The client records everyone's poses; killed by an enemy bot it plays the killcam
## showing that bot: the view held over its shoulder, two stand-ins out, the live players hidden,
## its shots played again with their sound;
## back in play everything is as it was; the kill that ends the match plays again for everyone; the
## server tells the client the experience the match gave it.
##   godot --headless --path . --script res://tests/run_killcam_tests.gd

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
	# (The UI, killcam included, is off in these tests: the client gets one by hand.)
	# (Loaded here, not named: the soldier models it uses need the game's autoloads, which a test
	# script is compiled without.)
	var kc: Node = load("res://scenes/range/killcam.gd").new()
	kc.session = client
	client.add_child(kc)
	client.killcam = kc
	var m: TdmMatch = server.tdm
	var playing := await _wait_until(func() -> bool:
		return client.local_player != null and m.phase == TdmMatch.Phase.PLAYING and client.local_player.camera != null, 70.0)
	check(playing, "a team match starts")
	if not playing:
		_finish()
		return
	await _seconds(3.0)
	check(kc._frames.size() > 20, "everyone's poses are being recorded (%d frames)" % kc._frames.size())
	var my_id: int = client.multiplayer.get_unique_id()
	var team := m.team_of(my_id)
	var foe_id: int = server.players.keys().filter(func(i: int) -> bool: return m.team_of(i) != team)[0]
	var foe: Node = server.players[foe_id]
	var me: Node = server.players[my_id]
	if not foe.alive:
		foe.respawn(foe.global_position)
	# Three shots at the client's player first (as the server tells clients of any shot).
	for k in 3:
		server._rpc_shot_fx.rpc(foe_id, foe.eye_position(), me.eye_position(), 0, Vector3.UP, 0, true)
		await _seconds(0.25)
	server._damage(foe_id, foe, me, 999.0, false)
	var started := await _wait_until(func() -> bool: return kc.playing, kc.START_AFTER + 1.5)
	check(started and kc.killer == foe_id, "killed by an enemy, the killcam plays, showing that enemy")
	if started:
		var lp: Node = client.local_player
		var hidden: bool = client.players.values().all(func(p: Node) -> bool: return p.replay_hidden)
		check(lp.camera_held and kc._ghosts.size() == 2 and hidden, "the view is held, two stand-ins are out and the live players are hidden")
		var ghost: Node3D = kc._ghosts[foe_id]
		var cam_to_ghost: float = lp.camera.global_position.distance_to(ghost.global_position + Vector3(0, 1.6, 0))
		check(cam_to_ghost < 3.5, "the view is over the killer's shoulder (%.1f m from its head)" % cam_to_ghost)
	var kind: String = client.weapon_datas[0].sound_kind()
	var heard_before := 0
	for key: String in client._fx.played:
		if key.begins_with(kind):
			heard_before += int(client._fx.played[key])
	var replayed := await _wait_until(func() -> bool: return kc.replayed_shots >= 3, kc.REPLAY_FROM + 1.0)
	var heard := 0
	for key: String in client._fx.played:
		if key.begins_with(kind):
			heard += int(client._fx.played[key])
	check(replayed and heard >= heard_before + 3, "the killer's three shots play again, with their sound (%d replayed, %d -> %d heard)" % [kc.replayed_shots, heard_before, heard])
	var ended := await _wait_until(func() -> bool: return not kc.playing and client.local_player.alive, 6.0)
	var restored: bool = not client.local_player.camera_held and client.players.values().all(func(p: Node) -> bool: return not p.replay_hidden)
	check(ended and restored, "back in play the killcam is over: the view and the players are back")
	# The final killcam: the enemy team one kill from winning, an enemy bot kills a bot of ours;
	# the match ends and the client plays that kill again although its own player is alive.
	var mate_id: int = server.players.keys().filter(func(i: int) -> bool: return i < 0 and m.team_of(i) == team)[0]
	var mate: Node = server.players[mate_id]
	if not foe.alive:
		foe.respawn(foe.global_position)
	if not mate.alive:
		mate.respawn(mate.global_position)
	# (A warrior played, nothing saved: his record takes the match's kills, for the heirloom.)
	var gs: Node = root.get_node("GameState")
	gs.active_slot = 0
	var c: BalanceConfig = gs.config
	gs.character = CharacterData.create("Hamad", CharacterData.default_appearance(), CharacterData.default_attributes(c), c, 0)
	m.scores[1 - team] = m.limit() - 1
	server._damage(foe_id, foe, mate, 999.0, false)
	var final_on := await _wait_until(func() -> bool: return kc.playing and kc.final, kc.START_AFTER + 2.0)
	check(final_on and kc.killer == foe_id and kc._victim == mate_id and client.local_player.alive, "the match-ending kill plays again for everyone as the final killcam")
	var want_xp := TdmMatch.match_xp(int(m.stats[my_id][2]), m.winner, team)
	var got_xp := await _wait_until(func() -> bool: return client.last_match_xp == want_xp, 2.0)
	check(got_xp, "the match over, the server tells the client its experience (%d, expected %d: a loss with score %d)" % [client.last_match_xp, want_xp, int(m.stats[my_id][2])])
	var rec: Dictionary = gs.character.stats
	check(int(rec.get("matches", 0)) == 1 and int(rec.get("kills", -1)) == int(m.stats[my_id][0]), "and his record takes the match and its kills (%d matches, %d kills)" % [int(rec.get("matches", 0)), int(rec.get("kills", -1))])
	gs.character = null
	var final_off := await _wait_until(func() -> bool: return not kc.playing, kc.REPLAY_FROM + 1.0)
	check(final_off and not client.local_player.camera_held, "then it ends and the view is given back")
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
	# Quiet bots: the checks measure the killcam, not a firefight.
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
	print("KILLCAM TEST " + ("PASS" if _failures.is_empty() else "FAIL"))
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
