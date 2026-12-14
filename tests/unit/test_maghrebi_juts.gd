extends TestCase

## The Casbah's overhangs (styles/maghrebi.gd juts, kbou): a standing-out wall is a solid box from
## the first floor's foot to the roof, in from the corners, out by its jut on the lane's side only;
## its logs sit under it, out a little past its face; a wall with none has none.

const MaghrebiStyle := preload("res://scenes/maps/styles/maghrebi.gd")


func _house() -> PackedVector2Array:
	return PackedVector2Array([Vector2(0, 0), Vector2(8, 0), Vector2(8, 6), Vector2(0, 6)])


func test_the_box_stands_out_on_the_lane_side() -> void:
	var map: CityMap = load("res://scenes/maps/city_map.gd").new()
	var poly := _house()
	# Only the wall from (0, 0) to (8, 0): its lane is at y < 0.
	map.data = {"maghrebi_juts": {MaghrebiStyle._edge_key(poly[0], poly[1]): 0.55}}
	check(is_equal_approx(MaghrebiStyle.jut_at(map, poly[1], poly[0]), 0.55), "a wall's jut found from either end")
	check(MaghrebiStyle.jut_at(map, poly[1], poly[2]) == 0.0, "another wall has none")
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	var made := MaghrebiStyle.juts(map, st, faces, poly, 7.0, 2)
	check(made == 1, "one wall stands out (%d)" % made)
	check(faces.size() == 30, "five solid faces, for shots and bodies (%d vertices)" % faces.size())
	var low := INF
	var out := 0.0
	var along := Vector2(INF, -INF)
	for v in faces:
		low = minf(low, v.y)
		out = minf(out, v.z)
		along = Vector2(minf(along.x, v.x), maxf(along.y, v.x))
	check(is_equal_approx(low, 3.5), "from the first floor's foot (%.2f)" % low)
	check(is_equal_approx(out, -0.55), "out over the lane by its jut (%.2f)" % out)
	check(along.x > 0.2 and along.y < 7.8, "in from the house's corners")
	map.free()


func test_logs_under_it() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	MaghrebiStyle.kbou(st, Vector2(0, 0), Vector2.RIGHT, Vector2(0, -1), 8.0, 3.5, 0.55)
	var verts: PackedVector3Array = st.commit_to_arrays()[Mesh.ARRAY_VERTEX]
	check(verts.size() > 600 and verts.size() < 1400, "about twenty logs and their second course (%d vertices)" % verts.size())
	var top := -INF
	var reach := 0.0
	for v in verts:
		top = maxf(top, v.y)
		reach = minf(reach, v.z)
	check(top <= 3.5 + 0.001, "the logs under the floor that stands out (top %.3f)" % top)
	check(reach < -0.55 and reach > -0.7, "out a little past its face (%.2f)" % reach)


func test_logs_uneven_under_dark_boards() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	MaghrebiStyle.kbou(st, Vector2(0, 0), Vector2.RIGHT, Vector2(0, -1), 8.0, 3.5, 0.55)
	var arrays := st.commit_to_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var boards := 0
	var ends := {}
	for i in verts.size():
		if (colors[i].is_equal_approx(MaghrebiStyle.KBOU_BOARDS) or colors[i].is_equal_approx(MaghrebiStyle.KBOU_BOARDS_LIMED)) and normals[i].is_equal_approx(Vector3.DOWN):
			boards += 1
		elif normals[i].is_equal_approx(Vector3(0, 0, -1)):
			ends[snappedf(verts[i].z, 0.01)] = true
	check(boards == 6, "a board ceiling over the logs (%d vertices)" % boards)
	check(ends.size() >= 4, "the logs end at different lengths (%d)" % ends.size())


func test_a_drainpipe_goes_round_it() -> void:
	var map: CityMap = load("res://scenes/maps/city_map.gd").new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	MaghrebiStyle._pipe_jut(map, st, Vector2(4, 0), Vector2.RIGHT, Vector2(0, -1), 7.0, 3.5, 0.55)
	var verts: PackedVector3Array = st.commit_to_arrays()[Mesh.ARRAY_VERTEX]
	var inside := 0
	var span := Vector2(INF, -INF)
	for v in verts:
		span = Vector2(minf(span.x, v.y), maxf(span.y, v.y))
		if v.y > 3.52 and v.y < 6.98 and v.z < -0.02 and v.z > -0.53:
			inside += 1
	check(inside == 0, "nothing of it inside the wall that stands out (%d vertices)" % inside)
	check(span.x < 0.1 and span.y > 6.8, "from the ground to the roof's edge (%.2f to %.2f)" % [span.x, span.y])
	check(MaghrebiStyle._under_jut(4.0, 8.0) and not MaghrebiStyle._under_jut(0.1, 8.0), "the box's span along its wall")
	map.free()
