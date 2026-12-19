extends SceneTree
## Bot integration test: a server running one bot and one client over real ENet sockets on
## localhost, inside one process (as run_net_tests.gd). The bot must show up on the client, find
## the player by sight, shoot and hurt them; the player shoots back and kills it; it comes back.
##   godot --headless --path . --script res://tests/run_bot_tests.gd
## Exits with code 1 on any failure. Range scripts are only referenced at run time (this script is
## compiled before the autoloads exist).

const RANGE := "res://scenes/range/range.tscn"

var _failures: PackedStringArray = []
var _checks := 0
var _server: Node
var _client: Node
## What the client does each tick: look at this point (Callable -> Vector3) and maybe fire.
var _aim: Callable
var _fire := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var port := 20000 + randi() % 20000
	_server = _make_side("Server", "server", port, Callable(), 1)
	await _seconds(0.2)
	_client = _make_side("Client", "client", port, func() -> NetInput: return _input(), 0)
	var joined := await _wait_until(func() -> bool:
		return _client.local_player != null and _server.players.size() == 2, 20.0)
	check(joined, "client joined a server with one bot")
	if not joined:
		_finish()
		return
	var seen := await _wait_until(func() -> bool: return _client.players.has(-1), 3.0)
	check(seen, "the client sees the bot (id -1) like any player")

	# Both on open ground in the south-west of the range, away from every prop: the player, and
	# the bot 25 m north of them, looking their way.
	var me: Node3D = _server.players[_client.multiplayer.get_unique_id()]
	var brain: Variant = _server._bots[-1]
	# These checks are about how a bot fights, not how well: a steady shot (skill 1, as hard bots
	# are), not the match's rolled one (an easy bot misses most shots past 20 m, and the checks
	# below flaked on the roll). The levels have their own test (run_bot_ttk_tests).
	brain.skill = 1.0
	brain.careless = false
	# The server gives each brain its light and air every tick, from its time of day (AiSenses, the
	# Unreal rules' sight: less far and less wide at night, less far in rain).
	var day_time: String = _server.time_of_day
	_server.time_of_day = "night_rain"
	await _seconds(0.3)
	check(brain.night and brain.sight_scale < 1.0,
		"on a rainy night the bot is told it is night and raining (sight x%.2f)" % brain.sight_scale)
	_server.time_of_day = day_time
	await _seconds(0.3)
	check(not brain.night and is_equal_approx(brain.sight_scale, 1.0), "and by a dry day that it is neither")
	check(is_equal_approx(brain.hear_scale, 1.0), "and that steps are heard from their whole range")
	# In a haboob's dust (HaboobSim) it sees SIGHT_IN metres of its 75 and hears a share; gone, as before.
	var h0 := HaboobSim.across(Vector2.ZERO, _server.MAP_HALF, Vector2(1, 0))
	_server.start_haboob(Vector2(1, 0), h0.span / HaboobSim.SPEED + 5.0)
	await _seconds(0.3)
	var d_bot: float = _server.haboob.density_at(brain.body.global_position, _server.haboob.t)
	var want := HaboobSim.sight(d_bot, AiSenses.SIGHT_RANGE) / AiSenses.SIGHT_RANGE
	check(d_bot > 0.55 and absf(brain.sight_scale - want) < 0.03 and brain.sight_scale * AiSenses.SIGHT_RANGE < 40.0 and brain.hear_scale < 0.65,
		"in a haboob the bot sees %.0f m and hears x%.1f (dust %.2f, its gust)" % [brain.sight_scale * AiSenses.SIGHT_RANGE, brain.hear_scale, d_bot])
	_server.haboob.t = _server.haboob.duration()
	await _seconds(0.3)
	check(_server.haboob == null and is_equal_approx(brain.sight_scale, 1.0) and is_equal_approx(brain.hear_scale, 1.0), "and when it is over, as before")
	# Footsteps (AiSenses, the Unreal rules' hearing): with no one in sight (a wall everywhere), a
	# sprinter 12 m off is heard and gone to; in rain (15 m x 0.6 = 9 m) not; a walker from 6 m;
	# someone crouched only from 2; no one standing still. (State 0 is PATROL, 1 INVESTIGATE.)
	var no_sight := func(_a: Vector3, _b: Vector3) -> bool: return false
	var me_was: Vector3 = me.global_position
	var hears := func(dist: float, speed: float, sprint: bool, crouched: bool, share: float) -> bool:
		brain.target = null
		brain._set_state(0)
		brain.hear_scale = share
		me.global_position = brain.body.global_position + Vector3(dist, 0.0, 0.0)
		me.velocity = Vector3(0.0, 0.0, speed)
		me.sprinting = sprint
		me.crouching = crouched
		brain._perceive([me], no_sight)
		var went: bool = brain.state == 1 and brain.last_known.distance_to(me.global_position) < 0.1
		brain._set_state(0)
		return went
	var rain_share: float = AiSenses.rain_hearing(1.0, _server.cfg)
	check(hears.call(12.0, 5.6, true, false, 1.0), "a sprinter 12 m off, out of sight, is heard and the bot goes to see")
	check(not hears.call(12.0, 5.6, true, false, rain_share), "in rain the same sprinter is not heard (x%.1f)" % rain_share)
	check(hears.call(8.0, 5.6, true, false, rain_share), "but from 8 m he is")
	check(hears.call(5.0, 3.0, false, false, 1.0), "a walker is heard from 5 m")
	check(not hears.call(5.0, 1.5, false, true, 1.0), "someone crouched is not, from 5 m")
	check(not hears.call(1.0, 0.0, false, false, 1.0), "nor someone standing still, however near")
	me.global_position = me_was
	me.velocity = Vector3.ZERO
	me.sprinting = false
	me.crouching = false
	# The technicals out of the way: placed anywhere each match, one parked on the line of fire took
	# every shot, and its gun drew the bot off (the checks failed in about one run in four).
	await _wait_until(func() -> bool: return not _server.vehicles.is_empty(), 3.0)
	for car: Node3D in _server.vehicles.values():
		if car.is_technical():
			car.global_position += Vector3(400.0, 0.0, 0.0)
	me.global_position = Vector3(-50, RangeMap.height_at(-50, 45) + 0.5, 45)
	brain.body.global_position = Vector3(-50, RangeMap.height_at(-50, 20) + 0.5, 20)
	await _seconds(0.5)
	_aim = func() -> Vector3: return me.global_position + Vector3(0, 0, -50)
	var hurt := await _wait_until(func() -> bool: return me.hp < me.MAX_HP, 10.0)
	# State 2 is BotBrain.State.COMBAT.
	check(brain.state == 2 or not me.alive, "the bot saw the player and fights (state %d)" % brain.state)
	check(hurt, "the bot's shots hurt the player (hp %.0f)" % me.hp)

	# The player fights back at the bot as the client draws it. This checks a kill over the
	# network, not the bot's tactics: its brain stops, so it cannot take cover.
	# It stops standing up (it may have been crouched in cover).
	_server._bots.erase(-1)
	brain.body.crouching = false
	# The bot may have won that exchange: the player respawns at a random point, maybe behind
	# cover. Back on their feet and back in the open before they shoot.
	await _wait_until(func() -> bool: return me.alive, 6.0)
	me.global_position = Vector3(-50, RangeMap.height_at(-50, 45) + 0.5, 45)
	me.hp = me.MAX_HP
	await _seconds(0.3)
	var shown: Node3D = _client.players.get(-1)
	_aim = func() -> Vector3: return shown.global_position + Vector3(0, 1.2, 0)
	_fire = true
	var killed := await _wait_until(func() -> bool: return not brain.body.alive, 10.0)
	_fire = false
	check(killed, "the player's shots kill the bot")
	var back := await _wait_until(func() -> bool: return brain.body.alive, _server.RESPAWN_TIME + 2.0)
	check(killed and back, "the bot comes back after the respawn time")

	# Grenades: the bot fights the player, who then stays behind a wall 16 m away: the bot lobs a
	# grenade at where it last saw them. (The player is kept on their feet by the test.)
	var ground := func(x: float, z: float) -> Vector3: return Vector3(x, RangeMap.height_at(x, z) + 0.05, z)
	var keep := func() -> void: me.hp = me.MAX_HP
	physics_frame.connect(keep)
	_aim = Callable()
	_server._bots[-1] = brain
	me.global_position = ground.call(-50.0, 45.0)
	brain.body.global_position = ground.call(-50.0, 29.0)
	brain._grenade_wait = 0.0
	# (A frag, not a stun grenade: see the flash check further on.)
	brain.body.loadout.flashes = 0
	var fighting := await _wait_until(func() -> bool: return brain.state == 2, 6.0)
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(8.0, 3.0, 0.4)
	shape.shape = box
	wall.add_child(shape)
	_server.add_child(wall)
	wall.global_position = me.global_position + Vector3(0, 1.5, -2.5)
	var thrown := await _wait_until(func() -> bool:
		for gid in _server._grenades:
			if _server._grenades[gid]["owner"] == -1:
				return true
		return false, 8.0)
	check(fighting and thrown, "a player hiding behind a wall gets a grenade from the bot")
	var landed := Vector3.INF
	while thrown and not _server._grenades.is_empty():
		for gid in _server._grenades:
			landed = (_server._grenades[gid]["sim"] as GrenadeSim).position
		await physics_frame
	var miss := Vector2(landed.x - me.global_position.x, landed.z - me.global_position.z).length() if landed != Vector3.INF else INF
	print("  bot grenade went off %.1f m from the player" % miss)
	check(miss < 5.0, "it goes off within 5 m of the hidden player (%.1f m)" % miss)
	wall.queue_free()
	physics_frame.disconnect(keep)

	# A grenade landing next to the bot sends it running.
	_server._bots.erase(-1)
	await _wait_until(func() -> bool: return brain.body.alive, _server.RESPAWN_TIME + 2.0)
	var spot: Vector3 = ground.call(-30.0, 20.0)
	brain.body.global_position = spot
	_server._bots[-1] = brain
	_server._add_grenade(777, _client.multiplayer.get_unique_id(), spot + Vector3(1.2, 0.1, 0), Vector3.ZERO, 2.6)
	await _seconds(1.6)
	var fled: float = Vector2(brain.body.global_position.x - spot.x - 1.2, brain.body.global_position.z - spot.z).length()
	check(fled > GrenadeSim.INNER + 3.0, "a bot runs from a grenade beside it (%.1f m away after 1.6 s)" % fled)

	# Healing: a bot left at 40 health with a bandage and nobody in sight crouches and heals (15,
	# after BANDAGE_TIME), the bandage used.
	brain.state = 0
	brain.target = null
	brain.body.hp = 40.0
	# (Not still bleeding from the grenade above: the bandage heals to 15 over what it has when it is
	# done, and a trickle of 0.25 a second had taken a point off it.)
	brain.body.bleed_rate = 0.0
	brain.body.loadout.bandages = 2
	brain.body.loadout.kits = 0
	brain.body.loadout.heal_left = 0.0
	# (Nobody in sight: blinded, so the player standing in the open is not seen.)
	brain.blind(12.0)
	var began := await _wait_until(func() -> bool: return brain.body.loadout.heal_left > 0.0, 1.0)
	check(began and brain.body.crouching, "a hurt bot out of sight starts a bandage, crouched (hp %.0f)" % brain.body.hp)
	var bandaged := await _wait_until(func() -> bool: return brain.body.hp >= 54.9, Loadout.BANDAGE_TIME + 1.5)
	check(bandaged and brain.body.loadout.bandages <= 1, "and is healed by it: hp %.0f, %d left" % [brain.body.hp, brain.body.loadout.bandages])
	brain.body.hp = 70.0
	brain.body.loadout.bandages = 2
	brain.body.loadout.pills = 0
	await _seconds(0.5)
	check(brain.body.loadout.heal_left <= 0.0, "not below %.0f health: no healing" % brain.HEAL_BELOW)
	# Bleeding at 70 health: the bot binds it anyway (a bandage stops the bleeding).
	brain.body.bleed_rate = 0.4
	brain.body.loadout.syringes = 0
	brain.blind(12.0)
	var bound := await _wait_until(func() -> bool: return brain.body.loadout.heal_left > 0.0, 1.0)
	check(bound and brain.body.loadout.heal_kind == "bandage", "a bleeding bot at 70 health starts a bandage (%s)" % brain.body.loadout.heal_kind)
	var stopped := await _wait_until(func() -> bool: return brain.body.bleed_rate <= 0.0, Loadout.BANDAGE_TIME + 1.5)
	check(stopped and brain.body.loadout.bandages <= 1, "and the bleeding stops (%.2f/s, %d bandages left)" % [brain.body.bleed_rate, brain.body.loadout.bandages])
	# Pills: at 70 health, nothing to heal with, pills and no energy: the bot takes them.
	brain.body.hp = 70.0
	brain.body.bleed_rate = 0.0
	brain.body.loadout.bandages = 0
	brain.body.loadout.pills = 2
	brain.body.loadout.boost = 0.0
	brain.body.loadout.heal_left = 0.0
	brain.blind(12.0)
	var dosed := await _wait_until(func() -> bool: return brain.body.loadout.heal_kind == "pills", 1.0)
	check(dosed, "a hurt bot out of sight with pills takes them")
	var boosted := await _wait_until(func() -> bool: return brain.body.loadout.boost > 0.0, Loadout.PILL_TIME + 1.0)
	check(boosted and brain.body.loadout.pills == 1, "and has the energy (%.0f, %d pills left)" % [brain.body.loadout.boost, brain.body.loadout.pills])
	await _seconds(0.5)
	check(brain.body.loadout.heal_left <= 0.0, "with energy up it takes no second (boost %.0f)" % brain.body.loadout.boost)
	brain.body.loadout.pills = 0
	brain.body.loadout.boost = 0.0
	brain.body.hp = brain.body.MAX_HP

	# Flash and push: the player hides behind a wall 12 m from a fighting bot that has no frag and
	# one stun grenade: the bot throws it there, keeps its back to it (barely blinded itself), then
	# comes on.
	brain.state = 0
	brain.target = null
	brain._blind_left = 0.0
	brain._grenade_wait = 0.0
	brain.body.hp = brain.body.MAX_HP
	brain.body.loadout.heal_left = 0.0
	brain.body.loadout.grenades = 0
	brain.body.loadout.flashes = 1
	brain._look_away_left = 0.0
	brain._rush_left = 0.0
	brain._hide_at = Vector3.INF
	var keep3 := func() -> void:
		me.hp = me.MAX_HP
	physics_frame.connect(keep3)
	me.global_position = ground.call(-50.0, 45.0)
	brain.body.global_position = ground.call(-50.0, 33.0)
	# Told where the player is (a teammate's report), so it turns to look.
	brain.hear_report(me.global_position)
	var fought := await _wait_until(func() -> bool: return brain.state == 2, 6.0)
	var wall2 := StaticBody3D.new()
	var shape2 := CollisionShape3D.new()
	var box2 := BoxShape3D.new()
	box2.size = Vector3(8.0, 3.0, 0.4)
	shape2.shape = box2
	wall2.add_child(shape2)
	_server.add_child(wall2)
	wall2.global_position = me.global_position + Vector3(0, 1.5, -2.5)
	var flash_at := [Vector3.INF, 0.0]
	var flashed := await _wait_until(func() -> bool:
		for gid in _server._grenades:
			if _server._grenades[gid]["owner"] == -1 and _server._grenades[gid]["flash"]:
				flash_at[1] = brain.body.global_position.distance_to(me.global_position)
				return true
		return false, 8.0)
	check(fought and flashed, "a player hiding behind a wall 12 m off gets a stun grenade from a bot with no frag")
	var popped := await _wait_until(func() -> bool:
		for gid in _server._grenades:
			if _server._grenades[gid]["owner"] == -1 and _server._grenades[gid]["flash"]:
				return false
		return true, 6.0)
	check(popped and brain._blind_left < 1.5, "it looks away: blinded %.1f s by its own flash" % brain._blind_left)
	await _seconds(2.0)
	var closer: float = float(flash_at[1]) - brain.body.global_position.distance_to(me.global_position)
	check(closer > 2.5, "then comes on: %.1f m closer two seconds after it went off" % closer)
	physics_frame.disconnect(keep3)
	wall2.queue_free()
	brain.body.loadout.grenades = 2
	# The smoke from the check above still hangs between them (it lasts in real time): clear it,
	# or the bot cannot see the player through it.
	_server.smokes.clear()
	_client.smokes.clear()

	# A bullet that flies: a bot holding the DMR (slowed to 100 m/s here: 0.6 s, 1.8 m of fall over
	# 60 m) lifts its aim for the fall and hits the player 60 m off (aimed straight, it fell short).
	var held: Variant = brain.body.weapon
	var kept_data: Variant = held.data
	var slow: Variant = (_server.weapon_datas.filter(func(d: Variant) -> bool: return d.id == "dmr")[0]).duplicate()
	slow.bullet_speed = 100.0
	held.data = slow
	held.ammo = slow.magazine
	# (A steady shot for this check, as hard bots are: it is about the lift for the fall, not the
	# easy level's wandering aim, which misses a body 60 m off most of the time.)
	var kept_skill: float = brain.skill
	brain.skill = 1.0
	brain.careless = false
	brain.state = 0
	brain.target = null
	brain._blind_left = 0.0
	brain.body.hp = brain.body.MAX_HP
	brain.body.loadout.heal_left = 0.0
	brain.body.loadout.grenades = 0
	brain.body.loadout.flashes = 0
	brain.body.loadout.smokes = 0
	me.global_position = ground.call(-50.0, 45.0)
	var post: Vector3 = ground.call(-50.0, -15.0)
	brain.body.global_position = post
	# The bot kept at its post (it closes in to fight, and nearer the fall is small), the player on
	# their feet; a hit is read from the server's note of who last hurt them.
	me.remove_meta("last_hit_by")
	# (Not bleeding from an earlier hit either: each tick of it is noted as the last hurt, over the
	# bot's, and the check missed the bot's hit now and then.)
	var pin := func() -> void:
		brain.body.global_position = post
		brain.body.velocity = Vector3.ZERO
		me.hp = me.MAX_HP
		me.bleed_rate = 0.0
	physics_frame.connect(pin)
	brain.hear_report(me.global_position)
	# (18 s: an easy bot's marksman shots at 60 m go wide often enough that 10 s missed now and
	# then, 1 run in 2 under load, the playtest, Dec 19.)
	var struck := await _wait_until(func() -> bool: return me.has_meta("last_hit_by") and int(me.get_meta("last_hit_by")[0]) == -1, 18.0)
	check(struck, "a bot with a DMR 60 m off hits the player, its aim lifted for the fall (%s)" % str(me.get_meta("last_hit_by", "no hit")))
	physics_frame.disconnect(pin)
	brain.skill = kept_skill
	held.data = kept_data
	held.ammo = kept_data.magazine

	# Smoke before healing: a bot at 40 health fighting the player 24 m off, with a smoke and a
	# bandage, lobs the smoke between them, then heals behind it. (The player is kept on their feet; the bot's own health is held at 40 until the
	# smoke is out, so its shots' trade does not decide the test.)
	brain.blind(0.0)
	brain._blind_left = 0.0
	brain.state = 0
	brain.target = null
	brain._smoke_wait = 0.0
	brain._look_away_left = 0.0
	brain._rush_left = 0.0
	brain.body.loadout.heal_left = 0.0
	brain.body.loadout.smokes = 1
	brain.body.loadout.bandages = 2
	# (The player alive and held where they stand: killed in the DMR check, they respawned at a
	# spawn point 55 m off in the middle of this one, every other run, and the line was measured to there.)
	if not me.alive:
		me.respawn(ground.call(-50.0, 53.0))
	var me_at: Vector3 = ground.call(-50.0, 53.0)
	var keep2 := func() -> void:
		me.hp = me.MAX_HP
		me.global_position = me_at
		me.velocity = Vector3.ZERO
	physics_frame.connect(keep2)
	me.global_position = me_at
	brain.body.global_position = ground.call(-50.0, 29.0)
	var hold := func() -> void:
		if brain.body.loadout.heal_left <= 0.0:
			brain.body.hp = 40.0
	physics_frame.connect(hold)
	# (In the fight already, facing the player: left to see them, the bot stood idle now and then,
	# facing away; told only by a report, it was investigating (state 1), not fighting, when its
	# first ticks came, counted itself safe and bandaged in the open; healing, it never threw, and
	# the check failed in two runs of three on a loaded machine.)
	var to_me: Vector3 = me.global_position - brain.body.global_position
	brain._yaw = atan2(-to_me.x, -to_me.z)
	brain.target = me
	brain.last_known = me.global_position
	brain._set_state(brain.State.COMBAT)
	brain._visible = true
	brain._out_of_sight = 0.0
	var thrower := [Vector3.INF]
	# (A new smoke and its own cloud: one thrown earlier in the run, still about, was taken for this
	# one, and its cloud measured, three times with the same numbers: -2.4 m along a 54.8 m line.)
	var old_grenades: Array = _server._grenades.keys()
	var old_smokes: int = _server.smokes.size()
	# (Held where it stands until it throws, as in the DMR check: in one run of three it ran 30 m to
	# cover first and threw from there; this checks the throw, not the way to cover.)
	var smoke_from: Vector3 = brain.body.global_position
	var hold_spot := func() -> void:
		brain.body.global_position = smoke_from
		brain.body.velocity = Vector3.ZERO
	physics_frame.connect(hold_spot)
	var smoked := await _wait_until(func() -> bool:
		for gid in _server._grenades:
			if not gid in old_grenades and _server._grenades[gid]["owner"] == -1 and _server._grenades[gid]["smoke"]:
				thrower[0] = brain.body.global_position
				return true
		return false, 6.0)
	physics_frame.disconnect(hold_spot)
	check(smoked, "a hurt bot in a fight throws a smoke (state %d)" % brain.state)
	var cloud := await _wait_until(func() -> bool: return _server.smokes.size() > old_smokes, 4.0)
	# Between them: nearer the bot (where it threw from) than the player, and near the line
	# between the two.
	var puff: Vector3 = _server.smokes.back()[0] if cloud else Vector3.INF
	var from_bot := Vector2(puff.x - thrower[0].x, puff.z - thrower[0].z)
	var line := Vector2(me.global_position.x - thrower[0].x, me.global_position.z - thrower[0].z)
	var along := from_bot.dot(line.normalized()) if cloud else INF
	var aside := absf(from_bot.cross(line.normalized())) if cloud else INF
	check(cloud and along > 6.0 and along < line.length() - 4.0 and aside < 3.0,
		"it goes off between them: %.1f m towards the player (of %.1f), %.1f m off the line" % [along, line.length(), aside])
	check(cloud and puff.y - RangeMap.height_at(puff.x, puff.z) < 0.5, "on the ground, not up in the air (%.1f m up)" % (puff.y - RangeMap.height_at(puff.x, puff.z) if cloud else INF))
	var healing := await _wait_until(func() -> bool: return brain.body.loadout.heal_left > 0.0, 10.0)
	# Behind it: on the far side of the cloud from the player, near the line through both.
	var b := Vector2(brain.body.global_position.x, brain.body.global_position.z)
	var foe := Vector2(me.global_position.x, me.global_position.z)
	var c := Vector2(puff.x, puff.z)
	var line2 := (c - foe).normalized()
	var past := (b - c).dot(line2)
	var aside2 := absf((b - c).cross(line2))
	check(healing and past > 0.5 and aside2 < 2.0, "and the bot heals behind it: %.1f m beyond the cloud, %.1f m off the line" % [past, aside2])
	physics_frame.disconnect(hold)
	physics_frame.disconnect(keep2)
	brain.body.loadout.heal_left = 0.0

	# Drawn smoothly: at 45 frames a second (a phone's rate, out of step with the 60 Hz ticks; the
	# bot steps every other tick) the bot's model, walking, covers about the same distance each
	# frame. Steps noticed late, in the frame, made 17.9% of frames jump (`--wow-hitch`).
	brain.state = 0
	brain.target = null
	brain.body.hp = brain.body.MAX_HP
	brain.blind(10.0)
	Engine.max_fps = 45
	var walked := [0, 0]
	var last := [Vector3.INF, 0.0]
	var watch := func() -> void:
		# (Where the model is drawn: the body plus its place between steps; the test's server
		# draws nothing, the offset is worked out the same.)
		var at: Vector3 = brain.body.global_position + brain.body._between_steps()
		var dt := maxf(_server.get_process_delta_time(), 0.001)
		if last[0] != Vector3.INF:
			var v: float = at.distance_to(last[0]) / dt
			if v > 0.5 and v < 12.0:
				walked[0] += 1
				if float(last[1]) > 0.5 and v > float(last[1]) * 1.6:
					walked[1] += 1
			last[1] = v
		last[0] = at
	process_frame.connect(watch)
	await _seconds(4.0)
	process_frame.disconnect(watch)
	Engine.max_fps = 0
	var share: float = 100.0 * walked[1] / maxf(walked[0], 1.0)
	check(walked[0] > 60 and share < 2.0, "at 45 fps the walking bot is drawn evenly: %.1f%% of %d frames jump" % [share, walked[0]])

	# A teammate's report: acted on within REPORT_RANGE when not fighting; not from further off.
	brain.state = 0
	brain.target = null
	var told: Vector3 = brain.body.global_position + Vector3(30.0, 0.0, 0.0)
	check(brain.hear_report(told) and brain.state == 1 and brain.last_known.is_equal_approx(told), "a report 30 m off sends the bot to see")
	brain.state = 0
	var far_off: Vector3 = brain.body.global_position + Vector3(brain.REPORT_RANGE + 40.0, 0.0, 0.0)
	check(not brain.hear_report(far_off) and brain.state == 0, "one beyond %.0f m does not" % brain.REPORT_RANGE)

	# A shot heard (PROJECT_NOTES.md s4's "investigate (sound)"): a bot not already fighting goes to look
	# where it came from when it is within hearing; a shot from further off it does not react to.
	brain.state = 0
	brain.target = null
	var shot_near: Vector3 = brain.body.global_position + Vector3(0.0, 0.0, 20.0)
	brain.hear_shot(shot_near, me)
	check(brain.state == 1 and brain.last_known.is_equal_approx(shot_near), "a shot 20 m off is investigated")
	brain.state = 0
	var shot_far: Vector3 = brain.body.global_position + Vector3(0.0, 0.0, brain.HEARING + 20.0)
	brain.hear_shot(shot_far, me)
	check(brain.state == 0, "a shot beyond %.0f m is not heard" % brain.HEARING)

	# Shot in a fight (bot_brain.was_hit): a closer attacker than the enemy it has in sight takes
	# its attention; a farther shot does not pull it off the one up close. A parked stand-in foe
	# holds the "enemy in sight" at a set distance; the player (me) is the second attacker.
	# Loaded by path at run time, not named: this script compiles before the autoloads NetPlayer needs.
	var parked_foe: Node3D = load("res://scenes/range/net_player.gd").new()
	me.get_parent().add_child(parked_foe)
	var bot_at: Vector3 = brain.body.global_position
	brain.state = 2
	brain._visible = true
	# The seen enemy is far (30 m); a shot lands from near (5 m): the bot turns to the near one (me).
	parked_foe.global_position = bot_at + Vector3(0.0, 0.0, 30.0)
	brain.target = parked_foe
	brain.was_hit(bot_at + Vector3(0.0, 0.0, 5.0), me)
	check(brain.target == me and brain.last_known.is_equal_approx(bot_at + Vector3(0.0, 0.0, 5.0)),
		"a nearer attacker steals the bot's attention from a far target")
	# The seen enemy is near (5 m); a shot lands from far (30 m): it stays on the one in front.
	parked_foe.global_position = bot_at + Vector3(0.0, 0.0, 5.0)
	brain.target = parked_foe
	brain._visible = true
	brain.was_hit(bot_at + Vector3(0.0, 0.0, 30.0), me)
	check(brain.target == parked_foe, "a farther shot does not pull it off the enemy it sees up close")
	parked_foe.free()
	brain.state = 0
	brain.target = null
	brain._visible = false
	brain._unseen_for = 0.0

	# Going to see, it sends its falcon ahead over the place (FalconSim), once, then it rests.
	brain._falcon_wait = 0.0
	brain.hear_report(brain.body.global_position + Vector3(50.0, 0.0, 0.0))
	var mine := func() -> int:
		return _server.falcons.values().filter(func(b: Variant) -> bool: return b.owner_id == brain.body.peer_id).size()
	var sent := await _wait_until(func() -> bool: return mine.call() == 1, 3.0)
	check(sent, "a bot going to see what was reported 50 m off sends its falcon there (state %d)" % brain.state)
	if sent:
		var bird: Variant = _server.falcons.values().filter(func(b: Variant) -> bool: return b.owner_id == brain.body.peer_id)[0]
		var off := Vector2(bird.target.x - brain.last_known.x, bird.target.z - brain.last_known.z).length()
		# (Where its look meets the world, as a player's: here a wall 19 m before the place; the
		# place is still under its watch.)
		check(off < FalconSim.SIGHT, "the place reported is under its watch (%.1f m from its point; bot at %s, place %s, falcon to %s)" % [off, brain.body.global_position.snapped(Vector3.ONE * 0.1), brain.last_known.snapped(Vector3.ONE * 0.1), bird.target.snapped(Vector3.ONE * 0.1)])
		check(brain._falcon_wait > FalconSim.COOLDOWN, "and rests (%.0f s) before the next" % brain._falcon_wait)

	# Pushing to an objective under fire: the enemy 24 m behind it, the bot runs for the objective
	# (37 m ahead) instead of strafing at the player; with the enemy 8 m off it fights, and breaks
	# the stand-off off after PUSH_FIGHT_MAX s.
	var me_spot := [me_at]
	var keep_push := func() -> void:
		me.hp = me.MAX_HP
		me.velocity = Vector3.ZERO
		me.global_position = me_spot[0]
	physics_frame.connect(keep_push)
	brain.body.hp = brain.body.MAX_HP
	brain._blind_left = 0.0
	brain.state = 0
	var objective: Vector3 = ground.call(-50.0, -8.0)
	_server.bots_objective = objective
	var fight_from := func(bot_pos: Vector3) -> void:
		brain.body.global_position = bot_pos
		brain.body.velocity = Vector3.ZERO
		var d: Vector3 = me.global_position - bot_pos
		brain._yaw = atan2(-d.x, -d.z)
		brain.target = me
		brain.last_known = me.global_position
		brain._set_state(brain.State.COMBAT)
		brain._visible = true
		brain._seen_for = 1.0
		brain._unseen_for = 0.0
		brain._close_fight = 0.0
		brain._break_left = 0.0
	var replans0: int = brain.replans
	fight_from.call(ground.call(-50.0, 29.0))
	var start_gap := Vector2(brain.body.global_position.x - objective.x, brain.body.global_position.z - objective.z).length()
	var saw_push := await _wait_until(func() -> bool: return brain._pushing, 3.0)
	var gap0 := Vector2(brain.body.global_position.x - objective.x, brain.body.global_position.z - objective.z).length()
	await _seconds(2.0)
	var gap := Vector2(brain.body.global_position.x - objective.x, brain.body.global_position.z - objective.z).length()
	check(saw_push and gap0 - gap > 7.0,
		"a fighting bot, the enemy 24 m behind, still closes on the objective: %.0f m closer in 2 s (sideways it would be 2 m), state %d" % [gap0 - gap, brain.state])
	check(brain.replans == replans0, "and walking well, it never re-plans")
	me_spot[0] = ground.call(-50.0, 37.0)
	fight_from.call(ground.call(-50.0, 29.0))
	await _seconds(3.0)
	var held_close: bool = not brain._pushing
	check(held_close, "with the enemy 8 m off it stands and fights, not running past (visible %s, %.1f m off, state %d, hp %.0f)" % [brain._visible, brain.body.global_position.distance_to(brain.last_known), brain.state, brain.body.hp])
	var broke := await _wait_until(func() -> bool: return brain._pushing, brain.PUSH_FIGHT_MAX + 4.0)
	check(broke, "and breaks a stand-off it cannot win off after %.0f s, to push on" % brain.PUSH_FIGHT_MAX)
	# Hurt, it fights from cover instead of running.
	me_spot[0] = me_at
	fight_from.call(ground.call(-50.0, 29.0))
	brain.body.hp = brain.PUSH_HURT - 5.0
	await _seconds(1.5)
	check(not brain._pushing, "a bot hurt below %.0f hp does not run on (it has %.0f)" % [brain.PUSH_HURT, brain.body.hp])
	brain.body.hp = brain.body.MAX_HP
	# Stuck: held in place on its way to the objective (nothing in view), it makes the way again.
	_server.bots_oblivious = true
	brain.target = null
	brain._visible = false
	brain.last_known = objective
	brain._set_state(brain.State.PATROL)
	brain._set_state(brain.State.INVESTIGATE)
	brain._route = []
	var held_at: Vector3 = ground.call(-50.0, 29.0)
	var pin_stuck := func() -> void:
		brain.body.global_position = held_at
		brain.body.velocity = Vector3.ZERO
	physics_frame.connect(pin_stuck)
	var before: int = brain.replans
	var replanned := await _wait_until(func() -> bool: return brain.replans > before, brain.JAM_AFTER + 4.0)
	physics_frame.disconnect(pin_stuck)
	check(replanned and not brain._route.is_empty(),
		"a bot that gets nowhere along its route for %.0f s makes the way again (re-plans %d -> %d)" % [brain.JAM_AFTER, before, brain.replans])
	# Held 1.5 m short of a waypoint: the next re-plan passes it instead of routing again.
	var me_p: Vector3 = brain.body.global_position
	brain._route = [me_p + Vector3(1.5, 0.0, 0.0), me_p + Vector3(20.0, 0.0, 0.0), me_p + Vector3(40.0, 0.0, 0.0)]
	var left0: int = brain._route.size()
	brain._replan()
	check(brain._route.size() == left0 - 1 and brain._route[0].distance_to(me_p) > 10.0,
		"a bot held 1.5 m short of a waypoint passes it and heads for the next (%d -> %d points)" % [left0, brain._route.size()])
	# Re-planning twice running, it jumps as it frees itself.
	brain._route = [me_p + Vector3(30.0, 0.0, 0.0)]
	brain._jam_run = 1
	brain._unjam_left = 0.0
	brain._replan()
	check(brain._unjam_left > 0.0 and not brain._route.is_empty(),
		"a bot stuck twice running jumps (%.1f s) and gets a way out" % brain._unjam_left)
	physics_frame.disconnect(keep_push)
	_server.bots_oblivious = false
	_server.bots_objective = Vector3.INF
	await _aim_assist_checks()
	_finish()


