extends SceneTree
## Two or more glTF/glb files side by side (any path, read by GLTFDocument, not imported), in
## sunlight on sand, from the side and from three-quarters above, for comparing a model with its
## lightened copy (tools/decimate_model.gd):
##   godot --path . --resolution 1600x700 --script res://tools/glb_compare.gd -- <out.png> <a.glb> <b.glb> [...]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("9fb6cf")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("c9c4bb")
	env.environment.ambient_light_energy = 0.8
	env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-50), deg_to_rad(40), 0)
	sun.shadow_enabled = true
	world.add_child(sun)
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	ground.mesh.size = Vector2(80, 80)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color("c9ad82")
	ground.material_override = gm
	world.add_child(ground)
	var files := args.slice(1)
	var height := 1.0
	var span := 0.0
	var models: Array[Node3D] = []
	for f: String in files:
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		if doc.append_from_file(f, st) != OK:
			print("COMPARE cannot read %s" % f)
			continue
		var m := doc.generate_scene(st) as Node3D
		world.add_child(m)
		models.append(m)
		var box := _bounds(m)
		height = maxf(height, box.size.y)
		span = maxf(span, maxf(box.size.x, box.size.z))
		var tris := 0
		for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
			for s in mi.mesh.get_surface_count():
				var a := mi.mesh.surface_get_arrays(s)
				var idx: Variant = a[Mesh.ARRAY_INDEX]
				tris += ((idx as PackedInt32Array).size() if idx != null else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
		print("COMPARE %s: %d triangles, %.1f m tall, %.1f m wide" % [f.get_file(), tris, box.size.y, maxf(box.size.x, box.size.z)])
	var gap := span * 1.15
	for i in models.size():
		models[i].position.x = (i - (models.size() - 1) * 0.5) * gap
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.current = true
	var shots: Array[Image] = []
	for view: Vector3 in [Vector3(0, height * 0.5, height * 1.6 + gap), Vector3(0, height * 1.5, height * 1.4 + gap)]:
		cam.position = view
		cam.look_at(Vector3(0, height * 0.5, 0))
		for i in 30:
			await process_frame
		await RenderingServer.frame_post_draw
		shots.append(root.get_texture().get_image())
	var w := shots[0].get_width()
	var h := shots[0].get_height()
	var sheet := Image.create(w, h * 2, false, shots[0].get_format())
	for k in 2:
		sheet.blit_rect(shots[k], Rect2i(0, 0, w, h), Vector2i(0, h * k))
	sheet.save_png(args[0])
	quit()


func _bounds(n: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		var b := mi.global_transform * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box
