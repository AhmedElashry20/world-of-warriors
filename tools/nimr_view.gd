extends SceneTree
## Renders NIMR (NimrModel) on its own, front, side and back:
##   godot --path . --resolution 500x700 --script res://tools/nimr_view.gd -- <out_dir> [close] [only=<material>] [hide=<m>,<m>]
## `close`: the chest; `only=`: every other material grey (to find what is drawn where).
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	var w := Node3D.new()
	root.add_child(w)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.7, 0.6, 0)
	w.add_child(sun)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.85, 0.84, 0.8)
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.55
	we.environment = env
	w.add_child(we)
	var n := NimrModel.instantiate()
	# --wow: "only <material>" greys every other material, to find what is where.
	var only := ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("only="):
			only = a.substr(5)
	if only != "":
		var grey := StandardMaterial3D.new()
		grey.albedo_color = Color(0.5, 0.5, 0.5)
		for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
			var src := mi.mesh.surface_get_material(0)
			if not (src and String(src.resource_name) == only):
				mi.set_surface_override_material(0, grey)
	# hide=<material>,<material>: those surfaces not drawn (how he looks without his helmet or vest).
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("hide="):
			var gone := a.substr(5).split(",")
			var clear := StandardMaterial3D.new()
			clear.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			clear.albedo_color = Color(0, 0, 0, 0)
			for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
				for si in mi.mesh.get_surface_count():
					var src := mi.mesh.surface_get_material(si)
					if src and String(src.resource_name) in gone:
						mi.set_surface_override_material(si, clear)
	w.add_child(n)
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		var b := mi.global_transform * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	print("NIMR box ", box)
	var cam := Camera3D.new()
	w.add_child(cam)
	cam.fov = 30
	# (Skinned: the meshes' boxes are in the file's centimetres; the body stands 1.8 m tall.)
	var c := Vector3(0, 0.95, 0)
	var out: String = OS.get_cmdline_user_args()[0]
	var i := 0
	for dir: Vector3 in [Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 0, -1)]:
		cam.position = c + dir * (1.1 if OS.get_cmdline_user_args().has("close") else 4.2) + (Vector3(0, 0.45, 0) if OS.get_cmdline_user_args().has("close") else Vector3.ZERO)
		cam.look_at(c + (Vector3(0, 0.45, 0) if OS.get_cmdline_user_args().has("close") else Vector3.ZERO))
		for k in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/nimr_%d.png" % [out, i])
		i += 1
	quit()
