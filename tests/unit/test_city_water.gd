extends TestCase
## A city's water (scenes/world/city_water.gdshader, CityMap._water): deep water has a depth map (its
## distance to the bank), and nothing grows in it (the grass tufts stood in Baghdad's Tigris,
## 2026-12-04).


func test_no_grass_in_the_river() -> void:
	var c := CityMap.new()
	c.build("baghdad", true)
	var tufts := c._grass_points(1.0)
	var wet := 0
	for t in tufts:
		if c._in_water(Vector2(t.origin.x, t.origin.z)):
			wet += 1
	check(tufts.size() > 100, "Baghdad has grass (%d tufts)" % tufts.size())
	check(wet == 0, "no tuft stands in the water (%d of %d)" % [wet, tufts.size()])
	c.free()


func test_water_depth_map() -> void:
	var c := CityMap.new()
	c.build("baghdad", true)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://scenes/world/city_water.gdshader")
	var ring: PackedVector2Array = c._deep_water[0][1]
	c._shore_depth(mat, ring)
	var tex := mat.get_shader_parameter("shore_tex") as Texture2D
	var rect := mat.get_shader_parameter("shore_rect") as Vector4
	check(tex != null and rect.z > 0.0 and rect.w > 0.0, "the water got its depth map over %.0f x %.0f m" % [rect.z, rect.w])
	if tex:
		var img := tex.get_image()
		var lo := 255
		var hi := 0
		for y in range(0, img.get_height(), 4):
			for x in range(0, img.get_width(), 4):
				var v := int(img.get_pixel(x, y).r * 255.0)
				lo = mini(lo, v)
				hi = maxi(hi, v)
		check(lo == 0 and hi == 255, "from the bank (%d) to deep water (%d)" % [lo, hi])
	c.free()


func test_a_badly_closed_bank_does_not_flood_the_district() -> void:
	# The importer closed Deira's creek bank (2.2 km) and Dubai's (10.5 km) with a straight line across
	# the land: all of Deira's fighting area was water. Baghdad's river (a 308 m crossing) stays.
	for name: String in ["deira", "dubai", "beirut"]:
		var c := CityMap.new()
		c.build(name, true)
		var wet := 0
		for p in c.waypoints:
			if c._in_water(Vector2(p.x, p.z)):
				wet += 1
		check(wet == 0, "%s: no walking point in the water (%d of %d)" % [name, wet, c.waypoints.size()])
		c.free()
	var b := CityMap.new()
	b.build("baghdad", true)
	check(b._deep_water.size() == 1, "Baghdad keeps its river (%d)" % b._deep_water.size())
	b.free()
	var t := CityMap.new()
	t.build("tripoli", true)
	check(t._deep_water.size() == 2, "Tripoli keeps its lake and sea (%d)" % t._deep_water.size())
	t.free()


func test_a_creek_bank_closed_along_the_edge_is_water() -> void:
	# tools/maps/repair_water.py closed Dubai's creek bank (cut by the district's box) round the box's edge:
	# the north-west corner is water, the middle of the district is not, and the game keeps the ring.
	var c := CityMap.new()
	c.build("dubai", true)
	check(c._in_water(Vector2(-300.0, -265.0)), "Dubai: the creek is water at the north-west corner")
	check(not c._in_water(Vector2(0.0, 0.0)), "Dubai: the middle is dry")
	check(not c._in_water(Vector2(200.0, 200.0)), "Dubai: the south-east is dry")
	for w: Dictionary in c.data["water"]:
		check(c._water_ring(w).size() >= 3, "Dubai: its water ring is kept (%d points)" % w["poly"].size())
	c.free()
	var d := CityMap.new()
	d.build("deira", true)
	check(not d._in_water(Vector2(0.0, 0.0)) and not d._in_water(Vector2(-400.0, 0.0)), "Deira: the fighting area is dry")
	check(d._in_water(Vector2(-548.0, 0.0)), "Deira: the creek's edge is water")
	d.free()
