extends Node
## Bakes the lobby's round icons (RoundIcon.paint and paint_ring) into one sheet,
## assets/ui/icons/round_icons.png, cells as RoundIcon.cell() places them. Run with a renderer:
##   xvfb-run -a -s "-screen 0 1600x720x24" godot --path . --resolution 1600x720 --rendering-driver opengl3 \
##       -- --wow-menu-shots=/tmp/x --wow-bake-icons
## It waits for the menu (drawn there, 1:1 at 720 high), draws the sheet over black and then over
## white, and takes the alpha from the difference (a transparent SubViewport came back empty).


func _ready() -> void:
	_bake.call_deferred()


func _bake() -> void:
	var menu: Node = null
	while menu == null or not menu.has_method("_show_range"):
		await get_tree().process_frame
		menu = get_tree().current_scene
	await get_tree().create_timer(0.5).timeout
	var px := RoundIcon.CELL_PX
	var cols := RoundIcon.ATLAS_COLUMNS
	var rows := ceili(RoundIcon.CELLS.size() / float(cols))
	var size := Vector2i(px * cols, px * rows)
	var layer := CanvasLayer.new()
	layer.layer = 200
	menu.add_child(layer)
	var bg := ColorRect.new()
	# (Left to right: in Arabic the game mirrors a lone Control's place across the window.)
	bg.layout_direction = Control.LAYOUT_DIRECTION_LTR
	bg.size = Vector2(4000, 2000)
	bg.position = Vector2(-100, -100)
	layer.add_child(bg)
	var sheet := Control.new()
	sheet.layout_direction = Control.LAYOUT_DIRECTION_LTR
	sheet.size = Vector2(size)
	sheet.draw.connect(func() -> void: _paint(sheet))
	layer.add_child(sheet)
	var shots: Array[Image] = []
	for back: Color in [Color.BLACK, Color.WHITE]:
		bg.color = back
		sheet.queue_redraw()
		await get_tree().create_timer(0.4).timeout
		await RenderingServer.frame_post_draw
		shots.append(get_viewport().get_texture().get_image().get_region(Rect2i(Vector2i.ZERO, size)))
	var out := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	for y in size.y:
		for x in size.x:
			var b := shots[0].get_pixel(x, y)
			var wh := shots[1].get_pixel(x, y)
			var a := clampf(1.0 - (wh.r - b.r + wh.g - b.g + wh.b - b.b) / 3.0, 0.0, 1.0)
			out.set_pixel(x, y, Color(minf(b.r / a, 1.0), minf(b.g / a, 1.0), minf(b.b / a, 1.0), a) if a > 0.004 else Color(0, 0, 0, 0))
	var err := out.save_png(ProjectSettings.globalize_path(RoundIcon.ATLAS_PATH))
	print("BAKED %s %dx%d err=%d" % [RoundIcon.ATLAS_PATH, size.x, size.y, err])
	get_tree().quit(0 if err == OK else 1)


func _paint(ci: Control) -> void:
	var px := float(RoundIcon.CELL_PX)
	var k := px / RoundIcon.SIZE
	for name: String in RoundIcon.CELLS:
		var c := RoundIcon.cell(name).get_center()
		var rad := px * 0.5 - 1.5 * k
		if name == "ring" or name == "ring_gold":
			# Drawn as hovered; RoundIcon fades it when not.
			RoundIcon.paint_ring(ci, c, rad, true, name == "ring_gold", k)
		else:
			RoundIcon.paint(ci, name, c, rad * 0.5, Color.WHITE, 2.0 * k)
