extends Node
## The technicals (Vehicle.Kind.TECHNICAL_*): where the match put them, one seen from the side, and
## the local player at its gun firing at an enemy 30 m off:
##   godot --path . --resolution 1280x720 -- --wow-host --wow-bots=1 --wow-map=riyadh_olaya --wow-match=tdm --wow-technical-shots=<dir>
## technical_side.png, technical_rockets.png (the rocket one), technical_gunner.png (from the gun);
## prints the technicals, the shots fired and the enemy's health.

var _dir := ""
var _yaw := [0.0]
var _pitch := [0.0]
var _fire := [false]


func _ready() -> void:
	_dir = String(GameState.cli.get("technical-shots", ""))
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	for i in 120:
		await get_tree().process_frame
	var me: NetPlayer = r.local_player
	var techs: Array = []
	for vid: int in r.vehicles:
		var car: Vehicle = r.vehicles[vid]
		print("TECH vehicle %d kind %d at %s" % [vid, car.kind, car.global_position])
		if car.is_technical():
			techs.append(car)
	if techs.is_empty():
		print("TECH none")
		get_tree().quit()
		return
	# (--wow-technical-bots: a bot that cares for the guns put 10 m from a machine-gun technical;
	# does it get up behind it, and fire at an enemy put 30 m in front?)
	if GameState.cli.has("technical-bots"):
		r.input_source = func() -> NetInput:
			var idle := NetInput.new()
			idle.yaw = me.yaw
			return idle
		var car: Vehicle = null
		for c: Vehicle in techs:
			if c.kind == Vehicle.Kind.TECHNICAL_MG:
				car = c
				break
		var bot_id := 0
		for bid: int in r._bots:
			if posmod(bid, r.BOT_GUN_SHARE) == 0 and r.tdm.enemies(bid, me.peer_id):
				bot_id = bid
				break
		var bot: NetPlayer = r.players[bot_id]
		var near := car.global_position + car.global_basis * Vector3(6.0, 0.0, 8.0)
		bot.global_position = Vector3(near.x, car.global_position.y + 0.1, near.z)
		bot.velocity = Vector3.ZERO
		var got_in := -1.0
		for k in 300:
			await get_tree().physics_frame
			if car.seats[Vehicle.GUNNER_SEAT] == bot_id:
				got_in = k / 60.0
				break
		print("TECH bots: bot %d put 10 m from technical %d; %s" % [bot_id, car.id, "up at the gun after %.1f s" % got_in if got_in >= 0.0 else "not at the gun after 5 s"])
		if got_in >= 0.0:
			var ammo0 := car.gun.ammo + car.gun.reserve
			var front := car.global_position + car.global_basis * Vector3.FORWARD * 30.0
			var hp0: float = me.hp
			var low := hp0
			for k in 300:
				await get_tree().physics_frame
				me.global_position = Vector3(front.x, car.global_position.y + 0.1, front.z)
				me.velocity = Vector3.ZERO
				low = minf(low, me.hp)
			await _shot("bot_gunner")
			print("TECH bots: with the local player 30 m in front for 5 s, the bot fired %d rounds; the player went from %.0f to %.0f health" % [ammo0 - car.gun.ammo - car.gun.reserve, hp0, low])
		get_tree().quit()
		return
	r.bots_passive = true
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = _yaw[0]
		f.pitch = _pitch[0]
		if _fire[0]:
			f.buttons = NetInput.FIRE
		return f
	# Each kind from the side, 7 m off.
	for car: Vehicle in techs:
		var name := "rockets" if car.kind == Vehicle.Kind.TECHNICAL_ROCKETS else "side"
		if FileAccess.file_exists(_dir.path_join("technical_%s.png" % name)):
			continue
		var side := car.global_basis * Vector3(1.0, 0.0, 0.25).normalized()
		var stand := car.global_position + side * 7.0
		me.global_position = Vector3(stand.x, car.global_position.y + 0.1, stand.z)
		me.velocity = Vector3.ZERO
		var to := car.global_position - me.global_position
		_yaw[0] = atan2(-to.x, -to.z)
		_pitch[0] = -0.12
		await _shot(name)
	# At the gun of the first machine-gun one.
	var mg: Vehicle = null
	for car: Vehicle in techs:
		if car.kind == Vehicle.Kind.TECHNICAL_MG:
			mg = car
			break
	var foe_id := -1
	for id: int in r.players:
		if id != me.peer_id and r.tdm and r.tdm.enemies(id, me.peer_id):
			foe_id = id
	if mg == null or foe_id == -1:
		print("TECH no machine gun or no enemy")
		get_tree().quit()
		return
	mg.seats[Vehicle.GUNNER_SEAT] = me.peer_id
	me.in_vehicle = mg.id
	me.seat = Vehicle.GUNNER_SEAT
	me.vehicle_node = mg
	var foe: NetPlayer = r.players[foe_id]
	var ahead := mg.global_basis * Vector3.FORWARD
	foe.global_position = mg.global_position + ahead * 30.0
	foe.velocity = Vector3.ZERO
	for i in 30:
		await get_tree().physics_frame
		foe.global_position = mg.global_position + ahead * 30.0
		foe.velocity = Vector3.ZERO
	var eye := me.eye_position()
	var chest := foe.global_position + Vector3(0, 1.2, 0)
	var d := chest - eye
	_yaw[0] = atan2(-d.x, -d.z)
	_pitch[0] = atan2(d.y, Vector2(d.x, d.z).length())
	for i in 20:
		await get_tree().physics_frame
	print("TECH me in_vehicle %d seat %d node %s at_gun %s mounted %s" % [me.in_vehicle, me.seat, me.vehicle_node, me.at_mounted_gun(), me.loadout.mounted])
	var hp0: float = foe.hp
	var ammo0 := mg.gun.ammo
	print("TECH at the gun: held %s, ammo %d, enemy %.0f m off with %.0f health" % [me.weapon.data.id, ammo0, eye.distance_to(chest), hp0])
	_fire[0] = true
	var lowest := hp0
	var died := false
	for i in 90:
		await get_tree().physics_frame
		foe.global_position = mg.global_position + ahead * 30.0
		foe.velocity = Vector3.ZERO
		lowest = minf(lowest, foe.hp)
		if not foe.alive:
			died = true
	_fire[0] = false
	await _shot("gunner")
	print("TECH fired %d rounds in 1.5 s; the enemy went from %.0f to %.0f health%s" % [ammo0 - mg.gun.ammo, hp0, lowest, " and fell" if died else ""])
	# The rocket one: its gunner fires at an enemy 40 m off.
	var rk: Vehicle = null
	for car: Vehicle in techs:
		if car.kind == Vehicle.Kind.TECHNICAL_ROCKETS:
			rk = car
	if rk:
		mg.seats[Vehicle.GUNNER_SEAT] = 0
		rk.seats[Vehicle.GUNNER_SEAT] = me.peer_id
		me.in_vehicle = rk.id
		me.vehicle_node = rk
		for i in 200:
			await get_tree().physics_frame
			if foe.alive:
				break
		var ahead2 := rk.global_basis * Vector3.FORWARD
		for i in 20:
			await get_tree().physics_frame
			foe.global_position = rk.global_position + ahead2 * 40.0
			foe.velocity = Vector3.ZERO
		var e2 := me.eye_position()
		var c2 := foe.global_position + Vector3(0, 0.6, 0)
		var d2 := c2 - e2
		_yaw[0] = atan2(-d2.x, -d2.z)
		_pitch[0] = atan2(d2.y, Vector2(d2.x, d2.z).length())
		for i in 20:
			await get_tree().physics_frame
		var hp1: float = foe.hp
		var left0 := rk.gun.ammo
		_fire[0] = true
		for i in 3:
			await get_tree().physics_frame
		_fire[0] = false
		await _shot("rocket_fired")
		var low2 := hp1
		for i in 90:
			await get_tree().physics_frame
			foe.global_position = rk.global_position + ahead2 * 40.0
			foe.velocity = Vector3.ZERO
			low2 = minf(low2, foe.hp)
		print("TECH rockets: held %s, fired %d, the enemy 40 m off went from %.0f to %.0f health" % [me.weapon.data.id, left0 - rk.gun.ammo, hp1, low2])
	get_tree().quit()


func _shot(name: String) -> void:
	for i in 20:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_dir.path_join("technical_%s.png" % name))
