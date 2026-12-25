extends SceneTree
## City district integration test: each district built in a physics world (as a dedicated server
## builds it), then real rays and a real player against it. Roofs stop rays from the sky, walls
## stop rays from outside and from inside, and a player walking at a wall stays outside.
##   godot --headless --path . --script res://tests/run_city_tests.gd
## Exits with code 1 on any failure. Scripts are loaded at run time (this one is compiled before
## the autoloads exist).

const DT := 1.0 / 60.0

var _failures: PackedStringArray = []
var _checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var city_script: GDScript = load("res://scenes/maps/city_map.gd")
	# A map script that does not compile must fail the run, not hang it.
	if city_script == null or not city_script.can_instantiate():
		check(false, "city_map.gd compiles")
		_finish()
		return
	var only := OS.get_environment("WOW_CITY")
	for name: String in city_script.CITIES:
		if only != "" and not name in only.split(","):
			continue
		if (city_script.load_data(name) as Dictionary).is_empty():
			continue
		var c: Node3D = city_script.new()
		root.add_child(c)
		c.build(name, true)
		# A door in every open house's doorway, shut at first (a body cannot walk through it); then
		# open, as the walks in below need them (in a match a player or a bot opens it, F or a push).
		var doors: Array = c.doors_list
		var mid0: Vector3 = c.door_middle(0) if not doors.is_empty() else Vector3.INF
		check(doors.size() == (c.entered as Array).size() and doors.all(func(d: Dictionary) -> bool: return not d["open"]),
			"%s: %d doors, one for each open house (%d), every one shut" % [name, doors.size(), (c.entered as Array).size()])
		check(doors.is_empty() or c.door_near(mid0 + Vector3(0.9, 0.0, 0.0), 1.8) >= 0, "%s: a door is found from beside its doorway" % name)
		for i in doors.size():
			c.set_door(i, true)
		await physics_frame
		await physics_frame
		var space := c.get_world_3d().direct_space_state
		var roofs := 0
		var walls := 0
		var tried := 0
		var pick := {}
		for b: Dictionary in c.data["buildings"]:
			if tried >= 40:
				break
			var poly: PackedVector2Array = city_script._poly(b["poly"])
			# Canopies (covered souqs) are open underneath by design, and walled forts and great
			# mosques have open courtyards.
			if poly.size() < 4 or String(b["kind"]) == "roof":
				continue
			var pc: Vector2 = city_script._centroid(poly)
			if (c.walled_forts + c.great_mosques).any(func(f: PackedVector2Array) -> bool: return city_script._centroid(f).distance_to(pc) < 0.5):
				continue
			tried += 1
			var mid: Vector2 = city_script._centroid(poly)
			# A point surely inside (the middle of one of its triangles: an L-shaped footprint's
			# centre can fall outside it).
			var tri := Geometry2D.triangulate_polygon(poly)
			var inner := (poly[tri[0]] + poly[tri[1]] + poly[tri[2]]) / 3.0
			var hit_roof := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(inner.x, 400, inner.y), Vector3(inner.x, -5, inner.y), 1))
			if not hit_roof.is_empty() and (hit_roof["position"] as Vector3).y > 2.0:
				roofs += 1
			# A quarter along the wall: the middle can be an open house's doorway.
			var e := poly[0].lerp(poly[1], 0.25)
			var inward := (mid - e).normalized()
			var a3 := Vector3(e.x, 1.0, e.y)
			var i3 := Vector3(inward.x, 0, inward.y)
			var from_out := space.intersect_ray(PhysicsRayQueryParameters3D.create(a3 - i3 * 3.0, a3 + i3 * 0.4, 1))
			var from_in := space.intersect_ray(PhysicsRayQueryParameters3D.create(a3 + i3 * 0.4, a3 - i3 * 3.0, 1))
			if not from_out.is_empty() and not from_in.is_empty():
				walls += 1
			if pick.is_empty() and poly[0].distance_to(poly[1]) > 5.0 and Geometry2D.is_point_in_polygon(e + inward * 1.5, poly):
				pick = {"edge": e, "inward": inward, "poly": poly}
		check(roofs == tried, "%s: a ray from the sky stops on the roof (%d of %d buildings)" % [name, roofs, tried])
		check(walls == tried, "%s: a wall stops rays from outside and from inside (%d of %d)" % [name, walls, tried])
		if not pick.is_empty():
			var p: Node = load("res://scenes/range/net_player.gd").new()
			p.setup(77, BalanceConfig.new(), load("res://data/weapons/rifle.tres"), false)
			c.add_child(p)
			var start: Vector2 = pick["edge"] - pick["inward"] * 3.0
			p.global_position = Vector3(start.x, 0.1, start.y)
			await physics_frame
			var d: Vector2 = pick["inward"]
			for i in 180:
				var f := NetInput.new()
				f.seq = i
				f.move = Vector2(0, -1)
				f.yaw = atan2(-d.x, -d.y)
				f.buttons = NetInput.SPRINT
				p.simulate(f, DT)
			var at := Vector2(p.global_position.x, p.global_position.z)
			check(not Geometry2D.is_point_in_polygon(at, pick["poly"]), "%s: a player sprinting at a wall for 3 s stays outside (%.2f m from the wall)" % [name, at.distance_to(pick["edge"])])
		# An enterable house: a player walking at its doorway from 3 m out ends up inside, and the
		# walls beside the doorway still stop rays.
		if not (c.entered as Array).is_empty():
			var hp: PackedVector2Array = c.entered[0]
			var di: int = c.entered_doors[0]
			var da := hp[di]
			var db := hp[(di + 1) % hp.size()]
			var dmid := (da + db) * 0.5
			var ddir := (db - da).normalized()
			var dout := Vector2(ddir.y, -ddir.x)
			var walker: Node = load("res://scenes/range/net_player.gd").new()
			walker.setup(78, BalanceConfig.new(), load("res://data/weapons/rifle.tres"), false)
			c.add_child(walker)
			# (From the open ground a doorway has in front of it: DOOR_FRONT.)
			var from: Vector2 = dmid + dout * (c.DOOR_FRONT - 0.4)
			walker.global_position = Vector3(from.x, 0.1, from.y)
			await physics_frame
			for i in 150:
				var f := NetInput.new()
				f.seq = i
				f.move = Vector2(0, -1)
				f.yaw = atan2(dout.x, dout.y)
				walker.simulate(f, DT)
			var at2 := Vector2(walker.global_position.x, walker.global_position.z)
			check(Geometry2D.is_point_in_polygon(at2, hp), "%s: a player walks in through a house's doorway (%d houses open, ended %.1f m from the door)" % [name, (c.entered as Array).size(), at2.distance_to(dmid)])
			var beside := dmid + ddir * 1.2
			var wall_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(beside.x, 1.0, beside.y) + Vector3(dout.x, 0, dout.y) * 2.0, Vector3(beside.x, 1.0, beside.y) - Vector3(dout.x, 0, dout.y) * 1.0, 1))
			check(not wall_hit.is_empty(), "%s: the wall beside the doorway is solid" % name)
			walker.queue_free()
			# Every open house's doorway is clear: a ray from DOOR_FRONT out in the street, at chest
			# height, through the middle of the doorway reaches 1 m inside without hitting a wall.
			var clear_doors := 0
			for k in (c.entered as Array).size():
				var hk: PackedVector2Array = c.entered[k]
				var dk: int = c.entered_doors[k]
				var ka := hk[dk]
				var kb := hk[(dk + 1) % hk.size()]
				var kmid := (ka + kb) * 0.5
				var kdir := (kb - ka).normalized()
				var kout := Vector3(kdir.y, 0, -kdir.x)
				var km := Vector3(kmid.x, 1.3, kmid.y)
				if space.intersect_ray(PhysicsRayQueryParameters3D.create(km + kout * (c.DOOR_FRONT - 0.1), km - kout * 1.0, 1)).is_empty():
					clear_doors += 1
			check(clear_doors == (c.entered as Array).size(), "%s: every open house's doorway is clear from the street (%d of %d)" % [name, clear_doors, (c.entered as Array).size()])
		# A walled fort (Al Masmak): a player walking in at its gate ends in the open courtyard
		# (rays from above reach the ground there), and the wall beside the gate is solid.
		for k in (c.walled_forts as Array).size():
			var gm: Vector2 = c.fort_gates[k][0]
			var go: Vector2 = c.fort_gates[k][1]
			var fwalker: Node = load("res://scenes/range/net_player.gd").new()
			fwalker.setup(79, BalanceConfig.new(), load("res://data/weapons/rifle.tres"), false)
			c.add_child(fwalker)
			var fstart := gm + go * 4.0
			fwalker.global_position = Vector3(fstart.x, 0.1, fstart.y)
			await physics_frame
			for i in 240:
				var f := NetInput.new()
				f.seq = i
				f.move = Vector2(0, -1)
				f.yaw = atan2(go.x, go.y)
				fwalker.simulate(f, DT)
			var fat := Vector2(fwalker.global_position.x, fwalker.global_position.z)
			var in_yard: bool = Geometry2D.is_point_in_polygon(fat, c.walled_forts[k])
			var sky := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(fat.x, 400.0, fat.y), Vector3(fat.x, -1.0, fat.y), 1))
			var open_above: bool = not sky.is_empty() and (sky["position"] as Vector3).y < 0.5
			check(in_yard and open_above, "%s: a player walks in at the fort's gate into its open courtyard (%.1f m in, ground %s)" % [name, fat.distance_to(gm), "open" if open_above else "covered"])
			var gd := go.orthogonal()
			var side := gm + gd * 4.0
			var side_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(side.x, 1.5, side.y) + Vector3(go.x, 0, go.y) * 3.0, Vector3(side.x, 1.5, side.y) - Vector3(go.x, 0, go.y) * 3.0, 1))
			check(not side_hit.is_empty(), "%s: the fort's wall beside the gate stops a shot" % name)
			# The minimap draws the fort open inside: its courtyard as ground, its walls high.
			var yard: Vector2 = c._centroid(c.walled_forts[k])
			var mh: PackedFloat32Array = c.minimap_heights(yard - Vector2(0.5, 0.5), 1.0, 1)
			var wall_pt := gm - go * 0.8 + go.orthogonal() * 4.0
			var mw: PackedFloat32Array = c.minimap_heights(wall_pt - Vector2(0.25, 0.25), 0.5, 1)
			check(mh[0] < 0.5 and mw[0] > 5.0, "%s: the minimap shows the fort's courtyard open (%.1f m) and its wall (%.1f m)" % [name, mh[0], mw[0]])
			fwalker.queue_free()
		# A great courtyard mosque (the Umayyad Mosque): its courtyard open to the sky, its tallest
		# minaret solid to over 30 m (rays stop on it).
		for k in (c.great_mosques as Array).size():
			var yd: Vector2 = c.great_yards[k]
			var ysky := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(yd.x, 400.0, yd.y), Vector3(yd.x, -1.0, yd.y), 1))
			var mn: Vector2 = c.great_minarets[k]
			var msky := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(mn.x, 400.0, mn.y), Vector3(mn.x, -1.0, mn.y), 1))
			check(not ysky.is_empty() and (ysky["position"] as Vector3).y < 0.5 and not msky.is_empty() and (msky["position"] as Vector3).y > 30.0,
				"%s: a great mosque's courtyard is open (%.1f m) and its minaret stands (%.1f m)" % [name, (ysky["position"] as Vector3).y if not ysky.is_empty() else -1.0, (msky["position"] as Vector3).y if not msky.is_empty() else -1.0])
		# A stair: a player starting on its first step and walking up it ends on the floor
		# above.
		if not (c.stairs as Array).is_empty():
			var s0: Dictionary = c.stairs[0]
			var sdir: Vector2 = s0["dir"]
			var foot: Vector2 = (s0["start"] as Vector2) + (s0["in"] as Vector2) * 0.5 + sdir * 0.15
			var climber: Node = load("res://scenes/range/net_player.gd").new()
			climber.setup(79, BalanceConfig.new(), load("res://data/weapons/rifle.tres"), false)
			c.add_child(climber)
			climber.global_position = Vector3(foot.x, 0.1, foot.y)
			await physics_frame
			for i in 240:
				var f := NetInput.new()
				f.seq = i
				f.move = Vector2(0, -1) if i < 200 else Vector2.ZERO
				f.yaw = atan2(-sdir.x, -sdir.y)
				climber.simulate(f, DT)
			var top: float = s0["top"]
			check(climber.global_position.y > top - 0.3, "%s: a player walks up a house's stair to the floor above (%d houses with one, ended %.2f m up, floor at %.1f m)" % [name, c.upper_floors, climber.global_position.y, top])
			# Steps up there are heard muffled from the room below (through the floor), and plainly
			# from beside them on the same floor.
			var upf: Vector3 = climber.global_position
			var below := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(upf.x, top - 0.2, upf.z), Vector3(upf.x, -1.0, upf.z), 1))
			if not below.is_empty() and (below["position"] as Vector3).y < 0.5:
				var ear_below := Vector3(upf.x, (below["position"] as Vector3).y + 1.6, upf.z)
				# (Beside: 1.5 m off on the same floor, the first way round with the room open to it.)
				var eye := upf + Vector3(0, 1.6, 0)
				var ear_beside := eye
				# (On along the stair's way first, into the room above: the first open way round could
				# look back over the stair's opening, whose edge then stood between, Cairo.)
				var ways: Array = [Vector3(sdir.x, 0, sdir.y)]
				for k in 8:
					ways.append(Vector3(cos(k * TAU / 8.0), 0, sin(k * TAU / 8.0)))
				for way: Vector3 in ways:
					var to := eye + way * 1.5
					if space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, to, 1)).is_empty():
						ear_beside = to
						break
				var from_below: bool = RangeFx.occluded(space, ear_below, upf)
				var from_beside: bool = RangeFx.occluded(space, ear_beside, upf)
				check(from_below and not from_beside,
					"%s: steps on the upper floor are muffled from the room below (%s), not from beside them (%s; at %s, ear below %s, beside %s)" % [name, from_below, from_beside, upf, ear_below, ear_beside])
			else:
				print("  note  %s: no open room under the stair's top" % name)
			climber.queue_free()
		# Pavements: none inside a building or on another street, and where a ray comes down on the
		# middle of one it stands CURB_H up (walked on, over its ramps).
		var walks: Array = c.sidewalk_pieces
		var walk_bad := 0
		var on_walk := 0
		for wp: Array in walks:
			var wa: Vector2 = wp[0]
			var wb: Vector2 = wp[1]
			var wout: Vector2 = wp[2]
			var wmid: Vector2 = (wa + wb) * 0.5 + wout * (float(wp[3]) + float(wp[4]) * 0.5)
			if c._in_building(wmid):
				walk_bad += 1
			if on_walk < 20:
				var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(wmid.x, 1.0, wmid.y), Vector3(wmid.x, -1.0, wmid.y)))
				if not down.is_empty() and absf((down["position"] as Vector3).y - c.CURB_H) < 0.01:
					on_walk += 1
		check(walk_bad == 0 and (walks.is_empty() or on_walk == mini(20, walks.size())), "%s: %d pieces of pavement, none in a building (%d), the first %d stood on at %.2f m" % [name, walks.size(), walk_bad, on_walk, c.CURB_H])
		# Zebra crossings: each on its street, back from the junction, none in a building.
		var zebras: Array = c.crossings
		var zebra_bad := 0
		for z: Array in zebras:
			if not c._on_street(z[0]) or c._in_building(z[0]):
				zebra_bad += 1
		check(zebra_bad == 0, "%s: %d zebra crossings, all on the street (%d off it or in a building)" % [name, zebras.size(), zebra_bad])
		# Roof water tanks: solid (a ray down onto one stops at its top) and on a roof (under it, the
		# roof at the tank's foot).
		var tanks: Array = c.roof_tanks
		var tank_bad := 0
		for tk: Array in tanks:
			var foot: Vector3 = tk[0]
			var tall: float = tk[2]
			var hit_top := space.intersect_ray(PhysicsRayQueryParameters3D.create(foot + Vector3(0, tall + 2.0, 0), foot + Vector3(0, -1.0, 0)))
			if hit_top.is_empty() or absf((hit_top["position"] as Vector3).y - (foot.y + tall)) > 0.05:
				tank_bad += 1
		check(tank_bad == 0, "%s: %d water tanks on roofs, each solid to its top (%d not)" % [name, tanks.size(), tank_bad])
		# Maghrebi towns: arches across the narrow lanes, each over open ground between two houses.
		if String(c.data.get("style", "")) == "maghrebi":
			var arches: Array = c.alley_arches
			var arch_bad := 0
			for am: Vector2 in arches:
				if c._in_building(am):
					arch_bad += 1
			check(arches.size() >= 10 and arch_bad == 0, "%s: %d arches across its lanes, each over open ground (%d not)" % [name, arches.size(), arch_bad])
		# The stairs' rooms on roofs: solid to their slab, and the roof by their door clear to stand on.
		var rooms: Array = c.stair_rooms
		var room_bad := 0
		for rm: Array in rooms:
			var base: Vector3 = rm[0]
			var al: Vector2 = rm[1]
			var room_top: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(base + Vector3(0, c.STAIR_ROOM.y + 2.0, 0), base + Vector3(0, -1.0, 0)))
			var door2: Vector2 = Vector2(base.x, base.z) + Vector2(-al.y, al.x) * (c.STAIR_ROOM.z * 0.5 + 0.6)
			var by_door := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(door2.x, base.y + 2.0, door2.y), Vector3(door2.x, base.y - 1.0, door2.y)))
			if room_top.is_empty() or absf((room_top["position"] as Vector3).y - (base.y + c.STAIR_ROOM.y)) > 0.05 \
					or by_door.is_empty() or absf((by_door["position"] as Vector3).y - base.y) > 0.05:
				room_bad += 1
				print("  note  %s: stair room at %s, top hit %s, by the door %s hit %s on %s" % [name, base, room_top.get("position", "none"), door2, by_door.get("position", "none"), by_door.get("collider", "none")])
		check(room_bad == 0, "%s: %d stair rooms on roofs, each solid with the roof clear by its door (%d not)" % [name, rooms.size(), room_bad])
		# A flight up to the roof: a player starting on its first step, on the upper floor, ends on
		# the roof.
		if not (c.roof_stairs as Array).is_empty():
			var r0: Dictionary = c.roof_stairs[0]
			var rdir: Vector2 = r0["dir"]
			var rfoot: Vector2 = (r0["start"] as Vector2) + (r0["in"] as Vector2) * 0.5 + rdir * 0.15
			var roofer: Node = load("res://scenes/range/net_player.gd").new()
			roofer.setup(78, BalanceConfig.new(), load("res://data/weapons/rifle.tres"), false)
			c.add_child(roofer)
			roofer.global_position = Vector3(rfoot.x, float(r0["base"]) + 0.1, rfoot.y)
			await physics_frame
			for i in 240:
				var f := NetInput.new()
				f.seq = i
				f.move = Vector2(0, -1) if i < 200 else Vector2.ZERO
				f.yaw = atan2(-rdir.x, -rdir.y)
				roofer.simulate(f, DT)
			var rtop: float = r0["top"]
			var sky := space.intersect_ray(PhysicsRayQueryParameters3D.create(roofer.global_position + Vector3(0, 2.0, 0), roofer.global_position + Vector3(0, 60.0, 0), 1))
			check(roofer.global_position.y > rtop - 0.3 and sky.is_empty(), "%s: a player walks up from the upper floor onto the roof, under open sky (%d flights to a roof, ended %.2f m up, roof at %.1f m)" % [name, (c.roof_stairs as Array).size(), roofer.global_position.y, rtop])
			# Off the roof (the owner, Nov 1: "I cannot jump off the house"): running out at the
			# parapet beside the stair's head with jump held, the player goes over it and down.
			var out: Vector2 = -(r0["in"] as Vector2)
			var stood: float = roofer.global_position.y
			var lowest := stood
			var vaulted := 0.0
			for i in 300:
				var f := NetInput.new()
				f.seq = 240 + i
				f.move = Vector2(0, -1)
				f.yaw = atan2(-out.x, -out.y)
				f.buttons = NetInput.SPRINT | (NetInput.JUMP if i % 10 == 0 else 0)
				roofer.simulate(f, DT)
				lowest = minf(lowest, roofer.global_position.y)
				if roofer.vault_left > 0.0:
					vaulted += DT
			check(lowest < stood - 3.0, "%s: running at the roof's parapet and jumping goes over it and down (from %.1f m to %.1f m)" % [name, stood, lowest])
			check(vaulted > 0.7, "%s: over the parapet takes as long as a real vault (%.2f s)" % [name, vaulted])
			roofer.queue_free()
		else:
			# (Cairo's and Abu Dhabi's open houses are taller than one flight: no roof is reached.)
			print("  note  %s: no house with a flight to its roof" % name)
		# Upstairs windows are real openings: a ray from inside through a window's middle goes out,
		# one beside it at the same height hits the wall.
		var through := 0
		var blocked := 0
		var tried_w := 0
		for s1: Dictionary in c.stairs:
			var hp2: PackedVector2Array = s1["poly"]
			for wi in hp2.size():
				# (The door's wall keeps its upstairs windows closed.)
				if wi == c.door_edge(hp2):
					continue
				for wn: Array in c._upper_windows(hp2, wi, float(s1["h"]), int(s1["levels"])):
					var wa := hp2[wi]
					var wb := hp2[(wi + 1) % hp2.size()]
					var wd := (wb - wa).normalized()
					var wout := Vector2(wd.y, -wd.x)
					var wc := wa + wd * float(wn[0])
					var wy := float(wn[1]) + float(wn[2]) * 0.5
					var o_in := Vector3(wc.x - wout.x * 0.6, wy, wc.y - wout.y * 0.6)
					var o_out := Vector3(wc.x + wout.x * 0.6, wy, wc.y + wout.y * 0.6)
					var beside := wd * (float(wn[3]) * 0.5 + 0.3)
					tried_w += 1
					if space.intersect_ray(PhysicsRayQueryParameters3D.create(o_in, o_out, 1)).is_empty():
						through += 1
					if not space.intersect_ray(PhysicsRayQueryParameters3D.create(o_in + Vector3(beside.x, 0, beside.y), o_out + Vector3(beside.x, 0, beside.y), 1)).is_empty():
						blocked += 1
					if tried_w >= 20:
						break
				if tried_w >= 20:
					break
			if tried_w >= 20:
				break
		if tried_w > 0:
			check(through == tried_w and blocked >= tried_w - 2, "%s: upstairs windows open (%d of %d let a ray out; the wall beside stops %d)" % [name, through, tried_w, blocked])
		# A place upstairs in a house: a player steered along route() from the street outside
		# (through the doorway and up the stair) gets there.
		var spot := {}
		var roof_spot := {}
		for hs: Dictionary in c.house_spots:
			if hs.get("roof", false):
				if roof_spot.is_empty():
					roof_spot = hs
			elif (hs["to"] as Vector3).y > 1.0 and spot.is_empty():
				spot = hs
		if not spot.is_empty():
			var at2: Vector3 = await _walk_route(c, spot)
			var end_d: float = at2.distance_to(spot["to"])
			check(end_d < 1.5, "%s: a player steered along the route reaches a place upstairs in a house (%d places in houses, %.1f m off, %.1f m up)" % [name, (c.house_spots as Array).size(), end_d, at2.y])
		# And one on a roof: from the street, through the doorway, up both flights.
		if not roof_spot.is_empty():
			var at3: Vector3 = await _walk_route(c, roof_spot)
			var end3: float = at3.distance_to(roof_spot["to"])
			check(end3 < 1.5, "%s: a player steered along the route reaches a place on a roof (%.1f m off, %.1f m up, roof at %.1f m)" % [name, end3, at3.y, (roof_spot["to"] as Vector3).y - 0.1])
		# A place in a walled fort's courtyard (a fort in the fighting area): reached the same way,
		# through the gate.
		for k in (c.walled_forts as Array).size():
			var gk: Vector2 = c.fort_gates[k][0] - c.play_centre()
			if absf(gk.x) > c.play_half().x or absf(gk.y) > c.play_half().y:
				continue
			var in_fort: Array = (c.house_spots as Array).filter(func(hs: Dictionary) -> bool:
				var t: Vector3 = hs["to"]
				return Geometry2D.is_point_in_polygon(Vector2(t.x, t.z), c.walled_forts[k]))
			check(not in_fort.is_empty(), "%s: bots have places in the fort's courtyard (%d)" % [name, in_fort.size()])
			if not in_fort.is_empty():
				var at3: Vector3 = await _walk_route(c, in_fort[in_fort.size() - 1])
				var fd: float = at3.distance_to(in_fort[in_fort.size() - 1]["to"])
				check(fd < 1.5, "%s: a player steered along the route reaches a place in the fort's courtyard (%.1f m off)" % [name, fd])
		# A route between two far street points follows the streets: no leg of it crosses a
		# building (sampled every metre at chest height).
		var w: PackedVector3Array = c.waypoints
		var r: Array = c.route(w[0], w[w.size() - 1])
		var crossings := 0
		var length := 0.0
		var prev: Vector3 = w[0]
		for q: Vector3 in r:
			var d := prev.distance_to(q)
			length += d
			for k in int(d):
				var m := prev.lerp(q, (k + 0.5) / d)
				# More than a metre in: a centre line along a narrow lane brushing a footprint's
				# edge is the sources not lining up, not a blocked street.
				if c.inside_depth(Vector2(m.x, m.z)) > 1.0:
					crossings += 1
			prev = q
		check(r.size() >= 2 and crossings <= 12, "%s: a route across the district follows the streets (%d corners, %.0f m, %d m more than 1 m inside a building)" % [name, r.size(), length, crossings])
		_townsfolk_take_shelter(c, name)
		_indoors(c, name)
		await _tpp_by_wall(c, name)
		_off_the_mosques(c, name)
		_furniture_in_rooms(c, name)
		_baghdad_rooms(c, name)
		_baghdad_roofs(c, name)
		_baghdad_shops_open(c, name)
		_place_names(c, name)
		_parked_cars_ok(c, name)
		_clutter_ok(c, name)
		_routes_in_and_out(c, name)
		_canopy_posts_ok(c, name)
		# Grass (drawn by clients; planted here by hand on the server's build): tufts in the
		# open, none inside a building nor on a street.
		var tufts: Array = c._grass()
		var bad_in := 0
		var bad_street := 0
		for x: Transform3D in tufts:
			var p := Vector2(x.origin.x, x.origin.z)
			bad_in += 1 if c.inside_depth(p) > 0.0 else 0
			for s: Dictionary in c.data["streets"]:
				var pts: Array = s["pts"]
				for i in pts.size() - 1:
					var q := Geometry2D.get_closest_point_to_segment(p, Vector2(pts[i][0], pts[i][1]), Vector2(pts[i + 1][0], pts[i + 1][1]))
					if q.distance_to(p) < float(s["width"]) * 0.5:
						bad_street += 1
						break
		check(tufts.size() > 500 and bad_in == 0 and bad_street == 0, "%s: grass grows in the open (%d tufts; %d inside a building, %d on a street)" % [name, tufts.size(), bad_in, bad_street])
		# Batched in small cells, each drawn only near the view (not whole 100 m chunks): the grass's
		# batches (told by the tufts' shader with its tint) are one per GRASS_CELL square the tufts
		# stand in. (Counted: the headless renderer keeps no instance positions to measure.)
		var squares := {}
		for x: Transform3D in tufts:
			squares[Vector2i(floori(x.origin.x / c.GRASS_CELL), floori(x.origin.z / c.GRASS_CELL))] = true
		var cells := 0
		var far := 0.0
		for mmi: MultiMeshInstance3D in c.find_children("*", "MultiMeshInstance3D", false, false):
			var mesh: Mesh = mmi.multimesh.mesh
			var mat := mesh.surface_get_material(0) as ShaderMaterial if mesh else null
			if mat and mat.get_shader_parameter("tint") != null and mmi.multimesh.instance_count > 0:
				cells += 1
				far = mmi.visibility_range_end
		check(cells == squares.size() * 2 or cells == squares.size(), "%s: grass in %d batches for %d squares of %.0f m, drawn to %.0f m" % [name, cells, squares.size(), c.GRASS_CELL, far])
		c.queue_free()
		await physics_frame
	_finish()


