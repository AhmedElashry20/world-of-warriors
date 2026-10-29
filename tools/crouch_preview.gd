extends SceneTree
## A soldier (NIMR, armed) walking crouched, from the side at four moments half a second apart, for
## the crouch walk (Quaternius's clip baked by tools/bake_ual.gd, or the walk lowered without it):
##   godot --path . --resolution 1280x480 --script res://tools/crouch_preview.gd -- <out.png> [speed m/s] [slide]
## With "slide": sliding (SoldierModel.slide 1) instead of walking crouched.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0]
	var speed := float(args[1]) if args.size() > 1 else 1.4
	var sliding := args.size() > 2 and args[2] == "slide"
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
	var model := SoldierModel.new()
	world.add_child(model)
	# Facing -Z as a player does, turned to walk towards +X: seen from the side by a camera on +Z.
	model.rotation.y = -PI * 0.5
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.current = true
	cam.position = Vector3(0, 0.9, 3.4)
	cam.look_at(Vector3(0, 0.7, 0))
	var shots: Array[Image] = []
	var t := 0.0
	while shots.size() < 4:
		await process_frame
		var dt := 1.0 / 60.0
		t += dt
		if sliding and "slide" in model:
			model.slide = 1.0
		model.animate(speed, 1.0, 0.0)
		if t > 1.0 and fmod(t - 1.0, 0.5) < dt:
			await RenderingServer.frame_post_draw
			shots.append(root.get_texture().get_image())
	var w := shots[0].get_width() / 4
	var h := shots[0].get_height()
	var sheet := Image.create(w * 4, h, false, shots[0].get_format())
	for k in 4:
		sheet.blit_rect(shots[k], Rect2i(shots[k].get_width() / 2 - w / 2, 0, w, h), Vector2i(w * k, 0))
	sheet.save_png(out)
	print("CROUCH saved %s at %.1f m/s" % [out, speed])
	quit()
