extends SceneTree
## A story mission over the network (the owner: "the game should have stories"): a server and a
## client over ENet in one process, on Riyadh, mission m1 ("Sunset over Al-Dirah"). The briefing
## first; Start from the client begins it; its places are found (the start about a 130 m walk from
## Masmak's gate); reaching the gate sends five enemies (bots, team 1) to clear; clearing them moves
## on to holding; holding the gate brings waves; the car ends it, won; the client sees each step,
## the radio lines and the end. The player is moved to each place by the test (it checks the
## mission, not walking), and the bots hold their fire. (No class that reads the Settings autoload
## is named here: a test script compiles before the autoloads exist.)
## Second argument: `fail` (the loss), `resume` (Start from a checkpoint the server signed: the
## mission begins at that step, the player moved there with what they carried), `escort` (the ally a step keeps alive falls: lost, with her reason), `forged` (Start
## with a checkpoint skipping to the last step, badly signed: refused, begins at the first step).
##   godot --headless --path . --script res://tests/run_story_tests.gd [-- <mission id> [fail|resume|forged|escort]]

const RANGE := "res://scenes/range/range.tscn"

var _failures: PackedStringArray = []
var _checks := 0
var _lines: Array = []


func _initialize() -> void:
	_run.call_deferred()


var _mission_id := "m1_dirah_sunset"
var _map := "riyadh"


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		_mission_id = args[0]
	var plan := StoryMission.load_mission(_mission_id)
	_map = plan.map_name
	# A character to be paid (one process: the host, the server and the client share it).
	var gs0: Node = root.get_node_or_null("GameState")
	if gs0 != null and gs0.get("character") == null and gs0.get("config") != null:
		var c0 = gs0.get("config")
		gs0.set("character", CharacterData.create("Hamad", CharacterData.default_appearance(), CharacterData.default_attributes(c0), c0, 0))
	var variant := args[1] if args.size() > 1 else ""
	var ch_pre = gs0.get("character") if gs0 != null else null
	if variant in ["resume", "forged"] and ch_pre != null:
		var key := StoryCheckpoint.load_secret()
		if variant == "resume":
			ch_pre.story_checkpoints[_mission_id] = StoryCheckpoint.issue(key, ch_pre.id, plan, 2, {"hp": 70.0, "armor": 30.0, "armor_level": 1})
		else:
			ch_pre.story_checkpoints[_mission_id] = {"m": _mission_id, "s": plan.steps.size() - 1, "n": plan.steps.size(), "hp": 100, "ar": 0, "al": 0, "sig": "ab".repeat(32)}
	var port := 20000 + randi() % 20000
	var server := _make_side("Server", "server", port)
	await _frames(5)
	var client := _make_side("Client", "client", port)
	client.story_line.connect(func(who: String, say: String) -> void: _lines.append([who, say]))
	var ready := await _wait_until(func() -> bool:
		return client.local_player != null and server.story != null and server.tdm.phase == TdmMatch.Phase.PLAYING and client.story_view != null, 70.0)
	check(ready, "a story match starts, and the client has the mission")
	if not ready:
		_finish()
		return
	var d = server.story
	var m: StoryMission = d.mission
	check(m.id == _mission_id and m.state == StoryMission.State.BRIEFING and client.story_view.state == StoryMission.State.BRIEFING, "on the briefing, on both")
	var city: CityMap = server.map
	var walk := city.walk_length(d.place("start"), d.place("landmark"))
	check(walk > 90.0 and walk < 180.0, "the start is a %.0f m walk from the gate" % walk)
	var me: Node = server.players[client.multiplayer.get_unique_id()]
	check(me.global_position.distance_to(d.place("start")) < 3.0, "the player starts there")
	# Resuming, or a forged checkpoint offered: its own run (checks, then the end).
	if variant in ["resume", "forged"]:
		await _run_checkpoint(variant, server, client, d, m, me, ch_pre)
		_finish()
		return
	# Start, from the client.
	client.request_story_begin()
	var began := await _wait_until(func() -> bool: return m.state == StoryMission.State.PLAYING and client.story_view.state == StoryMission.State.PLAYING, 3.0)
	check(began, "Start on the client begins it")
	var lv0 = gs0.get("character").level if gs0 != null and gs0.get("character") != null else 1
	check(d.hero_level == lv0, "the server has the player's level (%d) from Start" % d.hero_level)
	check(d.friends.size() == 2, "Rashid's section is at the gate (%d)" % d.friends.size())
	var named := await _wait_until(func() -> bool: return client.story_friends == d.friends, 2.0)
	check(named and m.allies.size() == 2, "the client knows who they are, to name them (%s)" % [Array(m.allies)])
	var heard := await _wait_until(func() -> bool: return not _lines.is_empty(), 4.0)
	check(heard and String(_lines[0][0]) == "story.who.salem", "the client hears the first radio line, from Captain Salem")
	check(client.story_target.distance_to(d.place("landmark_approach")) < 0.5, "the client's marker is on the way to the gate")
	# Reach the gate: five enemies are sent to the square.
	var reached := await _wait_until(func() -> bool:
		me.global_position = d.place("landmark_approach")
		return m.index == 1, 3.0)
	check(reached, "at the gate's approach: on to clearing the square")
	# A step done: the server issued a checkpoint, the client keeps it with the character.
	var chk = gs0.get("character") if gs0 != null else null
	if chk != null:
		var got := await _wait_until(func() -> bool: return chk.story_checkpoints.has(_mission_id), 2.0)
		check(got and StoryCheckpoint.verify(d.secret, chk.id, chk.story_checkpoints[_mission_id], m) and int(chk.story_checkpoints[_mission_id]["s"]) == 1, "step 1 reached: the server's signed checkpoint for it is kept on the character")
	var sent: Array = d.enemies.duplicate()
	var count: int = int(m.steps[1]["count"])
	var bots_ok: bool = sent.size() == count
	for id: int in sent:
		bots_ok = bots_ok and id < 0 and server.tdm.team_of(id) == 1 and is_equal_approx(server._bots[id].skill, StoryMission.enemy_skill(d.hero_level))
	check(bots_ok, "%d enemies sent, bots on the other team (%d)" % [count, sent.size()])
	var seen := await _wait_until(func() -> bool: return client.story_view.index == 1, 2.0)
	check(seen, "the client is on the second step")
	# Clear: they fall to the player; none comes back.
	for id: int in sent:
		var v: Node = server.players.get(id)
		if v and v.alive:
			server._damage(me.peer_id, me, v, 500.0, false)
	var cleared := await _wait_until(func() -> bool: return m.index == 2, 3.0)
	check(cleared, "the square cleared: on to holding the gate")
	var back := false
	for id: int in sent:
		var v: Node = server.players.get(id)
		back = back or (v != null and v.alive)
	check(not back, "the fallen enemies stay down")
	var gone := await _wait_until(func() -> bool:
		for id: int in sent:
			if server.players.has(id):
				return false
		return true, 8.0)
	check(gone, "and are taken away a little later")
	# Hold: time counts at the gate; a wave comes.
	var waved := await _wait_until(func() -> bool:
		me.global_position = d.place("landmark")
		return not d.enemies.is_empty(), 6.0)
	check(waved, "holding, a wave of enemies comes (%d)" % d.enemies.size())
	if variant == "escort":
		var ally_id: int = d.friends[m.escort_ally()]
		var friend: Node = server.players[ally_id]
		server._damage(-98, null, friend, 500.0, false)
		var lost_e := await _wait_until(func() -> bool:
			me.global_position = d.place("landmark")
			return m.state == StoryMission.State.FAILED and client.story_view.state == StoryMission.State.FAILED, 4.0)
		check(lost_e and m.fail_key == String(m.step()["escort"]["lost"]) and client.story_view.fail_key == m.fail_key, "the escorted ally falls: lost on both, with her reason (%s)" % m.fail_key)
		check(not d._paid, "and nothing is paid")
		_finish()
		return
	await _seconds(2.0)
	check(m.held > 1.0 and absf(client.story_view.held - m.held) < 1.0, "held at the gate: %.1f s, the client sees %.1f s" % [m.held, client.story_view.held])
	me.global_position = d.place("start")
	var before := m.held
	await _seconds(1.0)
	check(is_equal_approx(m.held, before), "away from the gate, the hold pauses")
	# Away while the enemies take it: it starts falling, and the client sees it.
	var falling := await _wait_until(func() -> bool:
		me.global_position = d.place("start")
		for id: int in d.enemies:
			var v: Node = server.players.get(id)
			if v and v.alive:
				v.global_position = d.place("landmark") + Vector3(randf_range(-3, 3), 0.1, randf_range(-3, 3))
				# (Put there afresh each step, 0.1 m up, they never reached the ground and their
				# speed down grew until a landing killed them, since falls hurt: held still.)
				v.velocity = Vector3.ZERO
		return client.story_view.overrun > 1.0, 15.0)
	check(falling, "away while they take it, it starts to fall (%.1f s), seen by the client" % client.story_view.overrun)
	# Losing: "fail" as the second argument lets them have it; the server and the client see it
	# failed, and no reward is paid.
	if OS.get_cmdline_user_args().size() > 1 and OS.get_cmdline_user_args()[1] == "fail":
		m.overrun = StoryMission.OVERRUN_TIME - 0.3
		var lost := await _wait_until(func() -> bool:
			me.global_position = d.place("start")
			return m.state == StoryMission.State.FAILED and client.story_view.state == StoryMission.State.FAILED, 8.0)
		check(lost, "overrun: the mission is failed, on the server and the client")
		var gs1: Node = root.get_node_or_null("GameState")
		var ch1 = gs1.get("character") if gs1 else null
		check(ch1 == null or not ch1.txns.has(StoryMission.reward_txn(_mission_id)), "a failed mission pays nothing")
		check(not d._paid, "and the server sent no reward")
		_finish()
		return
	me.global_position = d.place("landmark")
	m.overrun = 0.0
	# (The rest of the hold, not waited out: the mission's own test counts it.)
	m.held = float(m.step()["seconds"]) - 0.5
	var held := await _wait_until(func() -> bool:
		me.global_position = d.place("landmark")
		return m.index == 3, 3.0)
	check(held, "held: on to the next step")
	# A charge to set (Cairo's): at the place, holding use, sent by the client as a player would.
	if String(m.step()["kind"]) == "plant":
		var idle := await _wait_until(func() -> bool:
			me.global_position = d.place(String(m.step()["at"]))
			return m.held == 0.0, 1.0)
		await _seconds(1.0)
		check(idle and m.held == 0.0, "the charge: at it, not holding use, nothing is set")
		client.input_source = func() -> NetInput:
			var u := NetInput.new()
			u.buttons = NetInput.USE
			return u
		var set_ok := await _wait_until(func() -> bool:
			me.global_position = d.place(String(m.step()["at"]))
			return String(m.step().get("kind", "")) == "extract", float(m.step()["seconds"]) + 3.0)
		client.input_source = func() -> NetInput: return NetInput.new()
		check(set_ok, "holding use there sets it: on to the car")
	check(d.place("extract").distance_to(d.place("landmark")) > 20.0, "the car is off the gate (%.0f m)" % d.place("extract").distance_to(d.place("landmark")))
	var won := await _wait_until(func() -> bool:
		me.global_position = d.place("extract")
		return m.state == StoryMission.State.WON, 3.0)
	check(won, "in the car: mission complete")
	var told := await _wait_until(func() -> bool: return client.story_view.state == StoryMission.State.WON, 2.0)
	check(told, "the client sees it complete")
	# The reward: told to the client with the mission's id, taken once (one process: one character).
	var gs: Node = root.get_node_or_null("GameState")
	var ch = gs.get("character") if gs else null
	if ch != null:
		var txn := StoryMission.reward_txn(_mission_id)
		var paid := await _wait_until(func() -> bool: return ch.txns.has(txn), 2.0)
		check(paid and client.last_story_xp == m.xp, "the win pays the mission's %d xp, under %s" % [m.xp, txn])
		var xp_now: float = ch.xp + ch.level * 1000.0
		client._rpc_story_xp(m.xp, txn)
		check(is_equal_approx(ch.xp + ch.level * 1000.0, xp_now), "the same message again pays nothing")
		check(d._paid, "the server sent it once")
		var dropped := await _wait_until(func() -> bool: return not ch.story_checkpoints.has(_mission_id), 2.0)
		check(dropped, "the win drops the mission's checkpoint (nothing left to resume)")
	else:
		print("  (no character in this run: the pay is covered by the unit test)")
	# (Each step's first line; the later ones are timed, and a step ended quickly cuts them.)
	var says := []
	for l: Array in _lines:
		says.append(l[1])
	var firsts := []
	for st: Dictionary in m.steps:
		var ls: Array = st.get("lines", [])
		if not ls.is_empty():
			firsts.append(String(ls[0]["say"]))
	# (In order, others between them allowed: a step lasting longer says its later lines too.)
	var k := 0
	for sy: String in says:
		if k < firsts.size() and sy == firsts[k]:
			k += 1
	check(k == firsts.size(), "each step's first radio line heard, in order (%s)" % [says])
	_finish()


