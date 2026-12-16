extends Node
## (Run as a scene: the soldier's scripts need the Settings autoload.)
## NIMR's body on the one-surface atlas (NimrModel.ATLAS_BAKED) beside the eight materials it
## replaces, for checking it looks the same: a lineup of six soldiers (as issued; team 0; team 1;
## no kit; kit level 1; kit level 3) and one of six outfits, and the near soldier's face, vest and
## boots up close. Run once with --old (the eight materials) and once without, into two folders:
##   godot --path . --resolution 1280x720 --rendering-method gl_compatibility res://tools/atlas_compare.tscn -- <out_dir> [--old]

const OUTFITS := [{}, {"top": "woodland", "pants": "woodland"}, {"top": "desert", "pants": "desert", "head": "desert"},
	{"face": "shemagh_red"}, {"face": "black", "shoes": "black"}, {"top": "black", "pants": "black", "head": "black"}]


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	NimrModel.use_atlas = not "--old" in args
	DirAccess.make_dir_recursive_absolute(out)
	Settings.graphics = 3
	var world := Node3D.new()
	add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("8f9aa6")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("c9cdd2")
	env.environment.ambient_light_energy = 0.7
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-40), deg_to_rad(30), 0)
	world.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 40
	world.add_child(cam)
	cam.current = true
	for row in 2:
		var soldiers: Array[Node3D] = []
		for i in 6:
			var s: Node3D = load("res://scenes/range/soldier_model.gd").new()
			s.team = [-1, 0, 1, -1, 0, -1][i] if row == 0 else -1
			s.position.x = 1.0 * i - 2.5
			world.add_child(s)
			soldiers.append(s)
		await get_tree().process_frame
		for i in 6:
			soldiers[i].call("set_weapon", 0)
			if row == 0 and i >= 3:
				soldiers[i].call("set_kit", [0, 1, 3][i - 3], [0, 1, 3][i - 3], [0, 1, 3][i - 3])
			if row == 1:
				soldiers[i].call("set_outfit", OUTFITS[i])
		for k in 20:
			for s in soldiers:
				s.call("animate", 0.0, 0.0, 0.0, 0.0, 0.0)
			await get_tree().process_frame
		cam.look_at_from_position(Vector3(0, 1.1, -7.0), Vector3(0, 1.0, 0))
		await _save(out.path_join("lineup_%d.png" % row))
		if row == 0:
			cam.fov = 12
			for view: Array in [["face", Vector3(-2.5, 1.62, -2.2), Vector3(-2.5, 1.62, 0)],
					["vest", Vector3(-2.5, 1.25, -2.6), Vector3(-2.5, 1.2, 0)],
					["boots", Vector3(-2.5, 0.35, -2.4), Vector3(-2.5, 0.15, 0)],
					["team1", Vector3(-0.5, 1.1, -5.0), Vector3(-0.5, 1.0, 0)]]:
				cam.look_at_from_position(view[1], view[2])
				await _save(out.path_join("close_%s.png" % view[0]))
			cam.fov = 40
		for s in soldiers:
			s.queue_free()
		await get_tree().process_frame
	print("ATLAS_COMPARE done ", out)
	get_tree().quit()


func _save(path: String) -> void:
	for k in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
