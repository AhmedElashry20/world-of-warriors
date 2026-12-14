extends TestCase
## The lobby's round icons: each the same width, so a row is evenly spaced and the captions under
## them keep apart in Arabic as in English.


func test_icons_take_an_even_cell() -> void:
	var a := RoundIcon.make("help", "menu.how_to_play", func() -> void: pass)
	var b := RoundIcon.make("power", "menu.quit", func() -> void: pass)
	check(is_equal_approx(a.custom_minimum_size.x, RoundIcon.CELL) and is_equal_approx(b.custom_minimum_size.x, RoundIcon.CELL), "every icon the same cell width")
	check(RoundIcon.CELL > RoundIcon.SIZE + 12.0, "room either side of the ring for its caption")
	a.free()
	b.free()


## The icons come from one baked sheet (a row of icons costs a call or two, not 13 an icon), with a
## cell for every drawing paint() knows, and the line drawing still there to bake from.
func test_baked_sheet() -> void:
	var tex := RoundIcon.atlas()
	check(tex != null, "the sheet loads")
	if tex == null:
		return
	var rows := ceili(RoundIcon.CELLS.size() / float(RoundIcon.ATLAS_COLUMNS))
	check(tex.get_width() == RoundIcon.CELL_PX * RoundIcon.ATLAS_COLUMNS and tex.get_height() == RoundIcon.CELL_PX * rows, "sized for its cells (%dx%d)" % [tex.get_width(), tex.get_height()])
	var src := FileAccess.get_file_as_string("res://ui/round_icon.gd")
	for kind: String in RoundIcon.CELLS:
		if kind.begins_with("ring"):
			continue
		check(src.contains('"%s":' % kind), "paint() draws %s" % kind)
	var img := tex.get_image()
	if img.is_compressed():
		img.decompress()
	check(img.get_pixelv(RoundIcon.cell("gear").get_center() + Vector2(0, RoundIcon.CELL_PX * 0.2)).a > 0.5, "the gear is drawn in its cell")
	check(img.get_pixel(1, 1).a < 0.05, "the sheet is clear around the ring")
