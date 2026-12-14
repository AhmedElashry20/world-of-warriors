extends TestCase
## Wood (part 13): a door takes a round as wood, not as a plastered wall. Its own hit (splinters,
## fibre dust), its own pale hole, its own knock (rubberduck's CC0 wood hits), and steps on planks
## (Kenney's CC0 wood steps). The swinging doors of the cities and the Najdi town are tagged wood.


func test_wood_is_a_surface_after_the_old_ones() -> void:
	# (Sent over the wire as a number: the old ones keep theirs.)
	check_eq(int(RangeFx.Surface.WATER), 5, "water still 5")
	check_eq(int(RangeFx.Surface.WOOD), 6, "wood added after them")


func test_wood_has_its_own_hole() -> void:
	var stone := StandardMaterial3D.new()
	stone.albedo_texture = ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RGBA8))
	var mats := RangeFx.hole_materials(stone)
	var wood: StandardMaterial3D = mats.get(RangeFx.Surface.WOOD)
	check(wood != null and wood != stone, "wood has its own hole")
	check(wood.albedo_color.r > wood.albedo_color.b, "warm, torn wood")
	check(wood.albedo_texture == stone.albedo_texture, "one texture shared")


func test_wood_sounds_and_steps() -> void:
	var sounds := RangeFx.load_sounds()
	for i in 3:
		var s: AudioStream = sounds.get("impact_wood_%d" % (i + 1))
		check(s != null and s.get_length() > 0.05 and s.get_length() < 0.3, "wood knock %d, short" % (i + 1))
	check(String(RangeFx.step_sound_for("wood")[0]).begins_with("footstep_wood"), "planks have their own steps")
	check_eq(RangeFx.step_dust("wood"), 0.0, "no dust off planks")
	check(RangeFx.WOOD_SPLINTERS > 0 and RangeFx.WOOD_SPLINTERS <= RangeFx.WALL_CHIPS + 2, "a few splinters, no more than a wall's chips")


func test_doors_are_tagged_wood() -> void:
	for path: String in ["res://scenes/maps/city_map.gd", "res://scenes/maps/town_map.gd"]:
		var src := FileAccess.get_file_as_string(path)
		check(src.contains("set_meta(\"surface\", RangeFx.Surface.WOOD)"), "%s: the doors are wood" % path.get_file())
