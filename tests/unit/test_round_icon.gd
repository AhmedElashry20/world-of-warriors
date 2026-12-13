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
