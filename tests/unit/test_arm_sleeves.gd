extends TestCase
## The first-person arms' sleeves in the colour worn (ArmSleeves): the arms split once into the
## gloves and the sleeves, the sleeves being the camo's part of the map and nothing else; a plain
## colour or a civilian body gives the sleeves its colour, a T-shirt bare arms, the issued uniform
## and the camouflages the map as it is.


func _arms() -> MeshInstance3D:
	var arms: Node3D = (load(Viewmodel.ARMS_SCENE) as PackedScene).instantiate()
	return arms.find_children("*", "MeshInstance3D", true, false)[0]


func test_sleeves_are_the_camo_and_only_it() -> void:
	var mi := _arms()
	var a := mi.mesh.surface_get_arrays(0)
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var sleeve := ArmSleeves.sleeve_triangles(uv, idx)
	check(sleeve.size() > 1000 and sleeve.size() * 3 < idx.size(), "the sleeves found, and not the whole arm (%d of %d)" % [sleeve.size(), idx.size() / 3])
	var img := (mi.mesh.surface_get_material(0) as BaseMaterial3D).albedo_texture.get_image()
	if img == null:
		return
	if img.is_compressed():
		img.decompress()
	img.resize(512, 512)
	var green := [0, 0]
	var leather_green := [0, 0]
	for t in idx.size() / 3:
		var c := (uv[idx[t * 3]] + uv[idx[t * 3 + 1]] + uv[idx[t * 3 + 2]]) / 3.0
		var px := img.get_pixel(clampi(int(fposmod(c.x, 1.0) * 512), 0, 511), clampi(int(fposmod(c.y, 1.0) * 512), 0, 511))
		var g := px.g >= px.r * 0.98
		var to: Array = green if sleeve.has(t) else leather_green
		to[0] += 1
		to[1] += 1 if g else 0
	check(float(green[1]) / green[0] > 0.3, "the sleeves are on the camo (%d of %d green)" % [green[1], green[0]])
	check(float(leather_green[1]) / leather_green[0] < 0.05, "the gloves are not (%d of %d green)" % [leather_green[1], leather_green[0]])


func test_split_and_dressed() -> void:
	var mi := _arms()
	var whole: int = (mi.mesh as ArrayMesh).surface_get_array_index_len(0)
	mi.mesh = ArmSleeves.split(mi.mesh)
	check_eq(mi.mesh.get_surface_count(), 2, "gloves and sleeves")
	var split_mesh := mi.mesh as ArrayMesh
	check_eq(split_mesh.surface_get_array_index_len(0) + split_mesh.surface_get_array_index_len(1), whole, "every triangle kept")
	check(ArmSleeves.split(_arms().mesh) == mi.mesh, "split once for every pair of arms")
	ArmSleeves.dress(mi, Outfits.clean({"top": "civ_blue"}))
	check(mi.get_surface_override_material(1) is ShaderMaterial, "a civilian shirt: the sleeves in its colour")
	check((mi.get_surface_override_material(0) as BaseMaterial3D).albedo_texture == (mi.mesh.surface_get_material(0) as BaseMaterial3D).albedo_texture, "the gloves in their own map (toned, WeaponFinish)")
	ArmSleeves.dress(mi, Outfits.clean({}))
	check((mi.get_surface_override_material(1) as BaseMaterial3D).albedo_texture == (mi.mesh.surface_get_material(1) as BaseMaterial3D).albedo_texture, "the issued uniform: the map's own sleeves")
	mi.get_parent().free()


func test_colours() -> void:
	check(ArmSleeves.colour_of(Outfits.clean({})) == null, "issued: the map's own")
	check(ArmSleeves.colour_of(Outfits.clean({"top": "woodland"})) == null, "a camouflage: the map's own")
	check_eq(ArmSleeves.colour_of(Outfits.clean({"top": "black"})), Outfits.swatch("top", "black"), "a plain colour: its own")
	check_eq(ArmSleeves.colour_of(Outfits.clean({"top": "civ_tee"})), ArmSleeves.SKIN, "a T-shirt: bare arms")
	for k: String in Outfits.BODIES:
		check(ArmSleeves.colour_of(Outfits.clean({"top": k})) is Color, "%s: its colour on the sleeves" % k)
	var light := ArmSleeves.toned(Color(0.9, 0.9, 0.9))
	check(light.r * 0.2126 + light.g * 0.7152 + light.b * 0.0722 <= ArmSleeves.SLEEVE_MOST + 0.001, "a white shirt toned down so the sun does not burn it out")
	check_eq(ArmSleeves.toned(Color(0.1, 0.1, 0.12)), Color(0.1, 0.1, 0.12), "a dark one as it is")
