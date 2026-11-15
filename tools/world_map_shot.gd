extends SceneTree
## Pictures of the Arab world's map (WorldMapView), the whole of it and the Gulf, Egypt and the
## Levant closer, with a road route drawn (Riyadh to Jeddah):
##   godot --path . --resolution 1600x900 --script res://tools/world_map_shot.gd -- <out_dir>


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	var world := ArabWorld.load_world()
	# Drawn in a SubViewport of a fixed size (the window on this Mac is not the size asked for, and
	# the views came out displaced).
	var sub := SubViewport.new()
	sub.size = Vector2i(1600, 900)
	sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(sub)
	var view := WorldMapView.new()
	view.size = Vector2(sub.size)
	sub.add_child(view)
	view.set_world(world)
	# (The cities with playable districts ringed and named in green.)
	view.districts = WorldDistricts.load_districts(world)
	print("WORLD view %s in %s" % [view.size, sub.size])
	var riyadh := world.place("Riyadh")
	var jeddah := world.place("Jeddah")
	if not riyadh.is_empty() and not jeddah.is_empty():
		view.route = [riyadh, jeddah]
		var d := world.distance(riyadh, jeddah)
		print("WORLD Riyadh to Jeddah: %.0f km (%s), %.1f minutes" % [d["km"], "by road" if d["by_road"] else "across country", ArabWorld.travel_minutes(d["km"])])
	# The whole Arab world, then closer looks.
	var views := {"all": [ArabWorld.project(22.0, 21.0), 6.3], "gulf": [ArabWorld.project(24.5, 46.0), 1.6],
		"egypt_levant": [ArabWorld.project(30.5, 33.5), 1.4], "maghreb": [ArabWorld.project(32.0, 2.0), 2.2]}
	for name: String in views:
		view.focus = views[name][0]
		view.km_per_px = views[name][1]
		view.queue_redraw()
		# (Several frames: the first frame of a view can still show the last one.)
		for i in 60:
			await process_frame
		await RenderingServer.frame_post_draw
		sub.get_texture().get_image().save_png(out.path_join("world_%s.png" % name))
	for pair: Array in [["Riyadh", "Jeddah"], ["Riyadh", "Dammam"], ["Riyadh", "Kuwait City"], ["Cairo", "Alexandria"], ["Amman", "Damascus"], ["Baghdad", "Amman"], ["Cairo", "Khartoum"], ["Algiers", "Tunis"], ["Riyadh", "Dubai"], ["Muscat", "Dubai"]]:
		var a := world.place(pair[0])
		var b := world.place(pair[1])
		if a.is_empty() or b.is_empty():
			print("WORLD %s or %s not found" % pair)
			continue
		var d := world.distance(a, b)
		print("WORLD %s to %s: %.0f km %s, %.1f minutes" % [pair[0], pair[1], d["km"], "by road" if d["by_road"] else "across country", ArabWorld.travel_minutes(d["km"])])
	print("WORLD %d countries, %d places, %d roads" % [world.countries.size(), world.places.size(), world.roads.size()])
	quit()
