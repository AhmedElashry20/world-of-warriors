extends Node
## Inside the city's houses, for the owner (Nov 1: "go into the buildings, up, move inside, with
## weapons on the ground"): in a house's ground-floor room with a gun and gear on the floor, on
## the top of its stairs looking down the flight, and upstairs by a window with gear, the nearby list showing each:
##   godot --path . --resolution 1280x720 -- --wow-host --wow-bots=0 --wow-map=abudhabi --wow-house-loot-shots=<dir>
## house_room.png, house_stairs.png, house_upstairs.png; prints where.


func _ready() -> void:
	_run.call_deferred()


func _look(r: Node, from: Vector3, at: Vector3) -> Array:
	var d := at - (from + Vector3(0, 1.6, 0))
	return [atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length())]


func _run() -> void:
	var dir := String(GameState.cli.get("house-loot-shots", ""))
	DirAccess.make_dir_recursive_absolute(dir)
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	for i in 60:
		await get_tree().process_frame
	var me: NetPlayer = r.local_player
	var view := [0.0, 0.0]
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = view[0]
		f.pitch = view[1]
		return f
	var city: CityMap = r.map
	# A house with stairs up and a spot upstairs: its "via" holds the stair's foot and top.
	var up: Dictionary = {}
	var room: Dictionary = {}
	for hs: Dictionary in city.house_spots:
		if up.is_empty() and (hs["to"] as Vector3).y > 2.0 and (hs["via"] as Array).size() >= 6:
			up = hs
	for hs: Dictionary in city.house_spots:
		if hs.get("room", false) and (hs["via"] as Array)[1].distance_to((up["via"] as Array)[1]) < 0.5:
			room = hs
	if up.is_empty() or room.is_empty():
		print("HOUSE no house with stairs found")
		get_tree().quit()
		return
	var via: Array = up["via"]
	var add := func(kind: int, level: int, at: Vector3, ammo := 0, reserve := 0) -> void:
		var pid: int = r._next_pickup
		r._next_pickup += 1
		r._add_pickup(pid, kind, ammo, reserve if kind < r.weapon_datas.size() else level, at + Vector3(0, -0.05, 0), randf() * TAU)
	var room_at: Vector3 = room["to"]
	var inside: Vector3 = via[1]
	# On the ground floor: a long gun, an ammo box and a level-2 vest on the floor.
	var toward := (room_at - inside).normalized()
	var side := toward.cross(Vector3.UP)
	add.call(r.primary_choices()[0], 0, room_at + side * 0.5, 30, 60)
	add.call(r.KIND_AMMO, 0, room_at - side * 0.4)
	add.call(r.KIND_VEST, 2, room_at + toward * 0.6)
	var up_at: Vector3 = up["to"]
	var head: Vector3 = via[5]
	var toward_up := (up_at - head).normalized()
	var side_up := toward_up.cross(Vector3.UP)
	add.call(r.weapon_datas.size() - 1 if r.weapon_datas.size() > 2 else 0, 0, up_at - toward_up * 0.6 + side_up * 0.4, 20, 40)
	add.call(r.KIND_HELMET, 3, up_at - toward_up * 0.9 - side_up * 0.4)
	add.call(r.KIND_SYRINGE, 0, up_at - toward_up * 0.4 - side_up * 0.1)
	# (Standing 1.5 m from the things, so the nearby list shows them.)
	var room_stand := room_at - toward * 1.5
	var up_stand := up_at - toward_up * 1.9
	var shots := [
		["room", room_stand, room_at + Vector3(0, 0.1, 0)],
		# (From the top of the stairs down the flight: from below, its underside fills the view.)
		["stairs", via[5] as Vector3, (via[3] as Vector3) + Vector3(0, 0.3, 0)],
		["upstairs", up_stand, up_at + Vector3(0, 0.1, 0)],
	]
	for s: Array in shots:
		var at: Vector3 = s[1]
		var l := _look(r, at, s[2])
		view[0] = l[0]
		view[1] = l[1]
		for i in 25:
			me.global_position = at
			me.velocity = Vector3.ZERO
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(dir.path_join("house_%s.png" % s[0]))
		print("HOUSE %s at %s (indoors %s), %d things in reach" % [s[0], at, r._indoors(at), r.pickups_in_reach().size()])
	get_tree().quit()
