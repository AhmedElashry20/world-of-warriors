extends SceneTree
## A soldier (NIMR, armed) standing and making one of the arms' moves (SoldierModel.set_action:
## "heal", "cook", "throw", "climb"), seen from the front at an angle at four moments, half a
## second apart, as another player sees it:
##   godot --path . --resolution 1280x480 --script res://tools/action_preview.gd -- <out.png> <action> [crouch] [pistol] [shotgun] [side]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0]
	var action := args[1] if args.size() > 1 else "heal"
	var crouched := args.has("crouch")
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
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	ground.mesh.size = Vector2(30, 30)
	world.add_child(ground)
	var model: Node3D = load("res://scenes/range/soldier_model.gd").new()
	world.add_child(model)
	# Facing -Z as a player does, turned most of the way to the camera on +Z.
	model.rotation.y = PI * 0.8
	if args.has("side"):
		# From the right side (a hand drawn back behind the head is hidden from the front).
		model.rotation.y = -PI * 0.5
	if args.has("pistol"):
		model.set_weapon(1)
	if args.has("shotgun"):
		model.set_weapon(3)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.current = true
	cam.position = Vector3(0, 1.3, 2.0)
	cam.look_at(Vector3(0, 1.0, 0))
	var shots: Array[Image] = []
	var t := 0.0
	while shots.size() < 4:
		await process_frame
		var dt := 1.0 / 60.0
		t += dt
		model.animate(0.0, 1.0 if crouched else 0.0, 0.0)
		# (A reload's amount is how far into it: swept across the four shots, about 0.3, 0.6, 0.9
		# and the end.)
		# (A shell at a time: one shell's cycle each 0.6 s, so the four frames catch it at different points.)
		var amount := clampf((t - 0.5) / 1.6, 0.0, 1.0) if action == "reload" else (fmod(t, 0.6) / 0.6 if action == "reload_shell" else clampf(t * 3.0, 0.0, 1.0))
		model.set_action(action, amount)
		if t > 1.0 and fmod(t - 1.0, 0.5) < dt:
			await RenderingServer.frame_post_draw
			shots.append(root.get_texture().get_image())
	var w := shots[0].get_width() / 4
	var h := shots[0].get_height()
	var sheet := Image.create(w * 4, h, false, shots[0].get_format())
	for k in 4:
		sheet.blit_rect(shots[k], Rect2i(shots[k].get_width() / 2 - w / 2, 0, w, h), Vector2i(w * k, 0))
	sheet.save_png(out)
	print("ACTION saved %s: %s" % [out, action])
	quit()
