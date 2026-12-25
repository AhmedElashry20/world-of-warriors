extends "res://tests/run_match_tests.gd"
## Night falling on a match over the network (Nightfall): it begins by itself a while into a match that started at
## sunset, on the server and the client together; the lamps come on quarter by quarter; the rules see night;
## a new match has the sunset again.
##   godot --headless --path . --script res://tests/run_nightfall_tests.gd


func _run() -> void:
	var cli: Dictionary = root.get_node("GameState").cli
	cli["team-size"] = "1"
	cli["time"] = "sunset"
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
	await _frames(30)
	check(_server.nightfall.t < 0.0 and _server.time_of_day == "sunset" and _server.city_lights() == null, "it begins at sunset")
	_server.tdm.clock = _server.tdm.rules.time_limit - 200.0
	check(await _wait_until(func() -> bool: return _server.nightfall.t >= 0.0 and _a.nightfall.t >= 0.0, 4.0), "a while in, the sun goes down for both")
	_server.nightfall.t = 49.0
	_a.nightfall.t = 49.0
	check(await _wait_until(func() -> bool: return _server.nightfall.turned and _a.nightfall.turned, 5.0), "and is gone")
	check(_server.time_of_day == "night" and _a.time_of_day == "night" and _server.map.night and _a.map.night, "it is night for the rules and the map, on both")
	var l: Variant = _server.city_lights()
	check(l != null and l.power.count(true) < 4, "the lamps are not all on at once")
	check(await _wait_until(func() -> bool: return l.power.count(true) == 4 and _a.city_lights().power.count(true) == 4, 12.0), "then every quarter's are, for both")
	_b = _make_side("ClientB", "client", port, "")
	var in_too := await _wait_until(func() -> bool: return _b.local_player != null and _b.map != null, 60.0)
	check(in_too and _b.time_of_day == "night" and _b.map.night, "one who joins now comes into the night")
	_server.tell_nightfall(-1.0)
	check(await _wait_until(func() -> bool: return _a.time_of_day == "sunset" and _b.time_of_day == "sunset" and not _a.map.night, 3.0) and _server.time_of_day == "sunset", "a new match has the sunset again")
	check(_server.city_lights() == null, "with no lamps lit")
	_server.tdm.rules.nightfall = false
	await _frames(20)
	check(not _server.nightfall.may(), "and a mode can do without it")
	_finish()
