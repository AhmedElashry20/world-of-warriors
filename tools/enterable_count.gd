extends SceneTree
## How many of the fighting area's houses can be entered, per district (CityMap._enterable): the
## owner, Nov 4: "let me go into any house":
##   godot --headless --path . --script res://tools/enterable_count.gd


func _initialize() -> void:
	var total_in := 0
	var total := 0
	for city: String in CityMap.CITIES:
		var c := CityMap.new()
		var as_client := OS.get_cmdline_user_args().has("client")
		var only: Array = Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return a in CityMap.CITIES)
		if not only.is_empty() and not only.has(city):
			continue
		c.server_only = not as_client
		root.add_child(c)
		if OS.get_cmdline_user_args().has("op"):
			c.area_half = CityMap.OP_HALF
		var t := Time.get_ticks_msec()
		c.build(city, not as_client)
		var steps: Array = c.build_times.keys()
		steps.sort_custom(func(x: String, y: String) -> bool: return c.build_times[x] > c.build_times[y])
		print("BUILD %s (%s): %s" % [city, "client" if as_client else "server", ", ".join(steps.slice(0, 7).map(func(k: String) -> String: return "%s %.0f ms" % [k, c.build_times[k]]))])
		var houses := 0
		var reasons := {}
		var entered := 0
		for b: Dictionary in c.data["buildings"]:
			if String(b["kind"]) not in ["house", "commercial"]:
				continue
			var poly := c._poly(b["poly"])
			var mid := c._centroid(poly)
			if absf(mid.x - c.play_centre().x) > c.play_half().x - 4.0 or absf(mid.y - c.play_centre().y) > c.play_half().y - 4.0:
				continue
			houses += 1
			var foot := absf(CityMap._area(poly))
			var why := ""
			if foot < CityMap.ENTER_SMALLEST:
				why = "small"
			elif foot > CityMap.ENTER_LARGEST:
				why = "big"
			elif poly.size() > CityMap.ENTER_CORNERS:
				why = "corners"
			elif c.door_edge(poly) < 0:
				why = "no door"
			if why != "":
				reasons[why] = int(reasons.get(why, 0)) + 1
		entered = c.entered.size()
		print("ENTER %-15s %4d houses in the fighting area, %4d can be entered (%d%%), %d house places; built in %d ms; shut for: %s" % [city, houses, entered, 100 * entered / maxi(houses, 1), c.house_spots.size(), Time.get_ticks_msec() - t, reasons])
		total += houses
		total_in += entered
		c.free()
	print("ENTER all: %d of %d (%d%%)" % [total_in, total, 100 * total_in / maxi(total, 1)])
	quit()
