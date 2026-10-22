extends SceneTree
## Renders a grenade blast on flat sand from 14 m, frame by frame, for checking the effect alone.
##   godot --path . --resolution 960x540 --script res://tools/explosion_preview.gd -- <out_dir>


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := OS.get_cmdline_user_args()[0]
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("6f95c8")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("d8d2c4")
	env.environment.ambient_light_energy = 0.6
	env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-50), deg_to_rad(-30), 0)
	world.add_child(sun)
	var ground := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 200)
	col.shape = box
	col.position.y = -0.5
	ground.add_child(col)
	var mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(200, 200)
	mi.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("b89a6e")
	mi.material_override = mat
	ground.add_child(mi)
	world.add_child(ground)
	var fx: Node3D = load("res://scenes/range/range_fx.gd").new()
	world.add_child(fx)
	var cam := Camera3D.new()
	cam.fov = 70
	world.add_child(cam)
	cam.position = Vector3(0, 1.6, 14)
	cam.look_at(Vector3(0, 1.0, 0))
	cam.current = true
	await process_frame
	# As the range does at spawn.
	await fx.warm_up(cam)
	for i in 5:
		await process_frame
	fx.explosion(Vector3(0, 0.05, 0))
	var t0 := Time.get_ticks_msec()
	for at in [0.03, 0.06, 0.12, 0.25, 0.5, 1.0, 2.0, 3.5]:
		while (Time.get_ticks_msec() - t0) / 1000.0 < at:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("blast_%04d.png" % int(at * 1000)))
	quit()
