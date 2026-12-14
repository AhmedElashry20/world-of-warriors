class_name RoundIcon
extends VBoxContainer
## A lobby icon (the owner, Dec 12: the big phone shooters' icons are easy on the eye): a round
## button with a thin light ring over a dark glass disc, a simple line drawing in it (our own:
## drawn here, no picture files), and a small caption under it. `kind` picks the drawing:
## gear, help, globe, bag, squad, trophy, list, shirt, pants, boot, helmet, power.

signal pressed

var kind := "gear"
var _button: Button
var caption: Label
const SIZE := 54.0
## A row's cell: the ring with room for its caption either side.
const CELL := 74.0
## Ringed in gold: the one chosen of a row (the wardrobe's slot).
var selected := false


func set_selected(on: bool) -> void:
	selected = on
	if _button:
		_button.queue_redraw()


static func make(icon_kind: String, caption_key: String, on_press: Callable) -> RoundIcon:
	var r := RoundIcon.new()
	r.kind = icon_kind
	r.pressed.connect(on_press)
	r.add_theme_constant_override("separation", 3)
	r.alignment = BoxContainer.ALIGNMENT_CENTER
	# Each the same width, so a row is evenly spaced and the captions keep apart (Arabic "how to
	# play" ran into "settings" beside it).
	r.custom_minimum_size.x = CELL
	r._button = Button.new()
	r._button.flat = true
	r._button.focus_mode = Control.FOCUS_NONE
	r._button.custom_minimum_size = Vector2(SIZE, SIZE)
	r._button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	r._button.pressed.connect(func() -> void: r.pressed.emit())
	r._button.draw.connect(r._draw_icon)
	UIKit.press_feel(r._button, 0.9)
	r._button.pressed.connect(func() -> void:
		var gs: Node = r.get_tree().root.get_node_or_null("GameState") if r.is_inside_tree() else null
		if gs:
			gs.ui_sound("click"))
	r.add_child(r._button)
	var cap := Label.new()
	cap.text = caption_key
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.add_theme_font_size_override("font_size", 13)
	cap.add_theme_color_override("font_color", Color(1, 1, 1, 0.88))
	cap.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	cap.add_theme_constant_override("outline_size", 4)
	r.caption = cap
	r.add_child(cap)
	return r


