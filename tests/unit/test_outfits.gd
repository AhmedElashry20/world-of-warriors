extends TestCase
## The wardrobe (Outfits): every slot cleaned to a known choice, the outfit's wire form both ways,
## bots dressed the same on every machine, and the soldier wearing it only when no team colours him.


func test_clean() -> void:
	var o := Outfits.clean({"top": "desert", "pants": "no-such", "shoes": 7})
	check_eq(String(o["top"]), "desert", "a known choice stays")
	check_eq(String(o["pants"]), "default", "an unknown one is the uniform as it comes")
	check_eq(String(o["shoes"]), "default", "not even a word: as it comes")
	check_eq(String(o["head"]), "default", "a missing slot: as it comes")
	check(Outfits.is_default(Outfits.clean(null)), "nothing at all is the uniform as it comes")
	check(not Outfits.valid("shoes", "navy"), "boots come in their own colours")


func test_wire() -> void:
	var o := {"top": "night", "pants": "woodland", "shoes": "brown", "head": "urban"}
	var back := Outfits.unpack(Outfits.pack(o))
	check_eq(back, Outfits.clean(o), "packed and unpacked, the same outfit")
	check(Outfits.is_default(Outfits.unpack(PackedInt32Array([99, -4, 2]))), "a short array is refused")
	var odd := Outfits.unpack(PackedInt32Array([99, -4, 1, 0]))
	check_eq(String(odd["top"]), "default", "an index out of the list is the uniform as it comes")
	check_eq(String(odd["shoes"]), Outfits.choices("shoes")[1], "a good index its choice")


func test_bots() -> void:
	check_eq(Outfits.for_seed(-7), Outfits.for_seed(-7), "a bot wears the same everywhere")
	var different := 0
	for i in 40:
		if not Outfits.is_default(Outfits.for_seed(-i - 1)):
			different += 1
	check(different > 15 and different < 40, "some bots in the uniform as it comes, most not (%d of 40 dressed)" % different)


func test_colours() -> void:
	for slot in Outfits.SLOTS:
		for c: String in Outfits.choices(slot):
			var s := Outfits.stops(slot, c)
			check(s.is_empty() == (c == "default"), "%s %s: four stops, or none for the uniform as it comes" % [slot, c])
			if not s.is_empty():
				check_eq(s.size(), 4, "%s %s: four stops" % [slot, c])
				check(Color(String(s[0])).get_luminance() <= Color(String(s[3])).get_luminance(), "%s %s: dark to light" % [slot, c])
			check(tr(Outfits.label_key(c)) != Outfits.label_key(c), "%s has a name" % c)


func test_nimr_material() -> void:
	var base := StandardMaterial3D.new()
	base.albedo_texture = PlaceholderTexture2D.new()
	var o := Outfits.clean({"top": "desert"})
	check(Outfits.nimr_material("Mark_Kitel_1", base, o) is ShaderMaterial, "the shirt in the desert print")
	check(Outfits.nimr_material("Mark_Pants_1", base, o) == null, "the trousers as they come")
	check(Outfits.nimr_material("Mark_Plate_1", base, o) == null, "the plates are not a garment of the wardrobe")
	check(Outfits.nimr_material("Mark_Kitel_1", base, o) == Outfits.nimr_material("Mark_Kitel_1", base, o), "one material for everyone in it")


func test_nimr_cloth_and_gear_take_the_light() -> void:
	var shirt := NimrModel.material("Mark_Kitel_1") as StandardMaterial3D
	check(shirt.normal_scale > 1.0, "the shirt's weave and folds read deeper than the flat map")
	check(shirt.rim_enabled and shirt.rim > 0.0, "the cloth has a sheen at its edges")
	check(shirt.metallic_specular < 0.5, "cloth shines less than the default")
	check(shirt.ao_light_affect > 0.0, "folds keep some shade in the sun")
	var mask := NimrModel.material("Mark_HeadMasked") as StandardMaterial3D
	check(not mask.rim_enabled, "the face mask no sheen (it read as a yellow face)")
	var pouch := NimrModel.material("Mark_Pouches_1") as StandardMaterial3D
	check(pouch.metallic_texture != null and pouch.metallic == 1.0, "the pouches' buckles are metal")
	var boots := NimrModel.material("Mark_Boots_2") as StandardMaterial3D
	check(boots.roughness < 0.8, "the boots' leather less matt than cloth")
	var dressed: ShaderMaterial = Outfits.nimr_material("Mark_Kitel_1", shirt, Outfits.clean({"top": "woodland"}))
	check_eq(float(dressed.get_shader_parameter("normal_depth")), shirt.normal_scale, "a wardrobe shirt's weave as deep")
	check_eq(float(dressed.get_shader_parameter("rim")), shirt.rim, "a wardrobe shirt with the same sheen")
