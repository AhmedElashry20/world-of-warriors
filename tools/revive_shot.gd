extends SceneTree
## A teammate reviving a knocked one, as a third player sees the two bodies (both NetPlayers, the
## real body pipeline): the knocked one lying, the reviver kneeling over them (reviving_at kept fresh
## as Range._note_revivers does while the revive goes up), from the side:
##   godot --path . --resolution 960x540 --script res://tools/revive_shot.gd -- <out.png> [side]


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
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	floor_mesh.mesh.size = Vector2(30, 30)
	world.add_child(floor_mesh)
	var down: Node = load("res://scenes/range/net_player.gd").new()
	down.setup(11, BalanceConfig.new(), load("res://data/weapons/rifle.tres"), false)
	world.add_child(down)
	down.global_position = Vector3(0.0, 0.0, 0.0)
	down.yaw = PI * 0.5
	var helper: Node = load("res://scenes/range/net_player.gd").new()
	helper.setup(12, BalanceConfig.new(), load("res://data/weapons/rifle.tres"), false)
	world.add_child(helper)
	# Beside the knocked one's chest, facing it.
	helper.global_position = Vector3(0.1, 0.0, -0.8)
	# (Looking off elsewhere: the body turns to the teammate itself.)
	helper.yaw = 0.0
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.current = true
	cam.fov = 45
	cam.position = Vector3(-0.6, 1.4, 3.0)
	cam.look_at(Vector3(0.0, 0.4, -0.4))
	# ("side" after the file: from the reviver's side, the kneel plain to see.)
	if OS.get_cmdline_user_args().size() > 1 and OS.get_cmdline_user_args()[1] == "side":
		cam.position = Vector3(2.4, 1.0, 1.4)
		cam.look_at(Vector3(0.0, 0.4, -0.5))
	for i in 30:
		await process_frame
	down.set_stance(FpsMovement.PRONE)
	down.knocked = true
	for i in 90:
		helper.reviving_spot = down.global_position
		helper.reviving_at = Time.get_ticks_msec()
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out)
	quit()
