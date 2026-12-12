extends SceneTree
## The four attachments as they lie on the floor (AttachmentModel.on_floor), side by side, for a picture:
## `godot --path . -s res://tools/attach_loot_shot.gd -- <out.png>`.

func _init() -> void:
	var out := "user://attach_loot.png"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.6, 0.66)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.32, 0.33, 0.36)
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-1.0, 0.6, 0.0)
	sun.light_energy = 0.9
	sun.shadow_enabled = true
	world.add_child(sun)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(3, 3)
	floor_mi.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.42, 0.38, 0.33)
	fm.roughness = 0.95
	floor_mi.material_override = fm
	world.add_child(floor_mi)
	var bits := [Attachments.SUPPRESSOR, Attachments.COMPENSATOR, Attachments.EXTENDED, Attachments.GRIP]
	for i in bits.size():
		var holder := Node3D.new()
		holder.position = Vector3(-0.45 + 0.3 * i, 0, 0)
		holder.rotation.y = 0.5
		world.add_child(holder)
		holder.add_child(AttachmentModel.on_floor(bits[i]))
	var cam := Camera3D.new()
	cam.fov = 40
	world.add_child(cam)
	cam.look_at_from_position(Vector3(0, 0.75, 0.75), Vector3(0, 0.0, -0.02))
	for k in 8:
		await process_frame
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(out)
	quit()