func check(cond: bool, msg: String) -> void:
	_checks += 1
	print(("  ok    " if cond else "  FAIL  ") + msg)
	if not cond:
		_failures.append(msg)


func _finish() -> void:
	print("")
	print("%d checks, %d failed" % [_checks, _failures.size()])
	print("CITY TEST " + ("PASS" if _failures.is_empty() else "FAIL"))
	quit(0 if _failures.is_empty() else 1)


## Canopies stand on posts (none floats: three at least each), and no post is in a doorway's way, on a street point
## or the line between two (where bots walk and players spawn) or on a spot inside a house the bots
## go to.
func _canopy_posts_ok(c: Node, name: String) -> void:
	var canopies := 0
	for b: Dictionary in c.data["buildings"]:
		canopies += 1 if String(b["kind"]) == "roof" else 0
	var by_door := 0
	var on_points := 0
	for post: Vector2 in c.canopy_posts:
		for f: Vector2 in c._door_fronts:
			by_door += 1 if f.distance_to(post) < 1.3 else 0
		for w: Vector3 in c.waypoints:
			on_points += 1 if Vector2(w.x, w.z).distance_to(post) < 0.7 else 0
		for hs: Dictionary in c.house_spots:
			for v: Vector3 in (hs["via"] as Array) + [hs["to"]]:
				on_points += 1 if v.y < 1.0 and Vector2(v.x, v.z).distance_to(post) < 0.7 else 0
		# And not on the way between two street points (the bots walk those lines).
		var g: AStar3D = c._graph
		for id in g.get_point_ids():
			var pa := g.get_point_position(id)
			for nb in g.get_point_connections(id):
				if nb > id:
					var pb := g.get_point_position(nb)
					var a2 := Vector2(pa.x, pa.z)
					var b2 := Vector2(pb.x, pb.z)
					on_points += 1 if post.distance_to(Geometry2D.get_closest_point_to_segment(post, a2, b2)) < 0.7 else 0
	check((canopies == 0 or c.canopy_posts.size() >= 3 * canopies) and by_door == 0 and on_points == 0, "%s: %d canopies on %d posts, none before a doorway (%d) or on a bot's way (%d)" % [name, canopies, c.canopy_posts.size(), by_door, on_points])
	var sets: Variant = c.radios
	check(sets.places.size() >= 2, "%s: %d radios by its doors" % [name, sets.places.size()])
	# The pigeons (Flocks): some in every city, each on clear ground, found in no time.
	var flocks_t := Time.get_ticks_msec()
	var flocks: Variant = c.flocks()
	flocks_t = Time.get_ticks_msec() - flocks_t
	var shut_in: int = flocks.places.filter(func(f: Array) -> bool: return c._in_building(f[0]) or c._in_water(f[0])).size()
	check(flocks.places.size() >= 5 and shut_in == 0, "%s: %d flocks of pigeons, on open ground (%d not), in %d ms" % [name, flocks.places.size(), shut_in, flocks_t])


