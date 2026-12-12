extends SceneTree
## The rifle scope alone, from the front-left and from behind-right, on a neutral sandy floor under
## the noon sun:  godot --path . --resolution 960x540 --script res://tools/scope_preview.gd -- <out_dir>


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := OS.get_cmdline_user_args()[0]
	var world := Node3D.new()
	root.add_child(world)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.8
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-50), deg_to_rad(-40), 0)
	sun.shadow_enabled = true
	world.add_child(sun)
	var floor := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(4, 4)
	floor.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.3, 0.26, 0.21)
	fm.roughness = 0.95
	floor.material_override = fm
	floor.position.y = -0.04
	world.add_child(floor)
	var holder := Node3D.new()
	world.add_child(holder)
	var script_path: String = OS.get_cmdline_user_args()[1] if OS.get_cmdline_user_args().size() > 1 else ""
	if script_path != "":
		load(script_path).call("old_scope", holder, Vector3.ZERO)
	else:
		Viewmodel.build_scope(holder, Vector3.ZERO)
	var cam := Camera3D.new()
	cam.fov = 30
	world.add_child(cam)
	for v: Array in [["front", Vector3(-0.2, 0.09, -0.2)], ["back", Vector3(0.19, 0.08, 0.2)], ["lens", Vector3(-0.05, 0.03, -0.32)]]:
		cam.position = v[1]
		cam.look_at(Vector3(0, 0, 0))
		for i in 8:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("scope_%s.png" % v[0]))
	quit()
