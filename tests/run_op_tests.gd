extends SceneTree
## Combat operation over the network: a server and a client over real ENet in one process, on the
## town (quick to build) or `-- <map>`. When play starts the server has a safe circle round the
## fighting area, the client's copy matches it, a player standing outside loses health and one
## inside does not, and the circle's kills are credited to the circle.
##   godot --headless --path . --script res://tests/run_op_tests.gd

const RANGE := "res://scenes/range/range.tscn"

var _failures: PackedStringArray = []
var _checks := 0
## The client holds USE while this is set.
var _use_client := false
var _jump_client := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# Every drop is laid out afresh by a match seed; 0 keeps the one fixed layout these checks count on.
	root.get_node("GameState").cli["seed"] = "0"
	var port := 20000 + randi() % 20000
	var args := OS.get_cmdline_user_args()
	var map := args[0] if not args.is_empty() else "town"
	# (A short lobby: these checks start once players and bots are in.)
	root.get_node("GameState").cli["op-lobby"] = "3"
	# 4 v 4, as these checks count (a dedicated server's own: Range.SERVER_TEAM_OP a side).
	root.get_node("GameState").cli["team-size"] = "4"
	var server := _make_side("Server", "server", port, map)
	await _frames(5)
	var client := _make_side("Client", "client", port, map)
	# The lobby (the owner, Dec 15: "I boarded the plane, then found myself on the ground before
	# jumping"): aboard from the moment the player is in, not stood in a street until play starts.
	var in_lobby := await _wait_until(func() -> bool:
		return client.local_player != null and server.players.has(client.multiplayer.get_unique_id()), 70.0)
	var lobby_rider: Node = server.players.get(client.multiplayer.get_unique_id()) if in_lobby else null
	if lobby_rider:
		await _wait_until(func() -> bool: return lobby_rider.in_plane, 1.0)
	check(in_lobby and server.tdm.phase == TdmMatch.Phase.WARMUP and lobby_rider.in_plane and lobby_rider.global_position.y > 200.0,
		"in the lobby the player is already aboard the plane, high up (%s)" % (str(lobby_rider.global_position.y) if lobby_rider else "not in"))
	var playing := await _wait_until(func() -> bool:
		return server.zone != null and client.zone != null and client.local_player != null, 70.0)
	check(playing, "play starts with a circle on the server and the client")
	# (Wounds do not bleed here: these checks count health exactly. run_net_tests checks bleeding.)
	if server.cfg:
		server.cfg.bleed_from = INF
	if not playing:
		_finish()
		return
	# The drop (PUBG's): everyone starts in a plane crossing the area high up; the client jumps
	# when it likes and comes down under a parachute; bots jump along the way; nobody is left
	# aboard once the plane leaves the area.
	var flyer: Node = server.players[client.multiplayer.get_unique_id()]
	var aboard: bool = server.players.values().all(func(p: Node) -> bool: return p.in_plane)
	check(aboard and flyer.global_position.y > 50.0 and not server.plane.is_empty(), "the round starts with everyone in the plane, high over the area (%.0f m up)" % flyer.global_position.y)
	var seen_plane := await _wait_until(func() -> bool: return not client.plane.is_empty() and client.local_player.in_plane, 2.0)
	check(seen_plane, "the client has the plane and sees itself aboard")
	var p0: Vector3 = flyer.global_position
	await _seconds(1.0)
	var moved: float = Vector2(flyer.global_position.x - p0.x, flyer.global_position.z - p0.z).length()
	check(flyer.in_plane and moved > server.PLANE_SPEED * 0.7 and moved < server.PLANE_SPEED * 1.3, "it carries the riders along (%.0f m in a second)" % moved)
	# Out over the area, not before it (the plane starts outside: jumped at once, the slower drop
	# since Oct 31 landed the player outside the circle, losing health to it for the checks below).
	# The way in first (the owner, Dec 14: "a while away from the city first"): the plane starts
	# PLANE_APPROACH seconds of flight short of its path; the ramp is shut, and a jump there does
	# nothing; the doors open over DOOR_TIME before the path starts.
	check(server.plane_seconds() < -server.PLANE_APPROACH + 3.0 and not flyer.ramp_down, "it starts on the way in, the ramp shut (%.1f s to the area's path)" % -server.plane_seconds())
	_jump_client = true
	await _seconds(1.0)
	_jump_client = false
	check(flyer.in_plane and flyer.plane_run <= 0.0, "no jumping before the ramp is down: still seated")
	await _wait_until(func() -> bool: return server.plane_door() > 0.3, 30.0)
	check(server.plane_door() > 0.3 and server.plane_seconds() < 0.0, "the rear doors open before the path starts (%.0f%% open, %.1f s to go)" % [server.plane_door() * 100.0, -server.plane_seconds()])
	await _wait_until(func() -> bool: return server.plane_share() >= 0.3, 30.0)
	check(server.plane_door() >= 1.0 and flyer.ramp_down, "over the area the doors are open and the ramp down")
	_jump_client = true
	var ran := await _wait_until(func() -> bool: return flyer.plane_run > 0.0 or not flyer.in_plane, 2.0)
	check(ran and (flyer.plane_run > 0.0 or not flyer.in_plane), "jump: runs down the hold to the ramp first")
	var jumped := await _wait_until(func() -> bool: return not flyer.in_plane, 4.0)
	_jump_client = false
	check(jumped and flyer.freefall and not flyer.chute, "jump: out of the plane, falling free (PUBG's)")
	# How high over the ground the parachute opened, noted while waiting on the bots below (it lands
	# some 18 s after the jump, often before they are all out).
	var open_at := [-1.0]
	var note_open := func() -> void:
		if flyer.chute and open_at[0] < 0.0:
			open_at[0] = flyer.height_over_ground()
	var bots_out := await _wait_until(func() -> bool:
		note_open.call()
		return server.players.keys().any(func(i: int) -> bool: return i < 0 and not server.players[i].in_plane) and server.plane_share() < 1.0, 30.0)
	check(bots_out, "bots jump along the way (%.0f%% of it flown)" % (server.plane_share() * 100.0))
	var all_out := await _wait_until(func() -> bool:
		note_open.call()
		return server.players.values().all(func(p: Node) -> bool: return not p.in_plane), 30.0)
	check(all_out and server.plane_share() <= 1.05, "by the time the plane leaves the area nobody is aboard (%.0f%%)" % (server.plane_share() * 100.0))
	var opened := await _wait_until(func() -> bool:
		note_open.call()
		return open_at[0] >= 0.0, 30.0)
	check(opened and open_at[0] < float(flyer.get_script().get_script_constant_map()["CHUTE_OPEN"]) + 8.0, "the parachute opens by itself low down (%.0f m over the ground)" % open_at[0])
	var landed := await _wait_until(func() -> bool: return not flyer.chute, 60.0)
	check(landed and flyer.global_position.y < 40.0, "the parachute brings the player down to land (%.1f m)" % flyer.global_position.y)
	var z: ShrinkingZone = server.zone
	var area: Rect2 = server.fight_area()
	# Everyone (the last bots put out too) comes down on the ground: the last one out was put out
	# past the area's edge and fell beyond the map's ground (the owner, Oct 31). (Landing outside
	# the area is allowed: the town's ground goes on past it, and a glide may end there.)
	var all_down := await _wait_until(func() -> bool:
		return server.players.values().all(func(p: Node) -> bool: return not p.freefall and not p.chute and not p.in_plane), 70.0)
	var below: Array = server.players.values().filter(func(p: Node) -> bool: return p.global_position.y < -1.0)
	var landed_out: Array = server.players.values().filter(func(p: Node) -> bool:
		return not area.has_point(Vector2(p.global_position.x, p.global_position.z)))
	check(all_down and below.is_empty(), "everyone lands on the ground (%d still coming down, %d below the ground; %d outside the area)" % [server.players.values().filter(func(p: Node) -> bool: return p.freefall or p.chute).size(), below.size(), landed_out.size()])
	# Everyone starts with the pistol only; long guns lie about the area.
	var me: Node = server.players[client.multiplayer.get_unique_id()]
	check(me.loadout.primary_empty() and me.loadout.slot == 1, "the player starts with the pistol in hand and an empty long gun (slot %d, ammo %d + %d)" % [me.loadout.slot, me.loadout.weapons[me.loadout.primary].ammo, me.loadout.weapons[me.loadout.primary].reserve])
	var loot: Array = server._pickups.keys().filter(func(i: int) -> bool: return server._pickups[i].get("loot", false) and int(server._pickups[i]["kind"]) < server.weapon_datas.size())
	check(loot.size() >= 5, "long guns lie about the area (%d)" % loot.size())
	# Every open house of a city's fighting area has things in it (the owner, Nov 4): some may be
	# picked up already by the bots that landed.
	if server.map is CityMap:
		var houses := 0
		var stocked := 0
		var inner: Rect2 = area.grow(-2.0)
		for hs: Dictionary in server.map.house_spots:
			var places: PackedVector3Array = hs.get("loot", PackedVector3Array())
			if places.is_empty() or not inner.has_point(Vector2(places[0].x, places[0].z)):
				continue
			houses += 1
			var has := false
			for pk: Dictionary in server._pickups.values():
				for q: Vector3 in places:
					if (pk["pos"] as Vector3).distance_to(q) < 0.5:
						has = true
			stocked += 1 if has else 0
		check(houses > 0 and stocked >= houses * 0.9, "things lie in the open houses (%d of %d with something left, %d things in all)" % [stocked, houses, server._pickups.size()])
	if not loot.is_empty():
		var at: Vector3 = server._pickups[loot[0]]["pos"]
		me.global_position = at + Vector3(0, 0.05, 0)
		var picked: bool = server._server_pick_up(me)
		check(picked and not me.loadout.primary_empty(), "standing on one, the player picks it up and has a loaded long gun")
	check(z.contains(area.position) and z.contains(area.end), "the first circle holds the whole fighting area")
	# Vests, helmets and first-aid kits lie about too: a vest takes 35% off a body shot and wears,
	# a helmet 30% off a headshot; a kit heals.
	var kinds: Array = server._pickups.values().map(func(pk: Dictionary) -> int: return int(pk["kind"]))
	check(kinds.has(server.KIND_VEST) and kinds.has(server.KIND_MEDKIT), "vests and first-aid kits lie about the area")
	var client_kinds: Array = client._pickups.values().map(func(pk: Dictionary) -> int: return int(pk["kind"]))
	check(client_kinds.has(server.KIND_VEST) and client_kinds.has(server.KIND_MEDKIT), "the client sees them too (they were left off clients before)")
	var tester: Node = server.players[client.multiplayer.get_unique_id()]
	for pid: int in server._pickups.keys():
		if int(server._pickups[pid]["kind"]) == server.KIND_VEST:
			tester.global_position = (server._pickups[pid]["pos"] as Vector3) + Vector3(0, 0.05, 0)
			break
	server._server_pick_up(tester)
	var hp0: float = tester.hp
	server._damage(-1, null, tester, 20.0, false)
	# (Each level its own share: NetPlayer.VEST_SHARES; level 2 the 35% of PROJECT_NOTES.md.)
	# (NetPlayer's numbers through its script: named here, it would compile before the autoloads.)
	var np_consts: Dictionary = tester.get_script().get_script_constant_map()
	var vest_lv: int = tester.armor_level
	var vest_takes := 20.0 * (1.0 - float(np_consts["VEST_SHARES"][maxi(vest_lv, 1) - 1]))
	check(vest_lv >= 1 and tester.armor > 0.0 and tester.armor < 100.0 and absf((hp0 - tester.hp) - vest_takes) < 0.01,
		"with a level-%d vest on, a 20-point hit takes %.0f and wears the vest (%.0f left)" % [vest_lv, vest_takes, tester.armor])
	# The vest does not cover the head; a helmet does: 30% off a headshot, worn by 25 a hit.
	var armor_before: float = tester.armor
	var hp_h: float = tester.hp
	server._damage(-1, null, tester, 20.0, true)
	check(absf((hp_h - tester.hp) - 20.0) < 0.01 and tester.armor == armor_before, "the vest does not stop a headshot (20 taken, vest still %.0f)" % tester.armor)
	# Nor the legs (as PUBG's): a leg hit is taken whole and leaves the vest as it was.
	var hp_l: float = tester.hp
	server._damage(-1, null, tester, 15.0, false, "", true)
	check(absf((hp_l - tester.hp) - 15.0) < 0.01 and tester.armor == armor_before, "nor a hit on the legs (15 taken, vest still %.0f)" % tester.armor)
	check(kinds.has(server.KIND_HELMET), "helmets lie about the area too")
	for pid: int in server._pickups.keys():
		if int(server._pickups[pid]["kind"]) == server.KIND_HELMET:
			tester.global_position = (server._pickups[pid]["pos"] as Vector3) + Vector3(0, 0.05, 0)
			break
	server._server_pick_up(tester)
	var hp_h2: float = tester.hp
	server._damage(-1, null, tester, 20.0, true)
	var helm_lv: int = tester.helmet_level
	var helm_takes := 20.0 * (1.0 - float(np_consts["HELMET_SHARES"][maxi(helm_lv, 1) - 1]))
	var helm_left := 100.0 - float(np_consts["HELMET_WEARS"][maxi(helm_lv, 1) - 1])
	check(helm_lv >= 1 and tester.helmet == helm_left and absf((hp_h2 - tester.hp) - helm_takes) < 0.01,
		"with a level-%d helmet on, a 20-point headshot takes %.0f and wears it to %.0f (%.0f)" % [helm_lv, helm_takes, helm_left, tester.helmet])
	var seen_helmet := await _wait_until(func() -> bool: return is_equal_approx(float(client.local_player.helmet), helm_left), 2.0)
	check(seen_helmet, "the client sees its helmet's condition (%.0f)" % client.local_player.helmet)
	for pid: int in server._pickups.keys():
		if int(server._pickups[pid]["kind"]) == server.KIND_MEDKIT:
			tester.global_position = (server._pickups[pid]["pos"] as Vector3) + Vector3(0, 0.05, 0)
			break
	# A first-aid kit is carried (PUBG's), then put on with HEAL: up to 75 after its 6 s.
	var kits0: int = tester.loadout.kits
	server._server_pick_up(tester)
	check(tester.loadout.kits == kits0 + 1, "a first-aid kit goes with the player (%d -> %d)" % [kits0, tester.loadout.kits])
	tester.hp = 30.0
	var hp1: float = tester.hp
	tester.loadout.hp_now = tester.hp
	var heal := NetInput.new()
	heal.buttons = NetInput.HEAL
	tester.loadout.step(heal, 0.05, 0.0, true, false, 5.0, 1)
	# Seen by others healing (the weapon let down, a bandage wound), in over the first quarter second.
	check(tester._arm_action() == "heal", "while healing the body shows it (%s)" % tester._arm_action())
	await _seconds(0.5)
	check(tester._arm_amount() > 0.9, "fully, once begun (%.2f)" % tester._arm_amount())
	var healed := await _wait_until(func() -> bool: return tester.hp >= 74.9, Loadout.KIT_TIME + 2.0)
	check(healed and tester.loadout.kits == kits0, "HEAL with it: %.0f -> %.0f, the kit used" % [hp1, tester.hp])
	# The backpack from the client: "Drop" on the bandages leaves a roll of three in front, which
	# the server and the client both have; standing there it is not taken back.
	tester.loadout.bandages = 4
	client.drop_item("bandage")
	var roll := [-1]
	var left := await _wait_until(func() -> bool:
		for pid: int in server._pickups:
			if int(server._pickups[pid].get("left_by", 0)) == tester.peer_id:
				roll[0] = pid
		return roll[0] >= 0 and client._pickups.has(roll[0]), 2.0)
	check(left and tester.loadout.bandages == 1 and int(server._pickups[roll[0]]["ammo"]) == 3, "the client drops a roll of bandages: three on the ground, one kept (%d)" % tester.loadout.bandages)
	await _seconds(0.5)
	check(server._pickups.has(roll[0]) and tester.loadout.bandages == 1, "not walked up again by the one who left it")
	if server._pickups.has(roll[0]):
		server._remove_pickup(roll[0])
		server._rpc_pickup_remove.rpc(roll[0])
	# Grenades found as loot: walked over, one more of their kind (the client sees it go); none
	# taken when the carrying limit is reached.
	var throws := {server.KIND_FRAG: "grenades", server.KIND_SMOKE: "smokes", server.KIND_FLASH: "flashes"}
	# (With the backpack worn, if one was walked over: Loadout.max_of.)
	var limits := {server.KIND_FRAG: tester.loadout.max_of("grenades"), server.KIND_SMOKE: tester.loadout.max_of("smokes"), server.KIND_FLASH: tester.loadout.max_of("flashes")}
	for kind: int in throws:
		var field: String = throws[kind]
		tester.loadout.set(field, 0)
		var gpid: int = server._next_pickup
		server._next_pickup += 1
		var at: Vector3 = tester.global_position + Vector3(0.3, 0.0, 0.0)
		server._add_pickup(gpid, kind, 0, 0, at, 0.0)
		server._rpc_pickup_add.rpc(gpid, kind, 0, 0, at, 0.0)
		var took := await _wait_until(func() -> bool: return not server._pickups.has(gpid) and int(tester.loadout.get(field)) == 1, 2.0)
		check(took, "%s lying underfoot is taken: %d carried" % [server.pickup_name_key(kind), int(tester.loadout.get(field))])
		tester.loadout.set(field, limits[kind])
		var full_pid: int = server._next_pickup
		server._next_pickup += 1
		server._add_pickup(full_pid, kind, 0, 0, at, 0.0)
		server._rpc_pickup_add.rpc(full_pid, kind, 0, 0, at, 0.0)
		await _seconds(0.5)
		check(server._pickups.has(full_pid) and int(tester.loadout.get(field)) == limits[kind], "with %d already carried it stays on the ground" % limits[kind])
		server._remove_pickup(full_pid)
		server._rpc_pickup_remove.rpc(full_pid)
	# A joiner hears of the same thing twice (the join list, then a broadcast while it loads): it is
	# listed once, and once taken nothing of it is left for the drawing to trip on.
	var twice_pid: int = server._next_pickup + 1000
	var twice_at: Vector3 = tester.global_position + Vector3(40.0, 0.0, 0.0)
	client._add_pickup(twice_pid, server.KIND_FRAG, 0, 0, twice_at, 0.0)
	client._add_pickup(twice_pid, server.KIND_FRAG, 0, 0, twice_at, 0.0)
	var twice_listed := (client._pickup_cells.get(client._pickup_cell(twice_at), []) as Array).count(twice_pid)
	client._remove_pickup(twice_pid)
	var twice_left := (client._pickup_cells.get(client._pickup_cell(twice_at), []) as Array).count(twice_pid)
	client._draw_near_pickups()
	check(twice_listed == 1 and twice_left == 0 and not client._pickups.has(twice_pid), "a thing heard of twice is listed once (%d) and gone when taken (%d left)" % [twice_listed, twice_left])
	# PUBG's "nearby" list: two things underfoot, a long gun nearest and a vest a little further;
	# the client lists both, nearest first, and asking for the vest gets the vest, not the gun.
	server._damage(-1, null, tester, 10.0, false)
	var spot: Vector3 = tester.global_position
	var gun_pid: int = server._next_pickup
	# (Past the walk-over reach, AMMO_REACH: within it the gun and the vest are taken by themselves.)
	server._drop_pickup(0, 30, 60, spot + Vector3(1.3, 0, 0))
	var vest_pid: int = server._next_pickup
	# (A level-3 one, new: better than whatever the tester wears.)
	server._drop_pickup(server.KIND_VEST, 0, 3, spot + Vector3(-1.8, 0, 0))
	var listed := await _wait_until(func() -> bool:
		tester.global_position = spot
		var l: Array = client.pickups_in_reach()
		return l.size() >= 2 and int(l[0]["pid"]) == gun_pid and l.any(func(e: Dictionary) -> bool: return int(e["pid"]) == vest_pid), 3.0)
	check(listed, "the client lists what lies underfoot, nearest first (%s)" % str(client.pickups_in_reach().map(func(e: Dictionary) -> int: return int(e["pid"]))))
	var worn: float = tester.armor
	client.request_pickup(vest_pid)
	var took := await _wait_until(func() -> bool:
		tester.global_position = spot
		return not server._pickups.has(vest_pid), 3.0)
	check(took and server._pickups.has(gun_pid) and tester.armor == 100.0, "a tap on the vest's row takes the vest (worn %.0f -> %.0f), the nearer gun stays" % [worn, tester.armor])
	var gone := await _wait_until(func() -> bool: return not client.pickups_in_reach().any(func(e: Dictionary) -> bool: return int(e["pid"]) == vest_pid), 2.0)
	check(gone, "and it leaves the client's list")
	server._remove_pickup(gun_pid)
	server._rpc_pickup_remove.rpc(gun_pid)
	# Ammo (PUBG's): walking over a box tops up the long gun's spare rounds by three magazines, up
	# to what it carries, and the box goes, on the client too; with all it can carry one stays.
	var long_gun: WeaponSim = tester.loadout.weapons[tester.loadout.primary]
	long_gun.reserve = 5
	var box_pid: int = server._next_pickup
	server._drop_pickup(server.KIND_AMMO, 0, 0, spot + Vector3(0.3, 0, 0.3))
	var topped := await _wait_until(func() -> bool:
		tester.global_position = spot
		return not server._pickups.has(box_pid), 2.0)
	var want: int = mini(5 + long_gun.data.magazine * server.AMMO_MAGS, long_gun.data.reserve)
	check(topped and long_gun.reserve == want, "walking over an ammo box tops the spare rounds up (5 -> %d, %d wanted)" % [long_gun.reserve, want])
	var box_gone := await _wait_until(func() -> bool: return not client._pickups.has(box_pid), 2.0)
	check(box_gone, "and the box goes on the client too")
	long_gun.reserve = long_gun.data.reserve
	var full_pid: int = server._next_pickup
	server._drop_pickup(server.KIND_AMMO, 0, 0, spot + Vector3(0.3, 0, 0.3))
	await _wait_until(func() -> bool:
		tester.global_position = spot
		return false, 0.6)
	check(server._pickups.has(full_pid), "carrying all it can, the box stays")
	server._remove_pickup(full_pid)
	server._rpc_pickup_remove.rpc(full_pid)
	# A red zone: marked on both sides; its shells fall in it; one standing in the open on a
	# shell's spot is hit.
	var shells_before: int = server._shells.size()
	server.start_red_zone()
	var red_shells: Array = server._shells.slice(shells_before)
	var red_seen := await _wait_until(func() -> bool: return not client.red_zone.is_empty(), 2.0)
	check(red_seen and red_shells.size() >= 10, "a red zone is marked on the client too, %d shells on their way" % red_shells.size())
	var open_spot := Vector3.INF
	for sh: Array in red_shells:
		var hit: Dictionary = server._grenade_ray((sh[0] as Vector3) + Vector3.UP * 40.0, (sh[0] as Vector3) + Vector3.DOWN * 2.0)
		if not hit.is_empty() and (hit["position"] as Vector3).y < 0.5:
			open_spot = sh[0]
			break
	if open_spot != Vector3.INF:
		tester.hp = tester.MAX_HP
		tester.armor = 0.0
		var red_hit := await _wait_until(func() -> bool:
			tester.global_position = Vector3(open_spot.x, 0.1, open_spot.z)
			return tester.hp < tester.MAX_HP or not tester.alive or tester.knocked, server.RED_WARN + server.RED_SPAN + 2.0)
		check(red_hit, "standing in the open where a red-zone shell falls hurts (hp %.0f%s)" % [tester.hp, ", knocked down" if tester.knocked else (", killed" if not tester.alive else "")])
		if tester.knocked or not tester.alive:
			tester.respawn(tester.global_position)
	else:
		check(false, "a red-zone shell falls in the open")
	await _seconds(1.0)
	check(absf(client.zone.radius - server.zone.radius) < 2.0 and client.zone.next_centre.distance_to(server.zone.next_centre) < 0.5,
		"the client sees the same circle (radius %.1f / %.1f m)" % [client.zone.radius, server.zone.radius])
	# One player far outside, one in the middle; the circle's first phase hurts 0.4 a second (PUBG's
	# first circle), so four seconds of it.
	var ids: Array = server.players.keys()
	var out_p: Node = server.players[ids[0]]
	var in_p: Node = server.players[ids[1]]
	var outside := Vector2(z.centre.x + z.radius + 40.0, z.centre.y)
	# Both standing to start (once the one outside began at 0.0 -> 0.0: killed just before, by the
	# red-zone shells or a bot, and the dead lose nothing).
	for p: Node in [out_p, in_p]:
		if not p.alive or p.knocked:
			p.respawn(p.global_position)
		# On the ground (still aboard or coming down, the circle does not count yet, as PUBG's).
		p.in_plane = false
		p.freefall = false
		p.chute = false
	var hp_out: float = out_p.hp
	var hp_in: float = in_p.hp
	# (Bots holding their fire meanwhile: this measures the circle, and a stray shot took 6 off the
	# one inside now and then.)
	var held: bool = server.bots_hold_fire
	server.bots_hold_fire = true
	# Nor red-zone shells (one inside lost 11.7 at once from no one: a shell, "last hit by
	# [0, "", 11.7]").
	var red_left: float = server._red_left
	server._red_left = INF
	server._shells.clear()
	# (Their speed held at nothing too: in a city, pinned in place, the one inside fell faster each
	# tick and was hurt by the landing once let go, "last hit by [0, "fall", 17.7]", Riyadh.)
	for i in 240:
		out_p.global_position = Vector3(outside.x, 0.1, outside.y)
		in_p.global_position = Vector3(z.centre.x, 0.1, z.centre.y)
		out_p.velocity = Vector3.ZERO
		in_p.velocity = Vector3.ZERO
		await physics_frame
	server.bots_hold_fire = held
	server._red_left = red_left
	check(out_p.hp < hp_out - 1.0, "a player outside the circle loses health (%.1f -> %.1f)" % [hp_out, out_p.hp])
	# Coming down under a parachute out there: nothing yet (it counts from the ground).
	var hp_chute: float = out_p.hp
	server.bots_hold_fire = true
	server._red_left = INF
	out_p.chute = true
	for i in 60:
		out_p.global_position = Vector3(outside.x, 40.0, outside.y)
		await physics_frame
	out_p.chute = false
	server.bots_hold_fire = held
	server._red_left = red_left
	check(is_equal_approx(out_p.hp, hp_chute), "under a parachute outside it, nothing is lost yet (%.1f -> %.1f)" % [hp_chute, out_p.hp])
	check(in_p.hp >= hp_in - 0.01 or not in_p.alive, "one inside does not lose it to the circle (%.1f -> %.1f)%s" % [hp_in, in_p.hp, "" if in_p.hp >= hp_in - 0.01 else " -- last hit by %s with '%s', %d shells, %d grenades" % [str(in_p.get_meta("last_hit_by", "?")), String(server.get("last_kill_with")), server._shells.size(), server._grenades.size()]])
	# One life a round: a fallen player stays down past the respawn time while play goes on.
	var m: TdmMatch = server.tdm
	var team0: Array = ids.filter(func(i: int) -> bool: return m.team_of(i) == 0)
	var team1: Array = ids.filter(func(i: int) -> bool: return m.team_of(i) == 1)
	# The first fall knocks down (teammates still stand); a teammate holding USE next to them
	# revives them in REVIVE_TIME. The helper is the client's player (holding USE through its
	# input); the fallen one a bot on its team, kept out of the fight meanwhile.
	var my_id: int = client.multiplayer.get_unique_id()
	var mates: Array = ids.filter(func(i: int) -> bool: return i != my_id and m.team_of(i) == m.team_of(my_id))
	var fallen: Node = server.players[mates[0]]
	var helper: Node = server.players[my_id]
	# Both inside the circle and clear of the red zone, the helper standing and whole: it was once
	# itself knocked down meanwhile (outside the circle, or under the red zone's shells), and a
	# knocked player cannot revive.
	var safe := Vector3(z.centre.x, 0.1, z.centre.y)
	var rz: Array = server.red_zone
	if not rz.is_empty():
		var rc: Vector2 = rz[0]
		var away := Vector2(z.centre.x, z.centre.y) - rc
		if away.length() < float(rz[1]) + 6.0:
			var dir2 := away.normalized() if away.length() > 0.1 else Vector2.RIGHT
			var pt := rc + dir2 * (float(rz[1]) + 6.0)
			safe = Vector3(pt.x, 0.1, pt.y)
	for who: Node in [fallen, helper]:
		if who.knocked or not who.alive:
			who.respawn(safe)
		who.hp = who.MAX_HP
		who.global_position = safe
	fallen.global_position = safe + Vector3(0.8, 0, 0)
	server._damage(server.ZONE_KILLER, null, fallen, 999.0, false)
	check(fallen.alive and fallen.knocked, "the first fall knocks the player down instead of killing")
	_use_client = true
	# The hp read on the first frame back up (read later, regeneration or a pickup could already
	# have added to it: the check once saw 35.5).
	var back_hp := [-1.0]
	var revived := await _wait_until(func() -> bool:
		helper.global_position = fallen.global_position - Vector3(0.8, 0, 0)
		# (Held there each step: its speed down would grow to a lethal landing, since falls hurt.)
		helper.velocity = Vector3.ZERO
		if not fallen.knocked and back_hp[0] < 0.0:
			back_hp[0] = fallen.hp
		return not fallen.knocked, server.REVIVE_TIME + 6.0)
	_use_client = false
	# (Back with REVIVED_HP; a stray shot may already have taken a little off.)
	var why := "helper alive %s knocked %s, %.2f m off (reach %.1f), USE held %s, same team %s, revive %.2f, fallen knocked %s alive %s" % [helper.alive, helper.knocked, helper.global_position.distance_to(fallen.global_position), server.REVIVE_REACH, helper.get_meta("use_held", false), m.team_of(helper.peer_id) == m.team_of(fallen.peer_id), fallen.revive, fallen.knocked, fallen.alive]
	check(revived and fallen.alive and back_hp[0] <= server.REVIVED_HP and back_hp[0] > 5.0, "a teammate holding USE beside them revives them (back with %.1f, %.1f now)%s" % [back_hp[0], fallen.hp, "" if revived else " -- " + why])
	# Knocked and then hit again: out for the round, past the respawn time.
	fallen.armor = 60.0
	fallen.helmet = 40.0
	# (A loaded gun too: everyone starts the round with an empty one, which stays out of the crate.)
	var fallen_gun: WeaponSim = fallen.loadout.weapons[fallen.loadout.primary]
	fallen_gun.ammo = 20
	fallen_gun.reserve = 40
	var had_gun: bool = true
	var fell_at: Vector3 = fallen.global_position
	# (What lay there before the death is not theirs: a bot that fell may have stood by a vest of
	# the loot it was going for.)
	var lying_before: Array = server._pickups.keys()
	server._damage(server.ZONE_KILLER, null, fallen, 999.0, false)
	server._damage(server.ZONE_KILLER, null, fallen, 999.0, false)
	# PUBG's death crate: a crate where they fell, their gun, vest (60) and helmet (40) round it.
	var near_fall := func(kind: int) -> int:
		for pid: int in server._pickups:
			if int(server._pickups[pid]["kind"]) == kind and (server._pickups[pid]["pos"] as Vector3).distance_to(fell_at) < server.CRATE_REACH and not pid in lying_before:
				return pid
		return -1
	var crate: int = near_fall.call(server.KIND_CRATE)
	var vest: int = near_fall.call(server.KIND_VEST)
	var helm: int = near_fall.call(server.KIND_HELMET)
	var gun := -1
	for k in server.weapon_datas.size():
		if gun < 0 and k != 1:
			gun = near_fall.call(k)
	check(crate >= 0 and (gun >= 0) == had_gun and vest >= 0 and helm >= 0 and int(server._pickups[vest]["ammo"]) == 60 and int(server._pickups[helm]["ammo"]) == 40, "killed, they leave a crate with their vest (60), helmet (40) and gun if loaded (%s) round it (%d %d %d %d)" % [had_gun, crate, gun, vest, helm])
	# (Unarmed bots passing may take the gun; they leave the vest and helmet.)
	var crate_seen := await _wait_until(func() -> bool: return crate >= 0 and client._pickups.has(crate), 2.0)
	check(crate_seen, "the client sees the crate")
	# (Many things dropped elsewhere after it, as in a match of a hundred: the crate stays. The cap on
	# things dropped took it within a few deaths: the owner's phone, Dec 14, no loot button.)
	var far_off := fell_at + Vector3(40.0, 0.0, 40.0)
	var others: Array = []
	for i in server.PICKUPS_MAX + 10:
		others.append(server._drop_pickup(server.KIND_BANDAGE, 1, 0, far_off + Vector3(i * 0.3, 0.0, 0.0)))
	check(crate >= 0 and server._pickups.has(crate) and (vest < 0 or server._pickups.has(vest)), "a death crate and its things stay however much is dropped after it (%d dropped)" % others.size())
	for pid: int in others:
		if server._pickups.has(pid):
			server._remove_pickup(pid)
			server._rpc_pickup_remove.rpc(pid)
	if crate >= 0 and vest >= 0 and helm >= 0:
		helper.armor = 0.0
		helper.helmet = 0.0
		helper.global_position = fell_at
		server._server_pick_up(helper, helm)
		check(helper.helmet == 40.0 and server._pickups.has(crate), "their helmet is taken as worn as it was (%.0f); the crate stays while the vest lies there" % helper.helmet)
		server._server_pick_up(helper, vest)
		check(helper.armor == 60.0, "and their vest (%.0f)" % helper.armor)
		# (Everything else round it too: their grenades (and bandages, if any) lie there as well now.)
		var round_it: Array = server._pickups.keys().filter(func(pid: int) -> bool:
			return pid != crate and not pid in lying_before and (server._pickups[pid]["pos"] as Vector3).distance_to(fell_at) < server.CRATE_REACH)
		check(round_it.any(func(pid: int) -> bool: return int(server._pickups[pid]["kind"]) in server.THROWABLE_KINDS or int(server._pickups[pid]["kind"]) == server.KIND_BANDAGE), "their grenades and bandages lie round the crate too (%d things round it)" % round_it.size())
		for pid: int in round_it:
			server._remove_pickup(pid)
			server._rpc_pickup_remove.rpc(pid)
		server._clear_empty_crates(fell_at)
		var crate_gone := await _wait_until(func() -> bool: return not server._pickups.has(crate) and not client._pickups.has(crate), 2.0)
		check(crate_gone, "with nothing left round it, the crate goes, on the client too")
	await _seconds(m.rules.respawn_time + 1.0)
	check(not fallen.alive and m.phase == TdmMatch.Phase.PLAYING, "knocked and hit again, the player stays down while the round goes on")
	# Last team standing: everyone on team 1 falls, team 0 wins the round.
	for i in team1:
		var p: Node = server.players[i]
		if p.alive:
			server._damage(server.ZONE_KILLER, null, p, 999.0, false)
	await _frames(5)
	check(m.phase == TdmMatch.Phase.RESULTS and m.winner == 0, "with team 1 all down, team 0 wins the round (phase %d, winner %d)" % [m.phase, m.winner])
	check(m.place_of(1) == 2 and m.place_of(0) == 1, "the fallen team is second, the winners first (%d, %d)" % [m.place_of(1), m.place_of(0)])
	# The next round: everyone back, a new circle.
	var back := await _wait_until(func() -> bool:
		return m.phase == TdmMatch.Phase.PLAYING and fallen.alive and server.zone != null, m.rules.results + m.rules.warmup + 5.0)
	check(back, "the next round starts with everyone back and a new circle")
	# The supply drop: announced to the client, and where it lands a scoped rifle, a vest and a kit.
	# (Brought forward: the drop is due AIRDROP_AFTER s into play.)
	server._airdrop_clock = server.AIRDROP_AFTER
	var announced := await _wait_until(func() -> bool:
		return server.airdrop_at != Vector3.INF and client.airdrop_at != Vector3.INF, 5.0)
	check(announced and client.airdrop_at.distance_to(server.airdrop_at) < 0.01, "a supply drop is announced, and the client knows where")
	var landed_gear := await _wait_until(func() -> bool:
		for pid: int in server._pickups:
			var pk: Dictionary = server._pickups[pid]
			if int(pk["kind"]) < server.weapon_datas.size() and server.weapon_datas[int(pk["kind"])].scope and (pk["pos"] as Vector3).distance_to(server.airdrop_at) < 2.0:
				return true
		return false, server.AIRDROP_FALL + 5.0)
	check(landed_gear, "where it lands there is a scoped rifle")

	# Bots kit themselves out (PUBG's): an armed bot with no vest, on the ground and not fighting,
	# goes for a vest lying 8 m off inside the circle and wears it. (A new round may be dropping:
	# waited for a bot on the ground; over a city the drop is longer, 40 s was not enough, Riyadh.)
	# (Found through an array: a lambda's assignment to an outer variable does not reach it.)
	var found := [null]
	var on_ground := await _wait_until(func() -> bool:
		for id: int in server._bots:
			var b: Node = server.players[id]
			if b.alive and not b.knocked and not b.chute and not b.in_plane and not b.freefall and b.grounded:
				found[0] = b
				return true
		return false, 90.0)
	check(on_ground, "a bot on the ground to watch")
	var kitter: Node = found[0]
	if kitter:
		# Armed (everyone starts a round with an empty gun, and an unarmed bot goes for guns).
		if kitter.loadout.primary_empty():
			var g: WeaponSim = kitter.loadout.weapons[kitter.loadout.primary]
			g.ammo = g.data.magazine
			g.reserve = g.data.magazine * 2
		var brain: Variant = server._bots[kitter.peer_id]
		brain.blind(15.0)
		brain.target = null
		brain.state = 0
		kitter.armor = 0.0
		kitter.helmet = 100.0
		var mid: Vector2 = server.zone.centre if server.zone else Vector2(kitter.global_position.x, kitter.global_position.z)
		var put := func(x: float, z: float) -> Vector3:
			var q := PhysicsRayQueryParameters3D.create(Vector3(x, 200.0, z), Vector3(x, -50.0, z), 1)
			var hit: Dictionary = server.get_world_3d().direct_space_state.intersect_ray(q)
			return (hit["position"] as Vector3) if not hit.is_empty() else Vector3(x, 0.0, z)
		# Off the circle's middle (an operation's bots head there when on the move: one put on it
		# stood still), the vest towards it; the bots holding their fire meanwhile (a shot heard
		# sends a bot to see, not to dress).
		kitter.global_position = put.call(mid.x - 6.0, mid.y) + Vector3(0, 0.1, 0)
		var vest_at: Vector3 = put.call(mid.x + 2.0, mid.y) + Vector3(0, -0.05, 0)
		# In a city the middle is often a roof (Baghdad: the bot stood 7 m up, the vest beyond it
		# out of reach): two street points 6 to 12 m apart near it, with a clear walk between.
		if server.map is CityMap:
			var c: CityMap = server.map
			var pair := []
			for w: Vector3 in c.waypoints:
				for w2: Vector3 in c.waypoints:
					var gap := w.distance_to(w2)
					if gap > 6.0 and gap < 12.0 and c.clear_walk(w, w2) and (pair.is_empty() or Vector2(w.x, w.z).distance_to(mid) < Vector2(pair[0].x, pair[0].z).distance_to(mid)):
						pair = [w, w2]
			if not pair.is_empty():
				kitter.global_position = pair[0] + Vector3(0, 0.1, 0)
				vest_at = pair[1] + Vector3(0, -0.05, 0)
		# (This check's bots move, holding their fire; the others' stand: bots_passive.)
		var held_fire: bool = server.bots_hold_fire
		var passive: bool = server.bots_passive
		server.bots_hold_fire = true
		server.bots_passive = false
		var vpid: int = server._next_pickup
		server._next_pickup += 1
		server._add_pickup(vpid, server.KIND_VEST, 0, 0, vest_at, 0.0)
		server._rpc_pickup_add.rpc(vpid, server.KIND_VEST, 0, 0, vest_at, 0.0)
		# Kept on patrol (not fighting, nor going to see a teammate's report: those come first).
		var calm := func() -> void:
			if brain.state != 0:
				brain.state = 0
				brain.target = null
		physics_frame.connect(calm)
		var kitted := await _wait_until(func() -> bool: return kitter.armor > 0.0, 12.0)
		physics_frame.disconnect(calm)
		# (The nearest vest it lacks: this one, or one of the loot nearer it.)
		var near_now: Vector3 = server._armour_near(kitter)
		check(kitted, "an armed bot with no vest goes for the nearest one and wears it (%.0f)%s" % [kitter.armor, "" if kitted else " -- at %s, nearest %s, route %s, state %d, alive %s, our vest there %s" % [kitter.global_position, near_now, brain._route, brain.state, kitter.alive, server._pickups.has(vpid)]])
		# Then with a vest and a helmet on but nothing to heal with: bandages lying 6 m off.
		kitter.armor = 100.0
		kitter.helmet = 100.0
		kitter.loadout.bandages = 0
		kitter.loadout.kits = 0
		# (In a city 6 m off may be inside a house or on a roof, out of its reach: a street point
		# 5 to 9 m off with a clear walk to it instead. The bandages and the grip were missed one
		# run in three, Dec 20.)
		var walk_to := func(off: float) -> Vector3:
			var at: Vector3 = put.call(kitter.global_position.x + off, kitter.global_position.z) + Vector3(0, -0.05, 0)
			if server.map is CityMap:
				var c: CityMap = server.map
				var from: Vector3 = kitter.global_position
				var best := Vector3.INF
				for w: Vector3 in c.waypoints:
					var d := Vector2(w.x, w.z).distance_to(Vector2(from.x, from.z))
					if d > 5.0 and d < 9.0 and c.clear_walk(from, w) and (best == Vector3.INF or absf(d - 6.0) < absf(Vector2(best.x, best.z).distance_to(Vector2(from.x, from.z)) - 6.0)):
						best = w
				if best != Vector3.INF:
					at = best + Vector3(0, -0.05, 0)
			return at
		var roll_at: Vector3 = walk_to.call(6.0)
		var rpid: int = server._next_pickup
		server._next_pickup += 1
		server._add_pickup(rpid, server.KIND_BANDAGE, 0, 0, roll_at, 0.0)
		server._rpc_pickup_add.rpc(rpid, server.KIND_BANDAGE, 0, 0, roll_at, 0.0)
		physics_frame.connect(calm)
		var stocked := await _wait_until(func() -> bool: return kitter.loadout.bandages > 0 or kitter.loadout.kits > 0, 12.0)
		physics_frame.disconnect(calm)
		check(stocked, "with nothing to heal with, it goes for the nearest bandages or first-aid kit (%d bandages, %d kits)" % [kitter.loadout.bandages, kitter.loadout.kits])
		# Then a grip lying 6 m off that fits its gun: it goes and fits it (as PUBG's bots kit out).
		var fit_gun: WeaponSim = server.attach_target(kitter.loadout, Attachments.GRIP)
		if fit_gun != null:
			var grip_at: Vector3 = walk_to.call(-6.0)
			var gpid: int = server._next_pickup
			server._next_pickup += 1
			server._add_pickup(gpid, server.KIND_ATTACH, 0, Attachments.GRIP, grip_at, 0.0)
			server._rpc_pickup_add.rpc(gpid, server.KIND_ATTACH, 0, Attachments.GRIP, grip_at, 0.0)
			physics_frame.connect(calm)
			var fitted := await _wait_until(func() -> bool: return fit_gun.mods & Attachments.GRIP != 0, 12.0)
			physics_frame.disconnect(calm)
			check(fitted, "a grip lying near that fits its gun: it goes and fits it (mods %d, the grip still there %s)" % [fit_gun.mods, server._pickups.has(gpid)])
		else:
			check(false, "the bot's gun takes a grip (none of its guns had room)")
		server.bots_hold_fire = held_fire
		server.bots_passive = passive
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
	r.match_mode = "op"
	# The bots stand and hold their fire: the checks measure the circle, the drop and revives, not
	# a firefight (bots shooting the players made the health checks flaky).
	r.bots_passive = true
	r.ui_enabled = false
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		if side_name == "Client" and _use_client:
			f.buttons = NetInput.USE
		if side_name == "Client" and _jump_client:
			f.buttons |= NetInput.JUMP
		return f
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
	print("OP TEST " + ("PASS" if _failures.is_empty() else "FAIL"))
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
