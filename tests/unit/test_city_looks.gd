extends TestCase
## The city collection (CityLooks): every city has its cloth, weapon, parachute and outfit, all sold
## for stars and none on a bot; the prints are a layer a city; a weapon's pattern is laid over the
## gun's own maps and comes off; the drawing tool's colours are the game's; the store has a picture
## of everything it sells; the numbers already on the wire stay.


func test_every_city_has_its_looks() -> void:
	var by := {}
	for item: Dictionary in Shop.catalog()["items"]:
		by[String(item["grant"])] = item
	for c: String in CityLooks.CITIES:
		for slot: String in ["top", "pants", "head"]:
			check(Outfits.valid(slot, "k_" + c), "%s: its cloth on %s" % [c, slot])
			check(by.has("%s:k_%s" % [slot, c]), "%s: %s sold" % [c, slot])
		for g: String in ["gun:gk_" + c, "chute:ck_" + c, "set:city_" + c]:
			check(by.has(g) and int(by.get(g, {}).get("stars", 0)) > 0 and String(by.get(g, {}).get("tab", "")) == "cities", "%s sold for stars" % g)
		check(CityLooks.CHUTE_LAY.has(c), "%s: its parachute's figure" % c)
		check_eq(CityLooks.city_of("city_" + c), c, "its outfit is its own")
		check(FileAccess.file_exists("res://data/maps/%s.json" % c), "%s is a city in the game" % c)
	check_eq(CityLooks.city_of("city_casual"), "", "the store's city casual is no city's")
	check_eq(CityLooks.of_map("deira"), "dubai", "a district is its city's")
	check_eq(CityLooks.of_map("range"), "", "the range is no city")


func test_prints() -> void:
	var p := CityLooks.prints()
	check(p != null and p.get_layers() == CityLooks.CITIES.size() + 1, "a layer a city, and the shemagh's check last")
	for path: String in ["res://scenes/range/outfit.gdshader", "res://scenes/range/nimr_atlas.gdshader"]:
		check(FileAccess.get_file_as_string(path).contains("WOVEN_LAYER = %d.0" % CityLooks.CITIES.size()), "%s reads the check from the last layer" % path)
	var o := Outfits.clean({"top": "k_cairo", "pants": "desert"})
	var m := NimrModel.atlas_material(o)
	var layer := m.get_shader_parameter("city_layer") as PackedFloat32Array
	check_eq(int(layer[NimrModel.ATLAS_PARTS.find("Mark_Kitel_1")]), CityLooks.CITIES.find("cairo"), "the shirt in Cairo's print")
	check_eq(int(layer[NimrModel.ATLAS_PARTS.find("Mark_Pants_1")]), -1, "the trousers in their own camouflage")


func test_the_tool_draws_the_games_colours() -> void:
	var code := FileAccess.get_file_as_string("res://tools/textures/make_city_patterns.py")
	for c: String in CityLooks.CITIES:
		var stops: Array = Outfits.GUNS["gk_" + c]
		check(code.contains('"%s": ["%s", "%s", "%s", "%s"]' % ([c] + stops)), "%s: the tool's colours are the game's" % c)
		check(CityLooks.gun_pattern("gk_" + c) != null, "%s: its pattern is there" % c)


func test_gun_pattern_on_and_off() -> void:
	var root := Node3D.new()
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	var own := StandardMaterial3D.new()
	own.albedo_texture = PlaceholderTexture2D.new()
	box.material = own
	mi.mesh = box
	mi.position = Vector3(0, 0, 0.2)
	root.add_child(mi)
	var dark := MeshInstance3D.new()
	var box2 := BoxMesh.new()
	var black := StandardMaterial3D.new()
	black.albedo_color = Color(0.06, 0.06, 0.06)
	box2.material = black
	dark.mesh = box2
	root.add_child(dark)
	GunPaint.apply(root, "gk_dubai")
	var m := mi.get_surface_override_material(0) as ShaderMaterial
	check(m != null and m.get_shader_parameter("pattern") == CityLooks.gun_pattern("gk_dubai"), "Dubai's pattern on it")
	check(m != null and m.get_shader_parameter("albedo_tex") == own.albedo_texture, "over the gun's own map")
	check(dark.get_surface_override_material(0) == black, "a small black part stays black")
	GunPaint.apply(root, "g_crimson")
	check(mi.get_surface_override_material(0) is StandardMaterial3D, "a plain paint after it, from the gun's own")
	GunPaint.apply(root, "default")
	check(mi.get_surface_override_material(0) == null, "and back as it came")
	root.free()


