extends SceneTree
## Five armed soldiers standing at ease side by side, for a look at their manners (SoldierModel.
## manner_for): the first picture each with his own, the second all alike (as before).
##   godot --path . --resolution 1280x720 --script res://tools/manner_lineup.gd -- <out_dir>


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://"
	for own in [true, false]:
		var world := Node3D.new()
		root.add_child(world)
		var env := WorldEnvironment.new()
		env.environment = Environment.new()
		env.environment.background_mode = Environment.BG_COLOR
		env.environment.background_color = Color("b9a88c")
		env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.environment.ambient_light_color = Color("c9c4bb")
		env.environment.ambient_light_energy = 0.6
		env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
		world.add_child(env)
		var sun := DirectionalLight3D.new()
		sun.rotation = Vector3(deg_to_rad(-40), deg_to_rad(200), 0)
		sun.shadow_enabled = true
		world.add_child(sun)
		var floor_mesh := MeshInstance3D.new()
		floor_mesh.mesh = PlaneMesh.new()
		(floor_mesh.mesh as PlaneMesh).size = Vector2(20, 20)
		world.add_child(floor_mesh)
		var cam := Camera3D.new()
		cam.fov = 34
		world.add_child(cam)
		cam.current = true
		cam.position = Vector3(-4.6, 1.5, -6.2)
		cam.look_at(Vector3(0, 1.0, 0))
		var men: Array[SoldierModel] = []
		for i in 5:
			var m := SoldierModel.new()
			if own:
				m.manner = SoldierModel.manner_for(i + 3)
			world.add_child(m)
			m.position = Vector3((i - 2) * 1.1, 0, 0)
			m.set_kit(2, 2, 1)
			m.set_weapon(0)
			men.append(m)
		for f in 45:
			for i in men.size():
				var m := men[i]
				if own:
					# Caught at different points of their glances round.
					m._glance_clock = float(m.manner["glance"]) * (i % 3) + SoldierModel.GLANCE_TIME * (0.3 + 0.12 * i)
				m.animate(0.0, 0.0, 0.0, 0.0, 0.0)
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("manner_%s.png" % ("own" if own else "alike")))
		if own:
			# And the middle one close up, face and kit.
			cam.position = Vector3(0.35, 1.6, -1.6)
			cam.look_at(Vector3(0, 1.45, 0))
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(out.path_join("manner_close.png"))
		world.queue_free()
		await process_frame
	quit()
