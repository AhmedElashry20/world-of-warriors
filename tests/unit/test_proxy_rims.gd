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
