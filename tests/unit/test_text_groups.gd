extends TestCase
## The HUD's words drawn grouped by glyph sheet (part 51): a line of words that switches size or
## outline breaks the batch each time, so the top of the screen draws each size's words together.

var drawn: Array = []


func draw_string(_font: Font, _at: Vector2, text: String, _align: int, _w: float, size: int, _col: Color) -> void:
	drawn.append("%s:%d" % [text, size])


func draw_string_outline(_font: Font, _at: Vector2, text: String, _align: int, _w: float, size: int, outline: int, _col: Color) -> void:
	drawn.append("%s:%d:o%d" % [text, size, outline])


func test_words_grouped_by_sheet() -> void:
	drawn.clear()
	var f := UITheme.font(true)
	var later: Array[Callable] = []
	later.append(draw_string_outline.bind(f, Vector2.ZERO, "a", 0, -1.0, 20, 4, Color.BLACK))
	later.append(draw_string.bind(f, Vector2.ZERO, "a", 0, -1.0, 20, Color.WHITE))
	later.append(draw_string.bind(f, Vector2.ZERO, "b", 0, -1.0, 13, Color.WHITE))
	later.append(draw_string_outline.bind(f, Vector2.ZERO, "c", 0, -1.0, 20, 4, Color.BLACK))
	later.append(draw_string.bind(f, Vector2.ZERO, "c", 0, -1.0, 20, Color.WHITE))
	MatchHud.flush_grouped(later)
	check(later.is_empty(), "the list emptied")
	check(drawn == ["a:20:o4", "c:20:o4", "a:20", "c:20", "b:13"], "each sheet's words together, outlines first: %s" % [drawn])


func test_sheet_keys() -> void:
	var f := UITheme.font(true)
	var r := UITheme.font(false)
	var k1 := MatchHud.text_sheet(draw_string.bind(f, Vector2.ZERO, "x", 0, -1.0, 15, Color.WHITE))
	check(k1 == MatchHud.text_sheet(draw_string.bind(f, Vector2(5, 5), "y", 0, 40.0, 15, Color.RED)), "same font and size: one sheet")
	check(k1 != MatchHud.text_sheet(draw_string.bind(r, Vector2.ZERO, "x", 0, -1.0, 15, Color.WHITE)), "the other font: its own")
	check(k1 != MatchHud.text_sheet(draw_string_outline.bind(f, Vector2.ZERO, "x", 0, -1.0, 15, 4, Color.WHITE)), "the outline: its own")


func test_compass_sizes_in_first_order() -> void:
	var words := [[Vector2.ZERO, "N", 15, Color.WHITE], [Vector2.ZERO, "15", 11, Color.WHITE], [Vector2.ZERO, "NE", 12, Color.WHITE], [Vector2.ZERO, "30", 11, Color.WHITE], [Vector2.ZERO, "E", 15, Color.WHITE]]
	check(HudCompass.sizes_of(words) == [15, 11, 12], "each size once, as first seen: %s" % [HudCompass.sizes_of(words)])
