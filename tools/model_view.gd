extends SceneTree
## Any model file from the side and from above, its size and materials printed, for a look:
##   godot --path . --resolution 1200x500 --script res://tools/model_view.gd -- <res://path> <out.png>


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var w := Node3D.new()
	root.add_child(w)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 0.6, 0)
	w.add_child(sun)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.7, 0.72, 0.74)
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.7
	we.environment = env
	w.add_child(we)
	var model: Node3D = (load(args[0]) as PackedScene).instantiate()
	w.add_child(model)
	await process_frame
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var b := mi.global_transform * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s)
			print("MAT %s/%d %s %s" % [mi.name, s, m.resource_name if m else "-", (m as BaseMaterial3D).albedo_color if m is BaseMaterial3D else ""])
	print("BOX %s size %s" % [box.position.snapped(Vector3.ONE * 0.01), box.size.snapped(Vector3.ONE * 0.01)])
	var cam := Camera3D.new()
	w.add_child(cam)
	var c := box.get_center()
	var r := box.get_longest_axis_size()
	cam.far = r * 10.0
	cam.near = r * 0.001
	var shots: Array[Image] = []
	for d: Vector3 in [Vector3(1, 0.15, 0), Vector3(0, 0.15, 1), Vector3(0.01, 1, 0)]:
		cam.position = c + d.normalized() * r * 1.6
		cam.look_at(c, Vector3.UP if d.y < 0.9 else Vector3.FORWARD)
		for i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		shots.append(root.get_texture().get_image())
	var ww := shots[0].get_width() / 3
	var strip := Image.create(ww * 3, shots[0].get_height(), false, Image.FORMAT_RGBA8)
	for i in 3:
		strip.blit_rect(shots[i], Rect2i(shots[i].get_width() / 3, 0, ww, shots[i].get_height()), Vector2i(i * ww, 0))
	strip.save_png(args[1])
	quit()