## Parked cars: some along the wide streets, none in a building or before a doorway, and no
## street point (where bots walk and players spawn) inside one.
func _parked_cars_ok(c: Node, name: String) -> void:
	var in_building := 0
	for car: Array in c.cars:
		var mid: Vector2 = car[0]
		var along: Vector2 = car[1]
		var side := Vector2(along.y, -along.x)
		for q: Vector2 in [mid + along * float(car[2]), mid - along * float(car[2]), mid + side * float(car[3]), mid - side * float(car[3])]:
			if c.inside_depth(q) > 0.0:
				in_building += 1
	var by_door := 0
	for f: Vector2 in c._door_fronts:
		if c._in_a_car(f, 0.0):
			by_door += 1
	var on_points := 0
	for w: Vector3 in c.waypoints:
		if c._in_a_car(Vector2(w.x, w.z), 0.3):
			on_points += 1
	var spawn_in := 0
	for i in 8:
		var sp: Vector3 = c.spawn_point(i)
		if c._in_a_car(Vector2(sp.x, sp.z), 0.3):
			spawn_in += 1
	check(in_building == 0 and by_door == 0 and on_points == 0 and spawn_in == 0, "%s: %d parked cars, none in a building (%d corners), before a doorway (%d), on a street point (%d) or a spawn (%d)" % [name, (c.cars as Array).size(), in_building, by_door, on_points, spawn_in])


