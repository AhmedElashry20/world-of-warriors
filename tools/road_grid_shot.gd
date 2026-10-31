extends Node
## A city's street grid (RoadGrid) as a picture, and how much of the district is road, once the
## local player is in:
##   godot --path . -- --wow-host --wow-bots=0 --wow-map=riyadh --wow-road-shot=<out.png>


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := String(GameState.cli.get("road-shot", ""))
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	var g: RoadGrid = r.roads
	if r.map is CityMap:
		var t0 := Time.get_ticks_usec()
		RoadGrid.from_streets((r.map as CityMap).data["streets"])
		print("ROADS built again in %.0f ms (%d streets)" % [(Time.get_ticks_usec() - t0) / 1000.0, ((r.map as CityMap).data["streets"] as Array).size()])
	if g == null:
		print("ROADS none (not a city)")
	else:
		var img := g.image()
		img.save_png(out)
		var road := 0
		for j in img.get_height():
			for i in img.get_width():
				if img.get_pixel(i, j).r < 0.5:
					road += 1
		print("ROADS %d x %d m, %.0f%% road; the player stands on %s" % [img.get_width(), img.get_height(), 100.0 * road / (img.get_width() * img.get_height()), "road" if g.is_road(r.local_player.global_position.x, r.local_player.global_position.z) else "sand"])
	get_tree().quit()
