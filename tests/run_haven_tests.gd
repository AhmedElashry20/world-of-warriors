extends "res://tests/run_match_tests.gd"
## The houses that shelter the hurt, over the network (Havens, HavenPlay): a server, two clients and a
## bot in one process. One who is hurt knocks and is taken in; nothing reaches him there; he heals and
## leaves by the door he turns to; the house's lantern is out for everyone, one who joins late too.
##   godot --headless --path . --script res://tests/run_haven_tests.gd


func _run() -> void:
	var cli: Dictionary = root.get_node("GameState").cli
	cli["team-size"] = "2"
	cli["time"] = "noon"
	cli["bots"] = "0"
	var port := 20000 + randi() % 20000
	_server = _make_side("Server", "server", port, "riyadh")
	await _frames(5)
	_a = _make_side("ClientA", "client", port, "")
	var joined := await _wait_until(func() -> bool: return _a.local_player != null and _a.havens() != null, 60.0)
	check(joined and _server.havens() != null, "a city has its guest houses on the server and on the client")
	if not joined:
		_finish()
		return
	_server.bots_passive = true
	_server.bots_oblivious = true
	var hs: Havens = _server.havens()
	var ha: Havens = _a.havens()
	check(hs.houses == ha.houses, "the same ones (%d)" % hs.houses.size())
	await _wait_until(func() -> bool: return _server.tdm.phase == TdmMatch.Phase.PLAYING, 12.0)
	var me := _id(_a)
	var p: Variant = _server.players[me]
	var at_door := func(i: int, off := 0.8) -> Vector3:
		var s := hs.step_of(i, 0, off)
		return Vector3(s.x, 0.1, s.y)
	# Whole, there is no knocking.
	p.global_position = at_door.call(0)
	await _frames(8)
	check(not _server.haven_play.knock(p) and _a.use_context() != "haven", "one who is not hurt is not taken in")
	# Hurt, the use button knocks.
	p.hp = 30.0
	p.leg_wound = true
	await _wait_until(func() -> bool: return _a.use_context() == "haven", 3.0)
	check(_a.use_context() == "haven", "hurt, the use button says so")
	_use_a = 3
	check(await _wait_until(func() -> bool: return hs.knocks.has(me), 2.0), "he knocks")
	check(await _wait_until(func() -> bool: return p.haven_left > 0.0, 4.0), "and is taken in")
	check(not p.leg_wound and hs.used[0] == 1, "his leg bound, the lantern out")
	check(await _wait_until(func() -> bool: return _a.local_player.haven_left > 0.0 and ha.used[0] == 1 and _a.haven_play.mine == 0, 3.0), "his own client knows, and that the house is taken")
	# No one touches him there.
	var hp: float = p.hp
	_server._damage(-99, null, p, 80.0, true, "carbine")
	check(p.alive and p.hp >= hp, "a hit does nothing to a guest")
	_server._blast(p.global_position + Vector3(0, 0.5, 0), 0)
	check(p.alive and p.hp >= hp, "nor a grenade at the door")
	check(_server._bullet_best(load("res://scenes/range/net_player.gd").new(), p.global_position + Vector3(0, 1.2, -4), Vector3(0, 0, 1), 20.0, float(_server._tick)).get("player") != p, "nor is he there to be hit")
	# He heals, and his own client works out the same.
	await _frames(60)
	check(p.hp > hp + 4.0, "he heals (%.0f to %.0f)" % [hp, p.hp])
	check(absf(_a.local_player.hp - p.hp) < 4.0, "on his own screen too (%.0f)" % _a.local_player.hp)
	# He turns to the other door and asks to go.
	await _wait_until(func() -> bool: return Havens.STAY - p.haven_left > Havens.LEAST + 0.2, 4.0)
	var back: Vector2 = hs.houses[0][1][1]
	_yaw_a = atan2(-back.x, -back.y)
	await _frames(8)
	_use_a = 3
	check(await _wait_until(func() -> bool: return p.haven_left <= 0.0, 3.0), "he goes when he asks to")
	var s1 := hs.step_of(0, 1)
	check(Vector2(p.global_position.x, p.global_position.z).distance_to(s1) < 1.5, "by the door he turned to (%.1f m from it)" % Vector2(p.global_position.x, p.global_position.z).distance_to(s1))
	check(await _wait_until(func() -> bool: return _a.local_player.haven_left <= 0.0 and _a.local_player.global_position.distance_to(p.global_position) < 1.0, 3.0), "his client finds him there")
	_server._damage(-99, null, p, 5.0, false, "carbine")
	var after: float = p.hp
	check(after < Havens.HEALED, "out of the house he can be hurt again (%.0f)" % after)
	# Not the same house, nor another at once.
	p.hp = 20.0
	p.global_position = at_door.call(0)
	check(not _server.haven_play.knock(p), "the same house takes no one else this match")
	p.global_position = at_door.call(1)
	check(not _server.haven_play.knock(p), "nor another house him so soon")
	# One knocked down is taken in and stands again; walking off gives the knock up.
	hs._rests.clear()
	check(_server.haven_play.knock(p), "rested, he may knock again")
	p.global_position = at_door.call(1, 5.0)
	await _frames(10)
	check(not hs.knocks.has(me) and hs.used[1] == 0, "walking off gives it up")
	p.global_position = at_door.call(1)
	p.knocked = true
	check(_server.haven_play.knock(p) and await _wait_until(func() -> bool: return p.haven_left > 0.0, 4.0) and not p.knocked, "one who is down is taken in, and stands again")
	# Left alone he goes at the end of the stay.
	p.haven_left = 0.6
	check(await _wait_until(func() -> bool: return p.haven_left <= 0.0, 3.0), "the stay ends by itself")
	# One who joins now.
	_b = _make_side("ClientB", "client", port, "")
	var in_too := await _wait_until(func() -> bool: return _b.local_player != null and _b.havens() != null, 60.0)
	check(in_too and await _wait_until(func() -> bool: return _b.havens().used == hs.used, 4.0), "one who joins late finds the same lanterns out")
	# A bot, hurt, with nothing to bind itself with and no one in sight, finds its own way to one.
	var bots: Array = _server._bots.keys()
	check(not bots.is_empty(), "a bot fills the team")
	if not bots.is_empty():
		var b: Variant = _server.players[bots[0]]
		for i in bots.size():
			b = _server.players[bots[i]] if _server.players[bots[i]].alive else b
		b.loadout.bandages = 0
		b.loadout.kits = 0
		b.loadout.syringes = 0
		b.loadout.pills = 0
		b.hp = 30.0
		var way := 0.0
		for off: float in [6.0, 8.0, 10.0, 12.0, 14.0]:
			var t := hs.step_of(3, 0, off)
			if _server.map._in_building(t):
				break
			way = off
		b.global_position = at_door.call(3, way)
		_server.bots_passive = false
		check(await _wait_until(func() -> bool: return b.haven_left > 0.0, 14.0), "a hurt bot %.0f m off comes and knocks (%.1f m from the door, hp %.0f, state %d)" % [way,
			Vector2(b.global_position.x, b.global_position.z).distance_to(hs.step_of(3, 0)), b.hp, _server._bots[b.peer_id].state])
		check(hs.used[3] == 1, "and its house is taken")
		check(await _wait_until(func() -> bool: return b.haven_left <= 0.0, 14.0) and b.alive, "it goes on after its stay (hp %.0f)" % b.hp)
	# A new match; a mode without them.
	_server._havens_restore()
	check(hs.is_whole() and await _wait_until(func() -> bool: return ha.is_whole(), 3.0), "a new match: every lantern lit")
	_server.tdm.rules.havens = false
	p.hp = 20.0
	p.global_position = at_door.call(2)
	check(not _server.haven_play.knock(p) and _server.havens() == null, "switched off, a door is only a door")
	_finish()
