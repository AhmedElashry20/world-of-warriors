extends SceneTree
## FarCrowd's figures up close, standing, crouched and lying, for each team:
##   godot --path . --resolution 960x540 --script res://tools/far_crowd_preview.gd -- <out.png>


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.7, 0.8)
	env.environment.ambient_light_color = Color(0.7, 0.7, 0.7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	world.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(20, 20)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.76, 0.66, 0.5)
	ground.material_override = gm
	world.add_child(ground)
	var crowd := FarCrowd.new()
	world.add_child(crowd)
	var bodies: Array = []
	var stances := [FpsMovement.STAND, FpsMovement.CROUCH, FpsMovement.PRONE]
	for team in 2:
		for k in 3:
			bodies.append([Vector3(-3.0 + k * 3.0, 0.0, -1.5 + team * 3.0), 0.6 - team * 1.2, stances[k], team])
	crowd.show_bodies(bodies)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.look_at_from_position(Vector3(0, 2.2, 7.5), Vector3(0, 0.7, 0))
	for i in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(out)
	print("PREVIEW saved %s, %d figures" % [out, crowd.multimesh.visible_instance_count])
	quit()