## In the hands the gun's metal is taken down (WeaponFinish); a city's pattern is not taken down with
## it, and a part just light enough for the pattern still takes it.
func test_gun_pattern_in_the_hands() -> void:
	var root := Node3D.new()
	var mats: Array[StandardMaterial3D] = [StandardMaterial3D.new(), StandardMaterial3D.new()]
	mats[0].albedo_texture = PlaceholderTexture2D.new()
	mats[1].albedo_color = Color(0.17, 0.17, 0.17)
	for own in mats:
		var mi := MeshInstance3D.new()
		mi.mesh = BoxMesh.new()
		(mi.mesh as BoxMesh).material = own
		root.add_child(mi)
	WeaponFinish.apply(root)
	var steel := (root.get_child(0) as MeshInstance3D).get_active_material(0) as BaseMaterial3D
	GunPaint.apply(root, "gk_cairo")
	var m := (root.get_child(0) as MeshInstance3D).get_active_material(0) as ShaderMaterial
	check(m != null and (m.get_shader_parameter("own") as Color).v > steel.albedo_color.v + 0.1, "lighter than the toned steel")
	check((root.get_child(1) as MeshInstance3D).get_active_material(0) is ShaderMaterial, "a dark grey part still in the pattern")
	GunPaint.apply(root, "default")
	check((root.get_child(0) as MeshInstance3D).get_active_material(0) == steel, "and off: the toned steel")
	root.free()


func test_warm_up_and_sleeves() -> void:
	var root := Node3D.new()
	for i in 2:
		var mi := MeshInstance3D.new()
		var st := SurfaceTool.new()
		st.create_from(BoxMesh.new(), 0)
		var own := StandardMaterial3D.new()
		own.albedo_texture = PlaceholderTexture2D.new()
		st.set_material(own)
		mi.mesh = st.commit()
		root.add_child(mi)
	check_eq(GunPaint.warm_looks([root, null]).size(), 1, "one look for the loading screen to a kind of mesh")
	root.free()
	for c: String in CityLooks.CITIES:
		check(ArmSleeves.colour_of(Outfits.clean({"top": "k_" + c})) is Color, "%s: its colour on the sleeves" % c)


func test_no_bot_wears_them() -> void:
	for i in 400:
		var o := Outfits.for_seed(-i - 1)
		for slot: String in Outfits.SLOTS:
			check(CityLooks.city_of(String(o[slot])) == "", "bot %d: %s is no city's" % [i, o[slot]])


func test_wire_numbers_stay() -> void:
	# Each list's city choices come after everything that was there on Dec 25.
	for row: Array in [["top", 39], ["pants", 33], ["head", 18], ["gun", 13], ["chute", 12]]:
		var c := Outfits.choices(row[0])
		check_eq(c.size(), int(row[1]) + CityLooks.CITIES.size(), "%s: the old ones and twelve" % row[0])
		for i in c.size():
			check((CityLooks.city_of(String(c[i])) != "") == (i >= int(row[1])), "%s %d keeps its place" % [row[0], i])


func test_pictures() -> void:
	var tool: GDScript = load("res://tools/shop_pictures.gd")
	for g: String in tool.grants():
		check(ShopPictures.of(g) != null, "a picture of %s (run tools/shop_pictures.tscn)" % g)
