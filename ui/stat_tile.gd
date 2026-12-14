class_name StatTile
extends PanelContainer
## A number and its name under it on a dark tile (part 46): your match at the end (kills,
## deaths, score, experience), read at a glance instead of in a line of words.

var number: Label
var caption: Label


static func make(value: String, key: String, accent := false) -> StatTile:
	var t := StatTile.new()
	var sb := UITheme.box(Color(0, 0, 0, 0.35), Color(1, 1, 1, 0.1) if not accent else Color(0.886, 0.69, 0.29, 0.6), 6, 6, 1)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	t.add_theme_stylebox_override("panel", sb)
	t.custom_minimum_size = Vector2(96, 0)
	var col := UIKit.vbox(0)
	t.add_child(col)
	t.number = UIKit.label(value, &"Heading", false)
	t.number.add_theme_font_size_override("font_size", 26)
	t.number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if accent:
		t.number.add_theme_color_override("font_color", Color(0.886, 0.69, 0.29))
	col.add_child(t.number)
	t.caption = UIKit.label(key, &"Caption")
	t.caption.modulate.a = 0.7
	t.caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(t.caption)
	return t
