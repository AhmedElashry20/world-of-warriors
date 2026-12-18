extends TestCase
## The town must be identical on every machine (client prediction depends on the same
## collision), spawns must be in the open, and townspeople must follow the streets.


func _shapes(town: TownMap) -> Array:
	var out := []
	for body in town.get_children():
		if not body is CollisionObject3D:
			continue
		for col in body.get_children():
			if col is CollisionShape3D:
				var xf: Transform3D = (body as Node3D).transform * (col as Node3D).transform
				out.append([col.shape.get_class(), xf.origin.snapped(Vector3.ONE * 0.001)])
	return out


func test_town_is_deterministic() -> void:
	var a := TownMap.new()
	a.build(true)
	var b := TownMap.new()
	b.build(true)
	var sa := _shapes(a)
	var sb := _shapes(b)
	check(sa.size() > 300, "the town has its houses, walls and stalls (%d shapes)" % sa.size())
	check(sa == sb, "two builds give identical collision")
	check_near(TownMap.height_at(10.0, -20.0), 0.0, "streets are flat")
	check(TownMap.height_at(120.0, 0.0) > 2.0, "dunes rise outside the walls")
	a.free()
	b.free()


func test_spawns_are_in_the_open() -> void:
	var town := TownMap.new()
	town.build(true)
	var space_free := true
	for i in 8:
		var p := town.spawn_point(i)
		var r := Vector2(p.x, p.z).length()
		# Between the well (1.4 m) and the benches and stalls (10.5 m and beyond).
		space_free = space_free and r > 2.5 and r < 9.5
	check(space_free, "spawn points sit in the open part of the square")
	check(town.waypoints.size() >= 30, "street and market waypoints exist (%d)" % town.waypoints.size())
	town.free()


func test_townsfolk_routes_follow_streets() -> void:
	var r := Townsfolk.route(Vector3(44, 0, 0), Vector3(0, 0, -33))
	check((r[0] as Vector3).distance_to(Vector3(11, 0, 0)) < 0.01, "goes to the square's ring first")
	check((r[-1] as Vector3).is_equal_approx(Vector3(0, 0, -33)), "ends at the destination")
	check(r.size() == 5, "a quarter turn round the ring (%d points)" % r.size())
	var straight := Townsfolk.route(Vector3(0, 0, 22), Vector3(0, 0, 55))
	check(straight.size() == 1, "same street, same side: straight there")
	for p: Vector3 in r:
		var on_ring := absf(Vector2(p.x, p.z).length() - Townsfolk.RING) < 0.01
		var on_street := absf(p.x) < 0.01 or absf(p.z) < 0.01
		check(on_ring or on_street, "every point is on the ring or a street (%s)" % p)


func test_townsfolk_live_a_smooth_varied_day() -> void:
	var town := TownMap.new()
	town.build(true)
	var spots: Array[Vector3] = []
	spots.assign(town.waypoints)
	var folk := Townsfolk.new()
	folk.setup(true, false, spots, town.stall_spots, town.bench_spots, 5)
	var dt := 1.0 / 60.0
	var seen := {}
	var worst_accel := 0.0
	var crowded := 0
	var prev := []
	for p: Dictionary in folk._people:
		prev.append(p["vel"])
	for step in 60 * 180:
		folk.tick(dt)
		for i in folk._people.size():
			var p: Dictionary = folk._people[i]
			seen[p["doing"] if p["doing"] != "" else "walk"] = true
			worst_accel = maxf(worst_accel, ((p["vel"] as Vector3) - (prev[i] as Vector3)).length() / dt)
			prev[i] = p["vel"]
		if step % 60 == 0:
			for i in folk._people.size():
				for j in range(i + 1, folk._people.size()):
					if (folk._people[i]["pos"] as Vector3).distance_to(folk._people[j]["pos"]) < 0.35:
						crowded += 1
	check(worst_accel <= Townsfolk.ACCEL * 2.0 + 0.01, "no sudden starts or stops (max %.2f m/s²)" % worst_accel)
	for kind in ["walk", "shop", "sit", "talk", "listen"]:
		check(seen.has(kind), "someone did '%s' within three minutes" % kind)
	check(crowded < 10, "people rarely overlap (%d close calls in 180 samples)" % crowded)
	folk.free()
	town.free()


