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
## Chapter 3's two rules: `spotted` (the first stealth step: a sentry that sees the player, by the bots' own
## senses, loses the mission, with the step's text) and `timeout` (the first step with a limit: the time
## runs out undone, the mission is lost). The other runs keep the sentries blind (`bots_oblivious`), as
## the test teleports the player past their posts: what is checked there is where the sentries stand,
## who sees whom, the allies, and the countdown.
## A difficulty level as the second argument (`easy`, `hard`, `veteran`; `bogus` asks for one the server
## does not know) plays the whole mission at it: Start carries the level, the server applies it (the
## enemies sent per step and wave, their aim, the seconds of a hold and a plant, the damage to the
## player, the reward and its id), and the client sees it in the mission's state.
##   godot --headless --path . --script res://tests/run_story_tests.gd [-- <mission id> [fail|resume|forged|escort|spotted|timeout|easy|hard|veteran|bogus]]

const RANGE := "res://scenes/range/range.tscn"

var _failures: PackedStringArray = []
var _checks := 0
var _lines: Array = []


func _initialize() -> void:
	_run.call_deferred()


var _mission_id := "m1_dirah_sunset"
## The level asked for at Start ("" = what the Settings hold, Normal) and the one the server must
## end up with (an unknown one is Normal).
var _asked := ""
var _level := "normal"
var _map := "riyadh"


func _run() -> void:
	# Every drop is laid out afresh by a match seed; 0 keeps the one fixed layout these checks count on.
	root.get_node("GameState").cli["seed"] = "0"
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
	if variant in DifficultyLevels.ids() or variant == "bogus":
		_asked = "nightmare" if variant == "bogus" else variant
		_level = DifficultyLevels.normalize(_asked)
		variant = ""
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
	# Sentries see no one until a run asks for it: the test moves the player by teleport.
	server.bots_oblivious = _has_unseen(plan)
	check(m.id == _mission_id and m.state == StoryMission.State.BRIEFING and client.story_view.state == StoryMission.State.BRIEFING, "on the briefing, on both")
	var city: CityMap = server.map
	var walk := city.walk_length(d.place("start"), d.place("landmark"))
	check(walk > 90.0 and walk < 180.0, "the start is a %.0f m walk from the place" % walk)
	var lm: Dictionary = city.landmark()
	print("  (the place: %s / %s; the car %.0f m from it)" % [lm.get("en", "none"), lm.get("ar", "none"), d.place("extract").distance_to(d.place("landmark"))])
	var me: Node = server.players[client.multiplayer.get_unique_id()]
	check(me.global_position.distance_to(d.place("start")) < 3.0, "the player starts there")
	# Resuming, or a forged checkpoint offered: its own run (checks, then the end).
	if variant in ["resume", "forged"]:
		await _run_checkpoint(variant, server, client, d, m, me, ch_pre)
		_finish()
		return
	# Start, from the client.
	client.request_story_begin(false, _asked)
	var began := await _wait_until(func() -> bool: return m.state == StoryMission.State.PLAYING and client.story_view.state == StoryMission.State.PLAYING, 3.0)
	check(began, "Start on the client begins it")
	check(d.difficulty == _level and m.difficulty == _level, "the server has the level (%s) from Start (asked '%s')" % [d.difficulty, _asked])
	var told_level := await _wait_until(func() -> bool: return client.story_view.difficulty == _level, 2.0)
	check(told_level, "the client sees the level in the mission's state (%s)" % client.story_view.difficulty)
	await _check_damage(server, d, me)
	var lv0 = gs0.get("character").level if gs0 != null and gs0.get("character") != null else 1
	check(d.hero_level == lv0, "the server has the player's level (%d) from Start" % d.hero_level)
	check(d.friends.size() == 2, "the two allies are there (%d)" % d.friends.size())
	var named := await _wait_until(func() -> bool: return client.story_friends == d.friends, 2.0)
	check(named and m.allies.size() == 2, "the client knows who they are, to name them (%s)" % [Array(m.allies)])
	var heard := await _wait_until(func() -> bool: return not _lines.is_empty(), 4.0)
	check(heard and String(_lines[0][0]) == "story.who.salem", "the client hears the first radio line, from Captain Salem")
	check(client.story_target.distance_to(d.place("landmark_approach")) < 0.5, "the client's marker is on the way to the place")
	# The steps, one after the other, each as its kind plays.
	for si in m.steps.size():
		var cont := await _play_step(si, variant, server, client, d, m, me, gs0)
		if not cont:
			return
	var gs: Node = root.get_node_or_null("GameState")
	var told := await _wait_until(func() -> bool: return client.story_view.state == StoryMission.State.WON, 2.0)
	check(told, "the client sees it complete")
	# The reward: told to the client with the mission's id, taken once (one process: one character).
	var ch = gs.get("character") if gs else null
	if ch != null:
		var txn := StoryMission.reward_txn(_mission_id, _level)
		var want_xp := StoryMission.reward_xp(m.xp, _level)
		var paid := await _wait_until(func() -> bool: return ch.txns.has(txn), 2.0)
		check(paid and client.last_story_xp == want_xp, "the win at %s pays %d xp (the mission's %d x %.2f), under %s" % [_level, want_xp, m.xp, DifficultyLevels.mult(_level, "xp"), txn])
		var xp_now: float = ch.xp + ch.level * 1000.0
		client._rpc_story_xp(want_xp, txn)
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


