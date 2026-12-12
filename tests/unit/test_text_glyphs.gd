extends TestCase
## No boxes anywhere (the owner, Dec 12: "some places show squares"): every character of every
## Arabic and English string, and of the symbols the code writes itself, is drawn by the game's own
## font or its symbols fallback, which the font carries from its import (so from the first frame,
## and in the dropdowns' own windows); the project's default font is that font.


const CODE_SYMBOLS := "▸◂▾●◆◎■▶◀✕⚠©▼…×–—°·↑↗→↘↓↙←↖−²"


func _font() -> Font:
	return load(UITheme.FONT_REGULAR)


func _missing(f: Font, text: String) -> String:
	var out := ""
	for i in text.length():
		var c := text.unicode_at(i)
		if c < 32 or c in [0x200c, 0x200d, 0x200e, 0x200f, 0x061c]:
			continue
		var ok := f.has_char(c)
		for fb: Font in f.fallbacks:
			ok = ok or fb.has_char(c)
		if not ok and not out.contains(char(c)):
			out += char(c)
	return out


func test_fallback_baked() -> void:
	var f := _font()
	check(f.fallbacks.size() >= 1, "the Arabic font carries the symbols font from its import")
	check_eq(String(ProjectSettings.get_setting("gui/theme/custom_font", "")), UITheme.FONT_REGULAR, "the project's default font is the game's")
	check_eq(_missing(load(UITheme.FONT_BOLD), CODE_SYMBOLS), "", "the bold one too")


func test_strings_drawn() -> void:
	var f := _font()
	var file := FileAccess.open("res://localization/strings.csv", FileAccess.READ)
	check(file != null, "the strings are there")
	if file == null:
		return
	var missing := ""
	file.get_csv_line()
	while not file.eof_reached():
		var row := file.get_csv_line()
		for i in range(1, row.size()):
			missing += _missing(f, row[i])
	check_eq(missing, "", "every character of every string has a glyph")
	check_eq(_missing(f, CODE_SYMBOLS), "", "and the symbols the code draws")


func test_line_icons() -> void:
	for name: String in TouchControls.BUTTON_ICONS.values():
		check(ResourceLoader.exists("res://assets/ui/icons_line/%s.png" % name), "a thin-line picture for " + name)
