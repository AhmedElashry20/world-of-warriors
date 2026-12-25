extends TestCase
## The open ground's plants (MapKit.Plant, drawn by tools/textures/make_desert_plants.py) and the
## desert's own ground (MapKit.desert).


func test_the_picture_holds_four_plants_on_their_feet() -> void:
	var img := Image.load_from_file(ProjectSettings.globalize_path(MapKit.PLANTS.resource_path))
	check_eq(img.get_size(), Vector2i(1024, 1024), "2 x 2 of 512")
	for k in 4:
		var at := Vector2i(k % 2, int(k * 0.5)) * 512
		var edge := 0.0
		var covered := 0
		for i in range(0, 512, 2):
			edge = maxf(edge, maxf(img.get_pixelv(at + Vector2i(i, 0)).a, maxf(img.get_pixelv(at + Vector2i(0, i)).a, img.get_pixelv(at + Vector2i(511, i)).a)))
			for j in range(0, 512, 8):
				covered += 1 if img.get_pixelv(at + Vector2i(i, j)).a > 0.5 else 0
		check_near(edge, 0.0, "plant %d: clear along its top and sides (no line of its neighbour)" % k, 0.01)
		check(covered > 256 * 64 * 0.12 and covered < 256 * 64 * 0.7, "plant %d: a plant, not a board (%.2f covered)" % [k, covered / (256.0 * 64.0)])
		var foot := 0
		for x in 512:
			foot += 1 if img.get_pixelv(at + Vector2i(x, 500)).a > 0.5 else 0
		check(foot > 8, "plant %d stands on the foot of its picture (%d)" % [k, foot])


func test_a_plant_is_three_cards() -> void:
	var m := MapKit._tuft_mesh(3)
	check_eq((m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), 18, "six triangles")
	check(m.get_aabb().size.y > 0.4 and m.get_aabb().size.y < 0.6, "knee high at its size of 1")
	for n: Vector3 in m.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]:
		check(n.y > 0.7, "lit as the ground under it")
	for kind: int in MapKit.Plant.values():
		check_eq(int(floorf((1.0 - MapKit.plant_alpha(kind)) * 4.0 + 0.5)), kind, "its kind told by its colour's alpha")


func test_the_desert_is_not_the_paving() -> void:
	var was := MapKit.bare
	MapKit.bare = false
	var open := MapKit.desert()
	var plain := MapKit.ground("gravelly_sand", 3.0, "2k", Color.WHITE, 0.0, 0.2)
	MapKit.bare = was
	check_near(float(open.get_shader_parameter("desert")), 1.0, "the wind's work on the open sand", 0.001)
	check(plain.get_shader_parameter("desert") == null, "none on the same set laid elsewhere")
	check_eq(open, MapKit.desert() if not MapKit.bare else open, "made once")
