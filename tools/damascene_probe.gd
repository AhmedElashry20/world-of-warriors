extends SceneTree
## Builds the three Levant districts (damascus, amman, beirut) headless and prints what the
## damascene style added and how long each build step took:
##   godot --headless --path . --script res://tools/damascene_probe.gd


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for c: String in ["damascus", "beirut", "amman"]:
		var m := CityMap.new()
		root.add_child(m)
		var t := Time.get_ticks_msec()
		m.build(c, false)
		print("%s: built in %d ms, tiled roofs %d, souq vault bays %d, dress %.0f ms, buildings %d, roof tanks %d" % [c,
			Time.get_ticks_msec() - t, int(m.get_meta("tiled_roofs", -1)), int(m.get_meta("souq_vault_bays", -1)),
			float(m.build_times.get("_damascene_dress", -1.0)), (m.data["buildings"] as Array).size(), m.roof_tanks.size()])
		print("  fighting area: centre %s, half %s, district half %s" % [m.play_centre(), m.play_half(), m._half])
		m.queue_free()
		await process_frame
	quit()
