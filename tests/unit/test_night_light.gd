extends TestCase
## The cities' lamps by night (NightLight): the painted light, the lanterns on the walls, and the
## shaders that read it.


func test_a_lamps_light_is_painted_where_it_stands() -> void:
	var area := Rect2(-60, -40, 120, 80)
	var made := NightLight.paint(area, [[Vector2(10, 5), Vector2.ZERO, NightLight.STREET], [Vector2(-30, 0), Vector2(1, 0), Color(0.2, 1.0, 0.4)]])
	var img: Image = made[0]
	var rect: Vector4 = made[1]
	var at := func(p: Vector2) -> Color:
		var uv := (p - Vector2(rect.x, rect.y)) * Vector2(rect.z, rect.w)
		return img.get_pixelv(Vector2i((uv * Vector2(img.get_size())).floor()))
	check(at.call(Vector2(10, 5)).a > 0.6, "bright under the lamp (%.2f)" % at.call(Vector2(10, 5)).a)
	check(at.call(Vector2(16, 5)).a < at.call(Vector2(10, 5)).a * 0.75 and at.call(Vector2(16, 5)).a > 0.05, "fading away from it")
	check_near(at.call(Vector2(10 + NightLight.LAMP_REACH + 2.0, 5)).a, 0.0, "nothing past its reach", 0.005)
	check(at.call(Vector2(-29, 0)).g > 0.5 and at.call(Vector2(-29, 0)).a < 0.01 and at.call(Vector2(-29, 0)).g > at.call(Vector2(-29, 0)).r * 3.0, "a sign's light in its own colour, not a street lamp's")
	check(at.call(Vector2(-33.5, 0)).g < 0.02, "and none of it behind its wall")
	for x in img.get_width():
		if img.get_pixel(x, 0) != Color(0, 0, 0, 0) or img.get_pixel(x, img.get_height() - 1) != Color(0, 0, 0, 0):
			check(false, "the picture's edge is dark")
			return


func test_many_lamps_do_not_run_over() -> void:
	var many := []
	for i in 20:
		many.append([Vector2.ZERO, Vector2.ZERO, NightLight.STREET])
	var img: Image = NightLight.paint(Rect2(-20, -20, 40, 40), many)[0]
	check_near(img.get_pixel(int(img.get_width() * 0.5), int(img.get_height() * 0.5)).a, 1.0, "full, not wrapped round to dark", 0.05)


func test_an_old_quarter_is_lit_by_lanterns() -> void:
	var c := CityMap.new()
	c.build("cairo", false)
	check(c.lanterns.size() > 60, "lanterns on the walls of the old quarter (%d)" % c.lanterns.size())
	check(c.night_map == null, "a day's match paints no night")
	var t0 := Time.get_ticks_usec()
	c.set_night(true)
	print("    lanterns hung in %.0f ms, the night lit in %.0f ms, %d lanterns, %d lamps, %d signs, %d strings" % [c.build_times["_hang_the_lanterns"],
		(Time.get_ticks_usec() - t0) / 1000.0, c.lanterns.size(), c._lamp_feet.size(), c.neon["signs"], c.neon["strings"]])
	check(c.night_map != null, "the first night does")
	var close := 0
	var inside := 0
	for i in c.lanterns.size():
		var at: Vector2 = c.lanterns[i][0]
		if c._in_building(at + (c.lanterns[i][1] as Vector2) * 0.8):
			inside += 1
		for j in range(i + 1, c.lanterns.size()):
			if at.distance_to(c.lanterns[j][0]) < NightLight.LANTERN_APART:
				close += 1
	check_eq(close, 0, "each its own piece of wall")
	check_eq(inside, 0, "over open ground, none inside a house")
	check(int(c.neon["signs"]) > 20 and int(c.neon["strings"]) > 20, "neon over some shops, bulbs across the lanes (%d, %d)" % [c.neon["signs"], c.neon["strings"]])
	var tris := 0
	for m: Array in c.neon["meshes"]:
		tris += ((m[0] as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	check(tris < 60000, "light enough for a phone (%d triangles in the whole district)" % tris)
	c.set_night(true)
	check(c._pools.size() > 0 and c._pools.all(func(p: Node3D) -> bool: return p.visible), "their glare by night")
	c.set_night(false)
	check(c._pools.all(func(p: Node3D) -> bool: return not p.visible), "none by day")
	c.free()


func test_everything_in_a_street_reads_the_lamps() -> void:
	for path in ["res://scenes/maps/ground.gdshader", "res://scenes/maps/building.gdshader", "res://scenes/maps/openings.gdshader",
			"res://scenes/range/grass.gdshader", "res://scenes/range/outfit.gdshader", "res://scenes/range/nimr_atlas.gdshader"]:
		var code := (load(path) as Shader).code
		check(code.contains("night_light.gdshaderinc") and code.contains("night_light("), path.get_file())


func test_the_neon_sheet_keeps_each_sign_to_its_cell() -> void:
	var img := Image.load_from_file(ProjectSettings.globalize_path(Neon.SHEET.resource_path))
	for i in Neon.SIGNS:
		var uv := Neon.sign_uv(i)
		var cell := Rect2i(uv.position * 1024.0, uv.size * 1024.0)
		var lit := 0
		var edge := 0.0
		for x in range(cell.position.x, cell.end.x, 4):
			edge = maxf(edge, maxf(img.get_pixel(x, cell.position.y).g, img.get_pixel(x, cell.end.y - 1).g))
			for y in range(cell.position.y, cell.end.y, 4):
				lit += 1 if img.get_pixel(x, y).r > 0.5 else 0
		check(lit > 20, "sign %d is drawn (%d)" % [i, lit])
		check(edge < 0.05, "sign %d: nothing of its neighbour's" % i)
