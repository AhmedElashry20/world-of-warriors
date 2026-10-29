extends SceneTree
## The transport plane and the parachute, for a look:
##   godot --path . --resolution 1280x720 --script res://tools/plane_preview.gd -- <out dir>
## plane_top.png (from above, nose should point up the picture: -Z), plane_side.png, chute.png.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var dir := OS.get_cmdline_user_args()[0]
	var w := Node3D.new()
	root.add_child(w)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.5, 0)
	w.add_child(sun)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.62, 0.72, 0.82)
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.5
	we.environment = env
	w.add_child(we)
	var plane: Node3D = load("res://scenes/range/plane_model.gd").new()
	w.add_child(plane)
	var cam := Camera3D.new()
	w.add_child(cam)
	cam.fov = 50
	cam.position = Vector3(0, 60, 0.01)
	cam.look_at(Vector3.ZERO, Vector3.FORWARD)
	await _save(dir.path_join("plane_top.png"))
	cam.position = Vector3(-28, 6, -22)
	cam.look_at(Vector3(0, 0, 0))
	await _save(dir.path_join("plane_side.png"))
	plane.queue_free()
	var chute: Node3D = (load("res://scenes/range/chute_model.gd") as GDScript).build()
	w.add_child(chute)
	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.25
	cap.height = 1.8
	body.mesh = cap
	body.position = Vector3(0, 0.9, 0)
	w.add_child(body)
	cam.position = Vector3(7, 2.5, 7)
	cam.look_at(Vector3(0, 3.5, 0))
	await _save(dir.path_join("chute.png"))
	quit()


func _save(path: String) -> void:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
