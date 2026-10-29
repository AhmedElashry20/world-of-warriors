extends SceneTree
## The two grenades side by side, built and real, for a look:
##   godot --path . --resolution 800x400 --script res://tools/grenade_preview.gd -- <out.png>


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var w := Node3D.new()
	root.add_child(w)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.7, 0.6, 0)
	w.add_child(sun)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.7, 0.68, 0.62)
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.6
	we.environment = env
	w.add_child(we)
	var x := -0.36
	for pair: Array in [["old", ""], ["frag", "frag"], ["smoke", "smoke"], ["flash", "flash"]]:
		var holder := Node3D.new()
		w.add_child(holder)
		holder.position = Vector3(x, 0, 0)
		if pair[1] == "":
			GrenadeModel.build(holder)
		else:
			GrenadeModel.build_kind(holder, pair[1])
		x += 0.24
	var cam := Camera3D.new()
	w.add_child(cam)
	cam.fov = 30
	cam.position = Vector3(0, 0.08, 0.75)
	cam.look_at(Vector3(0, 0, 0))
	for i in 5:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	quit()