## Plays step `si` as its kind goes, with the kind's own checks. Returns false when the run ended
## inside it (the loss variants, which finish themselves).
func _play_step(si: int, variant: String, server: Node, client: Node, d, m: StoryMission, me: Node, gs0: Node) -> bool:
	var st: Dictionary = m.steps[si]
	var kind := String(st["kind"])
	var at_name := String(st["at"])
	var tag := "step %d (%s)" % [si, kind]
	check(m.index == si and client.story_view.index == si or await _wait_until(func() -> bool: return client.story_view.index == si, 2.0), "%s: both sides are on it" % tag)
	if st.has("limit") and variant != "timeout":
		var want_lim := float(st["limit"]) / DifficultyLevels.mult(_level, "time")
		check_near_s(m.limit_seconds(), want_lim, "%s: a limit of its data's %d s over the level's time" % [tag, int(st["limit"])])
		check(absf(client.story_view.limit_seconds() - want_lim) < 0.001 and client.story_view.limit_left() > 0.0, "%s: the client has the limit too (%.1f s left)" % [tag, client.story_view.limit_left()])
	if st.get("unseen", false):
		_check_sentries(si, st, server, client, d, m, me)
		if variant == "spotted":
			return await _play_spotted(si, st, server, client, d, m, me)
	if variant == "timeout" and st.has("limit"):
		return await _play_timeout(si, st, server, client, d, m, me)
	match kind:
		"goto":
			var reached := await _wait_until(func() -> bool:
				me.global_position = d.place(at_name)
				return m.index == si + 1, 3.0)
			check(reached, "%s: at the place, on to the next" % tag)
		"clear":
			var sent: Array = d.enemies.duplicate()
			var count: int = DifficultyLevels.scaled(int(st["count"]), DifficultyLevels.mult(_level, "enemies"))
			var bots_ok: bool = sent.size() == count
			for id: int in sent:
				bots_ok = bots_ok and id < 0 and server.tdm.team_of(id) == 1 and is_equal_approx(server._bots[id].skill, StoryMission.skill_for(d.hero_level, m.tier, _level))
			check(bots_ok, "%s: %d enemies sent, bots on the other team (%d)" % [tag, count, sent.size()])
			# Clear: they fall to the player; none comes back.
			for id: int in sent:
				var v: Node = server.players.get(id)
				if v and v.alive:
					server._damage(me.peer_id, me, v, 500.0, false)
			var cleared := await _wait_until(func() -> bool: return m.index == si + 1, 3.0)
			check(cleared, "%s: cleared, on to the next" % tag)
			var back := false
			for id: int in sent:
				var v: Node = server.players.get(id)
				back = back or (v != null and v.alive)
			check(not back, "%s: the fallen enemies stay down" % tag)
			var gone := await _wait_until(func() -> bool:
				for id: int in sent:
					if server.players.has(id):
						return false
				return true, 8.0)
			check(gone, "%s: and are taken away a little later" % tag)
		"search":
			return await _play_search(si, st, server, client, d, m, me)
		"rescue":
			await _play_rescue(si, st, server, client, d, m, me)
		"hold":
			return await _play_hold(si, variant, server, client, d, m, me)
		"plant":
			# A charge to set (Cairo's): at the place, holding use, sent by the client as a player would.
			var idle := await _wait_until(func() -> bool:
				me.global_position = d.place(at_name)
				return m.held == 0.0, 1.0)
			await _seconds(1.0)
			check(idle and m.held == 0.0, "%s: at it, not holding use, nothing is set" % tag)
			client.input_source = func() -> NetInput:
				var u := NetInput.new()
				u.buttons = NetInput.USE
				return u
			var set_ok := await _wait_until(func() -> bool:
				me.global_position = d.place(at_name)
				return m.index == si + 1, m.seconds() + 3.0)
			client.input_source = func() -> NetInput: return NetInput.new()
			check(set_ok, "%s: holding use there sets it, on to the next" % tag)
		"extract":
			check(d.place("extract").distance_to(d.place("landmark")) > 20.0, "the car is off the place (%.0f m)" % d.place("extract").distance_to(d.place("landmark")))
			# With a chase, from where the last step ended: they come from behind, not from the car.
			if m.chase() > 0:
				var was: Array = d.enemies.duplicate()
				var sent := []
				var from: Vector3 = d.checkpoint
				me.global_position = from
				d._chase_wait = 0.0
				d._chase_left = DifficultyLevels.scaled(m.chase(), DifficultyLevels.mult(_level, "enemies"))
				m.step_time = 0.0
				await _wait_until(func() -> bool:
					me.global_position = from
					for id: int in d.enemies:
						if not id in was and not id in sent:
							sent.append(id)
							var p: Node = server.players[id]
							check(p.global_position.distance_to(from) > 25.0, "%s: one after the player, %.0f m from them and %.0f m from the car" % [tag, p.global_position.distance_to(from), p.global_position.distance_to(d.place("extract"))])
					return not sent.is_empty(), 3.0)
				check(not sent.is_empty() and d._chase_left > 0 or m.chase() == 1, "%s: half of the chase now, the rest later (%d and %d)" % [tag, sent.size(), d._chase_left])
				check(client.story_view.chase() == m.chase(), "%s: the client knows of it" % tag)
				if m.escort_ally() >= 0 and not sent.is_empty():
					check(d.damage_factor(sent[0], d.friends[m.escort_ally()]) < 1.0, "%s: the one to bring out keeps their head down" % tag)
			var won := await _wait_until(func() -> bool:
				me.global_position = d.place("extract")
				return m.state == StoryMission.State.WON, 3.0)
			check(won, "%s: in the car: mission complete" % tag)
			return true
	# A step done: the server issued a checkpoint for the next, the client keeps it with the character.
	var chk = gs0.get("character") if gs0 != null else null
	if chk != null and si + 1 < m.steps.size():
		var got := await _wait_until(func() -> bool: return chk.story_checkpoints.has(_mission_id) and int(chk.story_checkpoints[_mission_id]["s"]) == si + 1, 2.0)
		check(got and StoryCheckpoint.verify(d.secret, chk.id, chk.story_checkpoints[_mission_id], m), "%s done: the server's signed checkpoint for step %d is kept on the character" % [tag, si + 1])
	var seen := await _wait_until(func() -> bool: return client.story_view.index >= si + 1 or client.story_view.state == StoryMission.State.WON, 2.0)
	check(seen, "%s: the client has moved on" % tag)
	return true


