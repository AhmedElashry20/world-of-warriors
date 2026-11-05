extends SceneTree
## A soldier aiming down, level and up, seen from the side, as another player sees him (for how
## the body bends with the look):
##   godot --path . --resolution 1200x600 --script res://tools/aim_pitch_preview.gd -- <out.png> [nobend] [low] [close] [pistol] [shotgun] [pump] [kick] [hit] [draw=<0..1>] [crouch] [slideback] [gun] [dmr] [model=<AK47|MP5|...>] [listpistol]
## `nobend`: the spine and head stay upright (the look before); `low`: at the low ready instead of
## aimed; `close`: the head and shoulders, three-quarters from the front (for the cheek on the stock).
## Prints the spine's bend and the muzzle's height for each.

const PITCHES := [-0.6, 0.0, 0.6]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0]
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("b9a88c")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("c9c4bb")
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-45), deg_to_rad(35), 0)
	world.add_child(sun)
	var model: Node3D = load("res://scenes/range/soldier_model.gd").new()
	world.add_child(model)
	model.rotation.y = PI * 0.5
	model.bend_with_look = not args.has("nobend")
	if args.has("pistol"):
		model.set_weapon(1)
	if args.has("shotgun"):
		model.set_weapon(3)
	if args.has("dmr"):
		model.set_weapon(2)
	for a in args:
		if a.begins_with("model="):
			model.set_model(a.substr(6), false, args.has("listpistol"))
	if args.has("pump"):
		model.pump = 1.0
	for a in args:
		if a.begins_with("draw="):
			model.draw = float(a.substr(5))
	if args.has("bleed"):
		model.bleed_press = 1.0
	if args.has("slideback"):
		model.slide_back = 1.0
	if args.has("armhurt"):
		model.arm_hurt = 1.0
	if args.has("hit"):
		# A bullet from in front, at the peak of the jerk.
		model.flinch = Vector2(0.3, 1.0)
	if args.has("kick"):
		# The rifle's kick at its height (NetPlayer: TP_KICK_BACK x 0.045 m, TP_KICK_ROT x 4 degrees).
		model.kick_back = 0.7 * 0.045
		model.kick_rot = deg_to_rad(4.0) * 0.6
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.current = true
	cam.fov = 40
	cam.position = Vector3(0, 1.25, 3.6)
	cam.look_at(Vector3(0, 1.15, 0))
	if args.has("close"):
		model.rotation.y = PI * 0.8
		cam.fov = 30
		cam.position = Vector3(0.0, 1.6, 2.2)
		cam.look_at(Vector3(0.0, 1.45, 0.0))
	var shots: Array[Image] = []
	for p: float in PITCHES:
		for f in 40:
			model.animate(0.0, 1.0 if args.has("crouch") else 0.0, p, 0.0, 0.0 if args.has("low") else 1.0)
			await process_frame
		if args.has("gun"):
			# Close on the weapon, from its right side.
			cam.fov = 12
			cam.position = model.muzzle_global() + Vector3(0.0, 0.05, 2.4)
			cam.look_at(model.muzzle_global() + Vector3(0.09, -0.03, 0.0))
			await process_frame
		await RenderingServer.frame_post_draw
		shots.append(root.get_texture().get_image())
		if args.has("measure"):
			var sk: Skeleton3D = model.skeleton
			for bn in ["Bip01 Head", "Bip01 R UpperArm", "Bip01 R Clavicle", "Bip01 Neck"]:
				var bi: int = sk.find_bone(bn)
				if bi >= 0:
					print("    %s at %s" % [bn, model.to_local(sk.global_transform * sk.get_bone_global_pose(bi).origin)])
			var ab := AABB()
			var first := true
			for mi in model._rifle.find_children("*", "MeshInstance3D", true, false):
				var m := mi as MeshInstance3D
				if not m.is_visible_in_tree():
					continue
				var bb := m.get_aabb()
				for k in 8:
					var c := model.to_local(m.global_transform * bb.get_endpoint(k))
					if first:
						ab = AABB(c, Vector3.ZERO)
						first = false
					else:
						ab = ab.expand(c)
			print("    rifle box (model space) from %s to %s" % [ab.position, ab.end])
			for side in ["L", "R"]:
				var u: int = sk.find_bone("Bip01 %s UpperArm" % side)
				var fa: int = sk.find_bone("Bip01 %s Forearm" % side)
				var ha: int = sk.find_bone("Bip01 %s Hand" % side)
				var ur: Vector3 = sk.get_bone_global_rest(u).origin
				var fr: Vector3 = sk.get_bone_global_rest(fa).origin
				var hr: Vector3 = sk.get_bone_global_rest(ha).origin
				var tgt: Node3D = model._left_target if side == "L" else model._right_target
				var at := model.to_local(sk.global_transform * sk.get_bone_global_pose(u).origin)
				print("    arm %s  length %.3f  shoulder %s  hand target %s  reach used %.0f%%" % [side, ur.distance_to(fr) + fr.distance_to(hr), at, model.to_local(tgt.global_position), 100.0 * at.distance_to(model.to_local(tgt.global_position)) / (ur.distance_to(fr) + fr.distance_to(hr))])
		print("  pitch %+.1f  spine bend %+.2f rad  head %s  muzzle y %.3f" % [p, model._bend, model._head, model.muzzle_global().y])
	var w := shots[0].get_width() / 3
	var h := shots[0].get_height()
	var sheet := Image.create(w * 3, h, false, shots[0].get_format())
	for k in 3:
		sheet.blit_rect(shots[k], Rect2i(shots[k].get_width() / 2 - w / 2, 0, w, h), Vector2i(w * k, 0))
	sheet.save_png(out)
	quit()
