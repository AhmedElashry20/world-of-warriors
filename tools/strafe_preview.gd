extends SceneTree
## Another player moving while facing ahead: sideways right, sideways left and backwards, as you see
## him from in front of him (for the legs' turn and the backward walk: StrafeLegs). Four frames each:
##   godot --path . --resolution 480x480 --script res://tools/strafe_preview.gd -- <out.png> [speed m/s]

const DIRS := [["right", Vector3(1, 0, 0)], ["left", Vector3(-1, 0, 0)], ["back", Vector3(0, 0, 1)]]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0]
	var speed := float(args[1]) if args.size() > 1 else 1.4
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("b9a88c")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("c9c4bb")
	env.environment.ambient_light_energy = 0.7
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-50), deg_to_rad(30), 0)
	world.add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	floor_mesh.mesh.size = Vector2(60, 60)
	world.add_child(floor_mesh)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.current = true
	cam.fov = 45
	var shots: Array[Image] = []
	for d: Array in DIRS:
		var p: Node = load("res://scenes/range/net_player.gd").new()
		p.setup(10, BalanceConfig.new(), load("res://data/weapons/rifle.tres"), false)
		world.add_child(p)
		p.global_position = Vector3.ZERO
		p.yaw = 0.0
		for i in 30:
			await process_frame
		var t := 0.0
		var next := 1.0
		var taken := 0
		while taken < 4:
			await process_frame
			t += 1.0 / 60.0
			p.global_position += (d[1] as Vector3) * speed / 60.0
			# Ahead of him and a little to the side, following him.
			cam.position = p.global_position + Vector3(1.2, 1.4, -3.0)
			cam.look_at(p.global_position + Vector3(0, 0.95, 0))
			if t >= next:
				await RenderingServer.frame_post_draw
				shots.append(root.get_texture().get_image())
				taken += 1
				next += 0.17
		p.queue_free()
		await process_frame
	var w := shots[0].get_width()
	var h := shots[0].get_height()
	var sheet := Image.create(w * 4, h * DIRS.size(), false, shots[0].get_format())
	for k in shots.size():
		sheet.blit_rect(shots[k], Rect2i(0, 0, w, h), Vector2i(w * (k % 4), h * (k / 4)))
	sheet.save_png(out)
	quit()
