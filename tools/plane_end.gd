extends SceneTree
## Combat operation: a host who never jumps, put out as the plane leaves the area. Where does he
## come down, and does he? (The owner, Oct 31: "the last one out keeps falling".) Per map:
##   godot --headless --path . --script res://tools/plane_end.gd -- cairo riyadh town

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# (A word "forward" or "back" among the maps: the stick held so all the way down.)
	var maps := OS.get_cmdline_user_args()
	var stick := 0.0
	if "forward" in maps:
		stick = -1.0
	if "back" in maps:
		stick = 1.0
	maps = PackedStringArray(Array(maps).filter(func(m: String) -> bool: return m != "forward" and m != "back"))
	if maps.is_empty():
		maps = PackedStringArray(["town"])
	for map in maps:
		for round in (1 if stick != 0.0 else 2):
			await _one(map, round, stick)
	quit()


func _one(map: String, seed: int, stick := 0.0) -> void:
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(vp)
	set_multiplayer(SceneMultiplayer.new(), vp.get_path())
	var r: Node = load("res://scenes/range/range.tscn").instantiate()
	r.mode = "host"
	r.port = 20000 + randi() % 20000
	r.map_name = map
	r.match_mode = "op"
	r.bots_passive = true
	r.ui_enabled = false
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.move = Vector2(0.0, stick)
		return f
	vp.add_child(r)
	var t0 := Time.get_ticks_msec()
	while (r.get("local_player") == null or r.plane.is_empty()) and Time.get_ticks_msec() - t0 < 90000:
		await process_frame
	var me: Node = r.local_player
	if me == null or r.plane.is_empty():
		print("PLANE %s: no plane" % map)
		vp.queue_free()
		return
	while me.in_plane:
		await physics_frame
	var out: Vector3 = me.global_position
	var area: Rect2 = r.fight_area()
	var t := 0.0
	var lowest := out.y
	var opened := -1.0
	while (me.freefall or me.chute) and t < 120.0:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		lowest = minf(lowest, me.global_position.y)
		if me.chute and opened < 0.0:
			opened = t
			var q := PhysicsRayQueryParameters3D.create(me.global_position + Vector3.UP * 2.0, me.global_position + Vector3.DOWN * 1000.0)
			q.exclude = [me.get_rid()]
			var hit: Dictionary = me.get_world_3d().direct_space_state.intersect_ray(q)
			if not hit.is_empty():
				var col: Object = hit["collider"]
				print("PLANE %s %d: the ray down meets %s (%s) at y %.1f" % [map, seed, col, (col as Node).get_path() if col is Node else "", (hit["position"] as Vector3).y])
			print("PLANE %s %d: the parachute opened after %.0f s, %.0f m up, %.0f m over what is below (ground under: %s)" % [map, seed, t, me.global_position.y, me.height_over_ground(), me.ground_below()])
	var at: Vector3 = me.global_position
	var flat := Vector2(at.x, at.z)
	var past := 0.0
	if not area.has_point(flat):
		past = maxf(maxf(area.position.x - flat.x, flat.x - area.end.x), maxf(area.position.y - flat.y, flat.y - area.end.y))
	print("PLANE %s %d: put out at (%.0f, %.0f, %.0f); after %.0f s %s at (%.0f, %.0f, %.0f), %.0f m past the fight area's edge, lowest y %.0f" % [map, seed, out.x, out.y, out.z, t,
		"still falling" if (me.freefall or me.chute) else "landed", at.x, at.y, at.z, past, lowest])
	vp.queue_free()
	await process_frame
	await process_frame