func _has_unseen(plan: StoryMission) -> bool:
	for st: Dictionary in plan.steps:
		if st.get("unseen", false):
			return true
	return false


## A stealth step's sentries: the level's count of them, bots of the other team, at their posts in the
## ring round the place and out of sight of where the player began; they read the player, never the allies;
## the allies see no one while it lasts; the client knows it is a stealth step. No waiting in here (the
## sentries are made blind again before any tick can run).
func _check_sentries(si: int, st: Dictionary, server: Node, client: Node, d, m: StoryMission, me: Node) -> void:
	var tag := "step %d (stealth)" % si
	var want := DifficultyLevels.scaled(int(st["guards"]), DifficultyLevels.mult(_level, "enemies"))
	var ids: Array = d.enemies.duplicate()
	var bots_ok := ids.size() == want
	var at: Vector3 = d.place(String(st["at"]))
	var rad := float(st.get("radius", 60.0))
	var near := float(st.get("guard_near", rad * 0.3 if String(st["kind"]) == "search" else 12.0))
	var far := (rad * 1.6) if String(st["kind"]) == "search" else float(st.get("guard_radius", 40.0)) * 0.8
	var ring_ok := true
	var apart := INF
	var held_ok := true
	for id: int in ids:
		var v: Node = server.players.get(id)
		bots_ok = bots_ok and v != null and id < 0 and server.tdm.team_of(id) == 1 and d._posts.has(id)
		if v == null or not d._posts.has(id):
			continue
		var flat := Vector2(v.global_position.x - at.x, v.global_position.z - at.z).length()
		ring_ok = ring_ok and flat >= near - 1.0 and flat <= far + 1.0
		apart = minf(apart, v.global_position.distance_to(d.checkpoint))
		held_ok = held_ok and v.global_position.distance_to(d._posts[id]) < 3.0
		var way: PackedVector3Array = d.steer(id, server._bots[id])
		held_ok = held_ok and way.size() == 1 and way[0].distance_to(d._posts[id]) < 0.01 and not server._bots[id].hurry
	# No post within a sentry's notice range of what must be reached: a point to collect, or the place.
	var keep := 10.0
	var clear_min := INF
	for id: int in ids:
		var v2: Node = server.players.get(id)
		if v2 == null:
			continue
		if String(st["kind"]) == "search":
			for pt: Vector3 in d.search_points:
				clear_min = minf(clear_min, Vector2(v2.global_position.x - pt.x, v2.global_position.z - pt.z).length() - 3.5)
		else:
			clear_min = minf(clear_min, Vector2(v2.global_position.x - at.x, v2.global_position.z - at.z).length() - float(st.get("radius", 6.0)))
	check(clear_min >= keep - 0.5, "%s: no post within %.0f m of anything to be reached (the nearest %.1f m clear)" % [tag, keep, clear_min])
	check(bots_ok, "%s: %d sentries (bots, the other team), each with a post (%d)" % [tag, want, ids.size()])
	check(ring_ok, "%s: posted in the ring %.0f-%.0f m round the place" % [tag, near, far])
	check(apart >= d.POST_APART - 1.0, "%s: no post within %.0f m of where the player began it (%.0f m)" % [tag, d.POST_APART, apart])
	check(held_ok, "%s: they stand at their posts, and steer keeps them there" % tag)
	check(d.is_stealth() and client.story_view.unseen(), "%s: the server and the client know it is a stealth step" % tag)
	# Who sees whom (with the sentries' blindness off for this one synchronous look).
	var was: bool = server.bots_oblivious
	server.bots_oblivious = false
	var allies_see: int = 0
	for fid: int in d.friends:
		allies_see += (server._bot_enemies(fid) as Array).size()
	var sentry_reads := true
	for id: int in ids:
		var seen: Array = server._bot_enemies(id)
		sentry_reads = sentry_reads and seen.has(me)
		for p: Node in seen:
			sentry_reads = sentry_reads and not (p.peer_id in d.friends)
	server.bots_oblivious = was
	check(allies_see == 0, "%s: the allies see no one (they hold their fire)" % tag)
	check(sentry_reads and not ids.is_empty(), "%s: the sentries read the player, and no ally" % tag)


