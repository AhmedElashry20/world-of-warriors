class_name UITheme
extends RefCounted
## Shared interface theme: dark field-kit panels, sand-coloured text, brass accent.
## Built in code so every screen uses the same tokens.

const BG := Color("14171a")
const PANEL := Color(0.118, 0.133, 0.149, 0.94)
const PANEL_2 := Color("262b30")
const LINE := Color("3a4046")
const INK := Color("ebdfc8")
const MUTED := Color("a39c8c")
const ACCENT := Color("c9973f")
const ACCENT_DARK := Color("1a1408")
const DANGER := Color("d0614b")
const OK := Color("8fb174")
const HEALTH := Color("b8483a")
const STAMINA := Color("cfa548")
const FATIGUE := Color("6f8899")
const XP := Color("7aa2b8")

const FONT_REGULAR := "res://assets/fonts/IBMPlexSansArabic-Regular.ttf"
const FONT_BOLD := "res://assets/fonts/IBMPlexSansArabic-Bold.ttf"
const FONT_SYMBOLS := "res://assets/fonts/DejaVuSans.ttf"

static var _theme: Theme


static func get_theme() -> Theme:
	if _theme == null:
		_theme = _build()
	return _theme


static func font(bold: bool = false) -> Font:
	var path := FONT_BOLD if bold else FONT_REGULAR
	if ResourceLoader.exists(path):
		var f: Font = load(path)
		# IBM Plex has no arrows, hands or warning signs: those showed as boxes on the phone, which
		# has no system font to fall back on. DejaVu Sans carries them.
		if f.fallbacks.is_empty() and ResourceLoader.exists(FONT_SYMBOLS):
			f.fallbacks = [load(FONT_SYMBOLS)]
		return f
	var sys := SystemFont.new()
	sys.font_names = PackedStringArray(["Geeza Pro", "Noto Sans Arabic", "Segoe UI", "Arial"])
	sys.font_weight = 700 if bold else 400
	return sys


static func box(bg: Color, border: Color = Color.TRANSPARENT, radius: int = 4, pad: int = 10, border_w: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w if border.a > 0.0 else 0)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = pad * 0.6
	sb.content_margin_bottom = pad * 0.6
	return sb


## A button's box with a soft shadow under it (`lift` px; 0 when it is pressed in).
static func raised(bg: Color, border: Color, radius: int, pad: int, lift := 3) -> StyleBoxFlat:
	var sb := box(bg, border, radius, pad)
	sb.content_margin_top = pad * 0.65
	sb.content_margin_bottom = pad * 0.65
	if lift > 0:
		sb.shadow_color = Color(0, 0, 0, 0.35)
		sb.shadow_size = lift
		sb.shadow_offset = Vector2(0, lift * 0.6)
	sb.anti_aliasing = true
	return sb


## A slider's track: 6 px high, round ended.
## The drawn width of a scroll bar's grabber (px).
const SCROLL_LINE := 5


