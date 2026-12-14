extends SceneTree
## The war's five chapters on each city: which landmark each fights over and how far apart they are.
##   godot --headless --path . --script res://tools/war_landmarks_probe.gd [-- <city> ...]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var cities: Array = OS.get_cmdline_user_args()
	if cities.is_empty():
		cities = CityMap.CITIES
	for city: String in cities:
		var c := CityMap.new()
		c.server_only = true
		c.landmark_index = WarCampaign.CHAPTERS - 1
		root.add_child(c)
		c.build(city, true)
		c.landmark()
		var names: PackedStringArray = []
		for l: Dictionary in c._landmarks:
			names.append("%s (%.0f, %.0f)" % [l["en"], (l["pos"] as Vector2).x, (l["pos"] as Vector2).y])
		print("WAR %s: %d distinct of %d chapters: %s" % [city, c._landmarks.size(), WarCampaign.CHAPTERS, " | ".join(names)])
		c.free()
	quit()
