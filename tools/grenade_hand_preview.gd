extends SceneTree
## A grenade in the first person: held cooking, then thrown, at moments through it:
##   godot --path . --resolution 960x540 --script res://tools/grenade_hand_preview.gd -- <out_dir> [before]
## Writes nade_<i>.png: 0 aimed at nothing (the rifle), 1 cooking, 2..4 through the throw
## (Loadout.THROW_RECOVER 0.1, 0.25 and 0.4 s in).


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
	var states := [[0.0, 0.0], [0.5, 0.0], [0.0, 0.45 - 0.1], [0.0, 0.45 - 0.25], [0.0, 0.45 - 0.4]]
	for i in states.size():
		player.loadout.cook = states[i][0]
		player.loadout.throw_left = states[i][1]
		for f in 40:
			vm.update_pose(player, 1.0 / 60.0)
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("nade_%d.png" % i))
	quit()
