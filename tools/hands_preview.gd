extends SceneTree
## The first-person hands on the rifle, close: the view at the hip, and from the right and the left
## side at the hands (with markers: wrist targets red/green, grip and foregrip centres yellow).
##   godot --path . --resolution 960x540 --script res://tools/hands_preview.gd -- <out_dir> [pistol|dmr|shotgun]


func _initialize() -> void:
	_run.call_deferred()


func _shot(out: String, name: String) -> void:
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name))


func _run() -> void:
	var out := OS.get_cmdline_user_args()[0]
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("8f8a80")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("c9c4bc")
	env.environment.ambient_light_energy = 0.7
	env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-40), deg_to_rad(-35), 0)
	sun.light_energy = 1.5
	world.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 75
	cam.near = 0.02
	world.add_child(cam)
	cam.current = true
	var vm: Node3D = load("res://scenes/range/viewmodel.gd").new()
	cam.add_child(vm)
	await process_frame
	var args := OS.get_cmdline_user_args()
	var slot := 1 if args.has("pistol") else (2 if args.has("dmr") else (3 if args.has("shotgun") else 0))
	vm._use(slot)
	vm.position = vm._hip_pose
	vm.rotation = vm._hip_rot
	vm.show_sight(0.0)
	vm.place_arms()
	vm._left_target.position = vm.within_reach(vm._fore)
	await _shot(out, "hands_hip.png")
	# A shot's flash, from the hip view.
	vm.fire(load("res://data/weapons/rifle.tres"), 0.0)
	vm._flash.visible = true
	vm._flash.scale = Vector3.ONE
	await _shot(out, "hands_flash.png")
	vm._flash.visible = false
	# Reach: each arm's length (shoulder to elbow to wrist) against the distance to its target.
	var sk: Skeleton3D = vm._arms.find_children("*", "Skeleton3D", true, false)[0]
	for side in [["R", "arm.R_021", "elbow.R_022", "hand.R_024", vm._right_target], ["L", "arm.L_01", "elbow.L_02", "hand.L_04", vm._left_target]]:
		var a := sk.global_transform * sk.get_bone_global_rest(sk.find_bone(side[1])).origin
		var e := sk.global_transform * sk.get_bone_global_rest(sk.find_bone(side[2])).origin
		var h := sk.global_transform * sk.get_bone_global_rest(sk.find_bone(side[3])).origin
		var hand_now := sk.global_transform * sk.get_bone_global_pose(sk.find_bone(side[3])).origin
		print("  arm %s  length %.3f  to target %.3f  hand off target %.3f" % [side[0], a.distance_to(e) + e.distance_to(h), a.distance_to((side[4] as Node3D).global_position), hand_now.distance_to((side[4] as Node3D).global_position)])
	# Markers in the weapon's space.
	for pair in [[vm._right_target.position, Color.RED], [vm._left_target.position, Color.GREEN]]:
		var m := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = 0.006
		sp.height = 0.012
		m.mesh = sp
		var mat := StandardMaterial3D.new()
		mat.albedo_color = pair[1]
		mat.no_depth_test = true
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.material_override = mat
		vm._root.add_child(m)
		m.position = pair[0]
	vm.reparent(world)
	var r: Vector3 = vm._root.global_transform * vm._grip
	var l: Vector3 = vm._root.global_transform * vm._fore
	cam.fov = 40
	cam.global_position = r + Vector3(0.45, 0.05, 0.05)
	cam.look_at(r)
	await _shot(out, "hands_right_side.png")
	cam.global_position = r + Vector3(-0.45, 0.05, 0.05)
	cam.look_at(r)
	await _shot(out, "hands_right_inner.png")
	cam.global_position = l + Vector3(-0.4, 0.05, 0.1)
	cam.look_at(l)
	await _shot(out, "hands_left_side.png")
	cam.global_position = l + Vector3(0.0, -0.4, 0.15)
	cam.look_at(l)
	await _shot(out, "hands_left_below.png")
	# Spent cases in flight (three shots' worth, a little apart), seen from the right of the port.
	for k in 3:
		vm._eject()
		for f in [6, 3, 1][k]:
			vm._step_cases(1.0 / 60.0)
	var port: Vector3 = vm._root.global_transform * vm._port
	var aim: Vector3 = port + vm._root.global_basis * Vector3(0.1, 0.05, 0.0)
	for c in vm._cases:
		if (c["node"] as Node3D).visible:
			print("  case at %s from port (weapon space)" % (vm._root.global_basis.inverse() * ((c["node"] as Node3D).global_position - port)))
	cam.fov = 45
	cam.global_position = aim + vm._root.global_basis * Vector3(0.12, 0.12, 0.45)
	cam.look_at(aim)
	await _shot(out, "hands_cases.png")
	quit()