## A scroll bar part drawn as a rounded line `w` px wide down the middle of the bar (`vertical`)
## or across it, the rest of the bar left clear.
static func scroll_line(c: Color, w: int, vertical: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(w)
	sb.anti_aliasing = true
	# Inset by negative grow so only a line shows; the bar itself stays wide for a finger.
	var side := -(SCROLL_BAR_W - w) * 0.5
	# Its content margins give the bar its width, so the list keeps a lane for it and its rows
	# don't run under the line (the bar's width is taken from its boxes, not its minimum size).
	if vertical:
		sb.expand_margin_left = side
		sb.expand_margin_right = side
		sb.content_margin_left = SCROLL_BAR_W * 0.5
		sb.content_margin_right = SCROLL_BAR_W * 0.5
	else:
		sb.expand_margin_top = side
		sb.expand_margin_bottom = side
		sb.content_margin_top = SCROLL_BAR_W * 0.5
		sb.content_margin_bottom = SCROLL_BAR_W * 0.5
	return sb


## How wide a scroll bar is to a finger (px).
const SCROLL_BAR_W := 18


static func _track(c: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(3)
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	return sb


## Coverage of a pixel by a shape `d` px outside it (negative inside): smooth over one pixel.
static func _cover(d: float) -> float:
	return clampf(0.5 - d, 0.0, 1.0)


## A slider's knob: a round of `c` with a dark edge.
static func _knob(c: Color) -> ImageTexture:
	var n := 26
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var mid := Vector2(n, n) * 0.5
	for y in n:
		for x in n:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(mid)
			var outer := _cover(d - 11.0)
			var inner := _cover(d - 8.5)
			var col := Color(0.08, 0.09, 0.1).lerp(c, inner)
			col.a = outer
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


## An on/off switch: a pill, brass when on, the knob at its "on" end (the left when mirrored, for
## right-to-left).
static func _switch(on: bool, mirrored: bool) -> ImageTexture:
	var w := 54
	var h := 30
	var r := h * 0.5
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var at_right := on != mirrored
	var knob := Vector2(w - r if at_right else r, r)
	var track := ACCENT if on else Color("454c53")
	for y in h:
		for x in w:
			var p := Vector2(x + 0.5, y + 0.5)
			var on_line := Vector2(clampf(p.x, r, w - r), r)
			var pill := _cover(p.distance_to(on_line) - r)
			var dot := _cover(p.distance_to(knob) - (r - 3.5))
			var col := track.lerp(Color("f4ecdc"), dot)
			col.a = pill
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


static func _build() -> Theme:
	var t := Theme.new()
	var regular := font(false)
	var bold := font(true)
	t.default_font = regular
	t.default_font_size = 18

	for type in ["Label", "Button", "LineEdit", "CheckBox", "OptionButton", "RichTextLabel"]:
		t.set_color("font_color", type, INK)
	t.set_color("font_color", "Label", INK)

	# Buttons: rounded, a soft shadow under them, the brass edge when a finger or pointer is on
	# them (the owner, Dec 12: the buttons and the settings to look better). Bold words: the thin
	# Arabic of the regular weight read weak on a phone.
	t.set_font("font", "Button", bold)
	t.set_stylebox("normal", "Button", raised(Color(0.13, 0.15, 0.17, 0.94), Color(1, 1, 1, 0.1), 8, 18))
	t.set_stylebox("hover", "Button", raised(Color(0.17, 0.19, 0.21, 0.96), Color(ACCENT, 0.75), 8, 18))
	t.set_stylebox("pressed", "Button", raised(Color(0.1, 0.11, 0.12, 0.96), ACCENT, 8, 18, 0))
	t.set_stylebox("hover_pressed", "Button", raised(Color(0.12, 0.13, 0.14, 0.96), ACCENT, 8, 18, 0))
	t.set_stylebox("disabled", "Button", raised(Color(0.12, 0.13, 0.15, 0.6), Color(1, 1, 1, 0.04), 8, 18, 0))
	t.set_stylebox("focus", "Button", box(Color.TRANSPARENT, Color(ACCENT, 0.6), 8, 18, 2))
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", ACCENT)
	t.set_color("font_hover_pressed_color", "Button", ACCENT)
	t.set_color("font_disabled_color", "Button", Color(MUTED, 0.55))
	t.set_color("font_focus_color", "Button", INK)

	t.set_type_variation("Primary", "Button")
	t.set_stylebox("normal", "Primary", raised(ACCENT, Color("e2b866"), 8, 22))
	t.set_stylebox("hover", "Primary", raised(Color("ddb05a"), Color("f0cd84"), 8, 22))
	t.set_stylebox("pressed", "Primary", raised(Color("a97c2e"), Color("a97c2e"), 8, 22, 0))
	t.set_stylebox("disabled", "Primary", raised(Color(ACCENT, 0.3), Color.TRANSPARENT, 8, 22, 0))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(c, "Primary", ACCENT_DARK)
	t.set_color("font_disabled_color", "Primary", Color(ACCENT_DARK, 0.6))
	t.set_font("font", "Primary", bold)

	t.set_type_variation("Ghost", "Button")
	t.set_stylebox("normal", "Ghost", box(Color(0, 0, 0, 0.25), Color(1, 1, 1, 0.14), 8, 16))
	t.set_stylebox("hover", "Ghost", box(Color(1, 1, 1, 0.06), Color(ACCENT, 0.7), 8, 16))

	t.set_type_variation("Small", "Button")
	t.set_font_size("font_size", "Small", 16)
	t.set_stylebox("normal", "Small", raised(Color(0.13, 0.15, 0.17, 0.94), Color(1, 1, 1, 0.1), 6, 10))
	t.set_stylebox("hover", "Small", raised(Color(0.17, 0.19, 0.21, 0.96), Color(ACCENT, 0.75), 6, 10))
	t.set_stylebox("pressed", "Small", raised(Color(0.1, 0.11, 0.12, 0.96), ACCENT, 6, 10, 0))
	t.set_stylebox("disabled", "Small", raised(Color(0.12, 0.13, 0.15, 0.6), Color.TRANSPARENT, 6, 10, 0))

	# A tab of a page with tabs (the settings): plain until chosen, then brass with dark words.
	t.set_type_variation("Tab", "Button")
	t.set_stylebox("normal", "Tab", box(Color(1, 1, 1, 0.04), Color(1, 1, 1, 0.08), 8, 14))
	t.set_stylebox("hover", "Tab", box(Color(1, 1, 1, 0.09), Color(ACCENT, 0.6), 8, 14))
	t.set_stylebox("pressed", "Tab", box(ACCENT, ACCENT, 8, 14))
	t.set_stylebox("hover_pressed", "Tab", box(Color("ddb05a"), Color("ddb05a"), 8, 14))
	for c in ["font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(c, "Tab", ACCENT_DARK)
	t.set_color("font_color", "Tab", MUTED)

	# On/off switches (the settings' toggles), drawn here: Godot's own were small and white.
	for c in ["CheckButton"]:
		for st in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			t.set_stylebox(st, c, StyleBoxEmpty.new())
		t.set_font("font", c, regular)
		for fc in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
			t.set_color(fc, c, INK)
		t.set_icon("checked", c, _switch(true, false))
		t.set_icon("unchecked", c, _switch(false, false))
		t.set_icon("checked_mirrored", c, _switch(true, true))
		t.set_icon("unchecked_mirrored", c, _switch(false, true))
		t.set_icon("checked_disabled", c, _switch(true, false))
		t.set_icon("unchecked_disabled", c, _switch(false, false))
		t.set_icon("checked_disabled_mirrored", c, _switch(true, true))
		t.set_icon("unchecked_disabled_mirrored", c, _switch(false, true))

	# The lists an option button opens.
	t.set_stylebox("panel", "PopupMenu", box(Color("1d2125"), Color(ACCENT, 0.5), 8, 8))
	t.set_stylebox("hover", "PopupMenu", box(Color(ACCENT, 0.22), Color.TRANSPARENT, 6, 8))
	t.set_font_size("font_size", "PopupMenu", 18)
	t.set_color("font_color", "PopupMenu", INK)
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	t.set_constant("v_separation", "PopupMenu", 10)

	# Panels
	t.set_stylebox("panel", "PanelContainer", box(PANEL, LINE, 6, 20))
	t.set_type_variation("Card", "PanelContainer")
	t.set_stylebox("panel", "Card", box(Color(PANEL_2, 0.85), Color.TRANSPARENT, 4, 12))
	t.set_type_variation("HudPanel", "PanelContainer")
	t.set_stylebox("panel", "HudPanel", box(Color(0.08, 0.09, 0.1, 0.62), Color.TRANSPARENT, 4, 12))
	# One setting's row: a soft card, the same height whatever it holds.
	t.set_type_variation("SettingRow", "PanelContainer")
	t.set_stylebox("panel", "SettingRow", box(Color(1, 1, 1, 0.035), Color(1, 1, 1, 0.06), 8, 16))

	# Inputs
	t.set_stylebox("normal", "LineEdit", box(Color("101316"), LINE, 4, 12))
	t.set_stylebox("focus", "LineEdit", box(Color("101316"), ACCENT, 4, 12))
	t.set_color("font_placeholder_color", "LineEdit", Color(MUTED, 0.7))
	t.set_color("caret_color", "LineEdit", ACCENT)
	t.set_stylebox("background", "ProgressBar", box(Color(0, 0, 0, 0.45), Color.TRANSPARENT, 2, 0))
	t.set_stylebox("fill", "ProgressBar", box(ACCENT, Color.TRANSPARENT, 2, 0))
	t.set_stylebox("slider", "HSlider", _track(Color(0, 0, 0, 0.45)))
	t.set_stylebox("grabber_area", "HSlider", _track(ACCENT))
	t.set_stylebox("grabber_area_highlight", "HSlider", _track(Color("ddb05a")))
	t.set_icon("grabber", "HSlider", _knob(INK))
	t.set_icon("grabber_highlight", "HSlider", _knob(Color.WHITE))
	t.set_icon("grabber_disabled", "HSlider", _knob(MUTED))

	# Scroll bars as a thin line (PUBG Mobile's lists): the grey 18 px block of Godot's own bar
	# drew over the rows' edge. The bar keeps its width for a thumb; only a line of it is drawn.
	for bar: String in ["VScrollBar", "HScrollBar"]:
		var v := bar == "VScrollBar"
		t.set_stylebox("scroll", bar, scroll_line(Color(1, 1, 1, 0.07), 2, v))
		t.set_stylebox("scroll_focus", bar, scroll_line(Color(1, 1, 1, 0.07), 2, v))
		t.set_stylebox("grabber", bar, scroll_line(Color(ACCENT, 0.6), SCROLL_LINE, v))
		t.set_stylebox("grabber_highlight", bar, scroll_line(Color(ACCENT, 0.85), SCROLL_LINE, v))
		t.set_stylebox("grabber_pressed", bar, scroll_line(ACCENT, SCROLL_LINE, v))

	# Label variations
	t.set_type_variation("Title", "Label")
	t.set_font("font", "Title", bold)
	t.set_font_size("font_size", "Title", 56)
	t.set_color("font_color", "Title", INK)
	t.set_type_variation("Heading", "Label")
	t.set_font("font", "Heading", bold)
	t.set_font_size("font_size", "Heading", 24)
	t.set_type_variation("Eyebrow", "Label")
	t.set_font_size("font_size", "Eyebrow", 15)
	t.set_color("font_color", "Eyebrow", ACCENT)
	t.set_type_variation("Caption", "Label")
	t.set_font_size("font_size", "Caption", 15)
	t.set_color("font_color", "Caption", MUTED)
	t.set_type_variation("Error", "Label")
	t.set_font_size("font_size", "Error", 15)
	t.set_color("font_color", "Error", DANGER)
	t.set_type_variation("Value", "Label")
	t.set_font("font", "Value", bold)
	t.set_color("font_color", "Value", INK)
	# A slider's number in a small dark box beside it (as PUBG Mobile's settings).
	t.set_type_variation("ValuePill", "Label")
	t.set_font("font", "ValuePill", bold)
	t.set_font_size("font_size", "ValuePill", 17)
	t.set_color("font_color", "ValuePill", INK)
	t.set_stylebox("normal", "ValuePill", box(Color(0, 0, 0, 0.4), Color(1, 1, 1, 0.09), 6, 8))
	return t
