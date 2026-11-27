extends SceneTree
## The falcon close up, for checking its shape (FalconModel): three frames side by side, wings up
## in a beat, wings down, and soaring banked round the circle, seen from below and a little behind.
##   godot --path . --script res://tools/falcon_preview.gd -- out.png


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "/tmp/falcon_preview.png"
	var frames: Array[Image] = []
	for pose: Array in [[0.054, false], [0.163, false], [8.0, true]]:
		var vp := SubViewport.new()
		vp.size = Vector2i(420, 320)
		vp.own_world_3d = true
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var env := WorldEnvironment.new()
		env.environment = Environment.new()
		env.environment.background_mode = Environment.BG_COLOR
		env.environment.background_color = Color(0.45, 0.62, 0.85)
		env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.environment.ambient_light_color = Color(0.55, 0.6, 0.7)
		vp.add_child(env)
		var sun := DirectionalLight3D.new()
		sun.rotation = Vector3(-0.9, 0.6, 0.0)
		vp.add_child(sun)
		var bird := FalconSim.new()
		bird.from = Vector3(0, 0, 30)
		bird.target = Vector3(0, -28, 0)
		var model := FalconModel.new(bird)
		vp.add_child(model)
		var t: float = pose[0]
		if pose[1]:
			t = bird.out_time() + 2.0
			model.place(t - 0.1, 0.0)
			for i in 30:
				model.place(t, 0.1)
		else:
			model.place(t, 0.0)
		model.position = Vector3.ZERO
		var cam := Camera3D.new()
		cam.fov = 40.0
		vp.add_child(cam)
		cam.look_at_from_position(model.global_transform * Vector3(0.9, -1.5, 0.7), model.global_position)
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		frames.append(vp.get_texture().get_image())
	var img := Image.create(420 * 3, 320, false, frames[0].get_format())
	for i in 3:
		img.blit_rect(frames[i], Rect2i(0, 0, 420, 320), Vector2i(420 * i, 0))
	img.save_png(out)
	print("PREVIEW %s" % out)
	quit()