## Stealth, lost: a sentry that sees the player standing before it loses the mission, with the step's
## text; the client is told; nothing is paid. (The sentries are let see again here.)
func _play_spotted(si: int, st: Dictionary, server: Node, client: Node, d, m: StoryMission, me: Node) -> bool:
	var tag := "step %d (spotted)" % si
	check(m.state == StoryMission.State.PLAYING, "%s: unseen so far, still playing" % tag)
	var ids: Array = d.enemies.duplicate()
	var sentry: Node = server.players[ids[0]]
	var brain = server._bots[ids[0]]
	server.bots_oblivious = false
	var tries := [0]
	var lost := await _wait_until(func() -> bool:
		# A few paces in front of the sentry (in its view, inside the distance anyone is noticed at), another
		# side every half second in case a wall is there.
		var k: int = int(float(tries[0]) / 15.0) % 8
		tries[0] += 1
		var dir := Basis(Vector3.UP, brain._yaw + TAU * k / 8.0) * Vector3.FORWARD
		me.global_position = sentry.global_position + dir * 3.0 + Vector3(0, 0.1, 0)
		me.velocity = Vector3.ZERO
		return m.state == StoryMission.State.FAILED and client.story_view.state == StoryMission.State.FAILED, 8.0)
	check(lost, "%s: a sentry sees the player before it: the mission is lost, on both sides" % tag)
	var want := String(st.get("lost", "story.lost_spotted"))
	check(m.fail_key == want and client.story_view.fail_key == want, "%s: the reason is the step's own (%s)" % [tag, m.fail_key])
	# (BotBrain.State: INVESTIGATE 1, COMBAT 2; the class is not named here, a suite script loads before the autoloads.)
	check(int(brain.state) == 1 or int(brain.state) == 2, "%s: by the sentry's own senses (its state %d)" % [tag, int(brain.state)])
	var gs1: Node = root.get_node_or_null("GameState")
	var ch1 = gs1.get("character") if gs1 else null
	check(ch1 == null or not ch1.txns.has(StoryMission.reward_txn(_mission_id, _level)), "%s: a failed mission pays nothing" % tag)
	check(not d._paid, "%s: and the server sent no reward" % tag)
	_finish()
	return false


