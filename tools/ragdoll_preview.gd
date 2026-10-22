extends SceneTree
## Three soldiers killed on flat ground (shot from the front, from the side, running), photographed
## from the side while they fall, to check the ragdoll joints and limits.
##   godot --path . --resolution 1280x720 --script res://tools/ragdoll_preview.gd -- <out_dir>

const TIMES := [0.0, 0.25, 0.6, 1.2, 2.5]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://"
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("b9a88c")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("c9c4bb")
	env.environment.ambient_light_energy = 0.6
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-45), deg_to_rad(30), 0)
	sun.shadow_enabled = true
	world.add_child(sun)
	var ground := StaticBody3D.new()
	var col := CollisionShape3D.new()
	col.shape = WorldBoundaryShape3D.new()
	ground.add_child(col)
	var plane := MeshInstance3D.new()
	plane.mesh = PlaneMesh.new()
	plane.mesh.size = Vector2(40, 40)
	ground.add_child(plane)
	world.add_child(ground)
	# [x, velocity, push]: shot from the front, shot from its left, shot while running forward.
	var cases := [[-2.5, Vector3.ZERO, Vector3(0, 0, 3)], [0.0, Vector3.ZERO, Vector3(3, 0, 0)], [2.5, Vector3(0, 0, -5), Vector3(0, 0, 2)]]
	var men: Array[SoldierModel] = []
	for c: Array in cases:
		var m := SoldierModel.new()
		m.position = Vector3(c[0], 0, 0)
		world.add_child(m)
		men.append(m)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.position = Vector3(0, 2.6, 4.2)
	cam.look_at(Vector3(0, 0.3, -0.6))
	cam.current = true
	for i in 20:
		for m in men:
			m.animate(1.0 if m == men[2] else 0.0, 0.0, 0.0)
		await process_frame
	for k in cases.size():
		men[k].die(cases[k][1], cases[k][2])
	var t0 := Time.get_ticks_msec()
	for k in TIMES.size():
		while (Time.get_ticks_msec() - t0) / 1000.0 < TIMES[k]:
			await physics_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("ragdoll_%d.png" % k))
	quit()
