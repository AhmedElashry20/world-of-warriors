extends SceneTree
## Team deathmatch over the network: one server and two clients over real ENet sockets in one
## process (as run_net_tests.gd; range scripts are only used untyped, see that file). Teams of four filled with bots, every team spawn point on open
## ground, no friendly fire, kills score and reach the clients with the kill feed, the match ends
## at the score limit and starts again, and a bot takes the place of a player who leaves.
##   godot --headless --path . --script res://tests/run_match_tests.gd

const RANGE := "res://scenes/range/range.tscn"

var _failures: PackedStringArray = []
var _checks := 0
var _server: Node
var _a: Node
var _b: Node
var _feed_a: Array = []
## Ticks of USE held by client A.
var _use_a := 0
## The way ClientA looks.
var _yaw_a := 0.0
var _walk_a := false
## Where the shooting checks are staged (see _find_arena).
var _arena := Vector3.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# Every drop is laid out afresh by a match seed; 0 keeps the one fixed layout these checks count on.
	root.get_node("GameState").cli["seed"] = "0"
	await _spawn_points_clear("range")
	var port := 20000 + randi() % 20000
	# The town by default (the match map, with its houses and doors); `-- <map>` runs another,
	# such as a city district.
	var args := OS.get_cmdline_user_args()
	var match_map := args[0] if not args.is_empty() else "town"
	# 4 v 4, as these checks count (a dedicated server's own teams are Range.SERVER_TEAM a side).
	root.get_node("GameState").cli["team-size"] = "4"
	_server = _make_side("Server", "server", port, match_map)
	await _frames(5)
	check(_server.tdm != null, "the server runs a team match")
	# (A district that failed to build left the server with no ground: its bots fell through.)
	check(match_map == "town" or _server.map != null, "the server built the %s map" % match_map)
	await _spawn_points_clear_in(_server)
	_arena = _find_arena(_server)
	# The lobby's loadout: the marksman rifle (index 2) to start with (set without saving).
	var settings: Node = root.get_node("Settings")
	var saved_primary: int = settings.loadout_primary
	settings.loadout_primary = 2
	_a = _make_side("ClientA", "client", port, "")
	_b = _make_side("ClientB", "client", port, "")
	_a.kill_feed.connect(func(k: int, v: int, h: bool) -> void: _feed_a.append([k, v, h]))
	# (Both clients build the map in this one process, one after the other: a city district takes
	# 6-13 s each on the reference Mac depending on its load.)
	var joined := await _wait_until(func() -> bool:
		return _a.local_player != null and _b.local_player != null and _a.tdm != null and _a.tdm.teams.size() == 8, 70.0)
	check(joined, "both clients joined and see the team roster")
	if not joined:
		_finish()
		return
	var m: TdmMatch = _server.tdm
	var ia: int = _id(_a)
	var ib: int = _id(_b)
	var took := await _wait_until(func() -> bool: return _server.players[ia].loadout.primary == 2 and _a.local_player.loadout.primary == 2, 3.0)
	check(took, "a player whose loadout is the marksman rifle starts the match with it (server %d, client %d)" % [_server.players[ia].loadout.primary, _a.local_player.loadout.primary])
	# Back to the rifle for the checks after (their numbers are the rifle's).
	settings.loadout_primary = saved_primary
	for pid in [ia, ib]:
		_server.players[pid].loadout.choose_primary(0)
		_server.players[pid].loadout.refill()
	_a.chosen_primary = 0
	_b.chosen_primary = 0
	await _seconds(0.3)
	check(m.team_of(ia) != m.team_of(ib), "the two players are on different teams")
	check(_server.players.size() == 8 and m._count(0) == 4 and m._count(1) == 4, "4 v 4 with six bots (%d bodies)" % _server.players.size())
	check(_a.tdm.team_of(ia) == m.team_of(ia) and _a.tdm.team_of(-1) == m.team_of(-1), "clients get the same teams as the server")
	check(_closest_pair() > 1.0, "no two players start on the same spot (closest %.2f m)" % _closest_pair())
	# Voice chat with teams: A's talk "to the team" does not reach B (the other team); "to
	# everyone" does.
	var codec: GDScript = load("res://core/net/voice_codec.gd")
	var pkt := PackedByteArray()
	pkt.resize(codec.FRAME)
	var heard: Array = []
	_b.voice_received.connect(func(sender: int, channel: int, _bytes: PackedByteArray) -> void: heard.append([sender, channel]))
	_a.send_voice(codec.TEAM, pkt)
	await _seconds(0.5)
	check(heard.is_empty(), "voice to the team does not reach the other team")
	# (As a voice comes, packet after packet, as the net suite's voice check does. One packet
	# alone, unreliable, may be lost, and with one this check failed in 7 of 13 runs on 2026-11-27
	# on a loaded machine, whatever the change under test: no code of it ran before this point.)
	var got := false
	for k in 8:
		_a.send_voice(codec.ALL, pkt)
		got = await _wait_until(func() -> bool: return not heard.is_empty(), 0.25)
		if got:
			break
	check(got and heard[0][0] == ia and heard[0][1] == codec.ALL, "voice to everyone reaches the other team")
	await _frames(2)
	var dressed := 0
	for id in _a.players:
		dressed += 1 if _a.players[id].team == m.team_of(id) else 0
	check(dressed == 8, "client A dresses every soldier in their team's uniform (%d of 8)" % dressed)

	# Warm-up: bots hold still and nobody can be hurt.
	var bot_at := _bot_positions()
	await _seconds(1.0)
	var still := true
	var now := _bot_positions()
	for id in bot_at:
		still = still and (now[id] as Vector3).distance_to(bot_at[id]) < 0.05
	var moved := []
	for id in bot_at:
		var dd := (now[id] as Vector3).distance_to(bot_at[id])
		if dd >= 0.05:
			moved.append("%d: %.2f m (%s -> %s)" % [id, dd, bot_at[id], now[id]])
	check(m.phase == TdmMatch.Phase.WARMUP and still, "bots hold still during the warm-up%s" % ("" if still and m.phase == TdmMatch.Phase.WARMUP else " -- phase %d, moved %s" % [m.phase, moved]))

	m.clock = 0.05
	var playing := await _wait_until(func() -> bool: return _a.tdm.phase == TdmMatch.Phase.PLAYING, 3.0)
	check(playing, "play starts and the clients know it")
	for id in _server._bots.keys():
		_server._bots.erase(id)

	var pa: Variant = _server.players[ia]
	var mate: Variant = _a_bot(m.team_of(ia))
	var foe: Variant = _a_bot(1 - m.team_of(ia))
	await _place_in_front(pa, mate)
	var mate_hp: float = mate.hp
	for i in 3:
		_shoot(pa, mate)
	check(mate.hp == mate_hp and mate.alive, "bullets pass a teammate (hp %.0f)" % mate.hp)
	# A grenade from A between a teammate and an enemy: only the enemy is hurt.
	var foe0: Variant = _a_bot(1 - m.team_of(ia))
	var mid := _arena + Vector3(0, mate.global_position.y, 0)
	mate.global_position = mid + Vector3(1.5, 0, 0)
	# Far enough to be wounded, not killed (a kill would score and upset the counts below).
	foe0.global_position = mid + Vector3(-4.0, 0, 0)
	pa.global_position = mid + Vector3(0, 0, 12)
	await _frames(3)
	var foe0_hp: float = foe0.hp
	_server._add_grenade(999, ia, mid + Vector3(0, 0.1, 0), Vector3.ZERO, 0.05)
	await _frames(12)
	check(mate.hp == mate_hp and foe0.hp < foe0_hp and foe0.alive, "a grenade spares the teammate and hurts the enemy (mate %.0f, enemy %.0f)" % [mate.hp, foe0.hp])
	foe0.hp = foe0.MAX_HP
	foe0.alive = true
	await _place_in_front(pa, foe)
	for i in 12:
		if foe.alive:
			_shoot(pa, foe)
	var team_a := m.team_of(ia)
	check(not foe.alive and m.scores[team_a] == 1 and m.stats[ia][0] == 1, "killing an enemy scores for the team (%s)" % [m.scores])
	var told := await _wait_until(func() -> bool: return _a.tdm.scores[team_a] == 1 and not _feed_a.is_empty(), 3.0)
	check(told and _feed_a[0][0] == ia and _feed_a[0][1] == foe.peer_id, "client A sees the score and the kill in the feed")

	# The match ends at the score limit, shows the result, then starts again.
	m.rules = m.rules.duplicate()
	m.rules.score_limit = 2
	m.rules.results = 1.0
	var foe2: Variant = _a_bot(1 - team_a, foe)
	await _place_in_front(pa, foe2)
	for i in 12:
		if foe2.alive:
			_shoot(pa, foe2)
	var ended := await _wait_until(func() -> bool: return _a.tdm.phase == TdmMatch.Phase.RESULTS, 3.0)
	check(ended and _a.tdm.winner == team_a, "the score limit ends the match and A's team wins")
	var again := await _wait_until(func() -> bool: return _a.tdm.phase == TdmMatch.Phase.WARMUP and _a.tdm.round == 2, 4.0)
	check(again and _a.tdm.scores[0] == 0 and _a.tdm.scores[1] == 0, "a new match starts with the score at zero")
	check(foe.alive and foe2.alive, "everyone is back for the new match")
	check(_closest_pair() > 1.0, "a new match spreads everyone over the spawn points (closest %.2f m)" % _closest_pair())

	# Doors (the town has them): A by a door presses F: it shuts for everyone; again: it opens.
	if _server.map is TownMap:
		var town: TownMap = _server.map
		var door_mid: Vector3 = town.door_middle(0)
		var front: Vector3 = (town.open_houses[0]["at"] as Transform3D).basis * Vector3.BACK
		pa.global_position = door_mid + front * 1.0 + Vector3(0, 0.05, 0)
		await _frames(6)
		_use_a = 2
		var shut := await _wait_until(func() -> bool: return not town.doors_list[0]["open"] and not (_b.map as TownMap).doors_list[0]["open"], 3.0)
		check(shut, "F by a door shuts it on the server and for the other player")
		check(_b._fx != null and int(_b._fx.played.get("door_shut", 0)) > 0, "the other player hears it shut")
		await _frames(10)
		_use_a = 2
		var reopened := await _wait_until(func() -> bool: return town.doors_list[0]["open"] and (_a.map as TownMap).doors_list[0]["open"], 3.0)
		check(reopened, "F again opens it")
		# Someone in the doorway: it will not shut on them.
		var bot: Variant = _a_bot(m.team_of(ia))
		bot.global_position = door_mid + Vector3(0, 0.05, 0)
		await _frames(10)
		_use_a = 2
		await _seconds(0.5)
		check(town.doors_list[0]["open"], "a door does not shut on someone standing in the doorway")
		# A bot shut in a house with somewhere to go outside opens the door to get out.
		var door_playing := await _wait_until(func() -> bool: return m.phase == TdmMatch.Phase.PLAYING, 20.0)
		print("  door test: playing %s, clock %.1f" % [door_playing, m.clock])
		# (A well away behind the house: four metres before the door it was seen through a window in half
		# of the runs, and a bot that sees its enemy fights from where it stands.)
		pa.global_position = door_mid - front * 60.0 + Vector3(0, 0.05, 0)
		# The test took the bots' brains away (they stand still); this one gets a brain back.
		var bid: int = _server.players.find_key(bot)
		var brain: Variant = load("res://scenes/range/bot_brain.gd").new(bot, 77)
		_server._bots[bid] = brain
		# (It fights no one here: with an enemy in sight from the window it stays and shoots.)
		var saw: bool = not _server.bots_oblivious
		_server.bots_oblivious = true
		var inside: Variant = bot
		# (Nor is it sent after anyone meanwhile: at the wrong moment that took it from the door.)
		inside.set_meta("hunt_at", 1 << 40)
		inside.global_position = door_mid + Vector3(0, 0.05, 0)
		await _frames(4)
		_server._server_set_door(0, false)
		inside.global_position = door_mid - front * 1.3 + Vector3(0, 0.05, 0)
		await _frames(4)
		brain.hear_shot(door_mid + front * 8.0, pa)
		# Opened on the server, and the word reached A (checking A at the same moment was a race).
		var got_out := await _wait_until(func() -> bool: return town.doors_list[0]["open"] and (_a.map as TownMap).doors_list[0]["open"], 8.0)
		check(got_out, "a bot behind a shut door opens it to go out (server %s, A %s, phase %d, state %d, %.2f m from the doorway)" % [town.doors_list[0]["open"], (_a.map as TownMap).doors_list[0]["open"], m.phase, brain.state, Vector2(inside.global_position.x - door_mid.x, inside.global_position.z - door_mid.z).length()])
		_server._bots.erase(bid)
		_server.bots_oblivious = not saw
		inside.remove_meta("hunt_at")

	# A kill streak (as in Call of Duty): three kills in a row give A's team a UAV, on the server
	# and at A.
	var uav_on := await _wait_until(func() -> bool: return m.phase == TdmMatch.Phase.PLAYING, 20.0)
	var shooter: Variant = _server.players[ia]
	var foes: Array = _server.players.keys().filter(func(i: int) -> bool: return m.team_of(i) != m.team_of(ia) and _server.players[i].alive)
	for k in mini(3, foes.size()):
		_server._damage(ia, shooter, _server.players[foes[k]], 999.0, false)
	var a_sees := await _wait_until(func() -> bool: return _a.uav_up(m.team_of(ia)), 2.0)
	check(uav_on and _server.uav_up(m.team_of(ia)) and a_sees and not _server.uav_up(1 - m.team_of(ia)), "three kills in a row put up a UAV for the killer's team, on the server and at A")

	# The death screen: A killed by an enemy bot knows who did it.
	var killer_id: int = _server.players.keys().filter(func(i: int) -> bool: return i < 0 and m.team_of(i) != m.team_of(ia))[0]
	for who: Variant in [shooter, _server.players[killer_id]]:
		if not who.alive:
			who.respawn(who.global_position)
	_server._damage(killer_id, _server.players[killer_id], shooter, 999.0, false, "shotgun")
	var a_knows := await _wait_until(func() -> bool: return _a.killed_by == killer_id, 2.0)
	check(a_knows, "killed by an enemy, A's death screen knows who (%d)" % _a.killed_by)
	# And the kill feed at A knows what with (the server sends it with the kill).
	check(_a.last_kill_with == "shotgun", "the kill feed at A shows what the kill was made with (%s)" % _a.last_kill_with)

	# Bots play as a team: one that sees an enemy tells its teammates, who go to see; the other
	# team's bots are not told.
	# (This test took the bots' brains away above, to keep them still: three are given brains of
	# their own for this, and taken away again after.)
	var team_t: int = m.team_of(ia)
	var bot_ids: Array = _server.players.keys().filter(func(i: int) -> bool: return i < 0)
	var mates: Array = bot_ids.filter(func(i: int) -> bool: return m.team_of(i) == team_t)
	var others: Array = bot_ids.filter(func(i: int) -> bool: return m.team_of(i) != team_t)
	var brain_script: GDScript = load("res://scenes/range/bot_brain.gd")
	for id: int in [mates[0] if mates.size() > 0 else 0, mates[1] if mates.size() > 1 else 0, others[0] if others.size() > 0 else 0]:
		if id != 0:
			_server.players[id].respawn(_server.players[id].global_position)
			_server._bots[id] = brain_script.new(_server.players[id], 9100 - id)
	if mates.size() >= 2 and others.size() >= 1:
		var spot: Vector3 = _server.players[mates[1]].global_position + Vector3(20.0, 0.0, 0.0)
		var mate_brain: Variant = _server._bots[mates[1]]
		var foe_brain: Variant = _server._bots[others[0]]
		_server.players[others[0]].global_position = spot + Vector3(-25.0, 0.0, 5.0)
		for brain: Variant in [mate_brain, foe_brain]:
			brain.state = 0
			brain.target = null
		var foe_known: Vector3 = foe_brain.last_known
		var before: int = _server.bot_reports
		_server._bot_report(mates[0], spot)
		check(mate_brain.state == 1 and mate_brain.last_known.is_equal_approx(spot) and _server.bot_reports > before,
			"a bot's report sends its teammate to see (state %d)" % mate_brain.state)
		check(foe_brain.state == 0 and foe_brain.last_known == foe_known, "the other team's bots are not told")
		# A team's UAV (Call of Duty's) tells its bots where the enemy is, beyond a report's reach:
		# the enemy 80 m off (a report carries 60), the UAV up for A's team: its bot goes to see.
		# (The bot alive and whole first: once in some twenty runs it had been killed by then, a dead
		# bot is told nothing, and the check failed with the UAV up and its other bot told.)
		await _wait_until(func() -> bool: return _server.players[mates[1]].alive, 8.0)
		_server.players[mates[1]].hp = _server.players[mates[1]].MAX_HP
		mate_brain.state = 0
		mate_brain.target = null
		mate_brain.blind(6.0)
		foe_brain.state = 0
		foe_brain.target = null
		var far_foe: Vector3 = _server.players[mates[1]].global_position + Vector3(80.0, 0.0, 0.0)
		_server.players[others[0]].global_position = far_foe
		_server._set_uav(team_t, 8.0)
		# (To its nearest enemy: the one put 80 m off, or another nearer.)
		var at_an_enemy := func() -> bool:
			for o: int in _server.players:
				if m.enemies(mates[1], o) and _server.players[o].alive and _server.players[o].global_position.distance_to(mate_brain.last_known) < 3.0:
					return true
			return false
		var swept := await _wait_until(func() -> bool: return mate_brain.state == 1 and at_an_enemy.call(), 3.0)
		var mate_body: Node3D = _server.players[mates[1]]
		var nearest := INF
		for o: int in _server.players:
			if m.enemies(mates[1], o) and _server.players[o].alive:
				nearest = minf(nearest, _server.players[o].global_position.distance_to(mate_body.global_position))
		check(swept and _server.uav_reports > 0, "a team's UAV sends its bot to see its nearest enemy (state %d, %d UAV reports; the bot alive %s, target %s, nearest enemy %.0f m, last known %.0f m from it)" % [mate_brain.state, _server.uav_reports, mate_body.get("alive"), mate_brain.target != null, nearest, mate_brain.last_known.distance_to(mate_body.global_position)])
		check(foe_brain.state == 0, "the other team, without one, is not told")
		_server._set_uav(team_t, 0.0)
	else:
		check(false, "two bots on A's team and one on the other for the report check (%d, %d)" % [mates.size(), others.size()])
	for id: int in _server._bots.keys():
		_server._bots.erase(id)

	# Leaving: a bot takes the place.
	_b.multiplayer.multiplayer_peer.close()
	var filled := await _wait_until(func() -> bool:
		return not m.teams.has(ib) and _server.players.size() == 8 and m._count(0) == 4 and m._count(1) == 4, 4.0)
	check(filled, "a bot takes the place of the player who left")
	await _haboob_checks(m)
	_finish()


