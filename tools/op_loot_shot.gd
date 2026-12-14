extends Node
## The things a combat operation lays in a city's open houses (Range._place_loot,
## CityMap._loot_places), as they lie: from just inside the doorway of a big house (four things)
## and of a small one (one), and from the street in front of the big one:
##   godot --path . --resolution 1280x720 -- --wow-host --wow-bots=0 --wow-map=riyadh --wow-match=op --wow-op-loot-shots=<dir>
## op_loot_big.png, op_loot_small.png, op_loot_street.png; prints what lies in each.


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var dir := String(GameState.cli.get("op-loot-shots", ""))
	DirAccess.make_dir_recursive_absolute(dir)
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	var stocked := func() -> bool:
		return r._pickups.values().any(func(pk: Dictionary) -> bool: return pk.get("loot", false))
	for i in 1200:
		if stocked.call():
			break
		await get_tree().process_frame
	if not stocked.call():
		print("OPLOOT nothing laid out")
		get_tree().quit()
		return
	print("OPLOOT laid out after %d ms" % Time.get_ticks_msec())
	var me: NetPlayer = r.local_player
	var view := [0.0, 0.0]
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = view[0]
		f.pitch = view[1]
		return f
	var city: CityMap = r.map
	var area: Rect2 = r.fight_area().grow(-2.0)
	var big: Dictionary = {}
	var small: Dictionary = {}
	for hs: Dictionary in city.house_spots:
		var places: PackedVector3Array = hs.get("loot", PackedVector3Array())
		if places.is_empty() or not area.has_point(Vector2(places[0].x, places[0].z)):
			continue
		if big.is_empty() and places.size() >= 3:
			big = hs
		if small.is_empty() and places.size() == 1:
			small = hs
	for pair: Array in [[big, "big"], [small, "small"]]:
		var hs: Dictionary = pair[0]
		if hs.is_empty():
			print("OPLOOT no %s house" % pair[1])
			continue
		var via: Array = hs["via"]
		var inside: Vector3 = via[1]
		var room: Vector3 = hs["to"]
		var outside: Vector3 = via[0]
		# Back against the doorway, looking in at the room's middle on the floor.
		var stand := inside + (inside - room).normalized() * 0.3
		await _shoot(r, me, view, stand, room, dir.path_join("op_loot_%s.png" % pair[1]))
		var near: Array = []
		for pk: Dictionary in r._pickups.values():
			for q: Vector3 in (hs["loot"] as PackedVector3Array):
				if (pk["pos"] as Vector3).distance_to(q) < 0.5:
					near.append(int(pk["kind"]))
					var node: Node3D = pk.get("node")
					var floor_hit: Dictionary = city.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(q + Vector3(0, 2.5, 0), q + Vector3(0, -1.0, 0)))
					print("OPLOOT   kind %d at %s: drawn %s at %s, the floor under it at %s" % [int(pk["kind"]), pk["pos"], node != null and node.is_visible_in_tree(), node.global_position if node else Vector3.INF, floor_hit.get("position", "none")])
		print("OPLOOT %s house: %d places, kinds lying there %s; room at %s, door at %s, indoors %s" % [pair[1], (hs["loot"] as PackedVector3Array).size(), near, room, inside, city.indoors(room)])
		if pair[1] == "big":
			var street := outside + (outside - inside).normalized() * 2.5
			await _shoot(r, me, view, street, room, dir.path_join("op_loot_street.png"))
	# A door from the street, shut and then open (CityMap's swinging doors).
	for i in city.doors_list.size():
		var mid: Vector3 = city.door_middle(i)
		if not area.has_point(Vector2(mid.x, mid.z)):
			continue
		var pv: Node3D = city.doors_list[i]["pivot"]
		var along := Basis(Vector3.UP, float(city.doors_list[i]["base_yaw"])) * Vector3.RIGHT
		var out := along.cross(Vector3.UP).normalized()
		if city.indoors(mid + out * 1.0):
			out = -out
		var stand := mid + out * 3.2 + along * 0.8
		await _shoot(r, me, view, stand, mid + Vector3(0, 1.1, 0), dir.path_join("op_door_shut.png"))
		r._server_set_door(i, true)
		await _shoot(r, me, view, stand, mid + Vector3(0, 1.1, 0), dir.path_join("op_door_open.png"))
		print("OPLOOT door %d of %d at %s (hinge %s): open %s" % [i, city.doors_list.size(), mid, pv.position, city.doors_list[i]["open"]])
		break
	var all: int = r._pickups.values().filter(func(pk: Dictionary) -> bool: return pk.get("loot", false)).size()
	print("OPLOOT %d things laid out in all" % all)
	_stats(r, city, area)
	get_tree().quit()


func _shoot(r: Node, me: NetPlayer, view: Array, stand: Vector3, look_at: Vector3, path: String) -> void:
	me.in_plane = false
	me.freefall = false
	me.chute = false
	for i in 40:
		me.global_position = stand
		me.velocity = Vector3.ZERO
		var d := look_at - me.eye_position()
		view[0] = atan2(-d.x, -d.z)
		view[1] = atan2(d.y, Vector2(d.x, d.z).length())
		await get_tree().physics_frame
	for i in 20:
		await get_tree().process_frame
	# (Headless: where things lie is printed, nothing pictured.)
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)


## How much there is to find: the open houses in the fighting area, the things inside them and
## in the street, and how far a player landing at random walks to the nearest thing.
func _stats(r: Node, city: CityMap, area: Rect2) -> void:
	var houses := 0
	var stocked := 0
	var in_houses := 0
	var looted: Array[Vector3] = []
	for pk: Dictionary in r._pickups.values():
		if pk.get("loot", false):
			looted.append(pk["pos"])
	for poly in city.entered:
		var c := Vector2.ZERO
		for v in poly:
			c += v
		c /= poly.size()
		if not area.has_point(c):
			continue
		houses += 1
		var n := 0
		for q in looted:
			if Geometry2D.is_point_in_polygon(Vector2(q.x, q.z), poly):
				n += 1
		in_houses += n
		stocked += 1 if n > 0 else 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var ds: Array[float] = []
	for i in 300:
		var at := Vector3(rng.randf_range(area.position.x, area.end.x), 0.0, rng.randf_range(area.position.y, area.end.y))
		var best := INF
		for q in looted:
			best = minf(best, Vector2(q.x, q.z).distance_to(Vector2(at.x, at.z)))
		ds.append(best)
	ds.sort()
	print("OPLOOT area %.0f x %.0f m; open houses %d, %d with something in them, %d things in houses, %d elsewhere; nearest thing from a random spot: median %.0f m, 90%% %.0f m" % [area.size.x, area.size.y, houses, stocked, in_houses, looted.size() - in_houses, ds[ds.size() / 2], ds[int(ds.size() * 0.9)]])
