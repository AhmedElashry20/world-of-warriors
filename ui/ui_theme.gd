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

static var _theme: Theme


static func get_theme() -> Theme:
	if _theme == null:
		_theme = _build()
	return _theme


static func font(bold: bool = false) -> Font:
	var path := FONT_BOLD if bold else FONT_REGULAR
	if ResourceLoader.exists(path):
		return load(path)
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


static func _build() -> Theme:
	var t := Theme.new()
	var regular := font(false)
	var bold := font(true)
	t.default_font = regular
	t.default_font_size = 18

	for type in ["Label", "Button", "LineEdit", "CheckBox", "OptionButton", "RichTextLabel"]:
		t.set_color("font_color", type, INK)
	t.set_color("font_color", "Label", INK)

	# Buttons
	t.set_stylebox("normal", "Button", box(PANEL_2, LINE, 4, 16))
	t.set_stylebox("hover", "Button", box(Color("30363c"), MUTED, 4, 16))
	t.set_stylebox("pressed", "Button", box(Color("1c2024"), ACCENT, 4, 16))
	t.set_stylebox("disabled", "Button", box(Color(0.15, 0.16, 0.18, 0.6), Color(LINE, 0.5), 4, 16))
	t.set_stylebox("focus", "Button", box(Color.TRANSPARENT, ACCENT, 4, 16, 2))
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", ACCENT)
	t.set_color("font_disabled_color", "Button", Color(MUTED, 0.55))
	t.set_color("font_focus_color", "Button", INK)

	t.set_type_variation("Primary", "Button")
	t.set_stylebox("normal", "Primary", box(ACCENT, ACCENT, 4, 22))
	t.set_stylebox("hover", "Primary", box(Color("ddb05a"), Color("ddb05a"), 4, 22))
	t.set_stylebox("pressed", "Primary", box(Color("a97c2e"), Color("a97c2e"), 4, 22))
	t.set_stylebox("disabled", "Primary", box(Color(ACCENT, 0.3), Color.TRANSPARENT, 4, 22))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		t.set_color(c, "Primary", ACCENT_DARK)
	t.set_color("font_disabled_color", "Primary", Color(ACCENT_DARK, 0.6))
	t.set_font("font", "Primary", bold)

	t.set_type_variation("Ghost", "Button")
	t.set_stylebox("normal", "Ghost", box(Color.TRANSPARENT, LINE, 4, 16))
	t.set_stylebox("hover", "Ghost", box(Color(1, 1, 1, 0.04), MUTED, 4, 16))

	t.set_type_variation("Small", "Button")
	t.set_font_size("font_size", "Small", 16)
	t.set_stylebox("normal", "Small", box(PANEL_2, LINE, 4, 8))
	t.set_stylebox("hover", "Small", box(Color("30363c"), MUTED, 4, 8))
	t.set_stylebox("pressed", "Small", box(Color("1c2024"), ACCENT, 4, 8))
	t.set_stylebox("disabled", "Small", box(Color(0.15, 0.16, 0.18, 0.6), Color.TRANSPARENT, 4, 8))

	# Panels
	t.set_stylebox("panel", "PanelContainer", box(PANEL, LINE, 6, 20))
	t.set_type_variation("Card", "PanelContainer")
	t.set_stylebox("panel", "Card", box(Color(PANEL_2, 0.85), Color.TRANSPARENT, 4, 12))
	t.set_type_variation("HudPanel", "PanelContainer")
	t.set_stylebox("panel", "HudPanel", box(Color(0.08, 0.09, 0.1, 0.62), Color.TRANSPARENT, 4, 12))

	# Inputs
	t.set_stylebox("normal", "LineEdit", box(Color("101316"), LINE, 4, 12))
	t.set_stylebox("focus", "LineEdit", box(Color("101316"), ACCENT, 4, 12))
	t.set_color("font_placeholder_color", "LineEdit", Color(MUTED, 0.7))
	t.set_color("caret_color", "LineEdit", ACCENT)
	t.set_stylebox("background", "ProgressBar", box(Color(0, 0, 0, 0.45), Color.TRANSPARENT, 2, 0))
	t.set_stylebox("fill", "ProgressBar", box(ACCENT, Color.TRANSPARENT, 2, 0))
	t.set_stylebox("slider", "HSlider", box(Color("101316"), LINE, 3, 3))
	t.set_stylebox("grabber_area", "HSlider", box(ACCENT, Color.TRANSPARENT, 3, 3))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(Color("ddb05a"), Color.TRANSPARENT, 3, 3))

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
	return t
