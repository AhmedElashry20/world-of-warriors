extends SceneTree
## The camel close up, for checking its shape (CamelModel): from the side, three-quarters front,
## and mid-stride, on sand under a noon sun.
##   godot --path . --script res://tools/camel_preview.gd -- out.png


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "/tmp/camel_preview.png"
	var frames: Array[Image] = []
	for view: Array in [[Vector3(6.5, 1.6, 0.0), 0.0], [Vector3(4.0, 2.2, -5.0), 0.0], [Vector3(6.5, 1.6, 0.0), 0.55]]:
		var vp := SubViewport.new()
		vp.size = Vector2i(480, 360)
		vp.own_world_3d = true
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var env := WorldEnvironment.new()
		env.environment = Environment.new()
		env.environment.background_mode = Environment.BG_COLOR
		env.environment.background_color = Color(0.62, 0.74, 0.88)
		env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.environment.ambient_light_color = Color(0.62, 0.6, 0.58)
		env.environment.ambient_light_energy = 0.8
		vp.add_child(env)
		var sun := DirectionalLight3D.new()
		sun.rotation = Vector3(-0.9, 0.7, 0.0)
		sun.light_energy = 1.2
		sun.shadow_enabled = true
		vp.add_child(sun)
		var ground := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(30, 30)
		ground.mesh = pm
		var gm := StandardMaterial3D.new()
		gm.albedo_color = Color(0.83, 0.72, 0.55)
		ground.material_override = gm
		vp.add_child(ground)
		var camel := CamelModel.new()
		vp.add_child(camel)
		camel.walk(float(view[1]) * CaravanSim.SPEED / CamelModel.PACE)
		var cam := Camera3D.new()
		cam.fov = 45.0
		vp.add_child(cam)
		cam.look_at_from_position(view[0], Vector3(0, 1.3, -0.4))
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		frames.append(vp.get_texture().get_image())
	var img := Image.create(480 * 3, 360, false, frames[0].get_format())
	for i in 3:
		img.blit_rect(frames[i], Rect2i(0, 0, 480, 360), Vector2i(480 * i, 0))
	img.save_png(out)
	print("PREVIEW %s" % out)
	quit()
