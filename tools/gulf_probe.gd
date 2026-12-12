extends SceneTree
## Counts for the gulf districts as a server builds them (styles/gulf.gd):
##   godot --headless --path . --script res://tools/gulf_probe.gd

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var city_script: GDScript = load("res://scenes/maps/city_map.gd")
	var client := OS.get_environment("WOW_CLIENT") == "1"
	for name: String in ["dubai", "deira"]:
		var c: Node3D = city_script.new()
		root.add_child(c)
		var t := Time.get_ticks_msec()
		c.build(name, not client)
		var kinds := {}
		for b: Dictionary in c.data["buildings"]:
			var k := String(b.get("gulf", "map_" + String(b["kind"])))
			kinds[k] = int(kinds.get(k, 0)) + 1
		print("%s: %d buildings %s, water %d, built in %d ms, play centre %s half %s" % [name,
			c.data["buildings"].size(), kinds, c.data["water"].size(), Time.get_ticks_msec() - t,
			c.play_centre(), c.play_half()])
		var laps: Array = c.build_times.keys()
		laps.sort_custom(func(a, b): return float(c.build_times[a]) > float(c.build_times[b]))
		print("  slowest: ", laps.slice(0, 8).map(func(k): return "%s %s" % [k, c.build_times[k]]))
		c.free()
	quit()
