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
