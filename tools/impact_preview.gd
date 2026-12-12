extends SceneTree
## A round into water and a round glancing off a wall (RangeFx.shot / ricochet), at moments after:
##   xvfb-run godot --path . --resolution 960x540 --script res://tools/impact_preview.gd -- <out_dir>
## Writes water_<i>.png (0.05, 0.2, 0.45 s after) and ricochet_<i>.png (0.03, 0.07, 0.14 s after,
## at dusk, where a glancing round's streak shows), and prints what each played.

const WATER_TIMES := [0.05, 0.2, 0.45]
const RICOCHET_TIMES := [0.03, 0.07, 0.14]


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
	sun.rotation = Vector3(deg_to_rad(-40), deg_to_rad(-30), 0)
	world.add_child(sun)
	# A river 30 m across (its face at y 0), its banks of sand at y 0.4.
	var water := MeshInstance3D.new()
	var wq := PlaneMesh.new()
	wq.size = Vector2(30, 60)
	water.mesh = wq
	water.position = Vector3(0, 0, -20)
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color("35576a")
	wm.metallic_specular = 0.8
	wm.roughness = 0.15
	water.material_override = wm
	world.add_child(water)
	for side in [-1.0, 1.0]:
		var bank := MeshInstance3D.new()
		var bb := BoxMesh.new()
		bb.size = Vector3(20, 0.8, 60)
		bank.mesh = bb
		bank.position = Vector3(side * 25.0, 0.0, -20)
		var bmat := StandardMaterial3D.new()
		bmat.albedo_color = Color("b59f7c")
		bank.material_override = bmat
		world.add_child(bank)
	# A stone wall on the right bank, along the line of fire (for the glancing round).
	var wall := MeshInstance3D.new()
	var wb := BoxMesh.new()
	wb.size = Vector3(0.4, 3.0, 14.0)
	wall.mesh = wb
	wall.position = Vector3(16.0, 1.9, -16.0)
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color("9c968c")
	wall.material_override = stone
	world.add_child(wall)
	var cam := Camera3D.new()
	cam.fov = 50
	world.add_child(cam)
	cam.current = true
	var fx: RangeFx = load("res://scenes/range/range_fx.gd").new()
	world.add_child(fx)
	fx.water_height = func(x: float, z: float) -> float:
		return 0.0 if absf(x) < 15.0 and z < 10.0 and z > -50.0 else -INF
	await process_frame
	# Into the river: from the bank, down onto its bed (the ray's hit) 25 m off.
	var from := Vector3(-16.0, 2.0, 0.0)
	var bed := Vector3(-2.0, -1.5, -22.0)
	# (It meets the face at about (-8, 0, -12.6).)
	cam.position = Vector3(-2.0, 1.3, -5.5)
	cam.look_at(Vector3(-8.0, 0.6, -12.6))
	for i in WATER_TIMES.size():
		fx.played.clear()
		fx.shot(from, bed, RangeFx.Surface.SAND, Vector3.UP)
		await _wait(WATER_TIMES[i])
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("water_%d.png" % i))
		print("water ", i, " ", fx.played)
		await _wait(1.2)
	# At dusk, along the wall: the round glances off and flies on.
	fx.darkness = 0.6
	env.environment.background_color = Color("39414c")
	env.environment.ambient_light_energy = 0.25
	sun.light_energy = 0.25
	var shooter := Vector3(12.0, 1.6, 2.0)
	var hit := Vector3(15.8, 1.7, -14.0)
	cam.position = Vector3(10.5, 1.8, -8.0)
	cam.look_at(Vector3(15.0, 1.8, -17.0))
	for i in RICOCHET_TIMES.size():
		fx.played.clear()
		fx.shot(shooter, hit, RangeFx.Surface.CONCRETE, Vector3(-1, 0, 0))
		fx.ricochet(hit, hit - shooter, Vector3(-1, 0, 0))
		await _wait(RICOCHET_TIMES[i])
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("ricochet_%d.png" % i))
		print("ricochet ", i, " ", fx.played)
		await _wait(1.2)
	# Holes by surface, in daylight: three panels (sand, stone, steel), six rounds in each.
	fx.darkness = 0.0
	env.environment.background_color = Color("a9b4bd")
	env.environment.ambient_light_energy = 0.7
	sun.light_energy = 1.0
	var colours := {RangeFx.Surface.SAND: Color("c2a77f"), RangeFx.Surface.CONCRETE: Color("9c968c"), RangeFx.Surface.METAL: Color("4f5a52")}
	var x := -1.0
	for surface: int in colours:
		var panel := MeshInstance3D.new()
		var pb := BoxMesh.new()
		pb.size = Vector3(0.9, 0.9, 0.05)
		panel.mesh = pb
		panel.position = Vector3(x, 1.5, -40.0)
		var pm := StandardMaterial3D.new()
		pm.albedo_color = colours[surface]
		pm.metallic = 0.6 if surface == RangeFx.Surface.METAL else 0.0
		pm.roughness = 0.5 if surface == RangeFx.Surface.METAL else 1.0
		panel.material_override = pm
		world.add_child(panel)
		for k in 6:
			var at := Vector3(x + randf_range(-0.3, 0.3), 1.5 + randf_range(-0.3, 0.3), -40.0 + 0.026)
			fx.impact(at, Vector3(0, 0, 1), surface)
		x += 1.0
	cam.position = Vector3(0.0, 1.5, -38.3)
	cam.look_at(Vector3(0.0, 1.5, -40.0))
	await _wait(1.5)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join("holes.png"))
	quit()