func _draw_icon() -> void:
	var b := _button
	var c := b.size * 0.5
	var rad := minf(b.size.x, b.size.y) * 0.5 - 1.5
	var hover := b.is_hovered() or b.button_pressed
	b.draw_circle(c, rad, Color(0.04, 0.05, 0.06, 0.55 if not hover else 0.72))
	b.draw_arc(c, rad, 0.0, TAU, 48, Color("e0b35a") if selected else Color(1, 1, 1, 0.55 if not hover else 0.9), 2.4 if selected else 1.6, true)
	var ink := Color(1, 1, 1, 0.92)
	var w := 2.0
	var u := rad * 0.5  # the drawing's unit: half the ring's radius
	match kind:
		"gear":
			b.draw_arc(c, u * 0.42, 0.0, TAU, 24, ink, w, true)
			b.draw_arc(c, u * 0.9, 0.0, TAU, 32, ink, w, true)
			for k in 8:
				var a := k * TAU / 8.0
				var d := Vector2(cos(a), sin(a))
				b.draw_line(c + d * u * 0.9, c + d * u * 1.22, ink, w * 1.6, true)
		"help":
			b.draw_arc(c + Vector2(0, -u * 0.35), u * 0.5, PI * 1.0, PI * 2.25, 16, ink, w, true)
			b.draw_line(c + Vector2(u * 0.35, -u * 0.0), c + Vector2(0, u * 0.3), ink, w, true)
			b.draw_line(c + Vector2(0, u * 0.3), c + Vector2(0, u * 0.5), ink, w, true)
			b.draw_circle(c + Vector2(0, u * 0.88), w * 0.9, ink)
		"globe":
			b.draw_arc(c, u, 0.0, TAU, 32, ink, w, true)
			b.draw_line(c + Vector2(-u, 0), c + Vector2(u, 0), ink, w * 0.8, true)
			b.draw_line(c + Vector2(0, -u), c + Vector2(0, u), ink, w * 0.8, true)
			var pts := PackedVector2Array()
			for k in 17:
				var t := -PI * 0.5 + k * PI / 16.0
				pts.append(c + Vector2(cos(t) * u * 0.48, sin(t) * u))
			b.draw_polyline(pts, ink, w * 0.8, true)
			var pts2 := PackedVector2Array()
			for p in pts:
				pts2.append(Vector2(2.0 * c.x - p.x, p.y))
			b.draw_polyline(pts2, ink, w * 0.8, true)
		"bag":
			var r := Rect2(c + Vector2(-u * 0.8, -u * 0.45), Vector2(u * 1.6, u * 1.35))
			b.draw_rect(r, ink, false, w)
			b.draw_arc(c + Vector2(0, -u * 0.45), u * 0.38, PI, TAU, 12, ink, w, true)
			b.draw_line(r.position + Vector2(0, u * 0.5), r.position + Vector2(r.size.x, u * 0.5), ink, w, true)
		"squad":
			for dx: float in [-0.55, 0.55]:
				b.draw_arc(c + Vector2(u * dx, -u * 0.35), u * 0.28, 0.0, TAU, 16, ink, w * 0.9, true)
				b.draw_arc(c + Vector2(u * dx, u * 0.62), u * 0.5, PI, TAU, 14, ink, w * 0.9, true)
			b.draw_arc(c + Vector2(0, -u * 0.5), u * 0.34, 0.0, TAU, 18, ink, w, true)
			b.draw_arc(c + Vector2(0, u * 0.62), u * 0.62, PI, TAU, 16, ink, w, true)
		"trophy":
			b.draw_arc(c + Vector2(0, -u * 0.35), u * 0.62, 0.0, PI, 16, ink, w, true)
			b.draw_line(c + Vector2(-u * 0.62, -u * 0.35), c + Vector2(u * 0.62, -u * 0.35), ink, w, true)
			for sx: float in [-1.0, 1.0]:
				b.draw_arc(c + Vector2(sx * u * 0.72, -u * 0.15), u * 0.22, -PI * 0.5 if sx > 0 else PI * 0.5, PI * 0.5 if sx > 0 else PI * 1.5, 8, ink, w * 0.8, true)
			b.draw_line(c + Vector2(0, u * 0.27), c + Vector2(0, u * 0.7), ink, w, true)
			b.draw_line(c + Vector2(-u * 0.45, u * 0.78), c + Vector2(u * 0.45, u * 0.78), ink, w, true)
		"list":
			for k in 3:
				var y := (k - 1) * u * 0.62
				b.draw_circle(c + Vector2(-u * 0.72, y), w, ink)
				b.draw_line(c + Vector2(-u * 0.4, y), c + Vector2(u * 0.82, y), ink, w, true)
		"shirt":
			var pts := PackedVector2Array([
				c + Vector2(-u * 0.32, -u * 0.8), c + Vector2(-u * 0.95, -u * 0.45), c + Vector2(-u * 0.7, -u * 0.05),
				c + Vector2(-u * 0.5, -u * 0.18), c + Vector2(-u * 0.5, u * 0.85), c + Vector2(u * 0.5, u * 0.85),
				c + Vector2(u * 0.5, -u * 0.18), c + Vector2(u * 0.7, -u * 0.05), c + Vector2(u * 0.95, -u * 0.45),
				c + Vector2(u * 0.32, -u * 0.8), c + Vector2(0, -u * 0.5), c + Vector2(-u * 0.32, -u * 0.8)])
			b.draw_polyline(pts, ink, w, true)
		"pants":
			var pts := PackedVector2Array([
				c + Vector2(-u * 0.6, -u * 0.85), c + Vector2(u * 0.6, -u * 0.85), c + Vector2(u * 0.75, u * 0.9),
				c + Vector2(u * 0.22, u * 0.9), c + Vector2(0, -u * 0.2), c + Vector2(-u * 0.22, u * 0.9),
				c + Vector2(-u * 0.75, u * 0.9), c + Vector2(-u * 0.6, -u * 0.85)])
			b.draw_polyline(pts, ink, w, true)
			b.draw_line(c + Vector2(-u * 0.6, -u * 0.6), c + Vector2(u * 0.6, -u * 0.6), ink, w * 0.8, true)
		"boot":
			var pts := PackedVector2Array([
				c + Vector2(-u * 0.55, -u * 0.85), c + Vector2(u * 0.05, -u * 0.85), c + Vector2(u * 0.05, u * 0.15),
				c + Vector2(u * 0.85, u * 0.4), c + Vector2(u * 0.9, u * 0.75), c + Vector2(-u * 0.6, u * 0.75),
				c + Vector2(-u * 0.55, -u * 0.85)])
			b.draw_polyline(pts, ink, w, true)
			b.draw_line(c + Vector2(-u * 0.6, u * 0.55), c + Vector2(u * 0.9, u * 0.55), ink, w * 0.8, true)
			for k in 3:
				var y := -u * 0.55 + k * u * 0.3
				b.draw_line(c + Vector2(-u * 0.2, y), c + Vector2(u * 0.05, y), ink, w * 0.7, true)
		"scarf":
			# A head wrapped in a shemagh: the head, the cloth's folds across the face, its tail.
			b.draw_arc(c + Vector2(0, -u * 0.2), u * 0.62, 0.0, TAU, 24, ink, w, true)
			for k in 3:
				var y := -u * 0.15 + k * u * 0.22
				b.draw_line(c + Vector2(-u * 0.6, y), c + Vector2(u * 0.6, y + u * 0.08), ink, w * 0.7, true)
			b.draw_line(c + Vector2(u * 0.45, u * 0.3), c + Vector2(u * 0.8, u * 0.95), ink, w, true)
		"outfit":
			# A hanger.
			b.draw_arc(c + Vector2(0, -u * 0.72), u * 0.18, PI, TAU * 1.1, 10, ink, w * 0.8, true)
			b.draw_line(c + Vector2(0, -u * 0.5), c + Vector2(-u * 0.95, u * 0.45), ink, w, true)
			b.draw_line(c + Vector2(0, -u * 0.5), c + Vector2(u * 0.95, u * 0.45), ink, w, true)
			b.draw_line(c + Vector2(-u * 0.95, u * 0.45), c + Vector2(u * 0.95, u * 0.45), ink, w, true)
		"helmet":
			b.draw_arc(c + Vector2(0, u * 0.25), u * 0.85, PI, TAU, 24, ink, w, true)
			b.draw_line(c + Vector2(-u * 1.0, u * 0.25), c + Vector2(u * 1.0, u * 0.25), ink, w, true)
			b.draw_line(c + Vector2(-u * 0.55, u * 0.25), c + Vector2(-u * 0.55, u * 0.7), ink, w * 0.8, true)
			b.draw_line(c + Vector2(u * 0.55, u * 0.25), c + Vector2(u * 0.55, u * 0.7), ink, w * 0.8, true)
		"power":
			b.draw_arc(c, u * 0.8, -PI * 0.32, PI * 1.32, 24, ink, w, true)
			b.draw_line(c + Vector2(0, -u * 1.0), c + Vector2(0, -u * 0.1), ink, w, true)
