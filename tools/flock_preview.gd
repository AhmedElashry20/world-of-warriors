extends SceneTree
## The pigeons (FlockView) by themselves on a plain ground, at moments of their flight:
##   xvfb-run godot --rendering-method gl_compatibility --path . --resolution 960x540 -s res://tools/flock_preview.gd -- <dir>


func _init() -> void:
	var dir := OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "user://"
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.45, 0.62, 0.85)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.7, 0.75, 0.85)
	env.environment.ambient_light_energy = 0.5
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, 40, 0)
	sun.shadow_enabled = true
	world.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	ground.mesh = plane
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.62, 0.52, 0.42)
	ground.material_override = m
	world.add_child(ground)
	var f := Flocks.new()
	f.add(Vector2.ZERO, 12.0)
	var view := FlockView.new()
	world.add_child(view)
	view.build(f, 2)
	var cam := Camera3D.new()
	world.add_child(cam)
	for v: Array in [["feed", 1000.0, Vector3(1.6, 0.7, 2.6), Vector3(0, 0.1, 0)], ["near", 1000.0, Vector3(0.4, 0.35, 1.7), Vector3(0, 0.1, 0.2)], ["up", 1.0, Vector3(0, 1.4, 5.5), Vector3(0, 1.3, 0)], ["up2", 2.2, Vector3(0, 1.4, 9.0), Vector3(0, 5.5, 0)],
			["air", 9.0, Vector3(0, 1.6, 14.0), Vector3(0, 11.0, 0)], ["down", 21.5, Vector3(0, 1.4, 9.0), Vector3(0, 4.0, 0)]]:
		cam.position = v[2]
		cam.look_at(v[3])
		f.since[0] = v[1]
		if v[1] < Flocks.UP:
			view.rise(0)
		view.step(f, sun)
		for i in 3:
			await process_frame
		root.get_texture().get_image().save_png(dir.path_join("flock_%s.png" % v[0]))
	quit()