## The haboob comes once each match (counted from the start of play), with the wind, and not in a
## mode whose rules switch it off; a new match starts with clear air. (The test world has
## ui_enabled off, which keeps a haboob from coming by itself: on for these checks.)
func _haboob_checks(m: TdmMatch) -> void:
	var s: Node = _server
	var was_ui: bool = s.ui_enabled
	s.ui_enabled = true
	check(m.rules.haboob and s._haboob_wanted(), "HABOOB: a team mode's rules allow one by default")
	# A match runs out and the next one starts: results, warm-up, play.
	# (No overtime here: these level matches are to end when their time does.)
	m.overtime = 0.0
	var next_phase := func(want: int) -> bool:
		m.clock = 0.01
		return await _wait_until(func() -> bool: return m.phase == want, 3.0)
	await next_phase.call(TdmMatch.Phase.RESULTS)
	s._haboob_due = -1
	s.start_haboob(Vector2(1, 0), 5.0)
	var warm: bool = await next_phase.call(TdmMatch.Phase.WARMUP)
	check(warm and s.haboob == null and s._haboob_due < 0, "HABOOB: a new match starts with clear air (the one about is gone, none due yet)")
	var cleared := await _wait_until(func() -> bool: return _a.haboob == null, 2.0)
	check(cleared, "HABOOB: and the client's sky is clear too")
	var play: bool = await next_phase.call(TdmMatch.Phase.PLAYING)
	var in_secs: float = float(s._haboob_due - s._tick) / Engine.physics_ticks_per_second
	check(play and s._haboob_due >= 0 and in_secs > s.HABOOB_FROM - 5.0 and in_secs <= s.HABOOB_TO, "HABOOB: play starts the match's haboob, %.0f s ahead (%.0f to %.0f)" % [in_secs, s.HABOOB_FROM, s.HABOOB_TO])
	# It comes with the wind.
	var wind: Vector2 = s._wind_now
	s._haboob_due = s._tick
	var came := await _wait_until(func() -> bool: return s.haboob != null, 2.0)
	check(came and s._haboob_due < 0, "HABOOB: it comes when due, once (nothing more due)")
	if came and wind.length() >= 0.5:
		check(s.haboob.dir.dot(wind.normalized()) > 0.8, "HABOOB: it travels with the wind (wind %s, its way %s)" % [wind.snapped(Vector2.ONE * 0.1), s.haboob.dir.snapped(Vector2.ONE * 0.1)])
	# The next match: another one.
	await next_phase.call(TdmMatch.Phase.RESULTS)
	await next_phase.call(TdmMatch.Phase.WARMUP)
	await next_phase.call(TdmMatch.Phase.PLAYING)
	check(s.haboob == null and s._haboob_due >= 0, "HABOOB: each match has its own (the next one is due)")
	# A mode whose rules switch it off gets none, and its rules are otherwise the same.
	var rules_before: MatchRules = m.rules
	m.rules = rules_before.duplicate()
	m.rules.haboob = false
	await next_phase.call(TdmMatch.Phase.RESULTS)
	await next_phase.call(TdmMatch.Phase.WARMUP)
	await next_phase.call(TdmMatch.Phase.PLAYING)
	check(s._haboob_due < 0 and s.haboob == null and not s._haboob_wanted(), "HABOOB: switched off in the rules: none comes")
	check(m.rules.score_limit == rules_before.score_limit and m.rules.time_limit == rules_before.time_limit and m.rules.team_size == rules_before.team_size, "HABOOB: off, the mode's other rules are as they were")
	m.rules = rules_before
	s.ui_enabled = was_ui


