extends TestCase
## The ground kinds of a city (RoadGrid, CityMap.ground_grid): unpaved ways, mapped parks and rock,
## the grass patches, and the shallows along a bank; the movement rules read them (PROJECT_NOTES.md "Surfaces").

const NO_WADE := Callable()


func _grid(grounds: Array, streets: Array) -> RoadGrid:
	return RoadGrid.from_map({"streets": streets, "grounds": grounds}, Vector2(200, 200), NO_WADE, null, 1.0)


func test_street_kinds() -> void:
	var g := RoadGrid.from_streets([
		{"pts": [[0.0, 0.0], [40.0, 0.0]], "width": 6.0, "kind": "residential"},
		{"pts": [[0.0, 20.0], [40.0, 20.0]], "width": 3.0, "kind": "track"},
		{"pts": [[0.0, 30.0], [40.0, 30.0]], "width": 3.0, "kind": "steps"},
		{"pts": [[20.0, 40.0], [20.0, -10.0]], "width": 4.0, "kind": "footway"},
	])
	check_eq(g.surface_at(10.0, 0.0), "road", "a residential street is road")
	check_eq(g.surface_at(10.0, 20.0), "gravel", "a track is gravel")
	check_eq(g.surface_at(10.0, 30.0), "rock", "stone steps are rock")
	check_eq(g.surface_at(20.0, 20.0), "road", "a paved way over a track is road where they cross")
	check_eq(g.surface_at(10.0, 10.0), "sand", "between them, sand")
	check(not g.is_road(10.0, 20.0) and g.is_road(10.0, 0.0), "is_road is the paved streets only")


func test_mapped_grounds() -> void:
	var park := [[-60.0, -60.0], [-20.0, -60.0], [-20.0, -20.0], [-60.0, -20.0]]
	var quarry := [[40.0, 40.0], [80.0, 40.0], [80.0, 80.0], [40.0, 80.0]]
	var lot := [[40.0, -80.0], [80.0, -80.0], [80.0, -40.0], [40.0, -40.0]]
	var g := _grid([{"poly": park, "kind": "grass"}, {"poly": quarry, "kind": "rock"}, {"poly": lot, "kind": "gravel"}],
		[{"pts": [[-80.0, -40.0], [0.0, -40.0]], "width": 6.0, "kind": "residential"}])
	check_eq(g.surface_at(-40.0, -30.0), "grass", "a city park reads as grass")
	check_eq(g.surface_at(60.0, 60.0), "rock", "a quarry reads as rock")
	check_eq(g.surface_at(60.0, -60.0), "gravel", "a gravel lot reads as gravel")
	check_eq(g.surface_at(-40.0, -40.0), "road", "a street through the park is road")
	check_eq(g.surface_at(0.0, 0.0), "sand", "the ground outside them is sand")
	# Rock over grass where they overlap.
	var both := _grid([{"poly": park, "kind": "rock"}, {"poly": park, "kind": "grass"}], [])
	check_eq(both.surface_at(-40.0, -40.0), "rock", "rock wins over grass")


func test_grass_patches() -> void:
	var noise := CityMap.grass_noise("riyadh")
	var share := CityMap.grass_share("najdi")
	var g := RoadGrid.from_map({"streets": [{"pts": [[-300.0, 0.0], [300.0, 0.0]], "width": 8.0, "kind": "primary"}]},
		Vector2(400, 400), NO_WADE, noise, CityMap.GRASS_LAWN / share)
	var grass := 0
	var total := 0
	for x in range(-390, 390, 6):
		for z in range(-390, 390, 6):
			total += 1
			if g.surface_at(float(x), float(z)) == "grass":
				grass += 1
	var frac := float(grass) / float(total)
	check(frac > 0.05 and frac < 0.5, "grass patches cover %.0f%% of the open ground (patches, not a lawn all over)" % (frac * 100.0))
	check_eq(g.surface_at(0.0, 0.0), "road", "no grass patch over a street")
	# The same noise at the same place from the same city: the server and the clients agree.
	var g2 := RoadGrid.from_map({"streets": []}, Vector2(400, 400), NO_WADE, CityMap.grass_noise("riyadh"), CityMap.GRASS_LAWN / share)
	var same := true
	for i in 200:
		var p := Vector2(float(i * 37 % 700 - 350), float(i * 91 % 700 - 350))
		if g2.surface_at(p.x, p.y) != g.surface_at(p.x, p.y) and not g.is_road(p.x, p.y):
			same = false
	check(same, "two grids of the same city give the same grass")


