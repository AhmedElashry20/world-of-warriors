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
	check(code.contains("mix(tn, col(cloth_tint.rgb), 0.30)"), "city dye is a 30% blend")
	check(code.contains("lin = tn * rgb"), "the camouflage pattern still multiplies the tint")
	var soldier := FileAccess.get_file_as_string("res://scenes/range/soldier_model.gd")
	check(not soldier.contains("CITY_UNIFORM.duplicate"), "no material per city")
	check(soldier.contains("CITY_UNIFORM.apply"), "the atlas instance receives the city uniform")
