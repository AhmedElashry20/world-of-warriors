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
	# (The baked sheet is drawn small: mipmaps keep its thin lines smooth.)
	r._button.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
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


## The baked sheet of every drawing (tools/ui/bake_round_icons.gd makes it from paint()): square
## cells, ATLAS_COLUMNS to a row, the ring first.
const ATLAS_PATH := "res://assets/ui/icons/round_icons.png"
const CELLS: Array[String] = ["ring", "ring_gold", "gear", "help", "globe", "bag", "squad", "trophy", "list",
		"shirt", "pants", "boot", "scarf", "outfit", "helmet", "power", "store", "star", "gun",
		"chute", "elite"]
const CELL_PX := 128
const ATLAS_COLUMNS := 8
static var _atlas: Texture2D
static var _atlas_tried := false


static func atlas() -> Texture2D:
	if not _atlas_tried:
		_atlas_tried = true
		if ResourceLoader.exists(ATLAS_PATH):
			_atlas = load(ATLAS_PATH)
	return _atlas


static func cell(name: String) -> Rect2:
	var i := maxi(CELLS.find(name), 0)
	return Rect2((i % ATLAS_COLUMNS) * CELL_PX, (i / ATLAS_COLUMNS) * CELL_PX, CELL_PX, CELL_PX)


func _draw_icon() -> void:
	var b := _button
	var hover := b.is_hovered() or b.button_pressed
	var tex := atlas()
	if tex:
		# From the baked sheet: the ring and the drawing are two pictures of one texture, so a row
		# of icons costs a call or two, not one per stroke (Dec 14: 13 draw calls an icon).
		var r := Rect2(Vector2.ZERO, b.size)
		b.draw_texture_rect_region(tex, r, cell("ring_gold" if selected else "ring"), Color(1, 1, 1, 1.0 if hover else 0.78))
		b.draw_texture_rect_region(tex, r, cell(kind), Color(1, 1, 1, 0.92))
		return
	paint_ring(b, b.size * 0.5, minf(b.size.x, b.size.y) * 0.5 - 1.5, hover, selected)
	paint(b, kind, b.size * 0.5, (minf(b.size.x, b.size.y) * 0.5 - 1.5) * 0.5, Color(1, 1, 1, 0.92), 2.0)


## The dark glass disc and its thin ring (gold when chosen).
static func paint_ring(ci: CanvasItem, c: Vector2, rad: float, hover: bool, gold: bool, k := 1.0) -> void:
	ci.draw_circle(c, rad, Color(0.04, 0.05, 0.06, 0.55 if not hover else 0.72))
	ci.draw_arc(c, rad, 0.0, TAU, 64, Color("e0b35a") if gold else Color(1, 1, 1, 0.55 if not hover else 0.9), (2.4 if gold else 1.6) * k, true)


