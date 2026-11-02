extends SceneTree
## Pushing a door open: the first-person view at moments through the push (NetPlayer.door_push),
## and another player pushing one, from the side:
##   godot --path . --resolution 960x540 --script res://tools/door_preview.gd -- <out_dir>
## Writes door_fp_<i>.png and door_tp_<i>.png (i = 0..3).

const TIMES := [0.0, 0.12, 0.3, 0.5]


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
	env.environment.background_color = Color("a9b8c8")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("c9c4bc")
	env.environment.ambient_light_energy = 0.6
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-50), deg_to_rad(-30), 0)
	world.add_child(sun)
	# A door ahead: 0.9 m wide, 2 m high, 0.6 m in front.
	var door := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.9, 2.0, 0.05)
	door.mesh = bm
	door.position = Vector3(0, 1.0, -0.6)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("8a6a48")
	door.material_override = m
	world.add_child(door)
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
	for f in 20:
		vm.update_pose(player, 1.0 / 60.0)
		await process_frame
	var now := Time.get_ticks_msec()
	for i in TIMES.size():
		player.door_push_at = Time.get_ticks_msec() - int(float(TIMES[i]) * 1000.0)
		for f in 3:
			vm.update_pose(player, 1.0 / 60.0)
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("door_fp_%d.png" % i))
	vm.visible = false
	# Third person: a soldier at the door, from the side.
	var model: Node3D = load("res://scenes/range/soldier_model.gd").new()
	world.add_child(model)
	model.position = Vector3(0, 0, 0.3)
	cam.position = Vector3(1.9, 1.3, -0.1)
	cam.look_at(Vector3(0, 1.1, -0.1))
	for i in TIMES.size():
		var t: float = TIMES[i]
		for f in 3:
			model.set_brace(player.door_push(t), player.door_reach(model.position, Vector3(0, 1.05, -0.6)))
			model.animate(0.0, 0.0, 0.0, 0.0, 0.0)
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("door_tp_%d.png" % i))
	quit()
