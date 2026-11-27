extends TestCase
## The light machine gun's look (2026-11-27): its colour map is near black and mostly metal, a black
## shape in this renderer, so it is drawn through a copy of its material with the colour lifted and
## the metal held down (ClassicGun.GLB's "lift" and "metal", lit_material).


func test_lift_color_multiplies_in_light() -> void:
	check(ClassicGun.lift_color(1.0).is_equal_approx(Color(1, 1, 1)), "a factor of one leaves the map as it is")
	var four := ClassicGun.lift_color(4.0)
	check_near(four.r, 1.825, "four times the light is 1.825 written in sRGB", 0.005)
	check_near(four.srgb_to_linear().r, 4.0, "and four again taken back to light", 0.001)
	check(four.r == four.g and four.g == four.b, "no tint")
	check(ClassicGun.lift_color(0.5).r < 1.0, "under one darkens")


func test_lit_material_is_a_copy_made_once() -> void:
	var src := StandardMaterial3D.new()
	src.metallic = 1.0
	src.albedo_texture = ImageTexture.create_from_image(Image.create(2, 2, false, Image.FORMAT_RGB8))
	var lit := ClassicGun.lit_material("LMG", src) as BaseMaterial3D
	check(lit != null and lit != src, "the machine gun's material is drawn through a copy")
	if lit:
		check_near(lit.metallic, float(ClassicGun.GLB["LMG"]["metal"]), "its metal held down")
		check(lit.albedo_color.is_equal_approx(ClassicGun.lift_color(float(ClassicGun.GLB["LMG"]["lift"]))), "its colour lifted")
		check(lit.albedo_texture == src.albedo_texture, "its maps are the model's")
		check(ClassicGun.lit_material("LMG", src) == lit, "made once for every gun built")
	check_near(src.metallic, 1.0, "the model's own material is left as it was")
	check(src.albedo_color == Color(1, 1, 1), "and its colour")
	check(ClassicGun.lit_material("AK47", src) == null, "a pack gun keeps the material it is dressed in")
	check(ClassicGun.lit_material("LMG", null) == null, "nothing for no material")


func test_the_machine_gun_is_built_lit() -> void:
	var gun := ClassicGun.instantiate("LMG")
	var surfaces := 0
	var lit := 0
	for mi: MeshInstance3D in gun.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			surfaces += 1
			var over := mi.get_surface_override_material(s) as BaseMaterial3D
			if over and over.metallic < 0.5 and over.albedo_color.r > 1.5:
				lit += 1
	check(surfaces > 0, "the model has its meshes (%d surfaces)" % surfaces)
	check_eq(lit, surfaces, "every surface of it is drawn lit")
	gun.free()
