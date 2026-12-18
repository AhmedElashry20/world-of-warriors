extends SceneTree
## Run with --script res://tools/canopy_probe.gd -- <existing image directory>.
## Build thirty riders but show one to compare the same silhouette and draw cost.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var model := load("res://scenes/range/chute_model.gd") as GDScript
	var settings := root.get_node("Settings")
	var original: int = settings.graphics
	var world := Node3D.new()
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.5, 0)
	world.add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("92b8d5")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("e7edf2")
	env.ambient_light_energy = 0.45
	var sky := WorldEnvironment.new()
	sky.environment = env
	world.add_child(sky)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.position = Vector3(3, 8, -7)
	cam.look_at(Vector3(0, 4.3, 0))
	cam.fov = 45
	var cords: PackedVector3Array
	var draws := -1
	var valid := true
	var quality := load("res://env/quality.gd") as GDScript
	for tier in [quality.LOW, quality.HIGH]:
		settings.graphics = tier
		var group := Node3D.new()
		world.add_child(group)
		for i in 30:
			var rider: Node3D = model.build()
			group.add_child(rider)
			rider.visible = i == 0
		var wing := group.get_child(0).get_child(0) as MeshInstance3D
		var lines := group.get_child(0).get_child(1) as MeshInstance3D
		var mesh := wing.mesh as ArrayMesh
		var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var weight := 0.0
		if tier == quality.LOW:
			cords = lines.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			valid = valid and mesh.get_blend_shape_count() == 0 and vertices.size() == 466 * 3
		else:
			valid = valid and cords == lines.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			for rider in group.get_children():
				valid = valid and rider.get_child(0).mesh == mesh and rider.get_child(1).mesh == lines.mesh
			var full: PackedVector3Array = mesh.surface_get_blend_shape_arrays(0)[0][Mesh.ARRAY_VERTEX]
			var travel := 0.0
			for i in full.size():
				travel = maxf(travel, vertices[i].distance_to(full[i]))
			valid = valid and is_equal_approx(travel, 0.04)
			weight = wing.get_blend_shape_value(0)
		var moving := false
		for i in 20:
			await RenderingServer.frame_post_draw
			if tier == quality.HIGH and not is_equal_approx(weight, wing.get_blend_shape_value(0)):
				moving = true
		var cost := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		print("Tier %d, triangles %d, draws %d, moving %s" % [tier, vertices.size() / 3, cost, moving])
		if tier == quality.LOW:
			draws = cost
		else:
			valid = valid and moving and cost == draws and cost > 0
		if OS.get_cmdline_user_args().size() > 0:
			var path := OS.get_cmdline_user_args()[0].path_join("canopy_%d.png" % tier)
			valid = root.get_texture().get_image().save_png(path) == OK and valid
		group.queue_free()
		await process_frame
	settings.graphics = original
	quit(0 if valid else 1)
