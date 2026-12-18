extends TestCase
## Riyadh's own surfaces, generated with Gemini and made PBR sets by tools/assets/make_pbr_set.py
## (docs/ASSETS.md): every map at both sizes, the tiling ones wrapping without a seam, their colour
## no brighter than the scans they stand beside, and the old town, its streets and its palms using them.

const TILES := ["najdi_mud_plaster", "riyadh_old_paving", "desert_sand_ripples", "palm_trunk_bark"]
const PANELS := ["najdi_door_planks", "najdi_shutter"]


func _picture(set_name: String, map: String, res: String) -> Image:
	return Image.load_from_file(ProjectSettings.globalize_path(MapKit.TEXTURES % [set_name, set_name, map, res]))


func _luminance(img: Image) -> float:
	# The mean linear brightness, from a 64 x 64 copy (as CityMap.WALL_MEANS is measured).
	var small := img.duplicate() as Image
	small.resize(64, 64, Image.INTERPOLATE_BILINEAR)
	var sum := 0.0
	for y in 64:
		for x in 64:
			var c := small.get_pixel(x, y).srgb_to_linear()
			sum += 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
	return sum / 4096.0


func test_every_map_at_both_sizes() -> void:
	for s: String in TILES + PANELS:
		for map: String in ["diff", "nor_gl", "rough", "ao"]:
			for res: String in ["2k", "1k"]:
				var path := MapKit.TEXTURES % [s, s, map, res]
				check(ResourceLoader.exists(path) and load(path) is Texture2D, "%s %s %s is imported" % [s, map, res])
		var big := _picture(s, "diff", "2k")
		check(big != null and big.get_width() == 2048 and big.get_height() == 2048, "%s: 2048 x 2048" % s)


func test_tiles_wrap_without_a_seam() -> void:
	# The step across the wrap (last column to first, last row to first) is no bigger than the
	# picture's own step between neighbours: no line where the tile repeats.
	for s: String in TILES:
		var img := _picture(s, "diff", "1k")
		var w := img.get_width()
		var h := img.get_height()
		var wrap := 0.0
		var inner := 0.0
		for i in w:
			wrap += _step(img.get_pixel(w - 1, i), img.get_pixel(0, i)) + _step(img.get_pixel(i, h - 1), img.get_pixel(i, 0))
			inner += _step(img.get_pixel(w / 2, i), img.get_pixel(w / 2 + 1, i)) + _step(img.get_pixel(i, h / 2), img.get_pixel(i, h / 2 + 1))
		check(wrap <= inner * 1.25, "%s: the wrap's step %.1f, the picture's own %.1f" % [s, wrap, inner])


func _step(a: Color, b: Color) -> float:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)


func test_as_bright_as_the_scans_beside_them() -> void:
	# A generated "photo" is exposed for the eye (the mud plaster came out four times the scan's
	# brightness): each set is scaled to the scanned set it replaces or stands beside.
	for pair: Array in [["najdi_mud_plaster", "clay_plaster"], ["riyadh_old_paving", "cobblestone_square"],
			["desert_sand_ripples", "gravelly_sand"], ["palm_trunk_bark", "old_planks_02"]]:
		var ours := _luminance(_picture(pair[0], "diff", "1k"))
		var scan := _luminance(_picture(pair[1], "diff", "1k"))
		check(absf(ours - scan) <= scan * 0.1, "%s: brightness %.3f, %s %.3f" % [pair[0], ours, pair[1], scan])
	var mud := _picture("najdi_mud_plaster", "diff", "1k")
	mud.resize(64, 64, Image.INTERPOLATE_BILINEAR)
	var mean := Color(0, 0, 0)
	for y in 64:
		for x in 64:
			var c := mud.get_pixel(x, y).srgb_to_linear()
			mean += Color(c.r, c.g, c.b) / 4096.0
	var listed: Color = CityMap.WALL_MEANS["najdi_mud_plaster"]
	check(absf(mean.r - listed.r) < 0.01 and absf(mean.g - listed.g) < 0.01 and absf(mean.b - listed.b) < 0.01,
		"the proxies' wall colour is the file's (%s, listed %s)" % [mean, listed])


func test_riyadh_uses_them() -> void:
	var was := MapKit.bare
	MapKit.bare = false
	var c := CityMap.new()
	c.build("riyadh", true)
	var wall := c._style_materials()["wall"] as ShaderMaterial
	var albedo := wall.get_shader_parameter("albedo_tex") as Texture2D
	check(albedo != null and albedo.resource_path.contains("najdi_mud_plaster"), "old Riyadh's walls are the Najdi mud plaster (%s)" % (albedo.resource_path if albedo else "none"))
	check(String(c.data.get("style", "")) == "najdi" and c.paving_set() == "PavingStones071", "and its lanes (Medium, out of a tree) the interlocking pavers")
	check(CityMap.PAVING_SCALE.has("riyadh_old_paving") and CityMap.PAVING_SCALE.has("PavingStones071"), "Low's old paving still listed beside them")
	c.data["style"] = "cairene"
	check(c.paving_set() == "cobblestone_square", "old Cairo keeps the cobbles")
	c.free()
	var palm := CityMap._palm_mesh()
	var bark := palm.surface_get_material(0) as StandardMaterial3D
	check(bark != null and bark.albedo_texture != null and bark.albedo_texture.resource_path.contains("palm_trunk_bark") and bark.normal_enabled,
		"the palms' trunks are the frond-base bark, with its relief")
	MapKit.bare = was
