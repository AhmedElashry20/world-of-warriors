extends TestCase
## The playable districts on the Arab world's map (WorldDistricts, data/world/districts.json).

static var _w: ArabWorld
static var _d: WorldDistricts


func _both() -> WorldDistricts:
	if _w == null:
		_w = ArabWorld.load_world()
		_d = WorldDistricts.load_districts(_w)
	return _d


func test_index_is_in_step_with_the_maps() -> void:
	var d := _both()
	var keys := []
	for one: Dictionary in d.list:
		keys.append(one["key"])
	var maps: Array = CityMap.CITIES.duplicate()
	keys.sort()
	maps.sort()
	check(keys == maps, "every district of CityMap is on the world's map, and no other (run tools/maps/districts_index.py): %s against %s" % [keys, maps])
	for one: Dictionary in d.list:
		var data := CityMap.load_data(one["key"])
		check(not data.is_empty() and data["city"] == one["city"] and data["district_ar"] == one["district_ar"],
			"%s carries its map's names" % one["key"])


func test_each_belongs_to_its_city() -> void:
	var d := _both()
	var want := {"riyadh": ["Riyadh", "SA"], "riyadh_olaya": ["Riyadh", "SA"], "jeddah": ["Jeddah", "SA"], "jeddah_hamra": ["Jeddah", "SA"],
		"cairo": ["Cairo", "EG"], "cairo_downtown": ["Cairo", "EG"], "damascus": ["Damascus", "SY"], "dubai": ["Dubai", "AE"],
		"deira": ["Dubai", "AE"], "abudhabi": ["Abu Dhabi", "AE"], "amman": ["Amman", "JO"], "baghdad": ["Baghdad", "IQ"],
		"tripoli": ["Tripoli", "LY"], "algiers": ["Algiers", "DZ"], "beirut": ["Beirut", "LB"]}
	for key: String in want:
		var p: Dictionary = d.find(key).get("place", {})
		check(p.get("name", "") == want[key][0] and p.get("country", "") == want[key][1],
			"%s is in %s, %s (got %s, %s)" % [key, want[key][0], want[key][1], p.get("name", "none"), p.get("country", "")])


func test_a_citys_districts() -> void:
	var d := _both()
	var riyadh := Array(d.in_city(_w.place("Riyadh")))
	riyadh.sort()
	check(riyadh == ["riyadh", "riyadh_olaya"], "Riyadh has its two districts (%s)" % [riyadh])
	check(d.in_city(_w.place("Rabat")).is_empty(), "a city with no district has none")


func test_travel() -> void:
	var d := _both()
	var same := d.travel(_w, "riyadh", "riyadh_olaya")
	check(same.get("km", -1.0) == 0.0 and same.get("minutes", 0.0) == ArabWorld.MINUTES_BASE, "two districts of one city: the shortest travel (%s)" % [same])
	var far := d.travel(_w, "riyadh", "jeddah")
	var by_city := _w.distance(_w.place("Riyadh"), _w.place("Jeddah"))
	check(far.get("by_road", false) and is_equal_approx(far["km"], by_city["km"]) and far["minutes"] > 10.0 and far["minutes"] <= ArabWorld.MINUTES_MOST,
		"Riyadh to Jeddah as between the cities: %.0f km, %.1f minutes" % [far.get("km", 0.0), far.get("minutes", 0.0)])
	var sea := d.travel(_w, "beirut", "tripoli")
	check(not sea.is_empty() and sea["minutes"] == ArabWorld.MINUTES_MOST, "Beirut to Tripoli of Libya: the longest travel (%s)" % [sea])
	check(d.travel(_w, "riyadh", "nowhere").is_empty(), "an unknown district: no travel")