## The landmark is found (all but Abu Dhabi, which has none named), and a route from the street to
## every open house's spot and back out of it comes back with points: the routes in and out of
## houses call each other, and once went round for ever (a stack overflow on Cairo's landmark).
func _routes_in_and_out(c: Node, name: String) -> void:
	var lm: Dictionary = c.landmark()
	if name != "abudhabi":
		check(not lm.is_empty(), "%s: the landmark is found (%s)" % [name, lm.get("en", "none")])
	var street: Vector3 = c.waypoints[0]
	var bad := 0
	var n := 0
	for hs: Dictionary in c.house_spots:
		n += 1
		var into: Array = c.route(street, hs["to"])
		var out: Array = c.route(hs["to"], street)
		if into.is_empty() or out.is_empty() or (into.back() as Vector3).distance_to(hs["to"]) > 0.01 or (out.back() as Vector3).distance_to(street) > 0.01:
			bad += 1
	check(bad == 0, "%s: routes into and out of every open house's spot (%d, %d wrong)" % [name, n, bad])


## Things by the walls: some in every city, none inside a building or within 1.3 m of a doorway's
## front, and no street point (bots walk, players spawn) within 0.6 m of a solid one.
func _clutter_ok(c: Node, name: String) -> void:
	var inside := 0
	var by_door := 0
	var on_points := 0
	for cl: Array in c.clutter_spots:
		var p: Vector2 = cl[0]
		if c.inside_depth(p) > 0.0:
			inside += 1
		for f: Vector2 in c._door_fronts:
			if f.distance_to(p) < 1.3:
				by_door += 1
		if cl[1]:
			for w: Vector3 in c.waypoints:
				if Vector2(w.x, w.z).distance_to(p) < 0.6:
					on_points += 1
	var spawn_in := 0
	for i in 8:
		var sp: Vector3 = c.spawn_point(i)
		for cl: Array in c.clutter_spots:
			if cl[1] and Vector2(sp.x, sp.z).distance_to(cl[0]) < 0.6:
				spawn_in += 1
	check(not c.clutter_spots.is_empty() and inside == 0 and by_door == 0 and on_points == 0 and spawn_in == 0, "%s: %d things by the walls (%d solid), none in a building (%d), at a doorway (%d), on a street point (%d) or a spawn (%d)" % [name, c.clutter_spots.size(), c.props.get("clutter_solid", 0), inside, by_door, on_points, spawn_in])