func test_townsfolk_run_from_gunfire() -> void:
	var town := TownMap.new()
	town.build(true)
	var spots: Array[Vector3] = []
	spots.assign(town.waypoints)
	var folk := Townsfolk.new()
	folk.setup(true, false, spots, town.stall_spots, town.bench_spots, 5)
	var dt := 1.0 / 60.0
	for step in 60 * 20:
		folk.tick(dt)
	# A shot in the middle of the square.
	var shot := Vector3(0, 0, 0)
	var near := []
	for i in folk._people.size():
		if (folk._people[i]["pos"] as Vector3).distance_to(shot) < Townsfolk.FEAR_RANGE:
			near.append([i, (folk._people[i]["pos"] as Vector3).distance_to(shot)])
	folk.hear_shot(shot)
	var fastest := 0.0
	for step in 60 * 4:
		folk.tick(dt)
		for n: Array in near:
			fastest = maxf(fastest, (folk._people[n[0]]["vel"] as Vector3).length())
	var further := 0
	for n: Array in near:
		further += 1 if (folk._people[n[0]]["pos"] as Vector3).distance_to(shot) > n[1] else 0
	check(near.size() > 0, "someone was near the shot (%d people)" % near.size())
	check(fastest > 2.5, "they run, not walk (%.1f m/s)" % fastest)
	check(further >= near.size() * 0.6, "most get further from the shot within 4 s (%d of %d)" % [further, near.size()])
	folk.free()
	town.free()


## True when `point` is inside one of the town's box colliders.
func _solid_at(town: TownMap, point: Vector3) -> bool:
	for body in town.get_children():
		if not body is CollisionObject3D:
			continue
		for col in body.get_children():
			if col is CollisionShape3D and col.shape is BoxShape3D:
				var xf: Transform3D = (body as Node3D).transform * (col as Node3D).transform
				var local := xf.affine_inverse() * point
				var half: Vector3 = (col.shape as BoxShape3D).size * 0.5
				if absf(local.x) < half.x and absf(local.y) < half.y and absf(local.z) < half.z:
					return true
	return false


