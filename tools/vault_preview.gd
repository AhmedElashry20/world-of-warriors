extends SceneTree
## The first-person view through a vault onto a 1 m wall (the eye along NetPlayer._vault_step's
## path), a strip of frames, for the left hand put down on the edge (Viewmodel.vault_hand):
##   godot --path . --resolution 960x540 --script res://tools/vault_preview.gd -- <out_dir> [nohand]
## Writes vault_<i>.png (i = 0..STEPS-1). `nohand`: the hand stays on the weapon (the look before).

const STEPS := 6
const EYE := 1.6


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
	env.environment.background_color = Color("a9b8c8")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("c9c4bc")
	env.environment.ambient_light_energy = 0.6
	env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-50), deg_to_rad(-30), 0)
	sun.light_energy = 1.4
	world.add_child(sun)
	# The ground and a 1 m wall ahead, its near face 0.55 m in front.
	for b in [[Vector3(20, 0.2, 20), Vector3(0, -0.1, 0), Color("8a7d66")], [Vector3(3.0, 1.0, 1.0), Vector3(0, 0.5, -1.05), Color("9c9488")]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = b[0]
		mi.mesh = bm
		mi.position = b[1]
		var m := StandardMaterial3D.new()
		m.albedo_color = b[2]
		mi.material_override = m
		world.add_child(mi)
	var cam := Camera3D.new()
	cam.fov = 75
	cam.near = 0.03
	world.add_child(cam)
	cam.current = true
	var player: Node = load("res://scenes/range/net_player.gd").new()
	player.setup(91, BalanceConfig.new(), load("res://data/weapons/rifle.tres"), false)
	world.add_child(player)
	player.global_position = Vector3(0, -50, 0)
	var vm: Node3D = load("res://scenes/range/viewmodel.gd").new()
	cam.add_child(vm)
	await process_frame
	for f in 30:
		vm.update_pose(player, 1.0 / 60.0)
		await process_frame
	var from := Vector3.ZERO
	var to := Vector3(0, 1.02, -0.9)
	player.vault_from = from
	player.vault_to = to
	player.vault_total = FpsMovement.VAULT_TIME
	player.vault_dive = false
	var nohand := args.has("nohand")
	for i in STEPS:
		var t := (i + 0.5) / STEPS
		var up := smoothstep(0.0, 0.6, t)
		var over := smoothstep(0.25, 1.0, t)
		var p := Vector3(lerpf(from.x, to.x, over), lerpf(from.y, to.y, up), lerpf(from.z, to.z, over)) + Vector3(0, sin(t * PI) * 0.12, 0)
		cam.global_position = p + Vector3(0, EYE, 0)
		cam.rotation = Vector3(-0.2, 0, 0)
		# The view settles each frame (the hand's turn and the weapon's drop are eased).
		for f in 12:
			player.vault_left = player.vault_total * (1.0 - t)
			if nohand:
				player.vault_from = Vector3(0, -50, 0)
				player.vault_to = Vector3(0, -50, 0)
				player.vault_dive = true
			vm.update_pose(player, 1.0 / 60.0)
			await process_frame
		await RenderingServer.frame_post_draw
		var vh: Dictionary = vm.vault_hand(t, nohand)
		var sh: Vector3 = vm._skel.global_transform * vm._skel.get_bone_global_rest(vm._left_shoulder_bone).origin
		var hb: Vector3 = vm._skel.global_transform * vm._skel.get_bone_global_pose(vm._skel.find_bone("hand.L_04")).origin
		print("  t %.2f  hand on edge %.2f  hand bone off its target %.3f m  hand %.2f m below the eye" % [t, vh["weight"], hb.distance_to(vm._left_target.global_position), cam.global_position.y - hb.y])
		root.get_texture().get_image().save_png(out.path_join("vault_%d.png" % i))
	quit()