## Names under the minimap: on the street points of the fighting area, most are named (a street or
## a landmark), and in the middle of a named landmark its own name comes first.
func _place_names(c: Node, name: String) -> void:
	var centre: Vector2 = c.play_centre()
	var tried := 0
	var named := 0
	var sample := ""
	for w: Vector3 in c.waypoints:
		if Vector2(w.x, w.z).distance_to(centre) > 100.0:
			continue
		tried += 1
		var n: String = c.place_name(Vector2(w.x, w.z), true)
		if n != "":
			named += 1
			if sample == "":
				sample = n
	var landmark := ""
	var got := ""
	for b: Dictionary in c.data["buildings"]:
		if CityMap.arabic_or_none(String(b.get("name_ar", ""))) != "" and String(b["kind"]) in ["mosque", "fort"]:
			var poly: PackedVector2Array = c._poly(b["poly"])
			var tri := Geometry2D.triangulate_polygon(poly)
			if tri.size() < 3:
				continue
			var inner := (poly[tri[0]] + poly[tri[1]] + poly[tri[2]]) / 3.0
			landmark = String(b["name_ar"]).replace("\u200f", "").strip_edges()
			got = c.place_name(inner, true)
			break
	# (Historic Jeddah's map data names 15 of its 170 streets, against Riyadh's 78 of 158: a lower
	# share expected there, not names made up.)
	# Tripoli's old city: 8 of its lanes' 58 points near the fighting are named in the data (its
	# zanqas mostly are not): the same.
	# (Names in Arabic only, Dec 25: Jeddah's are half in English, Baghdad's lanes mostly numbers, Dubai's too.)
	var share: float = {"jeddah": 0.1, "tripoli": 0.1, "baghdad": 0.2, "dubai": 0.3}.get(name, 0.4)
	check(tried > 0 and named >= tried * share and (landmark == "" or got == landmark), "%s: places have names under the minimap (%d of %d street points near the fighting named, e.g. \"%s\"; inside \"%s\": \"%s\")" % [name, named, tried, sample, landmark, got])


## The open houses' furniture (laid out by hand here: the server's build has none): every cushion
## and rug wholly inside its house, none in front of a doorway.
func _furniture_in_rooms(c: Node, name: String) -> void:
	var outside := 0
	var by_door := 0
	for k in (c.entered as Array).size():
		var poly: PackedVector2Array = c.entered[k]
		var door: int = c.entered_doors[k]
		var before: int = (c._cushions as Array).size()
		var rugs_before: int = (c._rugs as Array).size()
		c._furnish(poly, door, {})
		var da := poly[door]
		var db := poly[(door + 1) % poly.size()]
		var door_mid := (da + db) * 0.5
		for i in range(before, (c._cushions as Array).size()):
			var x: Transform3D = c._cushions[i]
			for corner: Vector3 in [Vector3(-0.49, 0, 0), Vector3(0.49, 0, 0), Vector3(-0.49, 0, 0.7), Vector3(0.49, 0, 0.7)]:
				var w := x * corner
				if not Geometry2D.is_point_in_polygon(Vector2(w.x, w.z), poly):
					outside += 1
			if Vector2(x.origin.x, x.origin.z).distance_to(door_mid) < 1.2:
				by_door += 1
		for i in range(rugs_before, (c._rugs as Array).size()):
			var r: Transform3D = c._rugs[i]
			for corner: Vector3 in [Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, -0.5), Vector3(0.5, 0, 0.5), Vector3(-0.5, 0, 0.5)]:
				var w := r * corner
				if not Geometry2D.is_point_in_polygon(Vector2(w.x, w.z), poly):
					outside += 1
	var n_c: int = (c._cushions as Array).size()
	var n_r: int = (c._rugs as Array).size()
	# (At least 5 cushions a house on average: Abu Dhabi has only 2 open houses.)
	check(n_c >= (c.entered as Array).size() * 5 and outside == 0 and by_door == 0, "%s: the open houses are furnished (%d cushions, %d rugs in %d houses; %d corners outside a house, %d cushions by a doorway)" % [name, n_c, n_r, (c.entered as Array).size(), outside, by_door])
	# Steps on a rug are soft (Range._footsteps): standing in a rug's middle is on it, a metre past
	# its end is not.
	if n_r > 0:
		c._rug_grid.clear()
		var on := 0
		var off := 0
		for i in mini(n_r, 40):
			var r: Transform3D = c._rugs[i]
			on += int(c.on_rug(r.origin + Vector3.UP * 0.05))
			off += int(c.on_rug(r * Vector3(0.5, 0, 0) + r.basis.x.normalized() * 1.0 + Vector3.UP * 0.05))
		check(on == mini(n_r, 40) and off == 0, "%s: a step on a rug is known (%d of %d middles on, %d points past the end)" % [name, on, mini(n_r, 40), off])