## Where the shooting checks happen: the origin in the town; in a city district a street point
## with a clear 12 m line north-south and 4 m clear either side (the origin there can be inside a
## building or outside the fighting area).
func _find_arena(side: Node) -> Vector3:
	if not side.map is CityMap:
		return Vector3.ZERO
	var space: PhysicsDirectSpaceState3D = side.get_world_3d().direct_space_state
	var clear := func(a: Vector3, b: Vector3) -> bool:
		return space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1)).is_empty()
	for w: Vector3 in (side.map as CityMap).waypoints:
		var o := Vector3(w.x, 1.0, w.z)
		if clear.call(o, o + Vector3(0, 0, 13)) and clear.call(o, o + Vector3(-5, 0, 0)) and clear.call(o, o + Vector3(2.5, 0, 0)) \
				and clear.call(o + Vector3(0, 0, 12), o + Vector3(-4, 0, 0)):
			return Vector3(w.x, 0, w.z)
	return Vector3.ZERO


## Every team spawn point of `map` stands on ground with room for a body.
func _spawn_points_clear(map: String) -> void:
	var side := _make_side("Spawns_" + map, "server", 20000 + randi() % 20000, map)
	await _frames(3)
	await _spawn_points_clear_in(side)
	side.multiplayer.multiplayer_peer.close()
	side.get_parent().queue_free()
	await _frames(2)