## The line drawing of `kind`, centred on c; u is half the ring's radius, w the line's width.
static func paint(ci: CanvasItem, kind: String, c: Vector2, u: float, ink: Color, w: float) -> void:
	match kind:
		"gear":
			ci.draw_arc(c, u * 0.42, 0.0, TAU, 24, ink, w, true)
			ci.draw_arc(c, u * 0.9, 0.0, TAU, 32, ink, w, true)
			for k in 8:
				var a := k * TAU / 8.0
				var d := Vector2(cos(a), sin(a))
				ci.draw_line(c + d * u * 0.9, c + d * u * 1.22, ink, w * 1.6, true)
		"help":
			ci.draw_arc(c + Vector2(0, -u * 0.35), u * 0.5, PI * 1.0, PI * 2.25, 16, ink, w, true)
			ci.draw_line(c + Vector2(u * 0.35, -u * 0.0), c + Vector2(0, u * 0.3), ink, w, true)
			ci.draw_line(c + Vector2(0, u * 0.3), c + Vector2(0, u * 0.5), ink, w, true)
			ci.draw_circle(c + Vector2(0, u * 0.88), w * 0.9, ink)
		"globe":
			ci.draw_arc(c, u, 0.0, TAU, 32, ink, w, true)
			ci.draw_line(c + Vector2(-u, 0), c + Vector2(u, 0), ink, w * 0.8, true)
			ci.draw_line(c + Vector2(0, -u), c + Vector2(0, u), ink, w * 0.8, true)
			var pts := PackedVector2Array()
			for k in 17:
				var t := -PI * 0.5 + k * PI / 16.0
				pts.append(c + Vector2(cos(t) * u * 0.48, sin(t) * u))
			ci.draw_polyline(pts, ink, w * 0.8, true)
			var pts2 := PackedVector2Array()
			for p in pts:
				pts2.append(Vector2(2.0 * c.x - p.x, p.y))
			ci.draw_polyline(pts2, ink, w * 0.8, true)
		"bag":
			var r := Rect2(c + Vector2(-u * 0.8, -u * 0.45), Vector2(u * 1.6, u * 1.35))
			ci.draw_rect(r, ink, false, w)
			ci.draw_arc(c + Vector2(0, -u * 0.45), u * 0.38, PI, TAU, 12, ink, w, true)
			ci.draw_line(r.position + Vector2(0, u * 0.5), r.position + Vector2(r.size.x, u * 0.5), ink, w, true)
		"squad":
			for dx: float in [-0.55, 0.55]:
				ci.draw_arc(c + Vector2(u * dx, -u * 0.35), u * 0.28, 0.0, TAU, 16, ink, w * 0.9, true)
				ci.draw_arc(c + Vector2(u * dx, u * 0.62), u * 0.5, PI, TAU, 14, ink, w * 0.9, true)
			ci.draw_arc(c + Vector2(0, -u * 0.5), u * 0.34, 0.0, TAU, 18, ink, w, true)
			ci.draw_arc(c + Vector2(0, u * 0.62), u * 0.62, PI, TAU, 16, ink, w, true)
		"trophy":
			ci.draw_arc(c + Vector2(0, -u * 0.35), u * 0.62, 0.0, PI, 16, ink, w, true)
			ci.draw_line(c + Vector2(-u * 0.62, -u * 0.35), c + Vector2(u * 0.62, -u * 0.35), ink, w, true)
			for sx: float in [-1.0, 1.0]:
				ci.draw_arc(c + Vector2(sx * u * 0.72, -u * 0.15), u * 0.22, -PI * 0.5 if sx > 0 else PI * 0.5, PI * 0.5 if sx > 0 else PI * 1.5, 8, ink, w * 0.8, true)
			ci.draw_line(c + Vector2(0, u * 0.27), c + Vector2(0, u * 0.7), ink, w, true)
			ci.draw_line(c + Vector2(-u * 0.45, u * 0.78), c + Vector2(u * 0.45, u * 0.78), ink, w, true)
		"list":
			for k in 3:
				var y := (k - 1) * u * 0.62
				ci.draw_circle(c + Vector2(-u * 0.72, y), w, ink)
				ci.draw_line(c + Vector2(-u * 0.4, y), c + Vector2(u * 0.82, y), ink, w, true)
		"shirt":
			var pts := PackedVector2Array([
				c + Vector2(-u * 0.32, -u * 0.8), c + Vector2(-u * 0.95, -u * 0.45), c + Vector2(-u * 0.7, -u * 0.05),
				c + Vector2(-u * 0.5, -u * 0.18), c + Vector2(-u * 0.5, u * 0.85), c + Vector2(u * 0.5, u * 0.85),
				c + Vector2(u * 0.5, -u * 0.18), c + Vector2(u * 0.7, -u * 0.05), c + Vector2(u * 0.95, -u * 0.45),
				c + Vector2(u * 0.32, -u * 0.8), c + Vector2(0, -u * 0.5), c + Vector2(-u * 0.32, -u * 0.8)])
			ci.draw_polyline(pts, ink, w, true)
		"pants":
			var pts := PackedVector2Array([
				c + Vector2(-u * 0.6, -u * 0.85), c + Vector2(u * 0.6, -u * 0.85), c + Vector2(u * 0.75, u * 0.9),
				c + Vector2(u * 0.22, u * 0.9), c + Vector2(0, -u * 0.2), c + Vector2(-u * 0.22, u * 0.9),
				c + Vector2(-u * 0.75, u * 0.9), c + Vector2(-u * 0.6, -u * 0.85)])
			ci.draw_polyline(pts, ink, w, true)
			ci.draw_line(c + Vector2(-u * 0.6, -u * 0.6), c + Vector2(u * 0.6, -u * 0.6), ink, w * 0.8, true)
		"boot":
			var pts := PackedVector2Array([
				c + Vector2(-u * 0.55, -u * 0.85), c + Vector2(u * 0.05, -u * 0.85), c + Vector2(u * 0.05, u * 0.15),
				c + Vector2(u * 0.85, u * 0.4), c + Vector2(u * 0.9, u * 0.75), c + Vector2(-u * 0.6, u * 0.75),
				c + Vector2(-u * 0.55, -u * 0.85)])
			ci.draw_polyline(pts, ink, w, true)
			ci.draw_line(c + Vector2(-u * 0.6, u * 0.55), c + Vector2(u * 0.9, u * 0.55), ink, w * 0.8, true)
			for k in 3:
				var y := -u * 0.55 + k * u * 0.3
				ci.draw_line(c + Vector2(-u * 0.2, y), c + Vector2(u * 0.05, y), ink, w * 0.7, true)
		"scarf":
			# A head wrapped in a shemagh: the head, the cloth's folds across the face, its tail.
			ci.draw_arc(c + Vector2(0, -u * 0.2), u * 0.62, 0.0, TAU, 24, ink, w, true)
			for k in 3:
				var y := -u * 0.15 + k * u * 0.22
				ci.draw_line(c + Vector2(-u * 0.6, y), c + Vector2(u * 0.6, y + u * 0.08), ink, w * 0.7, true)
			ci.draw_line(c + Vector2(u * 0.45, u * 0.3), c + Vector2(u * 0.8, u * 0.95), ink, w, true)
		"outfit":
			# A hanger.
			ci.draw_arc(c + Vector2(0, -u * 0.72), u * 0.18, PI, TAU * 1.1, 10, ink, w * 0.8, true)
			ci.draw_line(c + Vector2(0, -u * 0.5), c + Vector2(-u * 0.95, u * 0.45), ink, w, true)
			ci.draw_line(c + Vector2(0, -u * 0.5), c + Vector2(u * 0.95, u * 0.45), ink, w, true)
			ci.draw_line(c + Vector2(-u * 0.95, u * 0.45), c + Vector2(u * 0.95, u * 0.45), ink, w, true)
		"helmet":
			ci.draw_arc(c + Vector2(0, u * 0.25), u * 0.85, PI, TAU, 24, ink, w, true)
			ci.draw_line(c + Vector2(-u * 1.0, u * 0.25), c + Vector2(u * 1.0, u * 0.25), ink, w, true)
			ci.draw_line(c + Vector2(-u * 0.55, u * 0.25), c + Vector2(-u * 0.55, u * 0.7), ink, w * 0.8, true)
			ci.draw_line(c + Vector2(u * 0.55, u * 0.25), c + Vector2(u * 0.55, u * 0.7), ink, w * 0.8, true)
		"power":
			ci.draw_arc(c, u * 0.8, -PI * 0.32, PI * 1.32, 24, ink, w, true)
			ci.draw_line(c + Vector2(0, -u * 1.0), c + Vector2(0, -u * 0.1), ink, w, true)
		"store":
			# A stall: its awning's three scallops over the counter and the door.
			ci.draw_line(c + Vector2(-u * 0.95, -u * 0.75), c + Vector2(u * 0.95, -u * 0.75), ink, w, true)
			for k in 3:
				var x := -u * 0.95 + (k + 0.5) * u * 1.9 / 3.0
				ci.draw_arc(c + Vector2(x, -u * 0.75), u * 0.317, 0.0, PI, 10, ink, w, true)
			ci.draw_line(c + Vector2(-u * 0.8, -u * 0.45), c + Vector2(-u * 0.8, u * 0.85), ink, w, true)
			ci.draw_line(c + Vector2(u * 0.8, -u * 0.45), c + Vector2(u * 0.8, u * 0.85), ink, w, true)
			ci.draw_line(c + Vector2(-u * 0.95, u * 0.85), c + Vector2(u * 0.95, u * 0.85), ink, w, true)
			ci.draw_rect(Rect2(c + Vector2(-u * 0.25, u * 0.2), Vector2(u * 0.5, u * 0.65)), ink, false, w * 0.8)
		"gun":
			# A long gun from its side, its paint's swatch under it: a body, a barrel, a grip, a stock.
			var pts := PackedVector2Array([
				c + Vector2(-u * 0.95, -u * 0.32), c + Vector2(-u * 0.35, -u * 0.32), c + Vector2(-u * 0.3, -u * 0.45),
				c + Vector2(u * 0.45, -u * 0.45), c + Vector2(u * 0.45, -u * 0.2), c + Vector2(-u * 0.05, -u * 0.2),
				c + Vector2(-u * 0.2, u * 0.25), c + Vector2(-u * 0.42, u * 0.25), c + Vector2(-u * 0.32, -u * 0.12),
				c + Vector2(-u * 0.55, -u * 0.12), c + Vector2(-u * 0.95, u * 0.05), c + Vector2(-u * 0.95, -u * 0.32)])
			ci.draw_polyline(pts, ink, w, true)
			ci.draw_line(c + Vector2(u * 0.45, -u * 0.36), c + Vector2(u * 1.0, -u * 0.36), ink, w, true)
			ci.draw_line(c + Vector2(u * 0.05, -u * 0.2), c + Vector2(u * 0.15, u * 0.3), ink, w * 0.9, true)
			ci.draw_rect(Rect2(c + Vector2(-u * 0.55, u * 0.55), Vector2(u * 1.1, u * 0.28)), ink, false, w * 0.8)
		"chute":
			# A square parachute: the canopy's arch over its cells, the lines down to a rider.
			var arch := PackedVector2Array()
			for k in 13:
				var a := PI + PI * k / 12.0
				arch.append(c + Vector2(cos(a) * u * 0.95, sin(a) * u * 0.5 - u * 0.25))
			ci.draw_polyline(arch, ink, w, true)
			ci.draw_line(c + Vector2(-u * 0.95, -u * 0.25), c + Vector2(u * 0.95, -u * 0.25), ink, w, true)
			for k in 3:
				var x := -u * 0.32 + u * 0.32 * k
				ci.draw_line(c + Vector2(x, -u * 0.25), c + Vector2(x * 1.08, -u * 0.6 - u * 0.12 * (1 - absi(k - 1))), ink, w * 0.6, true)
			var hold := c + Vector2(0, u * 0.6)
			for x: float in [-0.95, -0.4, 0.4, 0.95]:
				ci.draw_line(c + Vector2(u * x, -u * 0.25), hold, ink, w * 0.55, true)
			ci.draw_circle(hold + Vector2(0, u * 0.12), u * 0.14, ink, false, w * 0.8, true)
		"elite":
			# Elite (the store's coin): a thin chevron badge, a small star over its two chevrons.
			var badge := PackedVector2Array([c + Vector2(0, -u * 0.98), c + Vector2(u * 0.72, -u * 0.62),
				c + Vector2(u * 0.72, u * 0.2), c + Vector2(0, u * 0.98), c + Vector2(-u * 0.72, u * 0.2),
				c + Vector2(-u * 0.72, -u * 0.62), c + Vector2(0, -u * 0.98)])
			ci.draw_polyline(badge, ink, w, true)
			for dy: float in [0.12, 0.44]:
				ci.draw_polyline(PackedVector2Array([c + Vector2(-u * 0.42, u * (dy - 0.1)), c + Vector2(0, u * (dy + 0.14)),
					c + Vector2(u * 0.42, u * (dy - 0.1))]), ink, w * 0.85, true)
			var st := PackedVector2Array()
			for k in 11:
				var a := -PI * 0.5 + k * PI / 5.0
				st.append(c + Vector2(cos(a), sin(a)) * u * (0.28 if k % 2 == 0 else 0.12) + Vector2(0, -u * 0.38))
			ci.draw_polyline(st, ink, w * 0.7, true)
		"star":
			var pts := PackedVector2Array()
			for k in 11:
				var a := -PI * 0.5 + k * PI / 5.0
				var r := u * (0.95 if k % 2 == 0 else 0.42)
				pts.append(c + Vector2(cos(a), sin(a)) * r + Vector2(0, u * 0.08))
			ci.draw_polyline(pts, ink, w, true)
