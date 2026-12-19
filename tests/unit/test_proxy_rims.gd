extends TestCase
## The far buildings' roof rims in meshes of their own, drawn only from up high (Dec 19: from a
## player's eyes a far roof is never seen; Cairo's street view on the low tier 503 to 367 thousand
## triangles).


func _tris(st: SurfaceTool) -> int:
	var arrays := st.commit_to_arrays()
	var idx: Variant = arrays[Mesh.ARRAY_INDEX]
	if idx is PackedInt32Array and not (idx as PackedInt32Array).is_empty():
		return (idx as PackedInt32Array).size() / 3
	var v: Variant = arrays[Mesh.ARRAY_VERTEX]
	return (v as PackedVector3Array).size() / 3 if v is PackedVector3Array else 0


func test_rims_go_to_their_own_mesh() -> void:
	var map := CityMap.new()
	var square := PackedVector2Array([Vector2(0, 0), Vector2(30, 0), Vector2(30, 30), Vector2(0, 30)])
	var whole := SurfaceTool.new()
	whole.begin(Mesh.PRIMITIVE_TRIANGLES)
	map._sky_prism(whole, square, 0.0, 10.0, Color.WHITE, 3.0, 3.2, Vector2(15, 15), 0.0)
	var body := SurfaceTool.new()
	body.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim := SurfaceTool.new()
	rim.begin(Mesh.PRIMITIVE_TRIANGLES)
	map._sky_prism(body, square, 0.0, 10.0, Color.WHITE, 3.0, 3.2, Vector2(15, 15), 0.0, true, {}, rim)
	var n_whole := _tris(whole)
	var n_body := _tris(body)
	var n_rim := _tris(rim)
	check_eq(n_rim, 8, "a square's rim: two triangles a wall")
	check_eq(n_body + n_rim, n_whole, "the same triangles, split (%d + %d of %d)" % [n_body, n_rim, n_whole])
	map.free()


func test_old_cities_built_lean() -> void:
	for style: String in ["baghdadi", "cairene", "damascene", "najdi"]:
		check(style in CityMap.LEAN_PROXY_STYLES, "%s lean" % style)
	check(not "gulf" in CityMap.LEAN_PROXY_STYLES, "the Gulf's towers as before")


func test_near_a_street_line_by_its_grid_as_by_every_street() -> void:
	# (CityMap._near_street_line through its grid: the same answer as walking every street.)
	var map := CityMap.new()
	var streets := []
	var rng := RandomNumberGenerator.new()
	rng.seed = 19
	for k in 30:
		var pts := []
		var at := Vector2(rng.randf_range(-300, 300), rng.randf_range(-300, 300))
		for j in rng.randi_range(2, 6):
			pts.append([at.x, at.y])
			at += Vector2(rng.randf_range(-90, 90), rng.randf_range(-90, 90))
		streets.append({"pts": pts})
	map.data = {"streets": streets}
	var same := 0
	var near := 0
	for k in 3000:
		var p := Vector2(rng.randf_range(-400, 400), rng.randf_range(-400, 400))
		for r: float in [1.5, 3.0, 4.0]:
			var a: bool = map._near_street_line(p, r)
			if a == map._near_street_line_all(p, r):
				same += 1
			if a:
				near += 1
	check_eq(same, 9000, "the grid's answers all as every street's (%d near)" % near)
	check(near > 100, "some points near a street")
	map.free()
