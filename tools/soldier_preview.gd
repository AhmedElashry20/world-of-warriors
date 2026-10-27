extends SceneTree
## Renders the third-person soldier on its own from a few angles, for quick checks of the
## model, materials, animation and rifle IK.
##   godot --path . --resolution 960x720 --script res://tools/soldier_preview.gd -- <out_dir> [speed] [pitch] [teams] [slot] [action] [raised]
## `raised`: 1 (default) the weapon aimed along the look, 0 at the low ready.
## `teams` (e.g. "-1,0,1") lines up one soldier per team camo, 1 m apart, the first in the middle
## of the frame as without it.

var _out := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else "user://"
	var speed := float(args[1]) if args.size() > 1 else 0.0
	var pitch := float(args[2]) if args.size() > 2 else 0.0
	var raised := float(args[6]) if args.size() > 6 else 1.0
	## `crouch` (8th): 0..1.
	var crouch := float(args[7]) if args.size() > 7 else 0.0
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("8f9aa6")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("c9cdd2")
	env.environment.ambient_light_energy = 0.7
	env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-40), deg_to_rad(30), 0)
	world.add_child(sun)
	var teams := (args[3] if args.size() > 3 else "-1").split(",")
	var soldiers: Array[Node3D] = []
	for i in teams.size():
		var s: Node3D = load("res://scenes/range/soldier_model.gd").new()
		s.team = int(teams[i])
		s.position.x = 1.0 * i - (teams.size() - 1) * 0.5
		world.add_child(s)
		soldiers.append(s)
	var soldier := soldiers[0]
	# Slot 1: the pistol in the hands.
	await process_frame
	for s in soldiers:
		s.set_weapon(int(args[4]) if args.size() > 4 else 0)
		# An arm move (cook, throw, climb) in full.
		if args.size() > 5:
			s.set_action(args[5], 1.0)
	var cam := Camera3D.new()
	cam.fov = 40
	world.add_child(cam)
	cam.current = true
	for i in 30:
		for s in soldiers:
			s.animate(speed, crouch, pitch, 0.0, raised)
		await process_frame
	# `prone` (9th, 1): lying as a prone player is drawn (tilted on a holder, as NetPlayer's body),
	# crawling at `speed`: four side views 0.2 s apart (soldier_crawl_0..3.png), then quit.
	if args.size() > 8 and args[8] == "1":
		var holder := Node3D.new()
		world.add_child(holder)
		soldier.reparent(holder)
		holder.rotation.x = -1.48
		holder.position = Vector3(0.0, 0.16, 0.85)
		# From above and a little behind: the knees come up beside the body, along the ground.
		cam.position = Vector3(0.0, 3.4, 2.4)
		cam.look_at(Vector3(0, 0.2, 0.0))
		for shot in 4:
			var t := 0.0
			while t < 0.2:
				soldier.animate(speed, 0.0, pitch, 1.48, raised)
				await process_frame
				t += 1.0 / 60.0
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(_out.path_join("soldier_crawl_%d.png" % shot))
		quit()
		return
	var views := {"front": Vector3(0.6, 1.3, -3.6), "side": Vector3(3.6, 1.3, -0.3), "back": Vector3(-0.8, 1.5, 3.4)}
	for v in views:
		cam.position = views[v] * (1.0 + 0.45 * (soldiers.size() - 1))
		cam.look_at(Vector3(0, 1.05, 0))
		for i in 3:
			soldier.animate(speed, crouch, pitch, 0.0, raised)
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(_out.path_join("soldier_%s.png" % v))
	var sk: Skeleton3D = soldier.skeleton
	for b in ["Bip01", "Bip01 R Hand", "Bip01 L Hand", "Bip01 Head"]:
		var i := sk.find_bone(b)
		print("%-14s global %s" % [b, (sk.global_transform * sk.get_bone_global_pose(i)).origin.snapped(Vector3.ONE * 0.01)])
	print("skeleton node scale %s, global basis scale %s" % [sk.scale, sk.global_transform.basis.get_scale().snapped(Vector3.ONE * 0.001)])
	quit()