func _spawn_points_clear_in(side: Node) -> void:
	var space: PhysicsDirectSpaceState3D = side.get_world_3d().direct_space_state
	var shape := CapsuleShape3D.new()
	shape.radius = 0.35
	shape.height = 1.7
	var bad: PackedStringArray = []
	var spawn_sets: Array = side.TEAM_SPAWNS.get(side.map_name, [])
	if side.map is CityMap:
		spawn_sets = (side.map as CityMap).team_spawns
	for team: Array in spawn_sets:
		for pt: Vector3 in team:
			var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(pt + Vector3.UP * 2.0, pt + Vector3.DOWN * 3.0, 1))
			if down.is_empty() or absf(pt.y - down["position"].y) > 0.7:
				bad.append("%s no ground" % pt)
				continue
			var q := PhysicsShapeQueryParameters3D.new()
			q.shape = shape
			q.collision_mask = 1
			q.transform = Transform3D(Basis(), down["position"] + Vector3.UP * 0.95)
			if not space.intersect_shape(q, 1).is_empty():
				bad.append("%s blocked" % pt)
	check(bad.is_empty(), "%s: every team spawn point is on open ground %s" % [side.map_name, bad])


## The smallest distance between two players on the server.
func _closest_pair() -> float:
	var ps: Array = _server.players.values()
	var best := INF
	for i in ps.size():
		for j in range(i + 1, ps.size()):
			best = minf(best, (ps[i].global_position as Vector3).distance_to(ps[j].global_position))
	return best


