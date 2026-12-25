extends "res://tests/run_match_tests.gd"
## The city's pigeons over the network (Flocks, FlockPlay): a server and a client have the same flocks; one who
## runs into one puts it up for both, one who crouches by does not; an enemy bot in sight comes to look; a shot
## puts them up; by night there are none.
##   godot --headless --path . --script res://tests/run_flock_tests.gd


func _run() -> void:
	var cli: Dictionary = root.get_node("GameState").cli
	cli["team-size"] = "1"
	cli["time"] = "noon"
	cli["bots"] = "0"
	var port := 20000 + randi() % 20000
	_server = _make_side("Server", "server", port, "damascus")
	await _frames(5)
	_a = _make_side("ClientA", "client", port, "")
	var joined := await _wait_until(func() -> bool: return _a.local_player != null and _a.map != null, 60.0)
	check(joined, "a client joins")
	if not joined:
		_finish()
		return
	_server.bots_passive = true
	_server.bots_oblivious = true
	var t0 := Time.get_ticks_msec()
	var fs: Flocks = _server.flock_play.flocks()
	print("  flocks chosen in %d ms" % (Time.get_ticks_msec() - t0))
	var fa: Flocks = _a.flock_play.flocks()
	check(fs != null and fs.places.size() >= 6, "a city has its flocks (%d)" % (fs.places.size() if fs else 0))
	check(fa != null and fa.places == fs.places, "the client the same ones")
	await _wait_until(func() -> bool: return _server.tdm.phase == TdmMatch.Phase.PLAYING, 12.0)
	var p: Variant = _server.players[_id(_a)]
	fs.settle()
	var at: Vector2 = fs.places[0][0]
	p.global_position = Vector3(at.x, 0.1, at.y)
	p.velocity = Vector3.ZERO
	await _frames(30)
	check(fs.can_rise(0), "someone standing there leaves them be")
	var foe := 0
	for id: int in _server._bots:
		if _server.tdm.enemies(id, _id(_a)):
			foe = id
	if foe != 0:
		var brain: Variant = _server._bots[foe]
		brain.skill = 2.0
		brain.body.global_position = Vector3(at.x + 30.0, 0.1, at.y)
		brain.state = 0
	_walk_a = true
	check(await _wait_until(func() -> bool: return not fs.down(0), 4.0), "running, he puts them up")
	check(await _wait_until(func() -> bool: return not fa.down(0), 3.0), "and the client sees them go")
	_walk_a = false
	if foe != 0:
		check(_server._bots[foe].last_known.distance_to(Vector3(at.x, 0.0, at.y)) < 1.0, "an enemy bot that sees it comes to look")
	_server.flock_play.clear()
	check(fs.can_rise(0), "a new match: on the ground")
	var other := 1
	_server.flock_play.bang(Vector3(fs.places[other][0].x + 20.0, 1.0, fs.places[other][0].y), Flocks.SHOT)
	check(not fs.down(other) and await _wait_until(func() -> bool: return not fa.down(other), 3.0), "a shot puts them up for both")
	# The radios by the doors (Radios), in the same city.
	var rs: Variant = _server.radios()
	var ra: Variant = _a.radios()
	check(rs != null and rs.places.size() >= 2 and ra.places == rs.places, "the same radios for both (%d)" % rs.places.size())
	var set_at: Vector3 = rs.places[0][0]
	var set_out := Vector3(rs.places[0][1].x, 0.0, rs.places[0][1].y)
	_server._lights_hit(set_at + set_out * 6.0, -set_out, 6.2)
	check(rs.broken[0] == 1 and await _wait_until(func() -> bool: return _a.radios().broken[0] == 1, 3.0), "a round through one silences it for both")
	_server.tdm.rules.flocks = false
	check(_server.flock_play.flocks() == null, "and a mode can do without them")
	_server.tdm.rules.flocks = true
	var was: String = _server.time_of_day
	_server.time_of_day = "night"
	check(_server.flock_play.flocks() == null, "none by night")
	_server.time_of_day = was
	_finish()
