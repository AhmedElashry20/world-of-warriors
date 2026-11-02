extends SceneTree
## A round striking a body, seen from the shooter's side and from the side: the puff
## (RangeFx.impact, Surface.FLESH) at moments after the hit, against a dummy torso:
##   godot --path . --resolution 960x540 --script res://tools/blood_preview.gd -- <out_dir>
## Writes blood_<view>_<i>.png, view front|side, i = 0..2 (0.04, 0.12, 0.3 s after).
## A second argument sand|concrete|metal strikes a wall of that instead (the block taken as it).

const TIMES := [0.04, 0.12, 0.3]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	var surface := 3
	if args.size() > 1:
		surface = {"sand": 1, "concrete": 2, "metal": 4}.get(args[1], 3)
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("b9a88e")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("d0c8bc")
	env.environment.ambient_light_energy = 0.7
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-45), deg_to_rad(-35), 0)
	world.add_child(sun)
	# A torso-sized block 6 m ahead of the shooter (who looks along -Z).
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.45, 0.6, 0.25)
	body.mesh = bm
	body.position = Vector3(0, 1.3, -6.0)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("3d4232")
	body.material_override = m
	world.add_child(body)
	var cam := Camera3D.new()
	cam.fov = 40
	world.add_child(cam)
	cam.current = true
	var fx: Node3D = load("res://scenes/range/range_fx.gd").new()
	world.add_child(fx)
	await process_frame
	var hit_at := Vector3(0.05, 1.4, -6.0 + 0.125)
	var dir := Vector3(0, 0, -1)
	for view in ["front", "side"]:
		if view == "front":
			cam.position = Vector3(0.6, 1.55, -1.0)
			cam.look_at(Vector3(0, 1.35, -6.0))
		else:
			cam.position = Vector3(3.2, 1.45, -6.0)
			cam.look_at(Vector3(0, 1.35, -6.0))
		for i in TIMES.size():
			fx.impact(hit_at, -dir, surface)
			var start := Time.get_ticks_msec()
			while Time.get_ticks_msec() - start < int(float(TIMES[i]) * 1000.0):
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(out.path_join("blood_%s_%d.png" % [view, i]))
			# Let it die before the next.
			var wait := Time.get_ticks_msec()
			while Time.get_ticks_msec() - wait < 1200:
				await process_frame
	quit()