## Baghdad's rooms (styles/baghdadi_home.gd): furnished, and the solid pieces (wardrobe, stand,
## fridge, cabinet) clear of every place the bots and the loot use and of the ways to them, by a
## player's width.
func _baghdad_rooms(c: Node, name: String) -> void:
	if not c.has_meta("baghdad_home"):
		return
	var s: Dictionary = c.get_meta("baghdad_home")
	var body: Node = c.get_node_or_null("BaghdadHomes")
	var boxes: Array = []
	if body:
		for cs in body.get_children():
			if cs is CollisionShape3D and (cs as CollisionShape3D).shape is BoxShape3D:
				boxes.append([(cs as CollisionShape3D).transform, ((cs as CollisionShape3D).shape as BoxShape3D).size])
	var blocked := 0
	var tried := 0
	for hs: Dictionary in c.house_spots:
		var pts: Array[Vector3] = []
		for v: Vector3 in hs.get("via", []):
			pts.append(v)
		pts.append(hs["to"])
		for l: Vector3 in hs.get("loot", PackedVector3Array()):
			pts.append(l)
		for k in pts.size():
			var seg: Array[Vector3] = [pts[k]]
			if k > 0 and k < (hs.get("via", []) as Array).size() + 1:
				for t in 4:
					seg.append(pts[k - 1].lerp(pts[k], (t + 1) / 5.0))
			for p in seg:
				tried += 1
				for b: Array in boxes:
					# (Only a place on the piece's own floor: a way across the room below an upstairs
					# bed is not in its way.)
					var floor_y: float = (b[0] as Transform3D).origin.y - (b[1] as Vector3).y * 0.5
					if absf(p.y - 0.1 - floor_y) > 1.3:
						continue
					var local: Vector3 = (b[0] as Transform3D).affine_inverse() * Vector3(p.x, (b[0] as Transform3D).origin.y, p.z)
					var half: Vector3 = (b[1] as Vector3) * 0.5 + Vector3(0.35, 0, 0.35)
					if absf(local.x) < half.x and absf(local.z) < half.z:
						blocked += 1
						break
	check(int(s["pieces"]) >= int(s["houses"]) and boxes.size() > 0 and blocked == 0, "%s: the rooms are furnished as Baghdad's (%d pieces in %d houses, %d of them upstairs, %d solid, %d dropped off another house's way), none in the way of the %d places and ways in, on either floor (%d)" % [name, s["pieces"], s["houses"], s.get("upstairs", 0), boxes.size(), s.get("dropped", 0), tried, blocked])


## Baghdad's roofs: washing lines, coolers and beds out on them; no cooler (solid) on a roof place
## or way the bots use, or over a stair's opening.
func _baghdad_roofs(c: Node, name: String) -> void:
	if not c.has_meta("baghdad_roofs"):
		return
	var counts: Dictionary = c.get_meta("baghdad_roofs")
	var body: Node = c.get_node_or_null("BaghdadRoofs")
	var boxes: Array = []
	if body:
		for cs in body.get_children():
			if cs is CollisionShape3D:
				boxes.append([(cs as CollisionShape3D).transform, ((cs as CollisionShape3D).shape as BoxShape3D).size])
	var blocked := 0
	var tried := 0
	var pts: Array[Vector3] = []
	for hs: Dictionary in c.house_spots:
		if not hs.get("roof", false):
			continue
		for v: Vector3 in [hs["to"]] + Array(hs["via"]):
			if v.y > 1.0:
				pts.append(v)
	for rs: Dictionary in c.roof_stairs:
		var head: Vector2 = (rs["start"] as Vector2) + (rs["dir"] as Vector2) * float(rs["run"])
		pts.append(Vector3(head.x, float(rs["top"]), head.y))
	for p in pts:
		tried += 1
		for b: Array in boxes:
			var t: Transform3D = b[0]
			if absf(p.y - (t.origin.y - (b[1] as Vector3).y * 0.5)) > 1.3:
				continue
			var local: Vector3 = t.affine_inverse() * Vector3(p.x, t.origin.y, p.z)
			var half: Vector3 = (b[1] as Vector3) * 0.5 + Vector3(0.35, 0, 0.35)
			if absf(local.x) < half.x and absf(local.z) < half.z:
				blocked += 1
				break
	check(int(counts["lines"]) > 50 and int(counts["coolers"]) > 100 and boxes.size() == int(counts["coolers"]) and blocked == 0, "%s: the roofs are lived on (%d washing lines with %d pieces hung, %d coolers, %d beds), no cooler on the %d roof places, ways and stair heads (%d)" % [name, counts["lines"], counts["clothes"], counts["coolers"], counts["beds"], tried, blocked])


## Baghdad's shops half open (BaghdadiStyle.raised_shutters): a few dozen bays with the shutter
## half up, each one whose shutter comes down only in a hostile quarter (so none stands shut in
## front of a half-open one), and the shops' glass showing goods (the openings' shop_goods).
func _baghdad_shops_open(c: Node, name: String) -> void:
	if String(c.data.get("style", "")) != "baghdadi":
		return
	# (Drawn on clients only, over the shops' bays laid out for the shutters, also clients' only:
	# headless, the rule alone.)
	var drawn := c.has_meta("baghdad_raised_shutters")
	var from: int = (load("res://scenes/maps/styles/baghdadi.gd") as GDScript).get_script_constant_map()["RAISED_FROM"]
	var wary: int = (c.get_script() as GDScript).get_script_constant_map()["SHUT_BY_MOOD"]["wary"]
	var mine := 0
	for b: Array in c.shutter_bays:
		if int(b[3]) >= from:
			mine += 1
	var goods: float = c._openings_material().get_shader_parameter("shop_goods")
	var bays: int = int(c.get_meta("baghdad_raised_shutters")["bays"]) if drawn else 0
	check((not drawn or (bays >= 20 and bays == mine)) and from > wary and goods == 1.0,
		"%s: %d shops half open (%d bays shut only when hostile, drawn: %s), goods behind the shops' glass (%.1f)" % [name, bays, mine, drawn, goods])