## A limit that runs out: the player does not finish the step; the clock counts on both sides; at its end
## the mission is lost with the step's text; nothing is paid.
func _play_timeout(si: int, st: Dictionary, server: Node, client: Node, d, m: StoryMission, me: Node) -> bool:
	var tag := "step %d (timeout)" % si
	var lim := float(st["limit"]) / DifficultyLevels.mult(_level, "time")
	check_near_s(m.limit_seconds(), lim, "%s: the limit is %d s over the level's time" % [tag, int(st["limit"])])
	var t0: float = client.story_view.step_time
	await _seconds(1.5)
	var ticked := await _wait_until(func() -> bool: return client.story_view.step_time > t0 + 0.5, 2.0)
	check(ticked and client.story_view.limit_left() < lim, "%s: the clock runs on the client (%.1f s of %.1f left)" % [tag, client.story_view.limit_left(), lim])
	check(m.state == StoryMission.State.PLAYING, "%s: not done, the time is not up: playing" % tag)
	# The last moments.
	m.step_time = lim - 0.4
	var lost := await _wait_until(func() -> bool: return m.state == StoryMission.State.FAILED and client.story_view.state == StoryMission.State.FAILED, 4.0)
	check(lost, "%s: the time is up: the mission is lost, on both sides" % tag)
	var want := String(st.get("lost", "story.lost_time"))
	check(m.fail_key == want and client.story_view.fail_key == want, "%s: the reason is the step's (%s)" % [tag, m.fail_key])
	check_eq_str(StoryMission.end_plan(_mission_id, true, m.fail_key)["head"], want, "%s: the end screen says it" % tag)
	var gs1: Node = root.get_node_or_null("GameState")
	var ch1 = gs1.get("character") if gs1 else null
	check(ch1 == null or not ch1.txns.has(StoryMission.reward_txn(_mission_id, _level)), "%s: a failed mission pays nothing" % tag)
	check(not d._paid, "%s: and the server sent no reward" % tag)
	_finish()
	return false


func check_eq_str(a: String, b: String, msg: String) -> void:
	check(a == b, "%s (%s)" % [msg, a])


