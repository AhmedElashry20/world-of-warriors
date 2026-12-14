extends SceneTree
## Rounds into each surface side by side, in daylight, for a look (RangeFx.impact):
##   xvfb-run godot --path . --resolution 1280x540 --rendering-driver opengl3 \
##     --script res://tools/impact_gallery.gd -- <out_dir>
## Five panels left to right: sand, plaster, steel, a plank door hit as it was tagged before part 13
## (stone), the same door as wood. Writes impacts_puff.png (0.07 s after a round each) and
## impacts_marks.png (six rounds each, 1.5 s after, the dust gone), and prints the sounds played.

const PUFF_AT := 0.07


func _initialize() -> void:
	_run.call_deferred()


func _wait(s: float) -> void:
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < int(s * 1000.0):
		await process_frame


func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("a9b4bd")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("cfd3d6")
	env.environment.ambient_light_energy = 0.7
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-35), deg_to_rad(-25), 0)
	world.add_child(sun)
	var planks: Texture2D = load("res://assets/textures/old_planks_02/old_planks_02_diff_1k.jpg")
	var panels := [
		[RangeFx.Surface.SAND, Color("c2a77f"), null],
		[RangeFx.Surface.CONCRETE, Color("b8b0a2"), null],
		[RangeFx.Surface.METAL, Color("4f5a52"), null],
		[RangeFx.Surface.CONCRETE, Color(0.72, 0.56, 0.42), planks],
		[RangeFx.Surface.WOOD, Color(0.72, 0.56, 0.42), planks],
	]
	var xs: Array[float] = []
	for i in panels.size():
		var x := (float(i) - 2.0) * 1.1
		xs.append(x)
		var panel := MeshInstance3D.new()
		var pb := BoxMesh.new()
		pb.size = Vector3(1.0, 1.6, 0.06)
		panel.mesh = pb
		panel.position = Vector3(x, 1.0, 0.0)
		var pm := StandardMaterial3D.new()
		pm.albedo_color = panels[i][1]
		if panels[i][2]:
			pm.albedo_texture = panels[i][2]
		pm.metallic = 0.6 if panels[i][0] == RangeFx.Surface.METAL else 0.0
		pm.roughness = 0.5 if panels[i][0] == RangeFx.Surface.METAL else 0.9
		panel.material_override = pm
		world.add_child(panel)
	var cam := Camera3D.new()
	cam.fov = 50
	world.add_child(cam)
	cam.current = true
	cam.position = Vector3(0.0, 1.05, 3.4)
	cam.look_at(Vector3(0.0, 1.0, 0.0))
	var fx: RangeFx = load("res://scenes/range/range_fx.gd").new()
	world.add_child(fx)
	await _wait(0.5)
	var face := 0.031
	# One round each, all at once, caught as the dust and the bits fly.
	fx.played.clear()
	for i in panels.size():
		fx.impact(Vector3(xs[i], 1.25, face), Vector3(0, 0, 1), panels[i][0])
	await _wait(PUFF_AT)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join("impacts_puff.png"))
	print("puff sounds ", fx.played)
	# Six more each, then wait for the air to clear: what stays on each face.
	await _wait(1.5)
	seed(13)
	for k in 6:
		for i in panels.size():
			fx.impact(Vector3(xs[i] + randf_range(-0.3, 0.3), 0.85 + randf_range(-0.35, 0.35), face), Vector3(0, 0, 1), panels[i][0])
		await process_frame
	await _wait(2.0)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join("impacts_marks.png"))
	quit()
