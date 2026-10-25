extends SceneTree
## Fire modes (Call of Duty Mobile's "simple" fire): a server and a client over ENet in one
## process, on the town. With simple fire on, the client's trigger pulls itself while its
## crosshair is on an enemy, and the server's bullets hurt that enemy; it does not with the
## crosshair off to the side, on a teammate, or on an enemy behind a wall, nor with the mode off.
##   godot --headless --path . --script res://tests/run_fire_mode_tests.gd

const RANGE := "res://scenes/range/range.tscn"

var _failures: PackedStringArray = []
var _checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var port := 20000 + randi() % 20000
	# (The autoload by path: this script is compiled before the autoloads exist.)
	var settings: Node = root.get_node("Settings")
	var server := _make_side("Server", "server", port)
	await _frames(5)
	var client := _make_side("Client", "client", port)
	var m: TdmMatch = server.tdm
	var playing := await _wait_until(func() -> bool:
		return client.local_player != null and m.phase == TdmMatch.Phase.PLAYING, 70.0)
	check(playing, "a team match starts")
	if not playing:
		_finish()
		return
	var my_id: int = client.multiplayer.get_unique_id()
	var me: Node = server.players[my_id]
	var team := m.team_of(my_id)
	var foe: Node = server.players[server.players.keys().filter(func(i: int) -> bool: return m.team_of(i) != team)[0]]
	var mate_ids: Array = server.players.keys().filter(func(i: int) -> bool: return i != my_id and m.team_of(i) == team)
	# Everyone else well out of the way; the player in the square, the foe 10 m north of it.
	var spot := Vector3(0, me.global_position.y, 6)
	var park := func() -> void:
		for id in server.players:
			var p: Node = server.players[id]
			if p != me and p != foe:
				p.global_position = Vector3(60 + id % 7, p.global_position.y, 60)
	var hold := func(at: Vector3) -> void:
		park.call()
		me.global_position = spot
		me.velocity = Vector3.ZERO
		foe.global_position = at
		foe.velocity = Vector3.ZERO
		if not foe.alive:
			foe.respawn(at)
	var foe_at := Vector3(0, foe.global_position.y, -4)
	await _hold_for(hold, foe_at, 0.6)
	client._look_yaw = 0.0
	client._look_pitch = -0.02
	settings.touch_fire_mode = 1
	check(client.crosshair_on_enemy(), "the crosshair on an enemy 10 m ahead counts as on target")
	check(client.auto_trigger(0) & NetInput.FIRE, "simple fire pulls the trigger then")
	# The client plays with simple fire, the aim held on the foe (aiming down the sights: from the
	# hip the first rounds can spread past a body 10 m off, and then the recoil, which a player's
	# view follows but this fixed aim does not, carries the rest over its head): the server's
	# bullets hurt it.
	var hp0: float = foe.hp
	client.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = client._look_yaw
		f.pitch = client._look_pitch
		f.buttons = client.auto_trigger(NetInput.AIM)
		return f
	var hurt := await _wait_until(func() -> bool:
		hold.call(foe_at)
		return foe.hp < hp0 or not foe.alive, 3.0)
	check(hurt, "and the server's bullets hit the enemy (hp %.0f -> %.0f)" % [hp0, foe.hp])
	client.input_source = func() -> NetInput: return NetInput.new()
	await _hold_for(hold, foe_at, 0.4)
	# The weapon kicked 8 degrees up (a long burst): the crosshair on screen is over the head now,
	# and it stops firing.
	var gun: WeaponSim = client.local_player.weapon
	gun.recoil = Vector2(8.0, 0.0)
	check(not client.crosshair_on_enemy(), "with the recoil carrying the crosshair over the head it stops firing")
	gun.recoil = Vector2.ZERO
	# Looking 40 degrees to the side: nothing.
	client._look_yaw = deg_to_rad(40.0)
	check(not client.crosshair_on_enemy() and client.auto_trigger(0) == 0, "with the crosshair off to the side it does not fire")
	client._look_yaw = 0.0
	# The mode off: the trigger is the player's.
	settings.touch_fire_mode = 0
	check(client.auto_trigger(0) == 0, "with the fire button mode it never fires by itself")
	settings.touch_fire_mode = 1
	# A teammate where the foe was: nothing.
	if not mate_ids.is_empty():
		var mate: Node = server.players[mate_ids[0]]
		foe_at = Vector3(60, spot.y, 70)
		var mate_hold := func(_at: Vector3) -> void:
			hold.call(foe_at)
			mate.global_position = Vector3(0, mate.global_position.y, -4)
			mate.velocity = Vector3.ZERO
		await _hold_for(mate_hold, Vector3.ZERO, 0.6)
		check(not client.crosshair_on_enemy(), "a teammate under the crosshair is not a target")
	# An enemy behind a wall: from the spot, the nearest wall within 30 m in some direction, the
	# foe 2 m beyond it, the crosshair on it.
	var space: PhysicsDirectSpaceState3D = client.get_world_3d().direct_space_state
	var eye: Vector3 = spot + Vector3(0, 1.6, 0)
	var found := false
	for k in 36:
		var yaw := k * TAU / 36.0
		var dir := Hitscan.direction(yaw, 0.0)
		var r := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, eye + dir * 30.0, 1))
		if r.is_empty():
			continue
		# Past the wall where there is room to stand (a building is solid inside).
		var behind := Vector3.INF
		for ext in [1.5, 3.0, 5.0, 8.0, 12.0, 16.0]:
			var q: Vector3 = (r["position"] as Vector3) + dir * ext
			var pq := PhysicsPointQueryParameters3D.new()
			pq.position = Vector3(q.x, spot.y + 1.0, q.z)
			pq.collision_mask = 1
			if space.intersect_point(pq).is_empty():
				behind = q
				break
		if behind == Vector3.INF:
			continue
		# (On the square's ground: a body parked off the map may have fallen.)
		await _hold_for(hold, Vector3(behind.x, spot.y, behind.z), 0.6)
		client._look_yaw = yaw
		# At its chest; and with no wall the same line would hit it (so the wall is what stops it).
		var d := Vector2(behind.x - eye.x, behind.z - eye.z).length()
		client._look_pitch = atan2(foe.global_position.y + 1.2 - eye.y, d)
		var cp: Node = client.players.get(foe.peer_id)
		var line := Hitscan.direction(yaw, client._look_pitch)
		check(cp != null and not Hitscan.hit_pose(client.local_player.eye_position(), line, cp.global_position, cp.stance(), cp.yaw, cp.lean, 300.0).is_empty(), "with no wall in the way that aim would be on the enemy")
		check(not client.crosshair_on_enemy(), "an enemy behind a wall (%.1f m away, the wall at %.1f m) is not a target" % [eye.distance_to(behind), eye.distance_to(r["position"])])
		found = true
		break
	check(found, "a wall was found near the square to test against")
	settings.touch_fire_mode = 0
	_finish()


func _hold_for(hold: Callable, at: Vector3, secs: float) -> void:
	var t := 0.0
	while t < secs:
		hold.call(at)
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second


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
	r.map_name = "town"
	r.match_mode = "tdm"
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
	print("FIRE MODE TEST " + ("PASS" if _failures.is_empty() else "FAIL"))
	quit(0 if _failures.is_empty() else 1)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _wait_until(cond: Callable, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if cond.call():
			return true
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
	return cond.call()
