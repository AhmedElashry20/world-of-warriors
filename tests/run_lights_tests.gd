extends "res://tests/run_match_tests.gd"
## The city's lamps and power over the network (CityLights): a server and two clients in one process on
## a city by night. A round on the server puts a lamp out for everyone; a player at a power box cuts his
## quarter; one who joins late finds it as it is; a new match starts whole.
##   godot --headless --path . --script res://tests/run_lights_tests.gd


func _run() -> void:
	var cli: Dictionary = root.get_node("GameState").cli
	cli["team-size"] = "2"
	cli["time"] = "night"
	cli["bots"] = "0"
	var port := 20000 + randi() % 20000
	_server = _make_side("Server", "server", port, "dubai")
	await _frames(5)
	_a = _make_side("ClientA", "client", port, "")
	var joined := await _wait_until(func() -> bool: return _a.local_player != null and _a.city_lights() != null, 60.0)
	check(joined and _server.city_lights() != null, "a city by night has its lamps on the server and on the client")
	if not joined:
		_finish()
		return
	var ls: CityLights = _server.city_lights()
	var la: CityLights = _a.city_lights()
	check(ls.spots == la.spots and ls.boxes == la.boxes, "the same lamps and boxes on both (%d)" % ls.spots.size())
	# A round through a lamp's glass.
	var at := ls.spots[0]
	var from := at + Vector3(0, -3.0, 6.0)
	_server._lights_hit(from, (at - from).normalized(), 40.0)
	check(ls.broken[0] == 1, "shot out on the server")
	check(await _wait_until(func() -> bool: return la.broken[0] == 1, 3.0), "and on the client")
	# A grenade under another.
	var n := 5
	_server._blast(ls.spots[n] - Vector3(0, 2.0, 0), 0)
	check(await _wait_until(func() -> bool: return ls.broken[n] == 1 and la.broken[n] == 1, 3.0), "a blast takes the lamp over it")
	# At a power box, the use button.
	await _wait_until(func() -> bool: return _server.tdm.phase == TdmMatch.Phase.PLAYING, 12.0)
	var q := 1
	var box: Array = ls.boxes[q]
	var pa: Variant = _server.players[_id(_a)]
	pa.global_position = (box[0] as Vector3) + Vector3(box[1].x, 0, box[1].y) * 0.9 - Vector3(0, 1.3, 0)
	await _frames(8)
	_use_a = 3
	check(await _wait_until(func() -> bool: return not ls.power[q] and not la.power[q], 3.0), "a player at the box cuts his quarter's power, for everyone")
	check(ls.power[0] and ls.power[2] and ls.power[3], "his quarter's and no other's")
	check(_server.lit_share(pa) < 0.7, "a bot sees him from less far there (%.2f)" % _server.lit_share(pa))
	_server._heard_shot(pa)
	check(_server.lit_share(pa) > 1.4, "until he fires (%.2f)" % _server.lit_share(pa))
	# One who joins now.
	_b = _make_side("ClientB", "client", port, "")
	var in_too := await _wait_until(func() -> bool: return _b.local_player != null and _b.city_lights() != null, 60.0)
	check(in_too and await _wait_until(func() -> bool: return _b.city_lights().broken == ls.broken and _b.city_lights().power == ls.power, 4.0), "one who joins late finds the lamps out and the quarter dark")
	# Its time over, the power comes back.
	ls.left[q] = 0.05
	check(await _wait_until(func() -> bool: return ls.power[q] and la.power[q], 3.0), "the power comes back by itself")
	# A new match.
	_server._lights_restore()
	check(ls.is_whole() and await _wait_until(func() -> bool: return la.is_whole(), 3.0), "a new match: every lamp whole")
	# Switched off by the mode's rules: no lamp breaks.
	_server.tdm.rules.lights = false
	_server._lights_hit(from, (at - from).normalized(), 40.0)
	check(ls.broken[0] == 0 and _server.lit_share(pa) == 1.0, "switched off, a lamp is only a lamp")
	_finish()