## A search: the server's points (spread, near the place), sent to the client; reaching one collects
## it (once, in any order, seen by the client); the last ends the step; the guards withdraw.
func _play_search(si: int, st: Dictionary, server: Node, client: Node, d, m: StoryMission, me: Node) -> bool:
	var tag := "step %d (search)" % si
	var count := int(st["count"])
	var pts: PackedVector3Array = d.search_points
	check(pts.size() == count, "%s: %d points picked (%d)" % [tag, count, pts.size()])
	var centre: Vector3 = d.place(String(st["at"]))
	var near_ok := true
	var apart := INF
	for i in pts.size():
		near_ok = near_ok and Vector2(pts[i].x - centre.x, pts[i].z - centre.z).length() <= float(st["radius"]) + 1.0
		for j in range(i + 1, pts.size()):
			apart = minf(apart, pts[i].distance_to(pts[j]))
	check(near_ok, "%s: all within the radius of the place" % tag)
	check(apart >= 8.0, "%s: spread out, the nearest two %.0f m apart" % [tag, apart])
	var guards := DifficultyLevels.scaled(int(st.get("guards", 0)), DifficultyLevels.mult(_level, "enemies"))
	var guard_ids: Array = d.enemies.duplicate()
	check(guard_ids.size() == guards, "%s: %d mercenaries roam it (%d)" % [tag, guards, guard_ids.size()])
	var told := await _wait_until(func() -> bool: return client.story_points.size() == count, 3.0)
	check(told and client.story_points == pts, "%s: the client was sent the points to mark" % tag)
	# Standing at the middle of the place finds nothing: it is the points that count.
	me.global_position = centre
	await _seconds(1.0)
	check(m.found_count() == 0 and m.index == si, "%s: standing at the place finds nothing" % tag)
	# The marker leads to the nearest point not found.
	var near := INF
	var near_pt := Vector3.ZERO
	for p in pts:
		if p.distance_to(me.global_position) < near:
			near = p.distance_to(me.global_position)
			near_pt = p
	var led := await _wait_until(func() -> bool: return client.story_target.distance_to(near_pt) < 0.5, 2.0)
	check(led, "%s: the client's marker is on the nearest point" % tag)
	# Reach them last to first; each counts once; the client sees it.
	for n in count:
		var k := count - 1 - n
		var got := await _wait_until(func() -> bool:
			me.global_position = pts[k]
			return m.found & (1 << k) != 0 or m.index == si + 1, 3.0)
		check(got, "%s: point %d reached: collected" % [tag, k])
		if n < count - 1:
			var seen := await _wait_until(func() -> bool: return client.story_view.found == m.found, 2.0)
			check(seen and m.found_count() == n + 1 and client.story_view.found_count() == n + 1, "%s: %d of %d, the client counts the same" % [tag, n + 1, count])
			if n == 0:
				await _seconds(0.5)
				check(m.found_count() == 1, "%s: the same point again counts once" % tag)
	var done := await _wait_until(func() -> bool: return m.index == si + 1, 3.0)
	check(done, "%s: all found: on to the next step" % tag)
	var left := false
	for id: int in guard_ids:
		left = left or server.players.has(id)
	var chk_none: bool = d.search_points.is_empty() or String(m.steps[si + 1]["kind"]) == "search"
	check(not left, "%s: the roaming mercenaries withdrew with it" % tag)
	var cleared := await _wait_until(func() -> bool: return client.story_points.is_empty() or String(m.steps[si + 1]["kind"]) == "search", 3.0)
	check(chk_none and cleared, "%s: and the points are cleared on both sides" % tag)
	return true


## A rescue: the captive waits at the place and cannot be hurt; its guards are sent; the player
## at it with the guards up does not free it; guards down, it is free (no longer shielded).
func _play_rescue(si: int, st: Dictionary, server: Node, client: Node, d, m: StoryMission, me: Node) -> void:
	var tag := "step %d (rescue)" % si
	var cid: int = d.friends[int(st["ally"])]
	var captive: Node = server.players[cid]
	var held_at: Vector3 = d.place(String(st["at"]))
	check(captive.global_position.distance_to(held_at) < 12.0, "%s: the captive is held at the place (%.1f m)" % [tag, captive.global_position.distance_to(held_at)])
	check(d.is_shielded(cid), "%s: and cannot be hurt" % tag)
	var hp0: float = captive.hp
	var hit: bool = server._damage(-98, null, captive, 500.0, false)
	check(not hit and captive.alive and is_equal_approx(captive.hp, hp0), "%s: a hit on the captive does nothing" % tag)
	var guards: Array = d.enemies.duplicate()
	var want_guards := DifficultyLevels.scaled(int(st["count"]), DifficultyLevels.mult(_level, "enemies"))
	check(guards.size() == want_guards, "%s: %d guards sent at %s (%d)" % [tag, want_guards, _level, guards.size()])
	me.global_position = held_at
	await _seconds(1.5)
	check(m.index == si, "%s: at the captive with the guards up: not freed" % tag)
	for id: int in guards:
		var v: Node = server.players.get(id)
		if v and v.alive:
			server._damage(me.peer_id, me, v, 500.0, false)
	var freed := await _wait_until(func() -> bool:
		me.global_position = held_at
		return m.index == si + 1, 4.0)
	check(freed, "%s: the guards down and the player at the captive: freed, on" % tag)
	check(not d.is_shielded(cid), "%s: the freed ally can be hurt again, and follows" % tag)
	check(client.story_view.captive() == -1 or client.story_view.index > si, "%s: the client knows" % tag)


