extends SceneTree
## Integration check in the full project, with a display. Run using
## --script res://tools/shop_night/warm_check.gd.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var district := load("res://scenes/maps/city_map.gd") as GDScript
	var session := load("res://scenes/range/range.gd") as GDScript
	var settings := root.get_node("Settings")
	var original: int = settings.graphics
	for city in ["riyadh", "cairo_downtown"]:
		var map: Node = district.new()
		root.add_child(map)
		map.city = city
		map.data = district.load_data(city)
		# A single bulb stands in for _street_props without building physics.
		var lamps: Array[Transform3D] = [Transform3D(Basis.IDENTITY, Vector3(2, 0, -7))]
		map.set("_lamp_feet", lamps)
		# Start on High, before the atlas is available. No setting is saved.
		settings.graphics = Quality.HIGH
		map.call("_prepare_night_shops")
		for i in 3:
			await RenderingServer.frame_post_draw
		var shops: Node3D = map.get("_night_shops")
		if shops == null or shops.visible or shops.get_child_count() != 3:
			quit(1)
			return
		var reflected := shops.get("reflection") as MeshInstance3D
		var light := reflected.material_override as ShaderMaterial
		var projected := load("res://scenes/maps/batha_light.gdshader") as Shader
		if not reflected.visible or (light.shader == projected) != (city == "riyadh"):
			quit(5)
			return
		var roots: Array[Node] = []
		var looks: Array[Dictionary] = session.merge_looks(session.warm_looks(map), roots)
		var ids := {}
		for look in looks:
			var mat := look.material as ShaderMaterial
			if mat and mat.shader == load("res://scenes/maps/shop_light.gdshader"):
				if mat.get_shader_parameter("letters") != shops.get("atlas") or not (shops.get("atlas") is ImageTexture):
					quit(2)
					return
				ids[mat.get_instance_id()] = true
			elif mat and mat.shader == projected and mat == light:
				ids[mat.get_instance_id()] = true
		print(city, " hidden shop materials in merged looks: ", ids.size())
		for i in 20:
			var high := i % 2 == 0
			settings.graphics = Quality.HIGH if high else Quality.LOW
			settings.emit_signal("changed")
			map.call("set_night", true)
			if reflected.visible != high or not shops.visible:
				quit(6)
				return
			if city == "riyadh":
				var windows := map.get("_lit_windows") as ShaderMaterial
				if not is_equal_approx(float(windows.get_shader_parameter("energy")), 1.95 if high else 1.1):
					quit(7)
					return
			map.call("set_night", false)
		for layer in shops.get_children():
			if not ids.has(layer.material_override.get_instance_id()):
				quit(3)
				return
		if ids.size() != 3 or shops.visible or shops.get_child_count() != 3:
			quit(4)
			return
		map.queue_free()
		await process_frame
	settings.graphics = original
	print("SHOP WARM PASS")
	quit()
