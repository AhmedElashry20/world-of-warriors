extends SceneTree
## The control point (the owner's mode, "cp") over the network: a server and a client over ENet in
## one process, on Riyadh (or `-- <map>`). Play starts with one zone at the district's landmark
## (Riyadh: before Masmak fort's gate, never a mosque), seen by the client with its name; the client's player
## alone in it earns the team a point a second; an enemy in it too contests it; it never moves on;
## bots make their way to it.
##   godot --headless --path . --script res://tests/run_cp_tests.gd [-- <map> [<war chapter>]]

const RANGE := "res://scenes/range/range.tscn"

var _failures: PackedStringArray = []
var _checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var port := 20000 + randi() % 20000
	var args := OS.get_cmdline_user_args()
	var map := args[0] if not args.is_empty() else "riyadh"
	# (`-- <map> <chapter>`: a chapter of the war on it, fought at that chapter's place.)
	var chapter := int(args[1]) if args.size() > 1 else 0
	if chapter > 0:
		(root.get_node("GameState").cli as Dictionary)["war-chapter"] = str(chapter)
	var server := _make_side("Server", "server", port, map)
	await _frames(5)
	var client := _make_side("Client", "client", port, map)
	var m: TdmMatch = server.tdm
	var playing := await _wait_until(func() -> bool:
		return client.local_player != null and m.phase == TdmMatch.Phase.PLAYING and server.hardpoint != null, 70.0)
	check(playing, "a control-point match starts with a zone")
	if not playing:
		_finish()
		return
	# Under a rainy night (the server's choice): the client is told, and its rain falls, its
	# shaders are wet and the lamps' light lies on its streets; the server draws none of it.
	var c_city: CityMap = client.map
	var drops: int = client.rain.drops if client.rain else 0
	check(client.time_of_day == "night_rain" and drops > 0 and c_city.wet_glows > 10 and server.rain == null,
		"a rainy night on the server is the client's: %d drops round its view, a streak under each of %d lamps" % [drops, c_city.wet_glows])
	# Arrived, the view faces the open street, not a wall a metre off (the owner's phone, Jeddah).
	await _frames(3)
	var me_c: Node3D = client.local_player
	var eye: Vector3 = me_c.global_position + Vector3(0.0, 1.6, 0.0)
	var yaw: float = client._look_yaw
	var face_q := PhysicsRayQueryParameters3D.create(eye, eye + Vector3(-sin(yaw), 0.0, -cos(yaw)) * 40.0, 1)
	face_q.exclude = [me_c.get_rid()]
	var face_hit: Dictionary = client.get_world_3d().direct_space_state.intersect_ray(face_q)
	var open: float = 40.0 if face_hit.is_empty() else eye.distance_to(face_hit["position"])
	check(open >= 12.0, "arrived, the view looks down an open way (%.0f m clear)" % open)
	var lm: Dictionary = server.landmark()
	var zone: Vector2 = server.hardpoint.position()
	check(server.hardpoint.places.size() == 1 and zone.is_equal_approx(lm["pos"]), "one zone, at the landmark: %s / %s (%.0f, %.0f)" % [lm["ar"], lm["en"], zone.x, zone.y])
	if chapter > 1:
		var first: Vector2 = server.map._landmarks[0]["pos"]
		check(zone.distance_to(first) >= CityMap.LANDMARK_APART_SHORT, "chapter %d is fought away from chapter 1's place (%.0f m)" % [chapter, zone.distance_to(first)])
	elif map == "riyadh":
		check(String(lm["ar"]).contains("المصمك"), "on Riyadh the landmark is Masmak fort (%s)" % lm["ar"])
	var bad := false
	for word in ["مسجد", "جامع", "mosque"]:
		bad = bad or (String(lm["ar"]) + String(lm["en"])).to_lower().contains(word)
	check(not bad, "the landmark is not a mosque")
	var sp: Array = server._cp_spawns()
	# (The town is small: its own spawns at its gates are 70 m from the square.)
	if server.map is CityMap:
		var city: CityMap = server.map
		var goal := Vector3(zone.x, 0.1, zone.y)
		var mean := [0.0, 0.0]
		var longest := 0.0
		for t in 2:
			for q: Vector3 in sp[t]:
				var wl := city.walk_length(q, goal)
				mean[t] += wl / maxf((sp[t] as Array).size(), 1.0)
				longest = maxf(longest, wl)
		if lm.get("balanced", false):
			check(sp[0].size() >= 3 and sp[1].size() >= 3 and longest < CityMap.LANDMARK_WALK and absf(mean[0] - mean[1]) < 30.0, "each team spawns near it, on its own side, as long a walk (%d and %d places, %.0f and %.0f m on average, the longest %.0f m)" % [sp[0].size(), sp[1].size(), mean[0], mean[1], longest])
		else:
			var far := 0.0
			for t in 2:
				for q: Vector3 in sp[t]:
					far = maxf(far, Vector2(q.x, q.z).distance_to(zone))
			check(sp[0].size() >= 3 and sp[1].size() >= 3 and far < CityMap.LANDMARK_FAR, "no even split by the walk: each team spawns near it on its side as the crow flies (%d and %d places, the furthest %.0f m; %.0f and %.0f m' walk on average)" % [sp[0].size(), sp[1].size(), far, mean[0], mean[1]])
	var synced := await _wait_until(func() -> bool: return client.hardpoint != null and client.hardpoint.position().is_equal_approx(zone), 2.0)
	check(synced and client.tdm.limit() == server.HP_LIMIT and String(client.landmark()["ar"]) == String(lm["ar"]), "the client has the zone, the limit (%d) and the landmark's name" % client.tdm.limit())
	# Keep everyone else out of the zone: the checks measure one player holding it.
	var me: Node = server.players[client.multiplayer.get_unique_id()]
	var team := m.team_of(me.peer_id)
	var keep_out := func() -> void:
		for id in server.players:
			if id != me.peer_id:
				var o: Node = server.players[id]
				if Vector2(o.global_position.x, o.global_position.z).distance_to(zone) < Hardpoint.RADIUS + 2.0:
					o.global_position = server._team_spawn(m.team_of(id))
	var start: int = m.scores[team]
	var held := await _wait_until(func() -> bool:
		keep_out.call()
		me.global_position = Vector3(zone.x, 0.1, zone.y)
		return m.scores[team] >= start + 4, 7.0)
	check(held, "alone in the zone, the team earns a point a second (%d -> %d)" % [start, m.scores[team]])
	var seen := await _wait_until(func() -> bool: return client.hardpoint.holder == team, 2.0)
	check(seen, "the client sees it held by its team")
	# An enemy steps in: contested, nobody earns.
	var foe_id: int = server.players.keys().filter(func(i: int) -> bool: return m.team_of(i) != team)[0]
	var foe: Node = server.players[foe_id]
	if not foe.alive:
		foe.respawn(server._team_spawn(m.team_of(foe_id)))
	await _wait_until(func() -> bool:
		me.global_position = Vector3(zone.x, 0.1, zone.y)
		foe.global_position = Vector3(zone.x + 1.0, 0.1, zone.y)
		return server.hardpoint.holder == Hardpoint.CONTESTED, 2.0)
	var frozen: int = m.scores[team]
	var their: int = m.scores[1 - team]
	await _wait_until(func() -> bool:
		me.global_position = Vector3(zone.x, 0.1, zone.y)
		foe.global_position = Vector3(zone.x + 1.0, 0.1, zone.y)
		return false, 3.0)
	check(server.hardpoint.holder == Hardpoint.CONTESTED and m.scores[team] == frozen and m.scores[1 - team] == their, "with an enemy in it too it is contested: nobody earns")
	# It stays where it is (a Hardpoint zone would have moved on by now).
	await _seconds(1.0)
	check(server.hardpoint.position().is_equal_approx(zone) and client.hardpoint.position().is_equal_approx(zone) and server.hardpoint.index == 0, "it never moves on")
	# No one goes into the mosques (the owner, Nov 22): the client's player put on a mosque's roof in
	# the fighting area (as from the next roof, or by parachute) is put down by the server in the
	# street outside it, the client sees itself there, and is told why.
	if server.map is CityMap:
		var city: CityMap = server.map
		var area: Rect2 = server.fight_area().grow(-10.0)
		var roof := Vector3.INF
		# (Any point of a footprint inside the area: Riyadh's great mosque stands across its edge.)
		for poly: PackedVector2Array in city.no_combat:
			var tri := Geometry2D.triangulate_polygon(poly)
			for k in range(0, tri.size() - 2, 3):
				var inner := (poly[tri[k]] + poly[tri[k + 1]] + poly[tri[k + 2]]) / 3.0
				if not area.has_point(inner):
					continue
				var hit: Dictionary = server.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(inner.x, 300.0, inner.y), Vector3(inner.x, -1.0, inner.y), 1))
				if not hit.is_empty() and (hit["position"] as Vector3).y > 2.0:
					roof = (hit["position"] as Vector3) + Vector3(0, 0.3, 0)
					break
			if roof != Vector3.INF:
				break
		check(roof != Vector3.INF, "a mosque with its roof in the fighting area to try (%s)" % roof)
		if roof != Vector3.INF:
			var told := [false]
			client.mosque_closed.connect(func() -> void: told[0] = true)
			var before: int = server.kept_out
			# (Put up there once and left to settle: held in the air every frame it never stands, and
			# since Dec 12, Riyadh fighting 800 m across, the first roof found is a mosque's dome.)
			me.global_position = roof
			me.velocity = Vector3.ZERO
			var put := await _wait_until(func() -> bool: return server.kept_out > before, 8.0)
			await _seconds(0.5)
			var at: Vector3 = me.global_position
			check(put and not city.in_no_combat(at) and at.y < 0.5, "a player on a mosque's roof (%.1f m up) is put down in the street outside it (%s, %.1f m up)" % [roof.y, Vector2(at.x, at.z).snapped(Vector2.ONE * 0.1), at.y])
			var seen_down := await _wait_until(func() -> bool:
				var lp: Vector3 = client.local_player.global_position
				return not city.in_no_combat(lp) and lp.y < 0.5 and Vector2(lp.x, lp.z).distance_to(Vector2(at.x, at.z)) < 1.0, 2.0)
			check(seen_down, "the client sees itself there too (%s)" % client.local_player.global_position.snapped(Vector3.ONE * 0.1))
			var heard := await _wait_until(func() -> bool: return told[0], 2.0)
			check(heard, "and the client is told why (no one goes into the mosques)")
	# The bots go for it (holding their fire: this measures where they go). 60 s with spawns as long
	# a walk away on both sides; 90 s without (Masmak: a team walks round the fort, about 200 m).
	me.global_position = server._team_spawn(team)
	foe.global_position = server._team_spawn(m.team_of(foe_id))
	server.bots_passive = false
	server.bots_hold_fire = true
	# (Two held-fire teams that meet fight on and nobody dies: a bot with an objective runs for it
	# under fire, and breaks a close stand-off off after a few seconds, so they still get there.)
	# (The time allowed grows with the walk: a modern district's landmark, a tower at its edge,
	# is 400 m from a spawn; the old quarters' are 100-200 m. Twice the walk at a run, and more.)
	var walk := 0.0
	for t in 2:
		var spawn_at: Vector3 = server._team_spawn(t)
		# Along the streets (Al-Olaya's big blocks: 106 m as the crow flies, a long way round).
		var way: Array = (server.map as CityMap).route(spawn_at, Vector3(zone.x, 0.0, zone.y)) if server.map is CityMap else []
		var length := 0.0
		var prev := spawn_at
		for q: Vector3 in way:
			length += prev.distance_to(q)
			prev = q
		walk = maxf(walk, maxf(length, Vector2(spawn_at.x, spawn_at.z).distance_to(zone)))
	var allowed := maxf(60.0 if lm.get("balanced", true) else 90.0, walk * 2.0 / 3.6 + 30.0)
	var reached := await _wait_until(func() -> bool:
		for id in server.players:
			var o: Node = server.players[id]
			if id < 0 and o.alive and Vector2(o.global_position.x, o.global_position.z).distance_to(zone) < Hardpoint.RADIUS:
				return true
		return false, allowed)
	var nearest := INF
	for id in server.players:
		if id < 0:
			nearest = minf(nearest, Vector2(server.players[id].global_position.x, server.players[id].global_position.z).distance_to(zone))
	check(reached, "bots make their way to the landmark (nearest bot %.0f m; %.0f s allowed for a %.0f m walk)" % [nearest, allowed, walk])
	if not reached:
		for id in server.players:
			if id < 0:
				var bp: Vector3 = server.players[id].global_position
				var post := INF
				if server.map is CityMap:
					for q: Vector2 in (server.map as CityMap).canopy_posts:
						post = minf(post, q.distance_to(Vector2(bp.x, bp.z)))
				print("    bot %d at (%.1f, %.1f), %.0f m off, alive %s, nearest canopy post %.1f m" % [id, bp.x, bp.z, Vector2(bp.x, bp.z).distance_to(zone), server.players[id].alive, post])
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
	r.match_mode = "cp"
	if mode == "server":
		r.time_of_day = "night_rain"
	r.ui_enabled = false
	# Quiet bots: the checks measure the zone, not a firefight.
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
	print("CP TEST " + ("PASS" if _failures.is_empty() else "FAIL"))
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
