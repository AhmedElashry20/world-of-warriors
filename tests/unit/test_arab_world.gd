extends TestCase
## The Arab world's map (ArabWorld, data/world/arab_world.json): all 22 countries with their borders,
## their capitals inside them, the main roads joining the big cities at about their real road
## distances, and the travel time between cities in the owner's 5 to 15 minutes.

const MEMBERS := ["DZ", "BH", "KM", "DJ", "EG", "IQ", "JO", "KW", "LB", "LY", "MR", "MA", "OM", "PS", "QA",
	"SA", "SO", "SD", "SY", "TN", "AE", "YE"]

var _w: ArabWorld


func _world() -> ArabWorld:
	if _w == null:
		_w = ArabWorld.load_world()
	return _w


func test_every_country() -> void:
	var w := _world()
	var missing := []
	for iso: String in MEMBERS:
		var c := w.country(iso)
		if c.is_empty() or (c["rings"] as Array).is_empty():
			missing.append(iso)
	check(missing.is_empty(), "all 22 Arab League members have a border (missing: %s)" % [missing])


func test_capitals() -> void:
	var w := _world()
	for pair: Array in [["SA", "Riyadh"], ["EG", "Cairo"], ["IQ", "Baghdad"], ["SY", "Damascus"], ["MA", "Rabat"], ["AE", "Abu Dhabi"]]:
		var p := w.place(pair[1])
		check(not p.is_empty() and p["country"] == pair[0], "%s is a city of %s (%s)" % [pair[1], pair[0], p.get("country", "not found")])
	var riyadh := w.place("Riyadh")
	check(not riyadh.is_empty() and absf(float(riyadh["at"][0]) - 24.7) < 0.3 and absf(float(riyadh["at"][1]) - 46.7) < 0.3,
		"Riyadh is where it is (%s)" % [riyadh.get("at", [])])


func test_roads() -> void:
	var w := _world()
	# Road distances (Google's: Riyadh-Jeddah about 950 km, Cairo-Alexandria about 220 km,
	# Riyadh-Dammam about 410 km); the main roads here, a little shorter or longer.
	for t: Array in [["Riyadh", "Jeddah", 850.0, 1150.0], ["Cairo", "Alexandria", 180.0, 280.0], ["Riyadh", "Dammam", 360.0, 500.0]]:
		var d := w.distance(w.place(t[0]), w.place(t[1]))
		check(d["by_road"] and d["km"] >= t[2] and d["km"] <= t[3], "%s to %s by road: %.0f km (%s)" % [t[0], t[1], d["km"], "by road" if d["by_road"] else "across country"])


func test_travel_time() -> void:
	check_near(ArabWorld.travel_minutes(0.0), 5.0, "a city next door: 5 minutes", 0.01)
	check_near(ArabWorld.travel_minutes(950.0), 5.0 + 950.0 / 150.0, "Riyadh to Jeddah: about 11 minutes", 0.01)
	check_near(ArabWorld.travel_minutes(6000.0), 15.0, "across the Arab world: 15 at most", 0.01)