## Aim assist and the red crosshair on the client (Range._aim_assist, enemy_under_crosshair): the
## bot stood still 20 m in front of the player, its brain stopped.
func _aim_assist_checks() -> void:
	var brain: Variant = _server._bots.get(-1)
	_server._bots.erase(-1)
	await _wait_until(func() -> bool: return _client.local_player.alive and _server.players[-1].alive, 6.0)
	var me: Node3D = _server.players[_client.multiplayer.get_unique_id()]
	var bot: Node3D = _server.players[-1]
	me.global_position = Vector3(-50, RangeMap.height_at(-50, 45) + 0.5, 45)
	bot.global_position = Vector3(-50, RangeMap.height_at(-50, 25) + 0.5, 25)
	bot.crouching = false
	_server.smokes.clear()
	_client.smokes.clear()
	await _seconds(0.6)
	var lp: Node3D = _client.local_player
	var shown: Node3D = _client.players[-1]
	var to: Vector3 = shown.global_position + Vector3(0, shown.eye_height() - 0.35, 0) - lp.eye_position()
	var yaw0 := atan2(-to.x, -to.z)
	var pitch0 := atan2(to.y, Vector2(to.x, to.z).length())
	var settings: Node = root.get_node("Settings")
	var was: bool = settings.aim_assist
	settings.aim_assist = true
	# On the bot: a swipe turns at under half its speed.
	_client._look_yaw = yaw0
	_client._look_pitch = pitch0
	_client._assist_ads = false
	var look: Vector2 = _client._aim_assist(Vector2(0.02, 0.0), false)
	check(absf(look.x - 0.02 * AimAssist.SLOW) < 0.0005, "a swipe over the bot turns at %.2f of its speed" % (look.x / 0.02))
	# 3 degrees off it, aiming in draws the aim half way onto it.
	_client._look_yaw = yaw0 + 0.05
	_client._assist_ads = false
	_client._aim_assist(Vector2.ZERO, true)
	var left := absf(wrapf(_client._look_yaw - yaw0, -PI, PI))
	check(left < 0.03, "aiming in 0.05 rad off the bot draws the aim to %.3f rad off" % left)
	# Turned off in the settings: nothing.
	settings.aim_assist = false
	_client._look_yaw = yaw0
	look = _client._aim_assist(Vector2(0.02, 0.0), false)
	check(is_equal_approx(look.x, 0.02), "with aim assist off, the swipe is whole")
	settings.aim_assist = was
	# The crosshair is red on the bot, not beside it.
	# (The client's look comes from this test's input: _aim. From the eyes: over the shoulder, the
	# default since Dec 17, the camera sits off to the side of where the eyes look, and its middle
	# passed 0.75 m beside the bot 25 m off.)
	var was_tp: bool = lp.third_person
	lp.set_third_person(false)
	await _seconds(0.6)
	_aim = func() -> Vector3: return shown.global_position + Vector3(0, 1.2, 0)
	var red := await _wait_until(func() -> bool: return _client.enemy_under_crosshair(), 1.5)
	check(red, "the middle of the screen on the bot: the crosshair is red")
	_aim = func() -> Vector3: return shown.global_position + Vector3(8, 1.2, 0)
	var off := await _wait_until(func() -> bool: return not _client.enemy_under_crosshair(), 1.5)
	check(off, "turned away from it: not red")
	lp.set_third_person(was_tp)
	_aim = Callable()
	if brain:
		_server._bots[-1] = brain