## The third-person camera by a house: with the player's back to an open house's wall it stays on
## the street side (it does not show the room behind the wall); out in the open it sits well back
## over the shoulder.
func _tpp_by_wall(c: Node, name: String) -> void:
	# (A house's doorway in a wall: not a modern tower's lobby, whose front is open, nothing
	# across it, so the camera backs into the lobby as into a street; gulf_modern part 18.)
	var sh: Array = []
	for s: Array in c.shelters():
		var q: Vector3 = s[1][-1]
		var in_lobby := false
		for lob: PackedVector2Array in c.lobbies:
			if Geometry2D.is_point_in_polygon(Vector2(q.x, q.z), lob):
				in_lobby = true
				break
		if not in_lobby:
			sh.append(s)
	if sh.is_empty():
		return
	var o: Vector3 = sh[0][1][-2]
	var inn: Vector3 = sh[0][1][-1]
	var n := (o - inn).normalized()
	# On the wall: the way in starts 1.5 m out from the doorway's middle.
	var mid := o - n * 1.5
	var along := Vector3(-n.z, 0, n.x)
	var p: Node = load("res://scenes/range/net_player.gd").new()
	p.setup(81, BalanceConfig.new(), load("res://data/weapons/rifle.tres"), true)
	c.add_child(p)
	p.set_third_person(true)
	# As close as a body stands (its capsule's radius out), beside the doorway.
	var spot := mid + along * 1.5 + n * (float(load("res://scenes/range/net_player.gd").RADIUS) + 0.02)
	p.yaw = atan2(-n.x, -n.z)
	for i in 90:
		p.global_position = Vector3(spot.x, 0.05, spot.z)
		p.velocity = Vector3.ZERO
		await physics_frame
		await process_frame
	var cam: Vector3 = p.camera.global_position
	# Which side of the wall's plane the camera is on (the wall runs through `mid`).
	var side := (cam - mid).dot(n)
	var body: Vector3 = p.global_position
	check(side > 0.05, "%s: back to a house's wall, the third-person camera stays outside it (%.2f m in front of the wall; the body %.2f m)" % [name, side, (body - mid).dot(n)])
	# Out in the open (the street point farthest from any building nearby): well back.
	var open := Vector3.INF
	for w: Vector3 in c.waypoints:
		var clear := true
		for k in 12:
			var q := Vector2(w.x, w.z) + Vector2.from_angle(k * TAU / 12.0) * 4.0
			if c.inside_depth(q) > 0.0:
				clear = false
				break
		if clear:
			open = w
			break
	if open != Vector3.INF:
		for i in 60:
			p.global_position = open + Vector3(0, 0.05, 0)
			p.velocity = Vector3.ZERO
			await physics_frame
			await process_frame
		check(p.camera.position.length() > 2.0, "%s: in the open the third-person camera sits back over the shoulder (%.2f m from the body's centre)" % [name, p.camera.position.length()])
	p.queue_free()


## No one goes into the mosques (the owner, Nov 22): a body standing on every mosque of the fighting
## area (its roof, as from the next roof or a parachute; a great mosque's courtyard) is put down by
## CityMap.out_of_mosque in the street outside it and stands there: on the ground, in no building,
## no mosque, no water. A street point is not moved.
func _off_the_mosques(c: Node, name: String) -> void:
	var space: PhysicsDirectSpaceState3D = c.get_world_3d().direct_space_state
	var lim: Vector2 = c.play_half()
	var centre: Vector2 = c.play_centre()
	var p: Node = load("res://scenes/range/net_player.gd").new()
	p.setup(82, BalanceConfig.new(), load("res://data/weapons/rifle.tres"), false)
	c.add_child(p)
	var tried := 0
	var stood := 0
	var furthest := 0.0
	var by_street := 0
	var bad: PackedStringArray = []
	var spots: Array = []
	var yards := 0
	# (A point of each footprint inside the area: Riyadh's great mosque stands across its edge.)
	for poly: PackedVector2Array in c.no_combat:
		var tri := Geometry2D.triangulate_polygon(poly)
		for k in range(0, tri.size() - 2, 3):
			var inner := (poly[tri[k]] + poly[tri[k + 1]] + poly[tri[k + 2]]) / 3.0
			if absf(inner.x - centre.x) < lim.x - 4.0 and absf(inner.y - centre.y) < lim.y - 4.0:
				spots.append([inner, poly])
				break
	for yard: Vector2 in c.great_yards:
		if absf(yard.x - centre.x) > lim.x - 4.0 or absf(yard.y - centre.y) > lim.y - 4.0:
			continue
		for poly: PackedVector2Array in c.great_mosques:
			if Geometry2D.is_point_in_polygon(yard, poly):
				spots.append([yard, poly])
				yards += 1
	for e: Array in spots:
		var inner: Vector2 = e[0]
		var poly: PackedVector2Array = e[1]
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(inner.x, 300.0, inner.y), Vector3(inner.x, -1.0, inner.y), 1))
		var on: Vector3 = (hit["position"] as Vector3) if not hit.is_empty() else Vector3(inner.x, 0.0, inner.y)
		tried += 1
		var to: Vector3 = c.out_of_mosque(on + Vector3(0, 0.05, 0))
		if to == Vector3.INF:
			bad.append("not moved off (%.0f, %.0f)" % [inner.x, inner.y])
			continue
		var t2 := Vector2(to.x, to.z)
		var gap := INF
		for i in poly.size():
			gap = minf(gap, t2.distance_to(Geometry2D.get_closest_point_to_segment(t2, poly[i], poly[(i + 1) % poly.size()])))
		furthest = maxf(furthest, gap)
		by_street += 1 if gap > 3.0 * c.MOSQUE_OUT + 0.01 else 0
		p.global_position = to
		p.velocity = Vector3.ZERO
		for i in 30:
			var f := NetInput.new()
			f.seq = i
			p.simulate(f, DT)
		var at: Vector3 = p.global_position
		var a2 := Vector2(at.x, at.z)
		if gap < 6.0 and at.y < 0.3 and at.y > -0.3 and not c.in_no_combat(at) and c.inside_depth(a2) <= 0.0 and c.ashore(at) == Vector3.INF and a2.distance_to(t2) < 0.3:
			stood += 1
		else:
			bad.append("(%.0f, %.0f) -> %s" % [inner.x, inner.y, at.snapped(Vector3.ONE * 0.01)])
	p.queue_free()
	if tried == 0:
		print("  note  %s: no mosque in the fighting area" % name)
		return
	check(stood == tried, "%s: on any of the fighting area's %d mosques (%d great mosque courtyards), a body is put down in the street outside it and stands there (%d did; furthest %.1f m from its wall, %d at a street point)%s" % [name, tried, yards, stood, furthest, by_street, "" if bad.is_empty() else " -- " + ", ".join(bad.slice(0, 4))])
	var street: Vector3 = c.waypoints[0] if not (c.waypoints as PackedVector3Array).is_empty() else Vector3(9999, 0, 9999)
	check(c.out_of_mosque(street + Vector3(0, 0.1, 0)) == Vector3.INF, "%s: someone in the street is not moved" % name)


