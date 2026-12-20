extends SceneTree
## The sedan and the pickup in the noon light, from the front three-quarter and the side, for
## judging the cars' look:  godot --path . --resolution 1280x720 --script res://tools/car_preview.gd -- <out.png>


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	world.add_child(sun)
	sun.shadow_enabled = true
	var env := WorldEnvironment.new()
	env.environment = TimeOfDay.environment("noon_city", sun)
	world.add_child(env)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	ground.mesh = plane
	ground.material_override = MapKit.ground("gravelly_sand", 3.0, "2k", Color.WHITE, 0.0, 0.2)
	world.add_child(ground)
	var a := Node3D.new()
	world.add_child(a)
	CarModel.build(a, Color(0.78, 0.8, 0.82))
	a.position = Vector3(-2.6, 0, 0)
	a.rotation.y = deg_to_rad(-35)
	var b := Node3D.new()
	world.add_child(b)
	CarModel.build_pickup(b, Color(0.62, 0.55, 0.42))
	b.position = Vector3(2.8, 0, 1.0)
	b.rotation.y = deg_to_rad(80)
	var cam := Camera3D.new()
	cam.fov = 55
	world.add_child(cam)
	var eye := Vector3(0, 2.4, -8.5)
	cam.transform = Transform3D(Basis.looking_at(Vector3(0, 0.7, 0) - eye), eye)
	for i in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	quit()