## Open houses: a body fits through the doorway and stands in the room, the walls and roof are
## solid, the roof can still be walked on, and the way in from the street is clear.
func test_houses_can_be_entered() -> void:
	var town := TownMap.new()
	town.build(true)
	check(town.open_houses.size() >= 6, "several houses can be entered (%d)" % town.open_houses.size())
	var bad: PackedStringArray = []
	var windows := 0
	var two_floors := 0
	for hs: Dictionary in town.open_houses:
		var at: Transform3D = hs["at"]
		var w: float = hs["w"]
		var d: float = hs["d"]
		var dx: float = hs["door_x"]
		var floors: int = hs["floors"]
		var h := NajdiHouse.FLOOR_H * floors
		var t := NajdiHouse.WALL_T
		var free := func(p: Vector3) -> bool: return not _solid_at(town, at * p)
		for y in [0.3, 1.0, 1.75]:
			# The way in: from the street, through the doorway (a body 0.35 m round), to the room.
			for z in [d * 0.5 + 1.0, d * 0.5 - t * 0.5, 0.0]:
				for side in [-0.38, 0.0, 0.38]:
					if not free.call(Vector3(dx + side, y, z)):
						bad.append("%s blocked at %s" % [at.origin, Vector3(dx + side, y, z)])
			if not free.call(Vector3(w * 0.25, y, -d * 0.25)) or not free.call(Vector3(-w * 0.25, y, -d * 0.25)):
				bad.append("%s room not free at y %.1f" % [at.origin, y])
		if free.call(Vector3(0, 1.0, -d * 0.5 + t * 0.5)) or free.call(Vector3(-w * 0.5 + t * 0.5, 1.0, 0)) or free.call(Vector3(dx, h - 0.6, d * 0.5 - t * 0.5)):
			bad.append("%s a wall or the lintel is missing" % at.origin)
		if free.call(Vector3(0, h - 0.1, 0)) or not free.call(Vector3(0, h + 0.5, 0)):
			bad.append("%s the roof is not a floor to stand on" % at.origin)
		if floors > 1:
			# Upstairs: the floor is solid away from the stair opening, the room above it free.
			var fh := NajdiHouse.FLOOR_H
			if free.call(Vector3(w * 0.25, fh - 0.1, -d * 0.25)) or free.call(Vector3(w * 0.25, fh - 0.1, d * 0.25)):
				bad.append("%s the upper floor is missing" % at.origin)
			for y in [fh + 0.3, fh + 1.75]:
				if not free.call(Vector3(w * 0.25, y, -d * 0.25)) or not free.call(Vector3(0.0, y, 0.0)):
					bad.append("%s upstairs not free at y %.1f" % [at.origin, y])
			two_floors += 1
		# Windows: open through the wall at the middle of the opening, solid under the sill.
		for win: Array in hs["windows"]:
			var face: int = win[0]
			var normal: Vector3 = [Vector3.BACK, Vector3.RIGHT, Vector3.FORWARD, Vector3.LEFT][face]
			var side: Vector3 = [Vector3.RIGHT, Vector3.FORWARD, Vector3.LEFT, Vector3.BACK][face]
			var depth := (d if face % 2 == 0 else w) * 0.5 - t * 0.5
			var c: Vector3 = normal * depth + side * float(win[1])
			var base := float(win[2]) * NajdiHouse.FLOOR_H
			if not free.call(c + Vector3(0, base + (NajdiHouse.WIN_SILL + NajdiHouse.WIN_TOP) * 0.5, 0)) or free.call(c + Vector3(0, base + 0.6, 0)):
				bad.append("%s window %s is not an opening in a wall" % [at.origin, win])
		windows += (hs["windows"] as Array).size()
	check(windows >= town.open_houses.size(), "open houses have windows (%d)" % windows)
	check(two_floors >= 6, "some open houses have two floors (%d)" % two_floors)
	check(bad.is_empty(), "every open house can be walked into and stood on: %s" % [bad.slice(0, 4)])
	town.free()


## The covered souq: a roof over the street (solid: it stops bullets and grenades), posts along
## the sides, and the way down the middle clear for people.
func test_covered_souq() -> void:
	var town := TownMap.new()
	town.build(true)
	var x := TownMap.SOUQ_X.x + 0.5
	var roofed := true
	var clear := true
	while x < TownMap.SOUQ_X.y:
		roofed = roofed and _solid_at(town, Vector3(x, TownMap.SOUQ_H + 0.25, 0.0)) and _solid_at(town, Vector3(x, TownMap.SOUQ_H + 0.25, 4.0))
		for z in [-3.5, 0.0, 3.5]:
			for y in [0.3, 1.0, 1.8]:
				clear = clear and not _solid_at(town, Vector3(x, y, z))
		x += 0.75
	check(roofed, "the souq is roofed along its length")
	check(clear, "the way through the souq is clear")
	check(_solid_at(town, Vector3(TownMap.SOUQ_X.x + 4.0, 1.0, TownMap.SOUQ_Z - 0.05)), "posts stand along its sides")
	town.free()


