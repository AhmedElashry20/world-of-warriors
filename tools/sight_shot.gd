extends SceneTree
## Draws the weapon in the hands as the game does on a 16:9 screen (the game's 90 degree view, the
## weapon squeezed to its own 64 degree upright view, NetPlayer.viewmodel_squeeze): at the hip,
## half way to the eye and aimed, then its sight close from the side, the rear and the front, then
## the whole weapon without the hands from its left and from over its right. A pump gun also
## with its pump pulled back (at the hip, and whole from its left).
## Prints the sight's window on the screen aimed (its share of the screen's height and width).
##   godot --path . --resolution 1280x720 --script res://tools/sight_shot.gd -- <out_dir> [dmr|shotgun|pistol|<a code from the owner's list, ar_01 ...>]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0]
	DirAccess.make_dir_recursive_absolute(out)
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
	# Something to look at through the sight: a far wall of bands, and a post where the dot points.
	for i in 9:
		var band := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(60.0, 1.5, 0.2)
		band.mesh = box
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("b9a57e") if i % 2 == 0 else Color("7d6a4c")
		band.material_override = mat
		band.position = Vector3(0.0, -6.0 + 1.5 * i, -30.0)
		world.add_child(band)
	var post := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(0.5, 1.8, 0.3)
	post.mesh = pm
	var post_mat := StandardMaterial3D.new()
	post_mat.albedo_color = Color("3c4a2f")
	post.material_override = post_mat
	post.position = Vector3(0.0, 0.0, -25.0)
	world.add_child(post)
	var cam := Camera3D.new()
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.fov = 90
	cam.near = 0.03
	world.add_child(cam)
	cam.current = true
	var screen := Vector2(root.size)
	# As NetPlayer.viewmodel_squeeze (not called here: a tool script has no autoloads).
	var k := (tan(deg_to_rad(cam.fov) * 0.5) / (screen.x / screen.y)) / tan(deg_to_rad(64.0) * 0.5)
	var holder := Node3D.new()
	cam.add_child(holder)
	holder.scale = Vector3(k, k, 1.0)
	var vm: Node3D = load("res://scenes/range/viewmodel.gd").new()
	holder.add_child(vm)
	await process_frame
	var slot := 1 if args.has("pistol") else (2 if args.has("dmr") else (3 if args.has("shotgun") else 0))
	# Or a weapon from the owner's list, by its code (ar_01 ...).
	for d: WeaponData in WeaponCatalog.weapons():
		if args.has(d.id):
			slot = vm._kit_index(100, d)
	vm._use(slot)
	var tilt: float = vm._ads_tilt
	var sight: Vector3 = Vector3(0.0, 0.0, -vm._ads_eye) - vm._ads_pose
	for pose: Array in [["hip", 0.0], ["half", 0.5], ["ads", 1.0]]:
		var a: float = pose[1]
		for i in 4:
			vm.position = vm._hip_pose.lerp(vm._ads_pose, a) + (sight - Basis(Vector3.RIGHT, -tilt * a) * sight)
			vm.show_sight(a)
			# (The shoulders lean further into a long gun at the hip than aimed.)
			vm._aim_seen = a
			# As Viewmodel.update_pose: a shotgun's stock is against the cheek aimed, not drawn.
			if vm._stock:
				vm._stock.visible = a < 0.6
			vm.rotation = vm._hip_rot * (1.0 - a) + Vector3(-tilt * a, 0.0, 0.0)
			vm.place_arms()
			vm._left_target.position = vm.within_reach(vm._fore)
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("sight_%s.png" % pose[0]))
		# A pump gun at the hip with its pump pulled back, the hand with it (as update_pose).
		if a == 0.0 and vm._pump:
			var back := Vector3(0.0, 0.0, ShotgunModel.PUMP_TRAVEL)
			vm._pump.position = vm._pump_rest + back
			for i in 4:
				vm._left_target.position = vm.within_reach(vm._fore + back)
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(out.path_join("sight_hip_pumped.png"))
			vm._pump.position = vm._pump_rest
	# The window aimed: the glass' corners on the screen.
	var glass: MeshInstance3D = vm._root.find_child("Glass", true, false)
	if glass:
		var box := glass.get_aabb()
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for i in 8:
			var p := cam.unproject_position(glass.global_transform * box.get_endpoint(i))
			lo = lo.min(p)
			hi = hi.max(p)
		print("WINDOW aimed: %.0f x %.0f px of %.0f x %.0f: %.1f %% of the height, %.1f %% of the width; its middle at (%.3f, %.3f)" % [
			hi.x - lo.x, hi.y - lo.y, screen.x, screen.y, (hi.y - lo.y) / screen.y * 100.0, (hi.x - lo.x) / screen.x * 100.0,
			(lo.x + hi.x) * 0.5 / screen.x, (lo.y + hi.y) * 0.5 / screen.y])
	# Close on the sight, the weapon level.
	holder.scale = Vector3.ONE
	vm.position = Vector3.ZERO
	vm.rotation = Vector3.ZERO
	vm.show_sight(0.0)
	if vm._stock:
		vm._stock.visible = true
	vm.place_arms()
	var target: Vector3 = vm.global_transform * sight
	cam.reparent(world)
	holder.reparent(world)
	cam.fov = 40
	for view: Array in [["side", Vector3(-0.32, 0.06, 0.0)], ["rear", Vector3(-0.1, 0.07, 0.3)], ["front", Vector3(-0.14, 0.06, -0.3)]]:
		cam.global_position = target + (view[1] as Vector3)
		cam.look_at(target)
		for i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("sight_%s.png" % view[0]))
	# The whole weapon from its left and from above its right shoulder, the hands off it.
	if vm._arms:
		vm._arms.visible = false
	var middle: Vector3 = vm.global_transform * ((vm._muzzle as Vector3) * 0.5 + Vector3(0.0, -0.03, 0.2))
	for view: Array in [["whole_left", Vector3(-1.0, 0.12, 0.0)], ["whole_right", Vector3(0.75, 0.35, 0.6)]]:
		cam.global_position = middle + (view[1] as Vector3)
		cam.look_at(middle)
		for i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("sight_%s.png" % view[0]))
	# And from its left with the pump pulled back (a pump gun).
	if vm._pump:
		vm._pump.position = vm._pump_rest + Vector3(0.0, 0.0, ShotgunModel.PUMP_TRAVEL)
		cam.global_position = middle + Vector3(-1.0, 0.12, 0.0)
		cam.look_at(middle)
		for i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("sight_whole_left_pumped.png"))
		vm._pump.position = vm._pump_rest
	quit()