func test_shallow_bank_strip() -> void:
	var c := CityMap.new()
	c.build("baghdad", true)
	var ring: PackedVector2Array = c._deep_water[0][1]
	# A bank segment away from the district's edge and from streets: step into the water along its
	# normal (the inside is where the polygon says so).
	var found := 0
	var shallow_ok := 0
	var deep_ok := 0
	var grid := c.ground_grid()
	for i in range(0, ring.size(), maxi(ring.size() / 60, 1)):
		var a := ring[i]
		var b := ring[(i + 1) % ring.size()]
		if c._on_edge(a) or c._on_edge(b) or a.distance_to(b) < 3.0:
			continue
		var mid := (a + b) * 0.5
		var n := (b - a).normalized().orthogonal()
		var inward := n if Geometry2D.is_point_in_polygon(mid + n * 0.5, ring) else -n
		if not Geometry2D.is_point_in_polygon(mid + inward * 0.5, ring) or Geometry2D.is_point_in_polygon(mid - inward * 0.5, ring):
			continue
		var shallow := mid + inward * 1.0
		var deep := mid + inward * (CityMap.WADE_BAND + 3.0)
		if c._on_street(shallow) or c._on_street(deep) or not Geometry2D.is_point_in_polygon(deep, ring):
			continue
		found += 1
		if grid.surface_at(shallow.x, shallow.y) == "water" and not c.in_deep_water(shallow.x, shallow.y):
			shallow_ok += 1
		if c.in_deep_water(deep.x, deep.y) and grid.surface_at(deep.x, deep.y) != "water":
			deep_ok += 1
	check(found >= 5, "found %d bank stretches to test" % found)
	check(shallow_ok >= found * 0.9, "1 m in from the bank is shallow water, not swimming (%d of %d)" % [shallow_ok, found])
	check(deep_ok >= found * 0.9, "%.0f m in is deep water, swum, not shallows (%d of %d)" % [CityMap.WADE_BAND + 3.0, deep_ok, found])
	c.free()


func test_a_real_city_has_its_kinds() -> void:
	var c := CityMap.new()
	c.build("riyadh", true)
	var grid := c.ground_grid()
	var counts := {}
	for p in c.waypoints:
		var k := grid.surface_at(p.x, p.z)
		counts[k] = int(counts.get(k, 0)) + 1
	check(int(counts.get("road", 0)) > 0, "Riyadh's street points are road: %s" % str(counts))
	# The open ground off the streets: some grass, some sand.
	var open := {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 4000:
		var x := rng.randf_range(-400.0, 400.0)
		var z := rng.randf_range(-400.0, 400.0)
		var k := grid.surface_at(x, z)
		open[k] = int(open.get(k, 0)) + 1
	check(int(open.get("grass", 0)) > 100 and int(open.get("sand", 0)) > 100, "Riyadh's ground reads as grass patches and sand: %s" % str(open))
	c.free()


func test_every_ground_has_a_step_recording() -> void:
	var sounds := RangeFx.load_sounds()
	for ground: String in RangeFx.STEP_GROUNDS:
		for i in 30:
			var pick := RangeFx.step_sound_for(ground)
			check(sounds.has(pick[0]) and float(pick[1]) > 0.0, "%s: %s exists" % [ground, pick[0]])
	check_eq(RangeFx.step_ground(true), "stone", "the old stone flag is stone")
	check_eq(RangeFx.step_ground(false), "sand", "and the old sand flag is sand")
	check_eq(RangeFx.step_ground("lava"), "sand", "a ground it does not know sounds like sand")
	check(RangeFx.step_dust("grass") < RangeFx.step_dust("sand") and RangeFx.step_dust("water") == 0.0, "sand kicks up more dust than grass, water none")
