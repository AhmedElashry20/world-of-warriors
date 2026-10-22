extends SceneTree
## Other players as you see them in each stance: standing, crouching, prone, leaning left and
## right, side by side, from the front and the side, to check the models against the hitboxes.
##   godot --path . --resolution 1280x720 --script res://tools/stance_preview.gd -- <out_dir>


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
	env.environment.ambient_light_energy = 0.7
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-50), deg_to_rad(30), 0)
	sun.shadow_enabled = true
	world.add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	floor_mesh.mesh.size = Vector2(30, 30)
	world.add_child(floor_mesh)
	# [stance, lean]
	var poses := [[FpsMovement.STAND, 0.0], [FpsMovement.CROUCH, 0.0], [FpsMovement.PRONE, 0.0], [FpsMovement.STAND, -1.0], [FpsMovement.STAND, 1.0]]
	for i in poses.size():
		var p: Node = load("res://scenes/range/net_player.gd").new()
		p.setup(10 + i, BalanceConfig.new(), load("res://data/weapons/rifle.tres"), false)
		world.add_child(p)
		p.global_position = Vector3((i - 2) * 2.2, 0, 0)
		p.set_stance(poses[i][0])
		p.lean = poses[i][1]
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.current = true
	for view: Array in [["front", Vector3(0, 1.4, -7.5)], ["side", Vector3(9, 1.6, -1.5)]]:
		cam.position = view[1]
		cam.look_at(Vector3(0, 0.7, 0))
		for i in 90:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("stances_%s.png" % view[0]))
	quit()