## Start offered with the checkpoint the character holds; what the server does with it.
func _run_checkpoint(variant: String, server: Node, client: Node, d, m: StoryMission, me: Node, ch) -> void:
	check(ch != null and ch.story_checkpoints.has(_mission_id), "the character holds a checkpoint for %s" % _mission_id)
	client.request_story_begin(true)
	var began := await _wait_until(func() -> bool: return m.state == StoryMission.State.PLAYING and client.story_view.state == StoryMission.State.PLAYING, 3.0)
	check(began, "Start with the checkpoint begins the mission")
	if variant == "forged":
		check(m.index == 0 and d.started_at == 0, "a forged checkpoint (the last step, badly signed) is refused: the mission begins at the first step")
		check(client.story_view.index == 0, "the client sees the first step")
		check(me.global_position.distance_to(d.place("start")) < 3.0, "the player is at the start")
		var dropped := await _wait_until(func() -> bool: return not ch.story_checkpoints.has(_mission_id), 2.0)
		check(dropped, "the server tells the client to drop it")
		return
	check(m.index == 2 and d.started_at == 2, "resumed: the mission begins at step 2 (%d)" % m.index)
	var seen := await _wait_until(func() -> bool: return client.story_view.index == 2, 2.0)
	check(seen, "the client sees step 2")
	check(me.global_position.distance_to(d.place(String(m.steps[1]["at"]))) < 3.0, "the player is put where step 1 led to")
	check(is_equal_approx(me.hp, 70.0) and is_equal_approx(me.armor, 30.0), "with what they carried in: %.0f hp, %.0f armour" % [me.hp, me.armor])
	check(d.friends.size() == 2 and d.enemies.is_empty(), "the allies are there; the cleared square has no enemies back")
	check(ch.story_checkpoints.has(_mission_id), "the checkpoint stays until the mission is won")
	# On from there: the next step done issues the next checkpoint.
	m.held = float(m.step()["seconds"]) - 0.3
	var on := await _wait_until(func() -> bool:
		me.global_position = d.place(String(m.step()["at"]))
		return m.index == 3, 3.0)
	check(on, "step 2 done: on to step 3")
	var next := await _wait_until(func() -> bool: return int(ch.story_checkpoints[_mission_id]["s"]) == 3 if ch.story_checkpoints.has(_mission_id) else false, 2.0)
	check(next and StoryCheckpoint.verify(d.secret, ch.id, ch.story_checkpoints[_mission_id], m), "and its checkpoint replaces the old one, signed")


func _make_side(side_name: String, mode: String, port: int) -> Node:
	var vp := SubViewport.new()
	vp.name = side_name
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(vp)
	set_multiplayer(SceneMultiplayer.new(), vp.get_path())
	var r: Node = load(RANGE).instantiate()
	r.mode = mode
	r.port = port
	r.map_name = _map
	r.match_mode = "story"
	r.story_id = _mission_id
	r.ui_enabled = false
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
	print("STORY TEST " + ("PASS" if _failures.is_empty() else "FAIL"))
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
