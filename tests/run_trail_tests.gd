extends "res://tests/run_match_tests.gd"
## The prints in the sand over the network (Trail, TrailPlay): a server and a client each work out the same
## prints from the same walk; a bot that comes on an enemy's goes after him; the haboob takes them.
##   godot --headless --path . --script res://tests/run_trail_tests.gd


func _open_sand(side: Node, long: float) -> Vector3:
	var c: Variant = side.map
	for ring in 80:
		for a in 24:
			var q := Vector3(cos(a * TAU / 24.0), 0, sin(a * TAU / 24.0)) * (6.0 + ring * 4.0) + Vector3(c._play_centre.x, 0, c._play_centre.y)
			var ok := true
			for k in int(long) + 4:
				for x: float in [-1.5, 0.0, 1.5]:
					if ok and (side.roads.surface_at(q.x + x, q.z - k) != "sand" or c._in_building(Vector2(q.x + x, q.z - k)) or c._in_a_car(Vector2(q.x + x, q.z - k), 1.0)):
						ok = false
			if ok:
				return q
	return Vector3.INF


func _run() -> void:
	var cli: Dictionary = root.get_node("GameState").cli
	cli["team-size"] = "1"
	cli["time"] = "noon"
	cli["bots"] = "0"
	var port := 20000 + randi() % 20000
	_server = _make_side("Server", "server", port, "riyadh")
	await _frames(5)
	_a = _make_side("ClientA", "client", port, "")
	var joined := await _wait_until(func() -> bool: return _a.local_player != null and _a.map != null, 60.0)
	check(joined, "a client joins")
	if not joined:
		_finish()
		return
	_server.bots_passive = true
	_server.bots_oblivious = true
	await _wait_until(func() -> bool: return _server.tdm.phase == TdmMatch.Phase.PLAYING, 12.0)
	var me := _id(_a)
	var p: Variant = _server.players[me]
	var from := _open_sand(_server, 14.0)
	check(from != Vector3.INF, "open sand near the middle (%s)" % from)
	p.global_position = from + Vector3(0, 0.05, 0)
	await _frames(10)
	var ts: Trail = _server.trail_play.trail
	var ta: Trail = _a.trail_play.trail
	_walk_a = true
	await _wait_until(func() -> bool: return p.global_position.distance_to(from) > 9.0, 6.0)
	_walk_a = false
	await _frames(12)
	var mine := func(who: int) -> bool: return who == me
	var a := ts.around(from - Vector3(0, 0, 5), 7.0, mine)
	var b := ta.around(from - Vector3(0, 0, 5), 7.0, mine)
	check(a.size() >= 7, "he leaves prints on the server (%d in 9 m)" % a.size())
	check(b.size() >= 7 and absi(a.size() - b.size()) <= 3, "and on the client (%d)" % b.size())
	var r := ta.read(from - Vector3(0, 0, 5), 1.6, mine)
	check(not r.is_empty() and absf(wrapf(float(r["way"]), -PI, PI)) < 0.2, "pointing the way he went")
	check(ta.read(from - Vector3(0, 0, 5), 1.6, _a.trail_play._tells).is_empty(), "his own tell him nothing")
	# A bot of the other side comes on them.
	var foe := 0
	for id: int in _server._bots:
		if _server.tdm.enemies(id, me):
			foe = id
	if foe != 0:
		var brain: Variant = _server._bots[foe]
		brain.skill = 1.0
		var went := false
		p.global_position = from + Vector3(30, 0.05, 0)
		for i in 40:
			brain.body.global_position = from + Vector3(1.0, 0.05, -3.0)
			_server.trail_play._bot_next.clear()
			# (At ease, whatever it was at a moment ago.)
			brain.state = 0
			brain._visible = false
			brain.last_known = Vector3.ZERO
			_server.trail_play.bot_reads(foe, brain)
			if brain.last_known.z < from.z - 8.0:
				went = true
				break
			await _frames(2)
		check(went, "a bot that comes on them goes the way they went")
	else:
		check(false, "a bot on the other side")
	# The haboob.
	var n := ts.count
	ts.tick(5.0, 12.0, 1.0)
	check(n > 0 and ts.count == 0, "the haboob leaves nothing (%d before)" % n)
	_server.tdm.rules.trails = false
	check(not _server.trail_play.on(), "and a mode can do without them")
	_finish()

