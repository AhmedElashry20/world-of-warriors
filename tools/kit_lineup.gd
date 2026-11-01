extends SceneTree
## Four soldiers side by side with their kit by level (NimrModel.set_kit, the owner: "the helmet,
## the vest and the backpack in three levels"): none, level 1, 2, 3, from the front and the back.
##   godot --path . --resolution 1200x600 --script res://tools/kit_lineup.gd -- <out_dir>
## Writes kit_front.png and kit_back.png.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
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
	var soldiers: Array[Node3D] = []
	for i in 4:
		var s: Node3D = load("res://scenes/range/soldier_model.gd").new()
		s.team = 0
		s.position.x = 1.1 * i - 1.65
		world.add_child(s)
		soldiers.append(s)
	await process_frame
	for i in 4:
		soldiers[i].call("set_weapon", 0)
		soldiers[i].call("set_kit", i, i, i)
	var cam := Camera3D.new()
	cam.fov = 40
	world.add_child(cam)
	cam.current = true
	for i in 20:
		for s in soldiers:
			s.call("animate", 0.0, 0.0, 0.0, 0.0, 0.0)
		await process_frame
	for view: Array in [["front", Vector3(0, 1.1, -6.2)], ["back", Vector3(0, 1.1, 6.2)]]:
		cam.look_at_from_position(view[1], Vector3(0, 1.0, 0))
		for k in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("kit_%s.png" % view[0]))
		print("KIT %s saved" % view[0])
	quit()
