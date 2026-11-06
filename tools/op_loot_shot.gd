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
	var all: int = r._pickups.values().filter(func(pk: Dictionary) -> bool: return pk.get("loot", false)).size()
	print("OPLOOT %d things laid out in all" % all)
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
