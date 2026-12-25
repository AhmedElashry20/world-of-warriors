class_name RewardUI
extends RefCounted
## The small parts the store, the challenges, the season and the level-up card share: a star and
## its count, a look's picture, a bar with its numbers. Drawn here, no files of their own.

const GOLD := Color("e0b35a")
const STAR := Color("ffd36b")
const ELITE := Color("b9a2ff")
const DONE := Color("8fd19e")


## A warrior star, `px` high (elite's diamond with `elite`).
static func star(px := 18.0, elite := false) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(px, px)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void: draw_star(c, c.size * 0.5, minf(c.size.x, c.size.y) * 0.5, ELITE if elite else STAR, elite))
	return c


static func draw_star(ci: CanvasItem, at: Vector2, r: float, col: Color, elite := false) -> void:
	var pts := PackedVector2Array()
	if elite:
		pts = PackedVector2Array([at + Vector2(0, -r), at + Vector2(r * 0.72, 0), at + Vector2(0, r), at + Vector2(-r * 0.72, 0)])
	else:
		for i in 10:
			var a := -PI * 0.5 + TAU * i / 10.0
			pts.append(at + Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * 0.46))
	ci.draw_colored_polygon(pts, col)
	pts.append(pts[0])
	ci.draw_polyline(pts, col.darkened(0.35), 1.0, true)


## A count of stars: the star, then the number.
static func amount(n: int, variation: StringName = &"Body", col := STAR, plus := false, elite := false) -> HBoxContainer:
	var row := UIKit.hbox(5)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := UIKit.label(("+" if plus else "") + Loc.num(n), variation, false)
	l.add_theme_color_override("font_color", ELITE if elite else col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(star(17.0 if variation == &"Caption" else 21.0, elite))
	row.add_child(l)
	return row


## A look's picture `side` px square with round corners (its four colours where there is none);
## stars or elite: a big star over the same plate.
static func picture(rw: Dictionary, side: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(side, side)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.clip_contents = true
	var grant := String(rw.get("grant", ""))
	var tex := ShopPictures.of(grant) if grant != "" else null
	c.draw.connect(func() -> void:
		var r := Rect2(Vector2.ZERO, c.size)
		if tex:
			c.draw_texture_rect(tex, r, false)
		elif grant != "":
			var cols := ShopScreen.bands(grant)
			for k in 4:
				c.draw_rect(Rect2(r.size.x * k / 4.0, 0, r.size.x / 4.0 + 1.0, r.size.y), cols[k])
		else:
			c.draw_rect(r, Color("2a2f35"))
			draw_star(c, r.size * 0.5, r.size.y * 0.30, STAR if rw.has("stars") else ELITE, not rw.has("stars")))
	return c


## A bar with "have / need" over its end.
static func bar(have: int, need: int, col := GOLD, height := 9.0) -> ProgressBar:
	var b := UIKit.bar(col, height, float(maxi(need, 1)))
	b.value = float(mini(have, need))
	return b


## A dark glass plate (the wardrobe's), its corner and edge as given.
static func plate(edge := Color(1, 1, 1, 0.14), pad := 12, radius := 12, fill := Color(0.05, 0.06, 0.07, 0.86)) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = edge
	sb.set_border_width_all(1 if edge.a < 0.9 else 2)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	p.add_theme_stylebox_override("panel", sb)
	return p


## `text` with its digits in the language's own (Arabic: the numbers beside it are).
static func digits(text: String) -> String:
	return TranslationServer.format_number(text, "ar") if Loc.is_rtl() else text


## A label that wraps, at most `lines` lines.
static func wrapped(text: String, variation: StringName, lines := 2, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := UIKit.label(text, variation, false)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.max_lines_visible = lines
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.horizontal_alignment = align
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## A small gold dot with a number, for the corner of a button that has something ready to take.
static func mark(on: Control, n: int) -> void:
	var old := on.get_node_or_null(^"Mark")
	if old:
		old.name = "MarkGone"
		old.queue_free()
	if n <= 0:
		return
	var m := Control.new()
	m.name = "Mark"
	m.custom_minimum_size = Vector2(20, 20)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	m.offset_left = -18.0
	m.offset_right = 2.0
	m.offset_top = -4.0
	m.offset_bottom = 16.0
	m.draw.connect(func() -> void:
		m.draw_circle(Vector2(10, 10), 10.0, GOLD)
		var f := UITheme.font(true)
		m.draw_string(f, Vector2(0, 14.5), Loc.num(mini(n, 99)), HORIZONTAL_ALIGNMENT_CENTER, 20.0, 12, Color(0.1, 0.08, 0.03)))
	on.add_child(m)
