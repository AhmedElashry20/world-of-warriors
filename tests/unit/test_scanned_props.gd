extends TestCase
## Scanned props light enough for the phones (tools/models/lite_mesh.gd; the owner, Nov 24, on his
## phone: "the game's level is still 5%"): the street's concrete barriers are Poly Haven's scan, not
## a 16-triangle block.


func _tris(m: Mesh) -> int:
	var a := m.surface_get_arrays(0)
	return (a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3


func test_light_copies() -> void:
	for model: String in ["concrete_road_barrier_02", "concrete_road_barrier"]:
		var path := "res://assets/models/%s/%s_lite.res" % [model, model]
		var lite: ArrayMesh = load(path)
		var full := MapKit.mesh(model)
		check(lite != null and full != null, "%s: its light copy is there" % model)
		if lite == null or full == null:
			continue
		var mat := lite.surface_get_material(0) as BaseMaterial3D
		check(_tris(lite) <= 1500 and _tris(lite) * 15 < _tris(full), "%s: %d triangles of its %d" % [model, _tris(lite), _tris(full)])
		check(lite.get_aabb().size.distance_to(full.get_aabb().size) < 0.03, "as big as the scan (%s / %s)" % [lite.get_aabb().size, full.get_aabb().size])
		check(mat != null and mat.albedo_texture != null and mat.albedo_texture.resource_path.begins_with("res://assets/models/%s/textures/" % model)
			and mat.normal_texture != null, "with the scan's own textures, by their paths")


func test_the_cordon_is_scanned_barriers() -> void:
	var c := CityMap.new()
	c.build("riyadh", false)
	var pieces := 0
	var scan: Mesh = c._scanned_barrier()
	for n in c.get_children():
		if n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh.mesh == scan:
			pieces += (n as MultiMeshInstance3D).multimesh.instance_count
	var width := 0.0
	for st: Dictionary in c.data["streets"]:
		width = maxf(width, float(st["width"]))
	check(c.barriers > 0 and c.barrier_pieces >= c.barriers and pieces >= c.barrier_pieces,
		"Riyadh: %d streets out of the fighting area closed by %d scanned barriers (%d drawn with the cover's)" % [c.barriers, c.barrier_pieces, pieces])
	if c._facade_task >= 0:
		WorkerThreadPool.wait_for_group_task_completion(c._facade_task)
		c._facade_task = -1
	c.free()


## Shops shut by roller shutters (Poly Haven's, their clean ones, the graffiti ones dropped):
## in Riyadh's Olaya, over the ground-floor shops' bays.
func test_shops_shut_by_roller_shutters() -> void:
	for spec: Array in CityMap.SHUTTERS:
		var m: ArrayMesh = load(spec[0])
		check(m != null and _tris(m) <= 600, "%s: there, light (%d triangles)" % [spec[0], _tris(m) if m else -1])
		check(m != null and absf(m.get_aabb().size.x - (spec[1] as Vector2).x) < 0.05 and absf(m.get_aabb().size.y - (spec[1] as Vector2).y) < 0.05,
			"%s as big as SHUTTERS says (%s)" % [spec[0], m.get_aabb().size if m else Vector3.ZERO])
		var mat := m.surface_get_material(0) as BaseMaterial3D if m else null
		check(mat != null and mat.albedo_texture != null and not mat.albedo_texture.resource_path.contains("graffiti"), "with its clean texture")
	var c := CityMap.new()
	c.build("riyadh_olaya", false)
	var drawn := func() -> int:
		var n_drawn := 0
		for n in c.get_children():
			var mmi := n as MultiMeshInstance3D
			if mmi and mmi.multimesh.mesh and mmi.multimesh.mesh.resource_path.contains("rollershutter"):
				n_drawn += mmi.multimesh.visible_instance_count
		return n_drawn
	# (The instances' places are not kept headless: the dummy renderer gives them back empty.)
	var calm := c.shop_shutters_down
	check(calm > 20 and drawn.call() == calm, "Olaya: %d shops shut, %d shutters drawn" % [calm, drawn.call()])
	# The town that remembers: every shop shut in a hostile quarter, few in a friendly one.
	var all_down := c.set_shutters(func(_q: Vector2i) -> String: return "hostile")
	check(all_down == c.shutter_bays.size() and drawn.call() == all_down, "a hostile town: all %d shut" % all_down)
	var few := c.set_shutters(func(_q: Vector2i) -> String: return "friendly")
	check(few < calm * 0.5 and drawn.call() == few, "a friendly one: %d shut (calm %d)" % [few, calm])
	var one_q: Vector2i = c.shutter_bays[0][2]
	var mixed := c.set_shutters(func(q: Vector2i) -> String: return "hostile" if q == one_q else "calm")
	check(mixed > calm and mixed < all_down, "one quarter hostile: its shops shut, the others as ever (%d)" % mixed)
	if c._facade_task >= 0:
		WorkerThreadPool.wait_for_group_task_completion(c._facade_task)
		c._facade_task = -1
	c.free()


## Two more of Poly Haven's by the walls (Nov 24): a vegetable crate and a rusty bin, its twin (the
## file has a clean one beside it) left out and the one kept centred where it is put.
func test_crate_and_bin() -> void:
	var bin := MapKit.merged_mesh("metal_trash_can", CityMap.CLUTTER_SKIP["metal_trash_can"], true)
	var box := bin.get_aabb()
	check(box.size.x < 1.0 and absf(box.get_center().x) < 0.05 and absf(box.get_center().z) < 0.05 and absf(box.position.y) < 0.01,
		"the bin: one of the two, standing on the ground over its spot (%s)" % box)
	var crate := MapKit.merged_mesh("plastic_crate_02")
	check(crate != null and crate.get_aabb().size.x < 0.6, "the crate (%s)" % [crate.get_aabb() if crate else AABB()])
	var names: Array = CityMap.CLUTTER.map(func(e: Array) -> String: return e[0])
	check("plastic_crate_02" in names and "metal_trash_can" in names, "both in the clutter by the walls")


## The grass tufts' colours (CityMap.grass_colours): one per tuft, the same for the same place, and
## not all alike (some green, some pale, some dark beside the straw).
func test_grass_colours_vary() -> void:
	var xforms: Array[Transform3D] = []
	for i in 400:
		xforms.append(Transform3D(Basis.IDENTITY, Vector3(i * 1.37, 0.0, i * 0.71)))
	var a := CityMap.grass_colours(xforms, 5)
	var b := CityMap.grass_colours(xforms, 5)
	check(a.size() == 400, "one colour a tuft (%d)" % a.size())
	check(a == b, "the same place, the same colour every time")
	var kinds := {}
	var dark := 0
	var shades := {}
	for c in a:
		var kind := roundi((1.0 - c.a) * 4.0)
		kinds[kind] = kinds.get(kind, 0) + 1
		shades[roundi(c.r * 20.0)] = true
		dark += 1 if c.r < 0.9 and c.b < 0.72 else 0
	check_eq(kinds.size(), 4, "every kind of plant (%s)" % kinds)
	check(kinds.get(MapKit.Plant.GRASS, 0) > 140 and kinds.get(MapKit.Plant.RUSH, 0) < 60, "dry grass the most, green rushes few (%s)" % kinds)
	check(shades.size() > 6, "of many shades (%d)" % shades.size())
	check(dark > 10, "some dark, dead ones (%d)" % dark)
	var rushes := func(cols: Array[Color]) -> int: return cols.filter(func(c: Color) -> bool: return is_equal_approx(c.a, MapKit.plant_alpha(MapKit.Plant.RUSH))).size()
	check(rushes.call(CityMap.grass_colours(xforms, 5, true)) > 2 * rushes.call(a), "more of them in a green city")


func test_old_paving_wears() -> void:
	# The old town's paving gets its own wear (stone shades, missing and cracked stones, drifts);
	# asphalt and sand keep none, and the two materials are cached apart.
	var was := MapKit.bare
	MapKit.bare = false
	var worn := MapKit.ground("cobblestone_square", 1.2, "1k", Color(0.93, 0.9, 0.84), 0.3, 0.2, Color(0.32, 0.29, 0.26), 1.0)
	var plain := MapKit.ground("cobblestone_square", 1.2, "1k", Color(0.93, 0.9, 0.84), 0.3, 0.2)
	MapKit.bare = was
	check(worn != plain, "worn and plain paving are two materials")
	check(is_equal_approx(float(worn.get_shader_parameter("variety")), 1.0), "the old paving wears (%s)" % worn.get_shader_parameter("variety"))
	check(is_equal_approx(float(plain.get_shader_parameter("variety")), 0.0), "plain ground does not")
	var code := (load("res://scenes/maps/ground.gdshader") as Shader).code
	check(code.contains("uniform float variety"), "the shader takes the wear amount")
	var city := FileAccess.get_file_as_string("res://scenes/maps/city_map.gd")
	check(city.count("Color(0.32, 0.29, 0.26), 1.0)") >= 2, "Riyadh's squares and streets use it")


## The scanned road barrier is toned down from its scan (BARRIER_TONE): its pale concrete clipped to
## flat white under the cities' sun.
func test_barrier_toned_down() -> void:
	var map := CityMap.new()
	var mesh := map._scanned_barrier()
	var mat := mesh.surface_get_material(0) as BaseMaterial3D
	check(mat != null and mat.albedo_color.r < 0.8 and mat.albedo_texture != null, "toned, its texture kept (%s)" % [mat.albedo_color if mat else "none"])
	var raw := (load(CityMap.BARRIER_LITE) as Mesh).surface_get_material(0) as BaseMaterial3D
	check(raw.albedo_color == Color.WHITE, "the scan's own material untouched")
	map.free()
