extends TestCase
## The loot list's cards from the HUD's shared sheet, and the notes kept clear of the list
## (part 53).


func test_round_box_from_the_sheet() -> void:
	var a := IconAtlas.round_box(6)
	var b := IconAtlas.round_box(6)
	check(a != null and b != null, "a panel each time")
	check(a != b, "each caller its own panel (its own tint)")
	check(a.region_rect == b.region_rect, "the same cell for the same radius")
	check(a.texture_margin_left >= 6.0, "the corners kept whole when stretched")
	check(IconAtlas.round_box(9).region_rect != a.region_rect, "another radius: its own cell")
	HudNearby.tint(a, Color(0, 0, 0, 0.5))
	check(a.modulate_color == Color(0, 0, 0, 0.5), "tinted")
	var flat := StyleBoxFlat.new()
	HudNearby.tint(flat, Color.RED)
	check(flat.bg_color == Color.RED, "a flat panel filled")


func test_notes_beside_the_list() -> void:
	# 1600x720: the list from x 880 to 1200, two rows; the notes' right edge by the minimap.
	var list := Rect2(880, 158, 320, 92)
	var fit := RangeHud.notes_clear_of(list, 1376.0, 300.0, 150.0, 1.0)
	check(is_equal_approx(fit.x, 166.0), "narrowed to the room right of the list: %s" % fit)
	check(fit.y == 150.0, "at the same height")


func test_notes_under_the_list_when_no_room() -> void:
	var list := Rect2(880, 158, 400, 92)
	var fit := RangeHud.notes_clear_of(list, 1376.0, 300.0, 150.0, 1.0)
	check(fit.x == 300.0, "full width")
	check(fit.y == list.end.y + 8.0, "under the list: %s" % fit)


func test_notes_left_alone_when_apart() -> void:
	var list := Rect2(880, 158, 320, 92)
	check(RangeHud.notes_clear_of(list, 1376.0, 150.0, 150.0, 1.0) == Vector2(150, 150), "already right of it")
	check(RangeHud.notes_clear_of(list, 1376.0, 300.0, 260.0, 1.0) == Vector2(300, 260), "already below it")


func test_ring_on_the_sheet() -> void:
	var r := IconAtlas.ring()
	check(r != null and IconAtlas.ring() == r, "one ring, the same each time")
	var at := IconAtlas.ring_rect(Vector2(100, 50), 17.0, 2.0)
	check(at.get_center().is_equal_approx(Vector2(100, 50)), "round its middle")
	check(is_equal_approx(at.size.x, 36.0), "to the stroke's outer edge: %s" % at)
	if IconAtlas.sheet() == null or not (r is AtlasTexture):
		return
	var img: Image = IconAtlas._img
	var reg := Rect2i((r as AtlasTexture).region)
	check(img.get_pixelv(reg.position + reg.size / 2).a < 0.01, "clear in the middle")
	check(img.get_pixelv(reg.position + Vector2i(1, reg.size.y / 2)).a > 0.5, "solid at the rim")


func test_half_box_square_on_one_side() -> void:
	var full := IconAtlas.round_box(5)
	var left := IconAtlas.half_box(5, true)
	var right := IconAtlas.half_box(5, false)
	if full == null or left == null or right == null:
		check(full == null, "half boxes when there is a sheet")
		return
	check(left.texture == full.texture and right.texture == full.texture, "on the same sheet")
	check(is_equal_approx(left.texture_margin_left, 7.0) and left.texture_margin_right == 0.0, "rounded left only")
	check(is_equal_approx(right.texture_margin_right, 7.0) and right.texture_margin_left == 0.0, "rounded right only")
	check(is_equal_approx(left.region_rect.position.x, full.region_rect.position.x), "starts at the cell's left")
	check(is_equal_approx(right.region_rect.end.x, full.region_rect.end.x), "ends at the cell's right")
	var img: Image = IconAtlas._img
	var cut := Vector2i(left.region_rect.end) - Vector2i(1, 1)
	check(img.get_pixel(cut.x, int(left.region_rect.get_center().y)).a > 0.9, "the stretched column is solid")
	check(img.get_pixel(cut.x, int(left.region_rect.position.y) + 1).a > 0.9, "and square at its top")


func test_op_tab_box_tinted() -> void:
	var t := MatchHud._tab_box(5, true)
	var tex := t as StyleBoxTexture
	if tex:
		check(tex.modulate_color.is_equal_approx(Color(0.95, 0.93, 0.88, 0.88)), "light tab tint")
	else:
		check((t as StyleBoxFlat).corner_radius_top_right == 0, "flat fallback square on the right")


func test_thicker_ring_its_own_cell() -> void:
	var thin := IconAtlas.ring()
	var thick := IconAtlas.ring(0.24)
	check(thick != null and thick != thin, "a thicker ring is a cell of its own")
	check(IconAtlas.ring(0.24) == thick, "the same each time")
	if not (thick is AtlasTexture) or not (thin is AtlasTexture):
		return
	var img: Image = IconAtlas._img
	var at := Vector2i((thick as AtlasTexture).region.position) + Vector2i(6, IconAtlas.RING_SIDE / 2)
	var at_thin := Vector2i((thin as AtlasTexture).region.position) + Vector2i(6, IconAtlas.RING_SIDE / 2)
	check(img.get_pixelv(at).a > 0.9, "the thick one is solid 6 px in")
	check(img.get_pixelv(at_thin).a < 0.1, "the thin one is clear there")
