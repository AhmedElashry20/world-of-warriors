extends SceneTree
## A soldier stepping diagonally (way degrees off his facing, + to his left) at a speed, the camera
## following him low: where each foot was planted a red mark is left on the ground, so a foot that
## slides is seen leaving its mark. Frames saved for a GIF (ffmpeg):
##   godot --path . --resolution 480x480 --script res://tools/slide_clip.gd -- <out dir> [way] [speed] [old]
## old: the tactical clips as cut (SoldierModel.phase_fix off), for a before/after.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0]
	var way := deg_to_rad(float(args[1])) if args.size() > 1 else deg_to_rad(-45.0)
	var speed := float(args[2]) if args.size() > 2 else 1.0
	var model_script: GDScript = load("res://scenes/range/soldier_model.gd")
	if args.has("old"):
		model_script.set("phase_fix", false)
	DirAccess.make_dir_recursive_absolute(out)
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
	sun.rotation = Vector3(deg_to_rad(-55), deg_to_rad(30), 0)
	sun.shadow_enabled = true
	world.add_child(sun)
	# A floor in squares of 25 cm, so the eye reads the ground going by.
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	floor_mesh.mesh.size = Vector2(80, 80)
	var fm := StandardMaterial3D.new()
	var img := Image.create(8, 8, false, Image.FORMAT_RGB8)
	for y in 8:
		for x in 8:
			img.set_pixel(x, y, Color("9c8f78") if (x / 4 + y / 4) % 2 == 0 else Color("8a7e69"))
	fm.albedo_texture = ImageTexture.create_from_image(img)
	fm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	fm.uv1_scale = Vector3(160, 160, 1)
	floor_mesh.mesh.surface_set_material(0, fm)
	world.add_child(floor_mesh)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.current = true
	cam.fov = 40
	var s: Node3D = model_script.new()
	s.manual_animation = true
	world.add_child(s)
	for i in 3:
		await process_frame
	var skel: Skeleton3D = s.find_children("*", "Skeleton3D", true, false)[0]
	var feet := [skel.find_bone("Bip01 L Foot"), skel.find_bone("Bip01 R Foot")]
	var mark_mat := StandardMaterial3D.new()
	mark_mat.albedo_color = Color(0.85, 0.1, 0.08)
	mark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var travel := Vector3(-sin(way), 0.0, -cos(way))
	var dt := 1.0 / 60.0
	var planted := [false, false]
	var lowest := INF
	var frame := 0
	for i in 60 * 4:
		var st: Dictionary = s.legs_for(way, speed)
		var turn := float(st["turn"])
		s.backward = bool(st["backward"])
		s.move_off = way - turn
		s.rotation.y = turn
		s.position += travel * speed * dt
		s.animate(speed, 0.0, 0.0, 0.0, 1.0)
		s.step_animation(dt)
		await process_frame
		for k in 2:
			var p := skel.global_transform * skel.get_bone_global_pose(feet[k]).origin
			if i > 30:
				lowest = minf(lowest, p.y)
			var down := i > 60 and p.y < lowest + 0.02
			if down and not planted[k]:
				var m := MeshInstance3D.new()
				var disc := CylinderMesh.new()
				disc.top_radius = 0.045
				disc.bottom_radius = 0.045
				disc.height = 0.004
				m.mesh = disc
				m.material_override = mark_mat
				world.add_child(m)
				m.global_position = Vector3(p.x, 0.003, p.z)
			planted[k] = down
		# Beside and ahead of him, low, looking at his feet.
		var side := travel.cross(Vector3.UP)
		cam.position = s.position + side * 3.4 + travel * 1.6 + Vector3(0, 1.3, 0)
		cam.look_at(s.position + Vector3(0, 0.7, 0))
		if i >= 90 and i % 3 == 0:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/f%03d.png" % [out, frame])
			frame += 1
	quit()
