extends SceneTree
## Renders the first-person rifle and arms from the camera at the hip, aimed and mid-reload.
##   godot --path . --resolution 1280x720 --script res://tools/viewmodel_preview.gd -- <out_dir> [pistol|dmr|shotgun|<a code from the owner's list, ar_01 ...>]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := OS.get_cmdline_user_args()[0]
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("9aa3ad")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("c9cdd2")
	env.environment.ambient_light_energy = 0.6
	env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-45), deg_to_rad(-30), 0)
	sun.light_energy = 1.4
	world.add_child(sun)
	var cam := Camera3D.new()
	# As the game's: 90 degrees across the width (Settings.fov, KEEP_WIDTH).
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.fov = 90
	cam.near = 0.03
	world.add_child(cam)
	cam.current = true
	var vm: Node3D = load("res://scenes/range/viewmodel.gd").new()
	cam.add_child(vm)
	await process_frame
	var args := OS.get_cmdline_user_args()
	var slot := 1 if args.has("pistol") else (2 if args.has("dmr") else (3 if args.has("shotgun") else 0))
	var tag: String = ["", "_pistol", "_dmr", "_shotgun"][slot]
	# Or a weapon from the owner's list, by its code (ar_01 ...).
	for d: WeaponData in WeaponCatalog.weapons():
		if args.has(d.id):
			slot = vm._kit_index(100, d)
			tag = "_" + d.id
	vm._use(slot)
	var poses := {"hip": 0.0, "ads": 1.0}
	for name in poses:
		var a: float = poses[name]
		for i in 4:
			vm.position = vm._hip_pose.lerp(vm._ads_pose, a)
			vm.show_sight(a)
			vm.rotation = vm._hip_rot * (1.0 - a)
			vm.place_arms()
			vm._left_target.position = vm.within_reach(vm._fore)
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("vm_%s%s.png" % [name, tag]))
	# A wide look from the side at the hands on the rifle.
	vm.position = vm._hip_pose
	vm.show_sight(0.0)
	vm.reparent(world)
	# Debug markers: grip red, foregrip green, muzzle blue.
	for pair in [[vm._grip, Color.RED], [vm._fore, Color.GREEN], [vm._muzzle, Color.BLUE]]:
		var m := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = 0.012
		sp.height = 0.024
		m.mesh = sp
		var mat := StandardMaterial3D.new()
		mat.albedo_color = pair[1]
		mat.no_depth_test = true
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.material_override = mat
		vm._root.add_child(m)
		m.position = pair[0]
	for mi: MeshInstance3D in vm._root.find_children("*", "MeshInstance3D", true, false):
		if mi.visible and mi.is_visible_in_tree() and mi.get_parent() != vm._root:
			var bb: AABB = vm._root.global_transform.affine_inverse() * mi.global_transform * mi.get_aabb()
			print("  part %-24s centre %s size %s" % [mi.name, bb.get_center().snapped(Vector3.ONE * 0.001), bb.size.snapped(Vector3.ONE * 0.001)])
	cam.fov = 60
	cam.position = Vector3(0.75, 0.05, -0.35)
	cam.look_at(Vector3(0.12, -0.12, -0.4))
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join("vm_side%s.png" % tag))
	var sk: Skeleton3D = vm._arms.find_children("*", "Skeleton3D", true, false)[0]
	var hb := sk.find_bone("hand.R_024")
	var hand_world := sk.global_transform * sk.get_bone_global_pose(hb)
	print("hand.R fingers (world) ", hand_world.basis.y.normalized().snapped(Vector3.ONE * 0.01), " target fingers ", vm._right_target.global_basis.y.normalized().snapped(Vector3.ONE * 0.01))
	print("modifiers on skeleton: ", sk.get_children().map(func(c): return c.get_class() + ":" + str(c.get_script() != null) + ":active=" + str(c.get("active"))))
	print("grip ", vm._grip, " fore ", vm._fore, " muzzle ", vm._muzzle, " ads ", vm._ads_pose)
	quit()
