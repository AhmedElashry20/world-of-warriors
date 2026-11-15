extends SceneTree
## Writes the Godot game's ArabWorld answers for city pairs to unreal/RulesTests/data/world_distances.tsv,
## the fixture the Unreal rules' WowWorld test checks itself against (both read data/world/arab_world.json):
##   godot --headless --path . --script res://tools/world_fixture.gd

const PAIRS := [["Riyadh", "Jeddah"], ["Cairo", "Alexandria"], ["Riyadh", "Dubai"], ["Baghdad", "Basra"],
	["Amman", "Damascus"], ["Kuwait City", "Riyadh"], ["Muscat", "Abu Dhabi"], ["Casablanca", "Rabat"],
	["Tunis", "Algiers"], ["Khartoum", "Port Sudan"], ["Beirut", "Damascus"], ["Sana'a", "Aden"],
	["Doha", "Manama"], ["Tripoli", "Benghazi"], ["Nouakchott", "Rabat"], ["Mecca", "Medina"],
	["Cairo", "Riyadh"], ["Djibouti", "Mogadishu"]]


const DISTRICT_PAIRS := [["riyadh", "riyadh_olaya"], ["riyadh", "jeddah"], ["cairo", "baghdad"], ["damascus", "beirut"],
	["amman", "damascus"], ["dubai", "abudhabi"], ["deira", "dubai"], ["tripoli", "algiers"], ["beirut", "tripoli"], ["jeddah_hamra", "cairo_downtown"]]


func _init() -> void:
	var w := ArabWorld.load_world()
	var lines := PackedStringArray(["# Made by tools/world_fixture.gd from the Godot game's ArabWorld: a, b, km, by_road, minutes, route points",
		"#counts\t%d\t%d\t%d\t%d" % [w.countries.size(), w.places.size(), w.roads.size(), w._nodes.size()]])
	for pr: Array in PAIRS:
		var a := w.place(pr[0])
		var b := w.place(pr[1])
		if a.is_empty() or b.is_empty():
			print("WORLD fixture: no place %s or %s" % pr)
			continue
		var d := w.distance(a, b)
		lines.append("%s\t%s\t%.3f\t%d\t%.4f\t%d" % [pr[0], pr[1], d["km"], 1 if d["by_road"] else 0, ArabWorld.travel_minutes(d["km"]), w.route_points(a, b).size()])
	var f := FileAccess.open("res://unreal/RulesTests/data/world_distances.tsv", FileAccess.WRITE)
	f.store_string("\n".join(lines) + "\n")
	f.close()
	print("WORLD fixture: %d pairs" % (lines.size() - 2))
	# The playable districts: each one's city, and the travel between some.
	var d := WorldDistricts.load_districts(w)
	var rows := PackedStringArray(["# Made by tools/world_fixture.gd from the Godot game's WorldDistricts: 'in' key, city, country | 'go' a, b, km, by_road, minutes"])
	for one: Dictionary in d.list:
		rows.append("in\t%s\t%s\t%s" % [one["key"], (one["place"] as Dictionary).get("name", ""), (one["place"] as Dictionary).get("country", "")])
	for pr: Array in DISTRICT_PAIRS:
		var t := d.travel(w, pr[0], pr[1])
		rows.append("go\t%s\t%s\t%.3f\t%d\t%.4f" % [pr[0], pr[1], t["km"], 1 if t["by_road"] else 0, t["minutes"]])
	var f2 := FileAccess.open("res://unreal/RulesTests/data/world_districts.tsv", FileAccess.WRITE)
	f2.store_string("\n".join(rows) + "\n")
	f2.close()
	print("WORLD fixture: %d districts, %d travels" % [d.list.size(), DISTRICT_PAIRS.size()])
	quit()