## Holding: time counts at the place; a wave comes; away it pauses; the place can fall; the loss
## variants (`fail`: overrun; `escort`: the ally the step keeps alive falls) end the run here.
func _play_hold(si: int, variant: String, server: Node, client: Node, d, m: StoryMission, me: Node) -> bool:
	var tag := "step %d (hold)" % si
	var at_name := String(m.steps[si]["at"])
	var waved := await _wait_until(func() -> bool:
		me.global_position = d.place(at_name)
		return not d._alive_enemies().is_empty(), 6.0)
	check(waved, "%s: holding, a wave of enemies comes (%d)" % [tag, d.enemies.size()])
	var wave_want := mini(DifficultyLevels.hold_wave(_level), DifficultyLevels.hold_max(_level))
	check(d._alive_enemies().size() == wave_want, "%s: the first wave is %d at %s (%d alive)" % [tag, wave_want, _level, d._alive_enemies().size()])
	check_near_s(m.seconds(), float(m.steps[si]["seconds"]) * DifficultyLevels.mult(_level, "time"), "%s: the hold lasts its seconds x the level's time" % tag)
	check(absf(client.story_view.seconds() - m.seconds()) < 0.001, "%s: the client counts the same %.1f s" % [tag, client.story_view.seconds()])
	if variant == "escort":
		var ally_id: int = d.friends[m.escort_ally()]
		var friend: Node = server.players[ally_id]
		server._damage(-98, null, friend, 500.0, false)
		var lost_e := await _wait_until(func() -> bool:
			me.global_position = d.place(at_name)
			return m.state == StoryMission.State.FAILED and client.story_view.state == StoryMission.State.FAILED, 4.0)
		check(lost_e and m.fail_key == String(m.step()["escort"]["lost"]) and client.story_view.fail_key == m.fail_key, "%s: the escorted ally falls: lost on both, with the reason (%s)" % [tag, m.fail_key])
		check(not d._paid, "and nothing is paid")
		_finish()
		return false
	await _seconds(2.0)
	check(m.held > 1.0 and absf(client.story_view.held - m.held) < 1.0, "%s: held: %.1f s, the client sees %.1f s" % [tag, m.held, client.story_view.held])
	# (On their feet first: the guards of a rescue had often shot them, and they came back at the
	# place itself in the middle of this check.)
	await _wait_until(func() -> bool: return me.alive, 8.0)
	me.hp = 100.0
	me.global_position = d.place("start")
	await _seconds(0.1)
	var before := m.held
	await _seconds(1.0)
	check(is_equal_approx(m.held, before), "%s: away from the place, the hold pauses (%.2f s more, %.0f m off it)" % [tag, m.held - before, (me as Node3D).global_position.distance_to(d.place(at_name))])
	# Away while the enemies take it: it starts falling, and the client sees it. (At Easy a wave is one
	# man: the place falls only when three are in it, which takes longer than this waits.)
	var falling := _level == "easy" or await _wait_until(func() -> bool:
		me.global_position = d.place("start")
		for id: int in d.enemies:
			var v: Node = server.players.get(id)
			if v and v.alive:
				v.global_position = d.place(at_name) + Vector3(randf_range(-3, 3), 0.1, randf_range(-3, 3))
				# (Put there afresh each step, 0.1 m up, they never reached the ground and their
				# speed down grew until a landing killed them, since falls hurt: held still.)
				v.velocity = Vector3.ZERO
		return client.story_view.overrun > 1.0, 25.0)
	check(falling, "%s: away while they take it, it starts to fall (%.1f s), seen by the client" % [tag, client.story_view.overrun])
	# Losing: "fail" as the second argument lets them have it; the server and the client see it
	# failed, and no reward is paid.
	if variant == "fail":
		m.overrun = StoryMission.OVERRUN_TIME - 0.3
		var lost := await _wait_until(func() -> bool:
			me.global_position = d.place("start")
			return m.state == StoryMission.State.FAILED and client.story_view.state == StoryMission.State.FAILED, 8.0)
		check(lost, "overrun: the mission is failed, on the server and the client")
		var gs1: Node = root.get_node_or_null("GameState")
		var ch1 = gs1.get("character") if gs1 else null
		check(ch1 == null or not ch1.txns.has(StoryMission.reward_txn(_mission_id, _level)), "a failed mission pays nothing")
		check(not d._paid, "and the server sent no reward")
		_finish()
		return false
	me.global_position = d.place(at_name)
	m.overrun = 0.0
	# The last push: with those there down, a fresh wave at once, not a wave's wait later.
	if m.seconds() >= StoryMission.LAST_PUSH * 1.8:
		for foe: Node in d._alive_enemies():
			server._damage(me.peer_id, me, foe, 5000.0, false)
		d._wave_left = 15.0
		m.held = m.seconds() - StoryMission.LAST_PUSH + 0.1
		var push := await _wait_until(func() -> bool:
			me.global_position = d.place(at_name)
			return not d._alive_enemies().is_empty() and client.story_view.last_push(), 3.0)
		check(push, "%s: the last push comes at once, and the client knows it (%d alive)" % [tag, d._alive_enemies().size()])
	# (The rest of the hold, not waited out: the mission's own test counts it.)
	m.held = m.seconds() - 0.5
	var held := await _wait_until(func() -> bool:
		me.global_position = d.place(at_name)
		return m.index == si + 1, 3.0)
	check(held, "%s: held: on to the next step" % tag)
	return true


