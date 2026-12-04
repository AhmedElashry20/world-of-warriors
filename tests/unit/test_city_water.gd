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
