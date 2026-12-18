extends TestCase
## The street wear (riyadh_streets.gd: oil stains, blown sand, lane bands) in its own 100 m squares,
## each piece where it lies, so it is drawn only as far as it is meant to be (it was 420 m out in
## 400 m squares: 34k see-through triangles in Batha's street on the low tier, now 3k).

const Streets := preload("res://scenes/maps/styles/riyadh_streets.gd")


func test_pieces_go_where_they_lie() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var near := Color(0.1, 0.09, 0.08, 0.3)
	var far := Color(0.86, 0.73, 0.55, 0.5)
	for t: Array in [[Vector3(10, 0.03, 10), near], [Vector3(250, 0.03, -40), far]]:
		for p: Vector3 in [Vector3.ZERO, Vector3(1, 0, 0), Vector3(0, 0, 1)]:
			st.set_color(t[1])
			st.set_normal(Vector3.UP)
			st.add_vertex((t[0] as Vector3) + p)
	var out := Streets._rechunk({Vector2i(0, 0): st}, Streets.WEAR_CHUNK)
	check_eq(out.size(), 2, "two pieces 240 m apart, two squares")
	check(out.has(Vector2i(0, 0)) and out.has(Vector2i(2, -1)), "each in the square it lies in (%s)" % [out.keys()])
	var a := (out[Vector2i(2, -1)] as SurfaceTool).commit_to_arrays()
	check_eq((a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), 3, "a whole triangle each")
	check((a[Mesh.ARRAY_COLOR] as PackedColorArray)[0].is_equal_approx(far), "its colour (and see-through) kept")
	check((a[Mesh.ARRAY_NORMAL] as PackedVector3Array)[0].is_equal_approx(Vector3.UP), "its normal kept")
	check(Streets.WEAR_FAR + Streets.WEAR_REACH < Streets.WEAR_FAR + Streets.REACH, "seen no farther than before")
