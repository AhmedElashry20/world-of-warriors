extends TestCase
## A Najdi house door is a whole painted panel (najdi_door_planks), not five flat-brown planks: the
## owner wanted the old Riyadh houses to read as real (their doors were one dull colour). The leaf is
## laid as a single quad whose own UV rides in the vertex colour (openings.gdshader, part PART_DOOR),
## so the facade mesh keeps no UVs of its own. The other styles keep the plain planks.


## The vertex colours of a door drawn for a style, as [{a, r, g}, ...].
func _door_colours(style: String) -> PackedColorArray:
	var c := CityMap.new()
	c.data = {"style": style}
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# dir along +x, out facing -z (as a facade's longest wall gives it).
	c._wood_door(st, Vector2.ZERO, Vector2.RIGHT, Vector2(0.0, -1.0), 1.3, 2.3)
	var arrays := st.commit_to_arrays()
	c.free()
	return arrays[Mesh.ARRAY_COLOR] as PackedColorArray


## The vertex colours of a window's shutters drawn for a style (wh 0 passes the shut-shutter share).
func _shutter_colours(style: String) -> PackedColorArray:
	var c := CityMap.new()
	c.data = {"style": style}
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	c._window_dress(st, Vector2.ZERO, Vector2.RIGHT, Vector2(0.0, -1.0), 1.0, 1.7, 0.75, style, 0, false)
	var arrays := st.commit_to_arrays()
	c.free()
	if arrays.size() <= Mesh.ARRAY_COLOR or arrays[Mesh.ARRAY_COLOR] == null:
		return PackedColorArray()
	return arrays[Mesh.ARRAY_COLOR] as PackedColorArray


func _count_part(cols: PackedColorArray, part: float) -> int:
	var n := 0
	for col in cols:
		if absf(col.a - part) < 0.02:
			n += 1
	return n


## The 0..1 span of the panel UV (carried in the colour's red and green) over the verts of a part.
func _uv_span(cols: PackedColorArray, part: float) -> Rect2:
	var umin := 2.0
	var umax := -1.0
	var vmin := 2.0
	var vmax := -1.0
	for col in cols:
		if absf(col.a - part) < 0.02:
			umin = minf(umin, col.r)
			umax = maxf(umax, col.r)
			vmin = minf(vmin, col.g)
			vmax = maxf(vmax, col.g)
	return Rect2(umin, vmin, umax - umin, vmax - vmin)


func test_najdi_door_is_a_painted_panel() -> void:
	var cols := _door_colours("najdi")
	var door := _count_part(cols, CityMap.PART_DOOR)
	check(door >= 6, "Najdi: its door leaf is drawn as a painted panel (%d panel vertices)" % door)
	# The panel's UV spans the whole leaf (u and v both 0..1), carried in the colour's red and green.
	var span := _uv_span(cols, CityMap.PART_DOOR)
	check(span.position.x < 0.01 and span.end.x > 0.99, "the panel's u runs the width of the leaf (%s)" % span)
	check(span.position.y < 0.01 and span.end.y > 0.99, "the panel's v runs the height of the leaf (%s)" % span)


func test_other_styles_keep_plain_planks() -> void:
	var cols := _door_colours("gulf")
	check(_count_part(cols, CityMap.PART_DOOR) == 0, "Gulf: no painted-panel door (it has no Najdi scan)")
	check(_count_part(cols, CityMap.PART_WOOD) > 0, "Gulf: its door is still plain wooden planks")


func test_najdi_shutters_are_a_painted_panel() -> void:
	var cols := _shutter_colours("najdi")
	var leaves := _count_part(cols, CityMap.PART_SHUTTER)
	check(leaves >= 12, "Najdi: both shutter leaves are painted panels (%d panel vertices)" % leaves)
	# The scan is laid once across the pair: u runs 0..1 over the two leaves, v 0..1 over the height.
	var span := _uv_span(cols, CityMap.PART_SHUTTER)
	check(span.position.x < 0.01 and span.end.x > 0.99, "the pair's u runs across both leaves (%s)" % span)
	check(span.position.y < 0.01 and span.end.y > 0.99, "the pair's v runs the height (%s)" % span)


func test_other_styles_keep_plain_shutters() -> void:
	var cols := _shutter_colours("gulf")
	check(_count_part(cols, CityMap.PART_SHUTTER) == 0, "Gulf: no painted-panel shutters (no Najdi scan)")
	check(cols.size() > 0, "Gulf: its shutters are still drawn (plain painted leaves)")


func test_najdi_openings_material_samples_the_panels() -> void:
	var najdi := CityMap.new()
	najdi.data = {"style": "najdi"}
	var m := najdi._openings_material()
	check(m.get_shader_parameter("door_tex") != null, "Najdi: the openings material carries the door panel texture")
	check(m.get_shader_parameter("door_tex").resource_path.contains("najdi_door_planks"),
		"it is the najdi_door_planks scan")
	check(m.get_shader_parameter("shutter_tex") != null, "Najdi: it carries the shutter panel texture too")
	check(m.get_shader_parameter("shutter_tex").resource_path.contains("najdi_shutter"),
		"it is the najdi_shutter scan")
	najdi.free()
	var gulf := CityMap.new()
	gulf.data = {"style": "gulf"}
	var gm := gulf._openings_material()
	check(gm.get_shader_parameter("door_tex") == null and gm.get_shader_parameter("shutter_tex") == null,
		"Gulf: no door or shutter panel textures are loaded")
	gulf.free()
