extends Node
## The open houses seen from outside (the owner: "the houses look like glass, you see inside"):
##   godot --path . -- --wow-host --wow-bots=0 --wow-map=riyadh --wow-match=tdm --wow-house-shots=<dir>
## house_spawn.png where the match put us; house_respawn_<k>_<dir>.png at the 8 places a player
## comes back after dying; house_in_open_*/house_in_shut_*.png standing inside two open houses and
## two shut ones; then for the first open houses, house_<n>_<wall>.png from 7 m out in front of each
## wall, looking at it (where that spot is inside a neighbour, the shot is dark).

var _dir := ""


func _ready() -> void:
	_dir = String(GameState.cli.get("house-shots", ""))
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	for i in 90:
		await get_tree().process_frame
	var me: NetPlayer = r.local_player
	await _shot("spawn")
	print("HOUSE spawn at %s yaw %.0f" % [me.global_position, rad_to_deg(me.yaw)])
	var city: CityMap = r.map as CityMap
	if city == null:
		print("HOUSE no city")
		get_tree().quit()
		return
	var yaw := [0.0]
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = yaw[0]
		return f
	# The places a player comes back at after dying (range._spawn_point(randi() % 8)), each
	# looked round in four directions.
	for k in 8:
		var sp: Vector3 = city.spawn_point(k)
		me.global_position = sp
		for d in 4:
			yaw[0] = d * PI * 0.5
			await _shot("respawn_%d_%d" % [k, d])
		print("HOUSE respawn %d at %s: %s, inside a house %s" % [k, sp, city.place_name(Vector2(sp.x, sp.z), true), city.indoors(sp)])
	# Standing inside: an open house (from its middle) and a shut one (a player pushed into one).
	for k in 2:
		var c := Vector2.ZERO
		for v in city.entered[k]:
			c += v
		c /= city.entered[k].size()
		me.global_position = Vector3(c.x, 0.1, c.y)
		for d in 4:
			yaw[0] = d * PI * 0.5
			await _shot("in_open_%d_%d" % [k, d])
	var shut := 0
	for b: Dictionary in city.data["buildings"]:
		if shut >= 2 or b["kind"] != "house":
			continue
		var poly := CityMap._poly(b["poly"])
		var c := Vector2.ZERO
		for v in poly:
			c += v
		c /= poly.size()
		if city.entered.any(func(e: PackedVector2Array) -> bool: return Geometry2D.is_point_in_polygon(c, e)) \
				or absf(c.x - me.global_position.x) > 120.0 or absf(c.y - me.global_position.z) > 120.0 or absf(city._area(poly)) < 60.0:
			continue
		me.global_position = Vector3(c.x, 0.1, c.y)
		for d in 4:
			yaw[0] = d * PI * 0.5
			await _shot("in_shut_%d_%d" % [shut, d])
		shut += 1
	print("HOUSE inside done")
	print("HOUSE open houses: %d" % city.entered.size())
	for k in mini(4, city.entered.size()):
		var poly: PackedVector2Array = city.entered[k]
		for i in poly.size():
			var a := poly[i]
			var b := poly[(i + 1) % poly.size()]
			var mid := (a + b) * 0.5
			var dir := (b - a).normalized()
			var out := Vector2(dir.y, -dir.x)
			var at := mid + out * 7.0
			me.global_position = Vector3(at.x, 0.1, at.y)
			# Facing the wall: -Z forward, so yaw turns -Z towards (mid - at).
			var to := mid - at
			yaw[0] = atan2(-to.x, -to.y)
			await _shot("%d_%d%s" % [k, i, "_door" if i == city.entered_doors[k] else ""])
	print("HOUSE DONE")
	get_tree().quit()


func _shot(name: String) -> void:
	for i in 20:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_dir.path_join("house_%s.png" % name))
