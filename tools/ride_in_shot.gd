extends SceneTree
## Another player getting into a car's seat, from the side (NetPlayer: from where they stood to the
## seat over RIDE_SHIFT_TIME, not appearing there): standing, then 0.1, 0.25 and 0.5 s after getting in.
## (A stand-in for the car: a node where the seat is; the body moved there at once, as the server does.)
##   godot --path . --resolution 960x540 --script res://tools/ride_in_shot.gd -- <out.png>


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := OS.get_cmdline_user_args()[0]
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
	var seat := Node3D.new()
	world.add_child(seat)
	seat.position = Vector3(-1.2, 0.6, 0.0)
	var p: Node = load("res://scenes/range/net_player.gd").new()
	p.setup(51, BalanceConfig.new(), load("res://data/weapons/rifle.tres"), false)
	world.add_child(p)
	p.set_physics_process(false)
	p.yaw = 0.0
	p.global_position = Vector3(0.6, 0.0, 0.0)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.current = true
	cam.fov = 50
	cam.position = Vector3(-0.3, 1.2, 4.2)
	cam.look_at(Vector3(-0.3, 0.8, 0.0))
	for i in 40:
		await process_frame
	var shots: Array[Image] = []
	await RenderingServer.frame_post_draw
	shots.append(root.get_texture().get_image())
	p.vehicle_node = seat
	p.in_vehicle = 1
	p.seat = 1
	p.global_position = seat.global_position
	var t0 := Time.get_ticks_msec()
	for at_s in [0.1, 0.25, 0.5]:
		while Time.get_ticks_msec() - t0 < int(at_s * 1000.0):
			await process_frame
		# (This machine draws slowly: each picture holds the shift at its moment.)
		p._ride_at = Time.get_ticks_msec() - int(at_s * 1000.0)
		await process_frame
		await RenderingServer.frame_post_draw
		shots.append(root.get_texture().get_image())
	var w := shots[0].get_width() / 2
	var h := shots[0].get_height()
	var sheet := Image.create(w * shots.size(), h, false, shots[0].get_format())
	for k in shots.size():
		sheet.blit_rect(shots[k], Rect2i(w / 2, 0, w, h), Vector2i(w * k, 0))
	sheet.save_png(out)
	quit()
