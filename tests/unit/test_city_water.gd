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
	# (3 since 2026-12-12: the bigger district takes in the harbour, its own piece of sea by the moles.)
	check(t._deep_water.size() == 3, "Tripoli keeps its lake, sea and harbour (%d)" % t._deep_water.size())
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


## Raised deep water (2026-12-04): a swimmer lies on the bed with his eye 0.42 m up; the surface is
## 4 cm up at the bank and 30 cm over the bed in the deep part, a smooth ramp 6 m wide between.
func test_water_surface_ramp() -> void:
	check(is_equal_approx(CityMap.water_level_at(0.0), 0.04), "at the bank the surface is 4 cm up")
	check(is_equal_approx(CityMap.water_level_at(6.0), 0.30) and is_equal_approx(CityMap.water_level_at(40.0), 0.30), "6 m out and beyond it is 30 cm up")
	check(CityMap.water_level_at(3.0) > 0.04 and CityMap.water_level_at(3.0) < 0.30, "between, a ramp")
	check(CityMap.water_level_at(1.0) < CityMap.water_level_at(2.0) and CityMap.water_level_at(4.0) < CityMap.water_level_at(5.0), "rising with the distance")
	check(NetPlayer.EYE_PRONE > 0.30 and NetPlayer.EYE_PRONE - 0.30 < 0.2, "the prone eye (%.2f m) is just above the deep surface" % NetPlayer.EYE_PRONE)


func test_swimmers_surface_in_a_built_city() -> void:
	var c := CityMap.new()
	c.build("baghdad", true)
	var ring: PackedVector2Array = c._deep_water[0][1]
	# (As _water() lists it; a server-only build draws no water.)
	c._raised_water.append([CityMap._ring_box(ring), ring, c._bridge_segments(ring)])
	var deep := -INF
	var shore := INF
	var checked := 0
	for i in range(0, ring.size(), 3):
		var q := ring[i]
		var n := (ring[(i + 1) % ring.size()] - q).normalized().orthogonal()
		for sign in [1.0, -1.0]:
			var out: Vector2 = q + n * sign * 30.0
			if Geometry2D.is_point_in_polygon(out, ring) and not c._on_street(out):
				deep = maxf(deep, c.water_surface_at(out.x, out.y))
				checked += 1
			var near: Vector2 = q + n * sign * 0.3
			if Geometry2D.is_point_in_polygon(near, ring) and not c._on_street(near):
				shore = minf(shore, c.water_surface_at(near.x, near.y))
	check(checked > 0, "found deep water to look at (%d points)" % checked)
	check(is_equal_approx(deep, 0.30), "30 m from the bank the surface is 30 cm up (%.3f)" % deep)
	check(shore < 0.1, "at the bank it is low (%.3f)" % shore)
	check(c.water_surface_at(1.0e6, 1.0e6) == -INF, "no water, no surface")
	# The mesh is cut fine at the bank and left whole in deep water.
	var mat := ShaderMaterial.new()
	mat.shader = load("res://scenes/world/city_water.gdshader")
	var cpu := c._shore_depth(mat, ring, true)
	check(not cpu.is_empty() and cpu.has("sdist"), "the depth arrays come back for the cutting")
	var flat := PackedVector2Array()
	for idx in Geometry2D.triangulate_polygon(ring):
		flat.append(ring[idx])
	var cut := c._tessellate_shore(flat, cpu)
	check(cut.size() > flat.size() * 20, "the bank's triangles are cut fine (%d -> %d)" % [flat.size() / 3, cut.size() / 3])
	check(cut.size() % 3 == 0, "whole triangles")
	var area0 := 0.0
	var area1 := 0.0
	for k in range(0, flat.size(), 3):
		area0 += absf((flat[k + 1] - flat[k]).cross(flat[k + 2] - flat[k])) * 0.5
	for k in range(0, cut.size(), 3):
		area1 += absf((cut[k + 1] - cut[k]).cross(cut[k + 2] - cut[k])) * 0.5
	check(absf(area1 - area0) < area0 * 0.001, "cutting loses and adds no water (%.0f -> %.0f m2)" % [area0, area1])
	c.free()