## Walled yards behind houses: walls a man cannot walk through but can climb (1.9 m), a gate
## that is open, and the alley before the next row's doors left clear.
func test_yards() -> void:
	var town := TownMap.new()
	town.build(true)
	check(town.yards.size() >= 12, "many houses have a walled yard (%d)" % town.yards.size())
	var bad: PackedStringArray = []
	for y: Dictionary in town.yards:
		var at: Transform3D = y["at"]
		var w: float = y["w"]
		var d: float = y["d"]
		var depth: float = y["depth"]
		var side := at * Vector3(-w * 0.5 + 0.15, 1.0, -d * 0.5 - depth * 0.5)
		var over := at * Vector3(-w * 0.5 + 0.15, NajdiHouse.YARD_H + 0.15, -d * 0.5 - depth * 0.5)
		if not _solid_at(town, side) or _solid_at(town, over):
			bad.append("%s: wall not %.1f m high" % [at.origin, NajdiHouse.YARD_H])
		var gate := at * Vector3(float(y["gate_x"]), 1.0, -d * 0.5 - depth + 0.15)
		if _solid_at(town, gate):
			bad.append("%s: gate shut" % at.origin)
		# The yard's inside and the alley behind it are free.
		if _solid_at(town, at * Vector3(0.0, 1.0, -d * 0.5 - depth * 0.5)) or _solid_at(town, at * Vector3(0.0, 1.0, -d * 0.5 - depth - 1.5)):
			bad.append("%s: yard or alley blocked" % at.origin)
	check(bad.is_empty(), "every yard: climbable walls, an open gate, clear inside and behind %s" % [bad.slice(0, 4)])
	check(NajdiHouse.YARD_H < FpsMovement.CLIMB_MAX and NajdiHouse.YARD_H > FpsMovement.VAULT_MAX, "yard walls are climbed by the hands, not vaulted")
	town.free()


## The doors of the open houses: one each, open at first (the doorway clear); shut, the leaf
## fills the doorway; open again, it is clear.
func test_doors() -> void:
	var town := TownMap.new()
	town.build(true)
	check(town.doors_list.size() == town.open_houses.size(), "every open house has a door (%d)" % town.doors_list.size())
	var in_doorway := func(i: int) -> bool:
		var body: StaticBody3D = (town.doors_list[i]["pivot"] as Node3D).get_child(0)
		var col: CollisionShape3D = body.get_child(0)
		var xf: Transform3D = (town.doors_list[i]["pivot"] as Node3D).transform * body.transform * col.transform
		var local := xf.affine_inverse() * (town.door_middle(i) + Vector3(0, 1.0, 0))
		var half: Vector3 = (col.shape as BoxShape3D).size * 0.5 + Vector3(0.05, 0.05, 0.1)
		return absf(local.x) < half.x and absf(local.y) < half.y and absf(local.z) < half.z
	var ok := true
	for i in town.doors_list.size():
		ok = ok and not in_doorway.call(i)
		town.set_door(i, false)
		ok = ok and in_doorway.call(i)
		town.set_door(i, true)
		ok = ok and not in_doorway.call(i)
	check(ok, "open, the doorway is clear; shut, the leaf fills it; open again, clear")
	check(town.door_near(town.door_middle(3) + Vector3(0.5, 0, 0), 1.8) == 3, "the door by you is the one found")
	town.free()


func test_townsfolk_weigh_only_the_furthest_spots_from_a_shot() -> void:
	var folk := Townsfolk.new()
	var spots: Array[Vector3] = []
	for i in 40:
		spots.append(Vector3(float(i) * 10.0, 0.0, 0.0))
	folk._streets = spots
	var picked := folk._flee_spots(Vector3.ZERO)
	check(picked.size() == Townsfolk.FLEE_TRIED, "%d spots weighed of 40 (FLEE_TRIED %d)" % [picked.size(), Townsfolk.FLEE_TRIED])
	check(picked[0] == Vector3(390, 0, 0) and picked[-1] == Vector3(320, 0, 0), "the furthest from the shot, furthest first (%s .. %s)" % [picked[0], picked[-1]])
	folk._streets = spots.slice(0, 5)
	check(folk._flee_spots(Vector3.ZERO).size() == 5, "all of a few")
	folk.free()
