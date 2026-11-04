extends SceneTree
## Another player standing at a wall, from the side (NetPlayer: the weapon's muzzle up against it),
## at 2 m and at 0.5 m from it:
##   godot --path . --resolution 960x540 --script res://tools/wall_body_shot.gd -- <out.png>


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := OS.get_cmdline_user_args()[0]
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
	# A wall across the way at z = -1 (a body facing -Z walks into it), with a collider.
	var wall := StaticBody3D.new()
	world.add_child(wall)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.0, 3.0, 0.2)
	shape.shape = box
	wall.add_child(shape)
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = box.size
	mesh.mesh = bm
	wall.add_child(mesh)
	wall.position = Vector3(0, 1.5, -1.1)
	var p: Node = load("res://scenes/range/net_player.gd").new()
	p.setup(31, BalanceConfig.new(), load("res://data/weapons/rifle.tres"), false)
	world.add_child(p)
	p.set_physics_process(false)
	p.yaw = 0.0
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.current = true
	cam.fov = 45
	cam.position = Vector3(3.6, 1.2, -0.2)
	cam.look_at(Vector3(0.0, 1.1, -0.2))
	var shots: Array[Image] = []
	for z in [1.0, -0.5]:
		p.global_position = Vector3(0, 0, z)
		for i in 60:
			await process_frame
		await RenderingServer.frame_post_draw
		shots.append(root.get_texture().get_image())
	var w := shots[0].get_width()
	var h := shots[0].get_height()
	var sheet := Image.create(w * 2, h, false, shots[0].get_format())
	for k in 2:
		sheet.blit_rect(shots[k], Rect2i(0, 0, w, h), Vector2i(w * k, 0))
	sheet.save_png(out)
	quit()