## Whatever step `si` needs to be done, done (a resumed run carries on from there).
func _finish_step(si: int, client: Node, d, m: StoryMission, me: Node, server: Node) -> void:
	var st: Dictionary = m.steps[si]
	var at_name := String(st["at"])
	match String(st["kind"]):
		"clear", "rescue":
			for id: int in d.enemies.duplicate():
				var v: Node = server.players.get(id)
				if v and v.alive:
					server._damage(me.peer_id, me, v, 500.0, false)
			await _wait_until(func() -> bool:
				me.global_position = d.place(at_name)
				return m.index == si + 1, 4.0)
		"hold":
			m.held = m.seconds() - 0.3
			await _wait_until(func() -> bool:
				me.global_position = d.place(at_name)
				return m.index == si + 1, 3.0)
		"plant":
			client.input_source = func() -> NetInput:
				var u := NetInput.new()
				u.buttons = NetInput.USE
				return u
			await _wait_until(func() -> bool:
				me.global_position = d.place(at_name)
				return m.index == si + 1, m.seconds() + 3.0)
			client.input_source = func() -> NetInput: return NetInput.new()
		"search":
			for k in d.search_points.size():
				await _wait_until(func() -> bool:
					if k < d.search_points.size():
						me.global_position = d.search_points[k]
					return m.found & (1 << k) != 0 or m.index != si, 3.0)
			await _wait_until(func() -> bool: return m.index == si + 1, 3.0)
		_:
			await _wait_until(func() -> bool:
				me.global_position = d.place(at_name)
				return m.index == si + 1, 3.0)


## A mercenary's hit on the player does the level's `damage` share (a body with no armour, hits under
## the bleeding threshold so only health is read); another's, or a friend's, is not scaled.
func _check_damage(server: Node, d, me: Node) -> void:
	var hp0: float = me.hp
	var armor0: float = me.armor
	me.armor = 0.0
	d.enemies.append(-997)
	server._damage(-997, null, me, 6.0, false)
	var lost: float = hp0 - me.hp
	var want := 6.0 * DifficultyLevels.mult(_level, "damage")
	check(absf(lost - want) < 0.01, "a mercenary's 6 damage costs the player %.2f at %s (should be %.2f)" % [lost, _level, want])
	me.hp = hp0
	d.enemies.erase(-997)
	server._damage(-996, null, me, 6.0, false)
	check(absf((hp0 - me.hp) - 6.0) < 0.01, "a hit from anyone else is not scaled (%.2f)" % (hp0 - me.hp))
	me.hp = hp0
	me.armor = armor0
	me.bleed_rate = 0.0


func check_near_s(a: float, b: float, msg: String) -> void:
	check(absf(a - b) < 0.001, "%s (%.2f vs %.2f)" % [msg, a, b])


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
	check(d.friends.size() == 2, "the allies are there")
	if m.steps[2].has("limit"):
		check(m.step_time < 8.0 and m.limit_left() > m.limit_seconds() - 8.0, "a resumed timed step starts its clock again (%.1f s of %.1f left)" % [m.limit_left(), m.limit_seconds()])
		var clock := await _wait_until(func() -> bool: return client.story_view.step_time < 8.0 and client.story_view.limit_seconds() > 0.0, 2.0)
		check(clock, "and the client sees it start again (%.1f s)" % client.story_view.step_time)
	if String(m.steps[2]["kind"]) == "clear":
		check(d.enemies.size() == int(m.steps[2]["count"]), "the step's own enemies are sent (%d), the cleared step's are not back" % d.enemies.size())
	elif String(m.steps[1]["kind"]) in ["clear", "rescue"]:
		check(d.enemies.is_empty(), "the cleared step has no enemies back")
	check(ch.story_checkpoints.has(_mission_id), "the checkpoint stays until the mission is won")
	# On from there: the next step done issues the next checkpoint.
	await _finish_step(2, client, d, m, me, server)
	var on := m.index == 3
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
