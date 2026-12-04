extends SceneTree
## Another player dropping from a height and landing, from the side (NetPlayer.land_crush): frames just
## before touching down and 0.1, 0.25, 0.5, 0.9, 1.4 s after:
##   godot --path . --resolution 960x540 --script res://tools/land_shot.gd -- <out.png> [height] [run m/s]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	var height := float(args[1]) if args.size() > 1 else 3.0
	var run := float(args[2]) if args.size() > 2 else 0.0
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("b9a88c")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("c9c4bb")
	env.environment.ambient_light_energy = 0.7
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-50), deg_to_rad(30), 0)
	world.add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	floor_mesh.mesh.size = Vector2(30, 30)
	world.add_child(floor_mesh)
	var p: Node = load("res://scenes/range/net_player.gd").new()
	p.setup(21, BalanceConfig.new(), load("res://data/weapons/rifle.tres"), false)
	world.add_child(p)
	p.yaw = PI * 0.5
	p.global_position = Vector3(0, height, 0)
	# (Moved by hand here, as interpolation moves a remote body; no physics of its own.)
	p.set_physics_process(false)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.current = true
	cam.fov = 45
	cam.position = Vector3(0.0, 1.0, 4.2)
	cam.look_at(Vector3(0.0, 0.85, 0.0))
	for i in 30:
		p.grounded = false
		await process_frame
	# Falling under gravity until the ground, then standing.
	var vy := 0.0
	var shots: Array[Image] = []
	var y := height
	# (By the real time between frames: this machine draws slowly, and the body's own measure of the
	# fall is by its frames' times.)
	var was := Time.get_ticks_msec()
	while y > 0.0:
		await process_frame
		var step := float(Time.get_ticks_msec() - was) / 1000.0
		was = Time.get_ticks_msec()
		vy -= 9.8 * step
		y = maxf(y + vy * step, 0.0)
		p.global_position = Vector3(0, y, 0)
		# (Running: the body takes its speed from its own motion, so its last place is set behind it.)
		p._last_pos = p.global_position + Vector3(run * step, 0.0, 0.0)
		p.grounded = y <= 0.0
		if y > 0.0 and y < 0.35 and shots.is_empty():
			await RenderingServer.frame_post_draw
			shots.append(root.get_texture().get_image())
	var t0 := Time.get_ticks_msec()
	var last := t0
	for at in [0.1, 0.25, 0.5, 0.9, 1.4]:
		while Time.get_ticks_msec() - t0 < int(at * 1000.0):
			await process_frame
			# (Still running on, as a body that landed at a run.)
			var now := Time.get_ticks_msec()
			if at < 0.9:
				p._last_pos = p.global_position + Vector3(run * float(now - last) / 1000.0, 0.0, 0.0)
			last = now
		await RenderingServer.frame_post_draw
		shots.append(root.get_texture().get_image())
	print("LAND fell at %.1f m/s, crush %.2f, fall_seen %.2f" % [-vy, p._land_amount, p._fall_seen])
	var w := shots[0].get_width() / 3
	var h := shots[0].get_height()
	var sheet := Image.create(w * shots.size(), h, false, shots[0].get_format())
	for k in shots.size():
		sheet.blit_rect(shots[k], Rect2i(w, 0, w, h), Vector2i(w * k, 0))
	sheet.save_png(out)
	quit()
