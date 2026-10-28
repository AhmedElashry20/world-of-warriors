extends SceneTree
## A wall and a strip of ground in the noon sun, for comparing wall and ground materials side by
## side, all with the same light and camera:
##   godot --path . --resolution 1200x500 --script res://tools/wall_preview.gd -- <out.png> <wall set>[:<bricks>] ...
## e.g. white_rough_plaster:plaster_stone_wall_02 white_rough_plaster:gemini_coral_stone


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	var sets := args.slice(1)
	var w := Node3D.new()
	root.add_child(w)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.5, 0)
	sun.light_energy = 1.3
	w.add_child(sun)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.62, 0.7, 0.8)
	env.ambient_light_color = Color(0.85, 0.85, 0.9)
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = env
	w.add_child(we)
	var span := 7.0
	for i in sets.size():
		var parts := String(sets[i]).split(":")
		var mat := MapKit.building(parts[0], 2.0, "2k", Color.WHITE, parts[1] if parts.size() > 1 else "")
		var wall := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(span - 0.4, 5.0, 0.4)
		wall.mesh = bm
		wall.material_override = mat
		wall.position = Vector3(i * span, 2.5, 0)
		w.add_child(wall)
	var cam := Camera3D.new()
	w.add_child(cam)
	cam.fov = 50
	var mid := (sets.size() - 1) * span * 0.5
	cam.position = Vector3(mid, 2.0, sets.size() * 4.6)
	cam.look_at(Vector3(mid, 2.2, 0))
	for k in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out)
	print("WALL PREVIEW ", sets)
	quit()
