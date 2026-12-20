extends TestCase

const Shops = preload("res://scenes/maps/night_shops.gd")
const Boxes = preload("res://scenes/maps/signs/lightboxes.gd")
const Catalog = preload("res://scenes/maps/signs/catalog.gd")


func test_fascia_atlas_has_three_distinct_names_per_trade() -> void:
	var titles := {}
	var old := 0
	for i in Catalog.TRADES.size():
		var trade: Array = Catalog.TRADES[i]
		for k in 3:
			titles[trade[5 + k]] = true
			if Catalog.aged(i * 3 + k):
				old += 1
	check_eq(titles.size(), 36, "unique Arabic names")
	check_eq(old, 9, "one quarter have heavy weathering")
	check_eq(Catalog.trade("pharmacy"), Catalog.trade("chemist"), "OSM alias")
	check_eq(Catalog.trade("unrecognised"), -1, "fallback to location seed")


func test_signs_keep_mapped_trades_and_vary_between_bays() -> void:
	var rows := []
	for k in 10:
		rows.append([Vector2(k * 7.0, 0), Vector2.UP, Vector2.ZERO, 6.0, "bakery" if k < 6 else ""])
	var picks := Boxes.designs(rows)
	check_eq(picks, Boxes.designs(rows), "same designs across loads")
	check_eq(Boxes.colors(picks).size(), rows.size(), "one reflected hue per frontage")
	for k in 6:
		check_eq(floori(picks[k] / 3.0), Catalog.trade("bakery"), "retain the mapped trade")
	for k in range(1, picks.size()):
		check(picks[k] != picks[k - 1], "adjacent shops have different designs")


func test_one_batch_with_the_correct_wall_and_device_atlas() -> void:
	var city := CityMap.new()
	var poly := PackedVector2Array([Vector2.ZERO, Vector2(10, 0), Vector2(10, 10), Vector2(0, 10)])
	city.falls.append([poly, 7.6, 0, 0, Vector2(5, 5), Vector2i.ZERO, null, false])
	city._fall_chunk[Vector2i.ZERO] = [0]
	var rows := [[Vector2(5, 0), Vector2.UP], [Vector2(20, 0), Vector2.UP]]
	var tags := Boxes.wall_ids(rows, city)
	check_eq(tags, PackedInt32Array([1, 0]), "use a point inside the wall")
	for mobile in [true, false]:
		var batch := Boxes.build(rows, Boxes.designs(rows), tags, mobile)
		var mat := batch.material_override as ShaderMaterial
		var atlas: Texture2D = mat.get_shader_parameter("artwork")
		var size := 1024 if mobile else 2048
		check_eq(atlas.get_size(), Vector2(size, size), "one atlas at device resolution")
		check_eq(batch.mesh.get_surface_count(), 1, "one district batch")
		var arrays := batch.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var ids: PackedFloat32Array = arrays[Mesh.ARRAY_CUSTOM0]
		check_eq(arrays[Mesh.ARRAY_INDEX].size(), 72, "two boxes with 12 triangles each")
		check_eq(verts.size(), 48, "share each pair of triangle corners")
		check_near(verts[0].distance_to(verts[5]), 0.22, "box depth")
		check_eq(ids.size(), verts.size(), "one collapse tag per vertex")
		for i in ids.size():
			check_near(ids[i], 1.0 if verts[i].x < 10.0 else 0.0, "only the first wall can fall")
		batch.free()
	city.free()


func test_merit_pasha_print_clears_the_stone_brackets() -> void:
	var rows := [[Vector2.ZERO, Vector2.DOWN]]
	var tags := PackedInt32Array([7])
	for city_name in ["cairo_downtown", "riyadh"]:
		var batch := Boxes.build(rows, Boxes.designs(rows), tags, false, city_name)
		var arrays := batch.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var flags: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var ids: PackedFloat32Array = arrays[Mesh.ARRAY_CUSTOM0]
		var front := 0
		for i in verts.size():
			check_near(ids[i], 7.0, "mount keeps the original wall")
			if flags[i].r > 0.5:
				front += 1
				if city_name == "cairo_downtown":
					var bracket := 0.03 + CaireneStyle.BALCONY_OUT * 0.5
					check_near(verts[i].z - bracket, 0.04, "letters clear the balcony support")
				else:
					check_near(verts[i].z, 0.37, "retain the Al Batha projection")
		check_eq(front, 4, "test the printed quad")
		batch.free()


func test_legacy_layer_restored_when_quality_drops() -> void:
	var city := CityMap.new()
	var shop := Shops.new()
	city.add_child(shop)
	shop.visible = false
	shop._fronts = [[Vector2(8, 2), Vector2.LEFT, Vector2(0, 2), 5.0]]
	shop._letters = MeshInstance3D.new()
	shop._pools = MeshInstance3D.new()
	shop.reflection = MeshInstance3D.new()
	shop.add_child(shop._letters)
	shop.add_child(shop._pools)
	shop.add_child(shop.reflection)
	shop.batha_lamps.append(Transform3D.IDENTITY)
	shop.set_high(false)
	check(shop._panels == null, "no panel mesh or texture on Low startup")
	shop.set_high(true)
	var batch := shop._panels
	var mat := batch.material_override as ShaderMaterial
	check(batch.visible and not shop._letters.visible, "daylight housing only")
	check_eq(mat.get_shader_parameter("lit"), false, "daylight backlight off")
	city.night = true
	shop.visible = true
	shop._switch_backlight()
	check_eq(mat.get_shader_parameter("lit"), true, "backlight on at night")
	shop.set_high(false)
	check(not batch.visible and shop._letters.visible and shop._pools.visible, "original night surfaces")
	shop.set_high(true)
	check_eq(shop._panels, batch, "quality toggles reuse the same batch")
	check(batch.visible and not shop._letters.visible, "no double signage")
	city.free()


func test_high_spill_keeps_wall_id_but_never_attaches_a_lamp() -> void:
	var target := MeshInstance3D.new()
	var lamps: Array[Transform3D] = [Transform3D.IDENTITY]
	var row := [Vector2(10, 2), Vector2.LEFT, Vector2(0, 2), 6.0]
	Shops.BathaLight.prepare(target, [row], lamps, [Color.WHITE], PackedInt32Array([9]))
	var tags: PackedFloat32Array = target.mesh.surface_get_arrays(0)[Mesh.ARRAY_CUSTOM0]
	check_eq(tags.size(), 24, "three light quads and one bulb")
	for k in tags.size():
		check_near(tags[k], 9.0 if k < 18 else 0.0, "street lamps are independent of buildings")
	target.free()
