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
