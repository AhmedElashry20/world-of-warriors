extends TestCase
## Real city districts (data/maps/*.json): every map file loads and builds the same collision on
## every machine, mosques are kept out of the fighting, and the walking points and spawns stand in
## the streets, not inside buildings.


func test_every_city_builds() -> void:
	for name: String in CityMap.CITIES:
		var data := CityMap.load_data(name)
		if data.is_empty():
			continue
		var a := CityMap.new()
		a.build(name, true)
		var b := CityMap.new()
		b.build(name, true)
		check(a.waypoints == b.waypoints, "%s: built the same way twice (%d walking points)" % [name, a.waypoints.size()])
		check(a.data["buildings"].size() > 20 and a.data["streets"].size() > 20, "%s: buildings %d, streets %d" % [name, a.data["buildings"].size(), a.data["streets"].size()])
		check(not a.team_spawns[0].is_empty() and not a.team_spawns[1].is_empty(), "%s: both teams have spawns (%d / %d)" % [name, a.team_spawns[0].size(), a.team_spawns[1].size()])
		var inside := 0
		for p in a.waypoints:
			if a._in_building(Vector2(p.x, p.z)):
				inside += 1
		check(inside == 0, "%s: no walking point inside a building" % name)
		check(String(data.get("city_ar", "")) != "" and String(data.get("district_ar", "")) != "", "%s: real names in Arabic (%s)" % [name, a.title(true)])
		check(not (data["credits"] as Array).is_empty(), "%s: the map data's credits travel with it" % name)
		a.free()
		b.free()


func test_mosques_are_out_of_the_fight() -> void:
	var c := CityMap.new()
	c.build("riyadh", true)
	check(not c.no_combat.is_empty(), "the district's mosques are listed (%d)" % c.no_combat.size())
	var m: PackedVector2Array = c.no_combat[0]
	var mid := CityMap._centroid(m)
	check(c.in_no_combat(Vector3(mid.x, 0, mid.y)), "a point in a mosque is in the no-combat area")
	check(not c.in_no_combat(c.waypoints[0]) or c.waypoints.size() == 0, "a street point is not")
	c.free()



## The minimap's heights from a district's data: a building's middle is at its height, a spot in
## the street is open ground.
func test_minimap_heights_from_data() -> void:
	var c := CityMap.new()
	c.data = CityMap.load_data("riyadh")
	var b: Dictionary = {}
	for x: Dictionary in c.data["buildings"]:
		if String(x["kind"]) == "house" and CityMap._poly(x["poly"]).size() == 4:
			b = x
			break
	var mid := CityMap._centroid(CityMap._poly(b["poly"]))
	var corner := mid - Vector2(20, 20)
	var hs := c.minimap_heights(corner, 0.5, 80)
	check_near(hs[40 * 80 + 40], float(b["height"]), "the house's middle is at its height (%.1f m)" % float(b["height"]))
	var open := 0
	for h in hs:
		if h == 0.0:
			open += 1
	check(open > 0 and open < hs.size(), "some of the square is open ground, some built (%d of %d open)" % [open, hs.size()])
	c.free()
