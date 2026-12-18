extends TestCase
const Uniform = preload("res://scenes/range/city_uniform.gd")


func test_only_issued_parts_are_masked() -> void:
	check_eq(Uniform.mask({}), 7, "all three issued parts")
	check_eq(Uniform.mask({"top": "jeans"}), 6, "a chosen top stays itself")
	check_eq(Uniform.mask({"pants": "urban", "head": "night"}), 1, "only the issued top")
	check_eq(Uniform.mask({"top": "desert", "pants": "urban", "head": "night"}), 0, "no chosen piece tinted")


func test_city_colours_are_dark_and_muted() -> void:
	for city: String in ["riyadh", "cairo", "damascus"]:
		var tint: Color = Uniform.TINT[city]
		check(tint.get_luminance() < 0.42, "%s stays dark" % city)
		check(maxf(tint.r, maxf(tint.g, tint.b)) - minf(tint.r, minf(tint.g, tint.b)) < 0.20,
				"%s stays muted" % city)


func test_shader_keeps_the_pattern_and_one_material() -> void:
	var code := FileAccess.get_file_as_string("res://scenes/range/nimr_atlas.gdshader")
	var print_end := code.find("outp = c *")
	var dye := code.find("c = mix(c, cloth_tint.rgb, 0.30)")
	check(code.find("band(b, p)") < dye and dye < print_end, "dye the print before restoring the fabric's light")
	check(code.contains("mix(tn, col(cloth_tint.rgb), 0.30)"), "city dye is a 30% blend")
	check(code.contains("lin = tn * rgb"), "the camouflage pattern still multiplies the tint")
	var soldier := FileAccess.get_file_as_string("res://scenes/range/soldier_model.gd")
	check(not soldier.contains("CITY_UNIFORM.duplicate"), "no material per city")
	check(soldier.contains("CITY_UNIFORM.apply"), "the atlas instance receives the city uniform")


func test_issued_print_uses_the_shared_atlas_and_resets_for_teams() -> void:
	var previous := Outfits.city
	var node := NimrModel.instantiate()
	var body := node.find_child("NimrBody", true, false) as MeshInstance3D
	var issued := Outfits.clean({})
	var shared: ShaderMaterial
	for city: String in ["cairo", "damascus", "riyadh"]:
		Outfits.city = city
		NimrModel.dress(node, issued)
		var mat := body.get_surface_override_material(0) as ShaderMaterial
		var wear: PackedFloat32Array = mat.get_shader_parameter("wear")
		check(wear[0] == 1 and wear[1] == 1 and wear[3] == 1, "issued parts use the print path")
		if city == "cairo":
			shared = mat
		if city == "damascus":
			check(mat == shared, "cities with the same camo share their material")
		check(Uniform.apply(node, issued, city, -1), "issued pieces tinted")
		var c: Color = Uniform.TINT[city]
		check_eq(body.get_instance_shader_parameter("cloth_tint"), Vector4(c.r, c.g, c.b, -7), city)
	Uniform.apply(node, {"top": "black"}, "riyadh", -1)
	check_eq(body.get_instance_shader_parameter("cloth_tint").w, -6.0, "chosen shirt excluded")
	Uniform.apply(node, issued, "riyadh", 0)
	check_eq(body.get_instance_shader_parameter("cloth_tint"), Vector4.ONE, "team colour takes over")
	Outfits.city = previous
	node.free()
