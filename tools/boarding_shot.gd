extends Node
## The squad boarding the transport (BoardingScene), for the owner's look and its numbers:
##   godot --path . --resolution 1280x720 -- --wow-boarding-shots=<dir>
## boarding_<n>.png at moments through it, and its draw calls, primitives and frame time.

const MOMENTS := [0.6, 2.0, 3.4, 4.6, 5.7]

var _dir := ""


func _ready() -> void:
	_dir = String(GameState.cli.get("boarding-shots", ""))
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	# (Over whatever the boot put up: its own full-screen layer.)
	var layer := CanvasLayer.new()
	layer.layer = 50
	get_tree().root.add_child(layer)
	var b := BoardingScene.new()
	b.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(b)
	b.start([{}, {}, {}, {}])
	b.set_process(false)
	var rs := RenderingServer
	var ms: Array[float] = []
	var t := 0.0
	var shot := 0
	while t < BoardingScene.DURATION and shot < MOMENTS.size():
		var dt := 1.0 / 30.0
		t += dt
		b._process(dt)
		var t0 := Time.get_ticks_usec()
		await RenderingServer.frame_post_draw
		ms.append((Time.get_ticks_usec() - t0) / 1000.0)
		if t >= MOMENTS[shot]:
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			img.save_png(_dir.path_join("boarding_%d.png" % shot))
			print("BOARDING t %.1f draws %d prims %d" % [t, rs.get_rendering_info(rs.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				rs.get_rendering_info(rs.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
			shot += 1
	ms.sort()
	print("BOARDING frame ms median %.1f worst %.1f (software GL in the cloud: for comparison only)" % [ms[ms.size() / 2], ms[-1]])
	print("BOARDING DONE")
	get_tree().quit()
