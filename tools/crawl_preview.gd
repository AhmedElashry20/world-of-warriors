extends SceneTree
## Crawling in the first person (lying, moving ahead), at moments through a pull:
##   godot --path . --resolution 960x540 --script res://tools/crawl_preview.gd -- <out_dir>
## Writes crawl_0.png lying still and crawl_1..5.png crawling at 1.2 m/s (about a sixth of a pull apart).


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
	env.environment.background_color = Color("b9a88e")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("c9c4bc")
	env.environment.ambient_light_energy = 0.6
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-50), deg_to_rad(-30), 0)
	world.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 75
	cam.near = 0.03
	world.add_child(cam)
	cam.current = true
	cam.position = Vector3(0, 1.6, 0)
	var player: Node = load("res://scenes/range/net_player.gd").new()
	player.setup(91, BalanceConfig.new(), load("res://data/weapons/rifle.tres"), false)
	world.add_child(player)
	player.global_position = Vector3(0, -50, 0)
	var vm: Node3D = load("res://scenes/range/viewmodel.gd").new()
	cam.add_child(vm)
	await process_frame
	player.prone = true
	player.prone_view = 1.0
	player.grounded = true
	# Still first, then crawling ahead at a crawl's pace, a frame every fifth of a pull.
	player.velocity = Vector3.ZERO
	for f in 30:
		vm.update_pose(player, 1.0 / 60.0)
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join("crawl_0.png"))
	player.velocity = Vector3(0, 0, -1.2)
	for i in range(1, 6):
		for f in 7:
			vm.update_pose(player, 1.0 / 60.0)
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("crawl_%d.png" % i))
	quit()
