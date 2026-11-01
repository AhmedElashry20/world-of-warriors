extends SceneTree
## The first-person view through a weapon switch (the new weapon coming up over its equip_time,
## Loadout.equip_left), a strip of frames:
##   godot --path . --resolution 960x540 --script res://tools/switch_preview.gd -- <out_dir> [pistol]
## Writes switch_<i>.png (i = 0..STEPS-1) and prints the weapon's place in the view at each.

const STEPS := 6


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0]
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("8f8a80")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("c9c4bc")
	env.environment.ambient_light_energy = 0.6
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-45), deg_to_rad(-30), 0)
	world.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 75
	cam.near = 0.03
	world.add_child(cam)
	cam.current = true
	var player: Node = load("res://scenes/range/net_player.gd").new()
	player.setup(91, BalanceConfig.new(), [load("res://data/weapons/rifle.tres"), load("res://data/weapons/pistol.tres")], false)
	world.add_child(player)
	player.global_position = Vector3(0, -50, 0)
	var vm: Node3D = load("res://scenes/range/viewmodel.gd").new()
	cam.add_child(vm)
	await process_frame
	if args.has("pistol"):
		player.loadout.slot = 1
	var total: float = player.weapon.data.equip_time
	for i in STEPS:
		var t := float(i) / (STEPS - 1)
		player.loadout.equip_left = total * (1.0 - t)
		for f in 4:
			vm.update_pose(player, 1.0 / 60.0)
			await process_frame
		await RenderingServer.frame_post_draw
		print("  t %.2f  pos %s  rot %s" % [t, vm.position, vm.rotation])
		root.get_texture().get_image().save_png(out.path_join("switch_%d.png" % i))
	# Then held: how it settles (the weapon's height in the view, cm, every 1/60 s).
	var line := PackedStringArray()
	var rest_y: float = vm._hip_pose.y
	for f in 30:
		vm.update_pose(player, 1.0 / 60.0)
		line.append("%.2f" % ((vm.position.y - rest_y) * 100.0))
	print("  settle_cm ", ",".join(line))
	quit()
