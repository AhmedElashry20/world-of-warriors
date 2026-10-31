class_name CornerCaption
extends PanelContainer
## A caption in a corner of the screen (the owner: the writing need not be big in the middle):
## a gold strip on the reading side, a dark see-through ground, a gold first line and smaller ones
## under it, typed out letter by letter, held, then faded. The place's name on arrival and a story
## mission's opening card use it. Anchored by the caller; `play(lines)` starts it.

const TYPE := 0.04      # seconds a letter
const HOLD := 4.0
const FADE := 1.0
const SIZES := [24, 17, 14]
const COLORS := [UITheme.ACCENT, Color(0.93, 0.91, 0.86), Color(0.72, 0.7, 0.66)]

var _box: VBoxContainer
var _lines: Array[Label] = []
var _t := -1.0
## Kept out of sight (a pause panel over it) without stopping it.
var suppressed := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ground := StyleBoxFlat.new()
	ground.bg_color = Color(0.03, 0.03, 0.03, 0.5)
	ground.border_color = UITheme.ACCENT
	# (the strip on the side the lines start from: a StyleBox does not mirror with the layout)
	if Loc.is_rtl():
		ground.border_width_right = 3
	else:
		ground.border_width_left = 3
	ground.corner_radius_top_left = 3
	ground.corner_radius_top_right = 3
	ground.corner_radius_bottom_left = 3
	ground.corner_radius_bottom_right = 3
	ground.content_margin_left = 14
	ground.content_margin_right = 14
	ground.content_margin_top = 8
	ground.content_margin_bottom = 9
	add_theme_stylebox_override("panel", ground)
	_box = UIKit.vbox(1)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)
	visible = false


## Shows `lines` (the first the name, then smaller ones; empty ones left out) from the start.
func play(lines: Array) -> void:
	for l in _lines:
		l.queue_free()
	_lines.clear()
	for text: String in lines:
		if text.strip_edges() == "":
			continue
		var i := mini(_lines.size(), SIZES.size() - 1)
		var l := UIKit.label(text, &"", false)
		l.add_theme_font_size_override("font_size", SIZES[i])
		l.add_theme_color_override("font_color", COLORS[i])
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
		l.add_theme_constant_override("outline_size", 3)
		l.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
		l.visible_characters = 0
		_box.add_child(l)
		_lines.append(l)
	modulate.a = 1.0
	visible = not _lines.is_empty()
	_t = 0.0 if visible else -1.0


func playing() -> bool:
	return _t >= 0.0


func _process(dt: float) -> void:
	if _t < 0.0:
		return
	visible = not suppressed
	_t += dt
	var left := _t / TYPE
	var typed := 0
	for l in _lines:
		var n := l.get_total_character_count()
		l.visible_characters = clampi(int(left), 0, n)
		left -= n
		typed += n
	var shown := typed * TYPE
	if _t > shown + HOLD:
		modulate.a = clampf(1.0 - (_t - shown - HOLD) / FADE, 0.0, 1.0)
		if modulate.a <= 0.0:
			visible = false
			_t = -1.0