## Gunfire sends the townspeople near it into the open houses (through the doorways, not the
## walls), and they come back out when it has been quiet for a while.
func _townsfolk_take_shelter(c: Node, name: String) -> void:
	var folk: Node3D = load("res://scenes/range/townsfolk.gd").new()
	folk.router = c.route
	# Everyone in the streets round the middle of the fighting, and the shot there.
	var centre: Vector2 = c.play_centre()
	var spots: Array[Vector3] = []
	for w: Vector3 in c.waypoints:
		if Vector2(w.x, w.z).distance_to(centre) < 40.0:
			spots.append(w)
	# (Deira's middle is a close block of lanes too narrow for street points: the dozen nearest.)
	if spots.size() < 6:
		var near: Array = (c.waypoints as Array).duplicate()
		near.sort_custom(func(a: Vector3, b: Vector3) -> bool: return Vector2(a.x, a.z).distance_to(centre) < Vector2(b.x, b.z).distance_to(centre))
		spots.assign(near.slice(0, 12))
	folk.setup(true, false, spots, [], [], 7)
	folk.shelters = c.shelters()
	folk.depth_at = c.inside_depth
	for step in 60 * 5:
		folk.tick(DT)
	var shot := Vector3(centre.x, 0.0, centre.y)
	# Those who hear it with an open house well within reach along the streets (the rest run
	# along the streets: a house the far side of a block is no shelter).
	var near: Array = []
	for i in folk._people.size():
		var pos: Vector3 = folk._people[i]["pos"]
		if pos.distance_to(shot) > folk.FEAR_RANGE:
			continue
		var close: Array = []
		for k in (folk.shelters as Array).size():
			var sh: Array = folk.shelters[k]
			if pos.distance_to(sh[1][0]) < folk.SHELTER_REACH - 5.0 and _way_length(pos, c.route(pos, sh[1][0]) + (sh[1] as Array).slice(1) + [sh[0]]) < folk.SHELTER_WAY - 10.0:
				close.append(k)
		if not close.is_empty():
			near.append([i, close])
	folk.hear_shot(shot)
	# (Not counting those whose close houses all filled up with others first.)
	near = near.filter(func(n: Array) -> bool: return folk._people[n[0]]["shelter"] >= 0 or (n[1] as Array).any(func(k: int) -> bool: return folk._sheltering(k) < folk.SHELTER_PEOPLE))
	near = near.map(func(n: Array) -> int: return n[0])
	var took: Array = near.filter(func(i: int) -> bool: return folk._people[i]["shelter"] >= 0)
	var through_walls := 0
	# (Where each stood when the shot was heard: the old cities' lanes run into the footprints in the
	# map's data, and someone standing a metre inside one stepping out of it counted, Damascus.)
	var started := {}
	for i: int in near:
		started[i] = folk._people[i]["pos"]
	for step in 60 * 25:
		folk.tick(DT)
		for i: int in near:
			var p: Dictionary = folk._people[i]
			if p["shelter"] < 0:
				continue
			# Deep inside a building only in their own house: no nearer its room than its doorway
			# (more than a metre in, as for the routes along the streets above).
			var room: Vector3 = folk.shelters[p["shelter"]][0]
			var door: Vector3 = folk.shelters[p["shelter"]][1][-2]
			var pos: Vector3 = p["pos"]
			if c.inside_depth(Vector2(pos.x, pos.z)) > 1.0 and pos.distance_to(room) > door.distance_to(room) + 1.0 and pos.distance_to(started[i]) > 2.0:
				through_walls += 1
				if through_walls <= 3:
					var own_room: Dictionary = c._room_of(pos)
					print("  note  %s: person %d at %s, %.1f m into a building, %.1f m from their room %s (door %s); the room this spot is in: %s" % [name, i, pos, c.inside_depth(Vector2(pos.x, pos.z)), pos.distance_to(room), room, door, own_room.get("to", "none")])
	var inside := 0
	var sheltered: Array = []
	for i: int in took:
		var p: Dictionary = folk._people[i]
		var pos: Vector3 = p["pos"]
		if p["shelter"] >= 0:
			sheltered.append(i)
			if p["doing"] == "wait" and c.inside_depth(Vector2(pos.x, pos.z)) > 0.3:
				inside += 1
			else:
				print("  note  %s: person %d not inside: at %s (%.2f m in), doing '%s', next %s, route %d points, room %s" % [name, i, pos, c.inside_depth(Vector2(pos.x, pos.z)), p["doing"], (p["route"] as Array).front() if not (p["route"] as Array).is_empty() else "none", (p["route"] as Array).size(), folk.shelters[p["shelter"]][0]])
	if near.is_empty():
		print("  (%s: no open house within reach of the middle of the fighting; people run along the streets)" % name)
		folk.free()
		return
	check(took.size() >= near.size() * 0.7 and inside >= took.size() * 0.8 and through_walls == 0, "%s: gunfire sends the townspeople near it into the houses (%d of %d with a house close by went for one, %d of those inside 25 s later, %d steps through a wall; %d houses open)" % [name, took.size(), near.size(), inside, through_walls, folk.shelters.size()])
	for step in 60 * 60:
		folk.tick(DT)
	var out := 0
	for i: int in sheltered:
		var p: Dictionary = folk._people[i]
		var pos: Vector3 = p["pos"]
		out += 1 if p["shelter"] < 0 and c.inside_depth(Vector2(pos.x, pos.z)) < 1.0 else 0
	check(sheltered.size() > 0 and out == sheltered.size(), "%s: a minute of quiet later they have come back out (%d of %d)" % [name, out, sheltered.size()])
	folk.free()


func _way_length(from: Vector3, way: Array) -> float:
	var length := 0.0
	for q: Vector3 in way:
		length += from.distance_to(q)
		from = q
	return length


## Steers a player like a bot along route() from a street point 8-25 m from the spot's way in to
## the spot (house_spots entry); returns where it ended.
func _walk_route(c: Node, spot: Dictionary) -> Vector3:
	var walker2: Node = load("res://scenes/range/net_player.gd").new()
	walker2.setup(80, BalanceConfig.new(), load("res://data/weapons/rifle.tres"), false)
	c.add_child(walker2)
	var door_out: Vector3 = (spot["via"] as Array)[0]
	var begin: Vector3 = c.waypoints[0]
	for w2 in c.waypoints:
		if w2.distance_to(door_out) > 8.0 and w2.distance_to(door_out) < 25.0:
			begin = w2
			break
	walker2.global_position = begin + Vector3(0, 0.05, 0)
	await physics_frame
	var way: Array = c.route(begin, spot["to"])
	var wi2 := 0
	var still := 0.0
	var side_left := 0.0
	var last: Vector3 = walker2.global_position
	# Long enough for a route that goes round a block (up to about 400 m at the jog's 3.8 m/s).
	for i in 60 * 120:
		if wi2 >= way.size():
			break
		var goal: Vector3 = way[wi2]
		var flat := Vector2(goal.x - walker2.global_position.x, goal.z - walker2.global_position.z)
		if flat.length() < 0.6:
			wi2 += 1
			continue
		# As a bot does: stuck for a moment, step aside for a moment.
		still = still + DT if walker2.global_position.distance_to(last) < 0.4 * DT else 0.0
		last = walker2.global_position
		if still > 0.6:
			side_left = 0.5
			still = 0.0
		var f := NetInput.new()
		f.seq = i
		f.move = Vector2(1, -1).normalized() if side_left > 0.0 else Vector2(0, -1)
		side_left -= DT
		f.yaw = atan2(-flat.x, -flat.y)
		walker2.simulate(f, DT)
	var at: Vector3 = walker2.global_position
	if OS.has_environment("WALK_TRACE"):
		var txt := ""
		for q: Vector3 in way:
			txt += " (%.1f,%.1f)" % [q.x, q.z]
		print("WALK from (%.1f,%.1f) way%s -> at (%.1f,%.1f) wi %d" % [begin.x, begin.z, txt, at.x, at.z, wi2])
	walker2.queue_free()
	return at


## Indoors (footsteps on tile): in an open house's room, yes; in the street, no; on a roof, no.
func _indoors(c: Node, name: String) -> void:
	var rooms := 0
	var inside := 0
	var roofs := 0
	var roof_out := 0
	for hs: Dictionary in c.house_spots:
		var at: Vector3 = hs["to"]
		if hs.get("roof", false):
			roofs += 1
			roof_out += 0 if c.indoors(at) else 1
		elif hs.get("room", false):
			rooms += 1
			inside += 1 if c.indoors(at) else 0
			if not c.indoors(at):
				var up: Dictionary = c.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3(0, 0.4, 0), at + Vector3(0, 30.0, 0), 1))
				print("  note  %s: a house room's place %s not indoors: in a building %s, the first thing above %s" % [name, at, c._in_building(Vector2(at.x, at.z)), up.get("position", "none")])
	var streets := mini((c.waypoints as Array).size(), 60)
	var street_out := 0
	for i in streets:
		street_out += 0 if c.indoors(c.waypoints[i]) else 1
	if rooms == 0:
		print("  (%s: no open house rooms)" % name)
		return
	check(inside == rooms and street_out == streets and roof_out == roofs,
		"%s: indoors in every house room (%d of %d), outdoors in the streets (%d of %d) and on the roofs (%d of %d)" % [name, inside, rooms, street_out, streets, roof_out, roofs])
