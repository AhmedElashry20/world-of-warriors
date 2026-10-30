extends SceneTree
## Water and fire on their own in the noon light, for judging their look:
##   godot --path . --resolution 1280x720 --script res://tools/fx_preview.gd -- <out.png> [dusk]
## A pool of water in the foreground, a campfire's flames and smoke (FX flipbooks) behind it.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var world := Node3D.new()
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	world.add_child(sun)
	sun.shadow_enabled = true
	var env := WorldEnvironment.new()
	env.environment = TimeOfDay.environment("sunset" if args.size() > 1 else "noon_city", sun)
	world.add_child(env)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(80, 80)
	ground.mesh = plane
	ground.material_override = MapKit.ground("gravelly_sand", 3.0, "2k", Color.WHITE, 0.0, 0.2)
	world.add_child(ground)
	var water := MeshInstance3D.new()
	var wp := PlaneMesh.new()
	wp.size = Vector2(30, 14)
	water.mesh = wp
	water.position = Vector3(0, 0.04, 6)
	water.material_override = MapKit.water()
	world.add_child(water)
	var flames := CPUParticles3D.new()
	flames.amount = 30
	flames.lifetime = 0.8
	flames.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	flames.emission_sphere_radius = 0.28
	flames.direction = Vector3.UP
	flames.spread = 18.0
	flames.initial_velocity_min = 0.5
	flames.initial_velocity_max = 1.1
	flames.gravity = Vector3(0, 1.0, 0)
	flames.scale_amount_curve = FX.curve([Vector2(0, 0.6), Vector2(0.3, 1.0), Vector2(1, 0.1)])
	# (Drawn added together, so each flame faint: at full strength they piled into a white column.)
	flames.color_ramp = FX.ramp([Color(1, 0.78, 0.4, 0.5), Color(1, 0.5, 0.14, 0.42), Color(0.65, 0.12, 0.02, 0.0)])
	flames.mesh = FX.flame_mesh(Vector2(0.38, 0.6))
	flames.anim_speed_min = 1.0
	flames.anim_speed_max = 1.0
	flames.angle_min = -12.0
	flames.angle_max = 12.0
	flames.position = Vector3(0, 0.22, -2)
	world.add_child(flames)
	var smoke := CPUParticles3D.new()
	smoke.amount = 26
	smoke.lifetime = 4.5
	smoke.direction = Vector3.UP
	smoke.spread = 8.0
	smoke.initial_velocity_min = 0.5
	smoke.initial_velocity_max = 0.9
	smoke.scale_amount_curve = FX.curve([Vector2(0, 0.4), Vector2(1, 2.4)])
	smoke.color_ramp = FX.ramp([Color(0.35, 0.33, 0.3, 0.0), Color(0.35, 0.33, 0.31, 0.35), Color(0.5, 0.48, 0.45, 0.0)])
	smoke.mesh = FX.smoke_mesh(Vector2(0.8, 0.8))
	smoke.anim_offset_max = 1.0
	smoke.angle_min = -180.0
	smoke.angle_max = 180.0
	smoke.position = Vector3(0, 0.9, -2)
	world.add_child(smoke)
	var cam := Camera3D.new()
	cam.fov = 60
	world.add_child(cam)
	var eye := Vector3(0, 1.7, 14)
	cam.transform = Transform3D(Basis.looking_at(Vector3(0, 0.6, -2) - eye), eye)
	for i in 90:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(args[0])
	# And the fire close up (2.2 m away).
	eye = Vector3(0.6, 1.1, 0.2)
	cam.transform = Transform3D(Basis.looking_at(Vector3(0, 0.9, -2) - eye), eye)
	for i in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(args[0].get_basename() + "_fire.png")
	quit()
