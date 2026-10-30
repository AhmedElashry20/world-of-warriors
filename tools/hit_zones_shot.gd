extends SceneTree
## Where a shot counts as what (Hitscan), drawn over the soldier standing and crouched: the head
## (red), the body (yellow) and the legs (blue, below LEGS_TOP_*), see-through:
##   godot --path . --resolution 1280x640 --script res://tools/hit_zones_shot.gd -- <out.png> [before]
## With "before": as it was before the legs counted apart (the whole body yellow).


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := OS.get_cmdline_user_args()[0]
	var before := OS.get_cmdline_user_args().size() > 1 and OS.get_cmdline_user_args()[1] == "before"
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("b9a88c")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("c9c4bb")
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-45), deg_to_rad(35), 0)
	world.add_child(sun)
	for k in 2:
		var crouched := k == 1
		var at := Vector3(-0.8 + k * 1.6, 0, 0)
		var model := SoldierModel.new()
		world.add_child(model)
		model.position = at
		model.rotation.y = PI * 0.75
		var top := Hitscan.BODY_TOP_CROUCH if crouched else Hitscan.BODY_TOP_STAND
		var legs := Hitscan.LEGS_TOP_CROUCH if crouched else Hitscan.LEGS_TOP_STAND
		var head := Hitscan.HEAD_CROUCH if crouched else Hitscan.HEAD_STAND
		_zone(world, at + Vector3(0, head, 0), Hitscan.HEAD_RADIUS, 0.0, Color(1, 0.1, 0.1, 0.45))
		_zone(world, at + Vector3(0, (legs + top) * 0.5, 0), Hitscan.BODY_RADIUS, top - legs, Color(1, 0.85, 0.1, 0.4))
		_zone(world, at + Vector3(0, (Hitscan.BODY_BOTTOM + legs) * 0.5, 0), Hitscan.BODY_RADIUS, legs - Hitscan.BODY_BOTTOM, Color(1, 0.85, 0.1, 0.4) if before else Color(0.15, 0.45, 1, 0.45))
		for f in 40:
			await process_frame
			model.animate(0.0, 1.0 if crouched else 0.0, 0.0)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.current = true
	cam.position = Vector3(0, 1.0, 3.6)
	cam.look_at(Vector3(0, 0.85, 0))
	for f in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out)
	print("ZONES saved %s" % out)
	quit()


## A see-through ball (`height` 0) or upright cylinder at `centre`.
func _zone(parent: Node3D, centre: Vector3, radius: float, height: float, col: Color) -> void:
	var mi := MeshInstance3D.new()
	if height <= 0.0:
		var s := SphereMesh.new()
		s.radius = radius
		s.height = radius * 2.0
		mi.mesh = s
	else:
		var c := CylinderMesh.new()
		c.top_radius = radius
		c.bottom_radius = radius
		c.height = height
		mi.mesh = c
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.no_depth_test = true
	mi.material_override = m
	parent.add_child(mi)
	mi.position = centre