func _bot_positions() -> Dictionary:
	var out := {}
	for id in _server.players:
		if id < 0:
			out[id] = (_server.players[id] as Node3D).global_position
	return out


func _a_bot(team: int, skip: Variant = null) -> Variant:
	for id in _server.players:
		var p: Variant = _server.players[id]
		if id < 0 and _server.tdm.team_of(id) == team and p != skip:
			return p
	return null


## Puts `target` 6 m in front of `shooter` on open ground and lets the lag-compensation history
## catch up.
func _place_in_front(shooter: Variant, target: Variant) -> void:
	shooter.global_position = _arena + Vector3(0, shooter.global_position.y, 12)
	target.global_position = _arena + Vector3(0, shooter.global_position.y, 6)
	await _frames(12)


func _shoot(shooter: Variant, target: Variant) -> void:
	var to: Vector3 = (target.global_position + Vector3.UP * 1.2) - shooter.eye_position()
	var d := to.normalized()
	_server._server_shot(shooter, Vector2(atan2(-d.x, -d.z), asin(d.y)), float(_server._tick))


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
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		if side_name == "ClientA" and _use_a > 0:
			f.buttons = NetInput.USE
			_use_a -= 1
		if side_name == "ClientA":
			f.yaw = _yaw_a
			f.move = Vector2(0, -1) if _walk_a else Vector2.ZERO
		return f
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
	print("MATCH TEST " + ("PASS" if _failures.is_empty() else "FAIL"))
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
