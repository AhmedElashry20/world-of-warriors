extends SceneTree
## The first-person reload, step by step (ReloadAnim through the real Viewmodel.update_pose): a
## strip of frames through a tactical reload and one through an empty one.
##   godot --path . --resolution 960x540 --script res://tools/reload_preview.gd -- <out_dir> [pistol|shotgun|<a code of the owner's list>] [game]
## `game`: framed as the game frames the weapon in the hands (else a wider view of it).
## A shotgun loads a shell at a time: its strips are one shell's cycle (reload_time).
## Writes reload_tactical_<i>.png and reload_empty_<i>.png (i = 0..STEPS-1).

const STEPS := 8


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := OS.get_cmdline_user_args()[0]
	var pistol := OS.get_cmdline_user_args().has("pistol")
	var shotgun := OS.get_cmdline_user_args().has("shotgun")
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("8f8a80")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("c9c4bc")
	env.environment.ambient_light_energy = 0.6
	env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-45), deg_to_rad(-30), 0)
	sun.light_energy = 1.4
	world.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 75
	cam.near = 0.03
	world.add_child(cam)
	cam.current = true
	# `game`: framed as the game frames the weapon (its 90 degree view across, the weapon squeezed
	# to its own 64 degree upright view, NetPlayer.viewmodel_squeeze), on this window's shape.
	var holder: Node3D = cam
	if OS.get_cmdline_user_args().has("game"):
		cam.keep_aspect = Camera3D.KEEP_WIDTH
		cam.fov = 90
		var screen := Vector2(root.size)
		var k := (tan(deg_to_rad(cam.fov) * 0.5) / (screen.x / screen.y)) / tan(deg_to_rad(64.0) * 0.5)
		holder = Node3D.new()
		cam.add_child(holder)
		holder.scale = Vector3(k, k, 1.0)
	# Or a weapon of the owner's list, by its code (pst_05 ...): the primary, in its own kit.
	var listed: WeaponData = null
	for d: WeaponData in WeaponCatalog.weapons():
		if OS.get_cmdline_user_args().has(d.id):
			listed = d
	var player: Node = load("res://scenes/range/net_player.gd").new()
	player.setup(91, BalanceConfig.new(), listed if listed else load("res://data/weapons/shotgun.tres" if shotgun else "res://data/weapons/rifle.tres"), false)
	world.add_child(player)
	player.global_position = Vector3(0, -50, 0)
	var vm: Node3D = load("res://scenes/range/viewmodel.gd").new()
	holder.add_child(vm)
	await process_frame
	if pistol:
		player.loadout.slot = 1
		vm._use(1)
	if shotgun:
		vm._held = player.loadout.held_index()
		vm._use(3)
	if listed:
		vm._held = player.loadout.held_index()
		vm._use(vm._kit_index(100, listed))
	var w: WeaponSim = player.weapon
	# At rest first (the pose every step should start from and end at).
	for f in 30:
		vm.update_pose(player, 1.0 / 60.0)
		await process_frame
	await RenderingServer.frame_post_draw
	print("  rest  pos %s  rot %s  equip %.2f  grounded %s" % [vm.position, vm.rotation, player.loadout.equip_left, player.grounded])
	root.get_texture().get_image().save_png(out.path_join("reload_rest.png"))
	for kind in ["tactical", "empty"]:
		var empty: bool = kind == "empty"
		var total: float = w.data.reload_empty_time if empty and not w.data.reload_per_round else w.data.reload_time
		w.ammo = 0 if empty else 12
		w.reload_left = 0.0
		vm.update_pose(player, 1.0 / 60.0)
		for i in STEPS:
			var t := (i + 0.5) / STEPS
			# (The first frame of a reload is where the view learns its length and kind.)
			w.reload_left = total if i == 0 else total * (1.0 - t)
			vm.update_pose(player, 1.0 / 60.0)
			w.reload_left = total * (1.0 - t)
			for f in (12 if shotgun else 3):
				vm.update_pose(player, 1.0 / 60.0 if shotgun else 0.0)
				await process_frame
			await RenderingServer.frame_post_draw
			var ph: Array = ReloadAnim.phase_at(t, empty)
			print("  %s %d  t %.2f  %s  left %s  pos %s rot %s" % [kind, i, t, ph[0], vm._left_target.position, vm.position, vm.rotation])
			root.get_texture().get_image().save_png(out.path_join("reload_%s_%d.png" % [kind, i]))
		w.reload_left = 0.0
		vm.update_pose(player, 1.0 / 60.0)
	quit()
