extends Node
## Draw calls of HUD parts alone, over the still main menu (no world moving, so the count holds):
##   xvfb-run godot --path . --resolution 1600x720 --rendering-driver opengl3 -- --wow-ui-part-cost
## Prints "UIPART <name>: dc N" for the touch buttons (the main ones, then with the extras), the
## performance box and the ping box.


var _layer: CanvasLayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_layer = CanvasLayer.new()
	_layer.layer = 120
	add_child(_layer)
	_run.call_deferred()


func _dc() -> float:
	for i in 10:
		await get_tree().process_frame
	var dc := 0.0
	for i in 30:
		await RenderingServer.frame_post_draw
		dc += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	return dc / 30.0


func _measure(label: String, node: Node) -> void:
	var base: float = await _dc()
	_layer.add_child(node)
	var with: float = await _dc()
	print("UIPART %s: dc %.0f" % [label, with - base])
	node.queue_free()
	await get_tree().process_frame


func _run() -> void:
	await get_tree().create_timer(2.0).timeout
	Settings.touch_more_buttons = false
	await _measure("touch buttons", TouchControls.new())
	Settings.touch_more_buttons = true
	var t := TouchControls.new()
	await _measure("touch buttons with the extras", t)
	var t2 := TouchControls.new()
	t2.lean = 1
	t2.crouching = true
	t2.holster = true
	await _measure("touch buttons with the extras, stances held", t2)
	Settings.perf_stats = true
	await _measure("performance box", HudPerf.new())
	Settings.ping_shown = true
	var p := HudPing.new()
	p.fake_ms = 45
	await _measure("ping box", p)
	get_tree().quit()
