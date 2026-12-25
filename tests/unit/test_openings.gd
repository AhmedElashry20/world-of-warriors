extends TestCase
## The windows, doors, shutters and bays (CityMap._facade, openings.gdshader; the owner on his phone,
## Nov 24: "the game's level is still 5%": they were one flat brown, the glass black): each part
## marked for the shader by its colour's alpha, the glass on meshes of its own with each window's
## number in its UV.


func test_parts_of_the_openings() -> void:
	var c := CityMap.new()
	c.build("jeddah", false)
	# (The facades are drawn on worker threads and added on a frame: the frames called here by hand.)
	var waited := 0
	while c.facades_pending and waited < 60000:
		c._process_timed(0.0)
		OS.delay_msec(20)
		waited += 20
	var mat := c._openings
	check(mat != null and mat.shader.resource_path.ends_with("openings.gdshader") and mat.get_shader_parameter("wood_tex") != null,
		"the openings' material is the parts shader with its planks")
	var parts := {"wood": 0, "paint": 0, "glass": 0, "other": 0}
	var glass_meshes := 0
	var stray_uv := 0
	var bad_glass := 0
	var numbers := {}
	for n in c.get_children():
		if not (n is MeshInstance3D and (n as MeshInstance3D).mesh and (n as MeshInstance3D).mesh.surface_get_material(0) == mat):
			continue
		var a := ((n as MeshInstance3D).mesh as ArrayMesh).surface_get_arrays(0)
		var cols: PackedColorArray = a[Mesh.ARRAY_COLOR]
		var uvs: Variant = a[Mesh.ARRAY_TEX_UV]
		var is_glass_mesh := uvs != null
		glass_meshes += 1 if is_glass_mesh else 0
		for k in cols.size():
			var al := cols[k].a
			var part := "glass" if al < 0.37 else ("paint" if al < 0.62 else ("wood" if al < 0.87 else "other"))
			parts[part] += 1
			if part == "glass":
				if not is_glass_mesh:
					bad_glass += 1
				else:
					var u: float = (uvs as PackedVector2Array)[k].x
					if u < 0.0 or u > 16.0:
						bad_glass += 1
			elif is_glass_mesh:
				stray_uv += 1
		# (A pane's near corners carry its number, its far ones the number plus one: a triangle's
		# least is the number. The facades are indexed: triangles by their indices.)
		if is_glass_mesh:
			var uv := uvs as PackedVector2Array
			var idx: Variant = a[Mesh.ARRAY_INDEX]
			var corners: PackedInt32Array = idx if idx != null else PackedInt32Array(range(uv.size()))
			for t in range(0, corners.size() - 2, 3):
				if cols[corners[t]].a < 0.37:
					numbers[floori(minf(minf(uv[corners[t]].x, uv[corners[t + 1]].x), uv[corners[t + 2]].x))] = true
	check(parts["wood"] > 1000 and parts["paint"] > 1000 and parts["glass"] > 1000,
		"Jeddah's openings in parts: wood, its painted rawasheen and shutters, glass (%s)" % [parts])
	check(glass_meshes > 0 and bad_glass == 0 and stray_uv == 0, "all the glass on meshes of its own with UVs, nothing else on them (%d off)" % [bad_glass + stray_uv])
	check(numbers.size() == 16 and numbers.keys().all(func(i: int) -> bool: return i >= 0 and i <= 15), "its windows numbered 0..15 in their UVs (%d numbers)" % numbers.size())
	c.free()


## The windows made only in the squares near enough to the fighting area to be seen from it.
func test_facades_made_in_view() -> void:
	var jobs := {}
	for x in range(-10, 10):
		for z in range(-10, 10):
			jobs["%d_%d_w" % [x, z]] = []
	var area := Rect2(-180, -180, 360, 360)
	check_eq(CityMap.facade_keys_within(jobs, area, INF, 100.0).size(), 400, "no limit: every square")
	var keys := CityMap.facade_keys_within(jobs, area, 320.0, 100.0)
	check_eq(keys.size(), 100, "to 500 m each way")
	check("4_-5_w" in keys and "-5_0_w" in keys and not "5_0_w" in keys and not "-6_0_w" in keys, "the edges' squares in, the next out")
	var far := CityMap.facade_keys_within(jobs, area, 0.0, 100.0)
	check_eq(far.size(), 16, "the squares it touches")
	# With no plane: only those whose middle is within the reach, round the corners too.
	var drawn := CityMap.facade_keys_drawn(keys, area, 205.0, 100.0)
	check("3_0_w" in drawn and not "4_0_w" in drawn, "a middle 170 m off is drawn, one 270 m off is not")
	check(not "3_3_w" in drawn and "3_1_w" in drawn, "the corner's, 240 m off, is not")
	check_eq(CityMap.square_off(Vector2(280, 0), area), 100.0, "100 m past the edge")


## A bay far outside the fighting area on the low tier keeps its shape without its small parts.
func test_plain_bay() -> void:
	var c := CityMap.new()
	var sizes: Array[int] = []
	for plain: bool in [false, true]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		c._mashrabiya(st, Vector2.ZERO, Vector2.RIGHT, Vector2(0, -1), 3.0, 2.2, CityMap.BAY_WOOD, 1.5, plain)
		sizes.append((st.commit_to_arrays()[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
	check(sizes[1] * 2 < sizes[0] and sizes[1] > 40, "a plain bay is under half (%s vertices)" % [sizes])
	c.free()


## The packed frames keep their places and colours (the shader reads the part from the alpha).
func test_packed_frames() -> void:
	var c := CityMap.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_R_FLOAT)
	var at: Array[Vector3] = [Vector3(300, 0, 500), Vector3(400, 0, 500), Vector3(400, 30, 600), Vector3(333.337, 7.123, 555.551), Vector3(333.4, 7.123, 555.551), Vector3(333.4, 7.3, 555.551)]
	for p in at:
		st.set_custom(0, Color(77.0, 0, 0, 0))
		st.set_color(Color(0.4, 0.3, 0.2, CityMap.PART_WOOD))
		st.set_normal(Vector3.BACK)
		st.add_vertex(p)
	c._add_facades([[[st.commit_to_arrays(), {}]]])
	var m: ArrayMesh = (c.get_child(0) as MeshInstance3D).mesh
	check(m.surface_get_format(0) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES != 0, "packed")
	var got := m.surface_get_arrays(0)
	var worst := 0.0
	for i in at.size():
		worst = maxf(worst, (got[Mesh.ARRAY_VERTEX][i] as Vector3).distance_to(at[i]))
	check(worst < 0.003, "every corner within 3 mm (%.4f m)" % worst)
	check(absf((got[Mesh.ARRAY_COLOR][0] as Color).a - CityMap.PART_WOOD) < 0.01, "the part still told")
	check(absf(float(got[Mesh.ARRAY_CUSTOM0][0]) - 77.0) < 0.01 and (got[Mesh.ARRAY_NORMAL][0] as Vector3).dot(Vector3.BACK) > 0.999, "the building's number and the normal kept")
	c.free()
