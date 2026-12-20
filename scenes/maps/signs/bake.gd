extends SceneTree
## Offline artwork generator. Run from the project root on a graphical display:
## godot --path . --script res://scenes/maps/signs/bake.gd
const Catalog = preload("res://scenes/maps/signs/catalog.gd")
const OUTPUT := "res://assets/ui/street/signs/fascias_%d.webp"


class Artwork extends Node2D:
	var bold: Font = load("res://assets/fonts/IBMPlexSansArabic-Bold.ttf")
	var regular: Font = load("res://assets/fonts/IBMPlexSansArabic-Regular.ttf")

	func _draw() -> void:
		for kind in Catalog.TRADES.size():
			for layout in 3:
				draw_set_transform(Vector2(layout * 682 + 1, kind * 170 + 4))
				_board(kind, layout)

	func _label(value: String, font: Font, center: float, y: float, width: int, size: int, ink: Color) -> void:
		while size > 24 and font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width - 8:
			size -= 1
		draw_string(font, Vector2(center - width * 0.5, y), value, HORIZONTAL_ALIGNMENT_CENTER,
				width, size, ink, TextServer.JUSTIFICATION_NONE, TextServer.DIRECTION_RTL)

	func _board(kind: int, layout: int) -> void:
		var row: Array = Catalog.TRADES[kind]
		var index := kind * 3 + layout
		var old := Catalog.aged(index)
		var paint := Color(row[2])
		paint.s *= 0.70 if old else (0.82 if layout == 2 else 0.90)
		if old:
			paint = paint.lerp(Color("e9cd9a"), 0.12)
		var ink := Color(row[3])
		var trim := Color(row[4])
		var dark := Color("20232b")
		var rim: Color = [Color("c8c6b9"), dark, trim][layout]
		draw_rect(Rect2(0, 0, 682, 170), dark)
		draw_rect(Rect2(3, 3, 676, 164), rim)
		draw_rect(Rect2(6, 6, 670, 158), rim.darkened(0.26))
		draw_rect(Rect2(10, 10, 662, 150), paint)
		draw_line(Vector2(10, 11), Vector2(672, 11), Color(0, 0, 0, 0.4), 3)
		var center := 420.0
		var emblem := Vector2(94, 85)
		var accent := trim
		var paper := paint
		var span := 458
		match layout:
			0:
				draw_circle(emblem, 62, trim, false, 3, true)
				draw_circle(emblem, 55, ink, false, 1.6, true)
				draw_line(Vector2(176, 31), Vector2(176, 139), trim, 2)
			1:
				center = 269.0
				span = 476
				emblem.x = 597
				draw_colored_polygon(PackedVector2Array([Vector2(508, 160), Vector2(541, 10), Vector2(672, 10), Vector2(672, 160)]), trim)
				draw_line(Vector2(528, 11), Vector2(495, 159), ink, 3, true)
				draw_rect(Rect2(11, 113, 496, 37), Color(0, 0, 0, 0.16))
				accent = paint
				paper = trim
			2:
				emblem.x = 87
				center = 390.0
				span = 445
				draw_rect(Rect2(22, 20, 637, 130), trim, false, 2)
				for j in [-1, 0, 1]:
					var dot := Vector2(640, 85 + j * 24)
					draw_line(dot - Vector2(3, 3), dot + Vector2(3, 3), ink, 7, true)
		_icon(kind, emblem, accent, paper)
		_label(row[5 + layout], bold, center, 98, span, 83 if layout == 0 else 78, ink)
		_label(row[1], regular, center, 139, 264, 30, trim)
		if layout != 1:
			for side in [-1, 1]:
				var start := Vector2(center + 128 * side, 130)
				draw_line(start, start + Vector2(side * 70, 0), trim, 2)
				draw_circle(start, 4, trim)
		_weather(index, old)

	func _weather(index: int, old: bool) -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = 8603 + index
		for i in (95 if old else 24):
			var x := rng.randf_range(13, 667)
			var length := rng.randf_range(10, 134 if old else 51)
			draw_line(Vector2(x, 11), Vector2(x - 0.6, length), Color(0.23, 0.13, 0.04, 0.08), rng.randf_range(1, 3))
		for j in 7:
			draw_line(Vector2(10, 12 + j), Vector2(672, 12 + j), Color(0.69, 0.48, 0.30, 0.17 - j * 0.02), 1)
		for x in [18, 664]:
			for y in [16, 154]:
				var pin := Vector2(x, y)
				if old:
					draw_circle(pin + Vector2.DOWN * 2, 6, Color("9a4c29ad"), true, -1, true)
					if y == 16:
						draw_line(pin, pin + Vector2(1, 28), Color("9a4c2966"), 2)
				draw_circle(pin, 4.5, Color("292326"), true, -1, true)
				draw_circle(pin - Vector2.ONE, 2.6, Color("e2d8bf"), true, -1, true)
				draw_line(pin - Vector2.ONE * 2, pin + Vector2.ONE, Color("625b53"), 1.2)

	func _icon(kind: int, c: Vector2, color: Color, paper: Color) -> void:
		match kind:
			0:
				_line(c, [-36,-8, -28,26, 28,26, 36,-8, -38,-8], color)
				for signum in [-1, 1]:
					_line(c, [signum*24,-10, signum*8,-31], color)
				for dx in [-13, 0, 13]:
					_line(c, [dx,-1, dx,17], color, 4)
			1:
				draw_arc(c + Vector2.DOWN * 13, 32, PI, TAU, 30, color, 6, true)
				draw_circle(c + Vector2.UP * 27, 5, color)
				_line(c, [-42,14, 42,14], color)
				_line(c, [-35,24, 35,24], color, 4)
			2:
				draw_circle(c, 37, color, true, -1, true)
				draw_circle(c + Vector2(12,-7), 32, paper, true, -1, true)
				_line(c, [2,-4, 14,8, 26,-4, 14,-16, 2,-4], color, 6)
			3:
				draw_rect(Rect2(c - Vector2(25, 37), Vector2(50, 74)), color, false, 5)
				_line(c, [-12,-28, 12,-28], color, 4)
				_line(c, [7,-18, -9,1, 6,1, -6,18], color, 5)
				draw_circle(c + Vector2.DOWN * 28, 3, color)
			4:
				draw_arc(c + Vector2(-5, 3), 25, -0.2, 5.8, 40, color, 4, true)
				_line(c, [-26,34, 24,-31, 33,-34, 30,-24, -26,34], color, 4)
				_line(c, [23,-24, 37,-16, 40,3, 31,15], color, 3)
			5:
				_line(c, [-33,1, 33,1, 21,25, -21,25, -33,1], color)
				_line(c, [2,-5, 26,-32], color, 10)
				_line(c, [-26,33, 26,33], color, 4)
				for dot: Vector2 in [Vector2(-23,-17),Vector2(-11,-9),Vector2(-14,-24)]:
					draw_circle(c + dot, 3, color)
			6:
				for d in [-1, 1]:
					draw_circle(c + Vector2(-23, d*21), 11, color, false, 5, true)
					_line(c, [-14,d*15, 34,-d*26], color)
				draw_circle(c, 5, paper)
			7:
				draw_arc(c + Vector2.DOWN * 12, 34, PI, TAU, 40, color, 6, true)
				_line(c, [-34,11, -30,25, 30,25, 34,11], color)
				for dx in [-17, 0, 17]:
					_line(c, [dx-3,-8, dx+3,6], color, 4)
			8:
				_line(c, [-39,-10, -21,-31, 21,-31, 39,-10, 0,32, -39,-10, 39,-10], color, 4)
				_line(c, [-8,-31, -17,-10, 0,32, 17,-10, 8,-31], color, 4)
			9:
				_line(c, [-36,-13, 30,-13, 13,-30], color)
				_line(c, [36,13, -30,13, -13,30], color)
			10:
				draw_circle(c, 35, color, false, 5, true)
				for i in 8:
					var axis := Vector2.RIGHT.rotated(i * PI / 4.0)
					draw_line(c + axis * 6, c + axis * 26, color, 4, true)
			11:
				_line(c, [-33,-6, 22,-6, 14,22, -23,22, -33,-6], color, 5)
				draw_arc(c + Vector2(22, 4), 10, -PI/2, PI/2, 18, color, 4, true)
				_line(c, [-40,30, 35,30], color, 4)
				for dx in [-12, 4]:
					_line(c, [dx,-14, dx-3,-23, dx+2,-34], color, 4)

	func _line(c: Vector2, coords: Array, ink: Color, width := 6.0) -> void:
		var points := PackedVector2Array()
		for i in range(0, coords.size(), 2):
			points.append(c + Vector2(coords[i], coords[i+1]))
		draw_polyline(points, ink, width, true)


func _initialize() -> void:
	_bake.call_deferred()


func _bake() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("A graphical renderer is required to bake signs")
		quit(1)
		return
	var vp := SubViewport.new()
	vp.size = Vector2i(2048, 2048)
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	root.add_child(vp)
	vp.add_child(Artwork.new())
	await RenderingServer.frame_post_draw
	var image := vp.get_texture().get_image()
	vp.queue_free()
	if image == null or image.is_empty():
		quit(1)
		return
	image.convert(Image.FORMAT_RGB8)
	for size in [2048, 1024]:
		if size == 1024:
			image.resize(size, size, Image.INTERPOLATE_LANCZOS)
		if image.save_webp(OUTPUT % size, false) != OK:
			quit(1)
			return
		print("Saved ", OUTPUT % size)
	quit()