var _ticks := 0


func _input() -> NetInput:
	var f := NetInput.new()
	var p: Node3D = _client.local_player
	if p and _aim.is_valid():
		var to: Vector3 = _aim.call() - (p.global_position + Vector3(0, p.eye_height(), 0))
		f.yaw = atan2(-to.x, -to.z)
		f.pitch = atan2(to.y, Vector2(to.x, to.z).length())
	_ticks += 1
	# Short bursts, as a player fires: the recoil settles between them.
	if _fire:
		f.buttons = NetInput.AIM | (NetInput.FIRE if _ticks % 30 < 6 else 0)
	return f


func _make_side(side_name: String, mode: String, port: int, source: Callable, bots: int) -> Node:
	var vp := SubViewport.new()
	vp.name = side_name
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(vp)
	set_multiplayer(SceneMultiplayer.new(), vp.get_path())
	var r: Node = load(RANGE).instantiate()
	r.mode = mode
	r.port = port
	r.ui_enabled = false
	r.bot_count = bots
	r.input_source = source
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
	print("BOT TEST " + ("PASS" if _failures.is_empty() else "FAIL"))
	quit(0 if _failures.is_empty() else 1)


func _seconds(s: float) -> void:
	await create_timer(s).timeout


func _wait_until(cond: Callable, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if cond.call():
			return true
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
	return false
