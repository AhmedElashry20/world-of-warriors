extends SceneTree
## The muzzle's smoke alone (Viewmodel.muzzle_smoke), a few of them side by side before a light
## wall, each made a different way, to see which way draws it wrong on this renderer:
##   godot --path . --resolution 1280x720 --script res://tools/smoke_shot.gd -- <out.png> [sun=front|back] [fill] [at=<seconds>] <way> ...
## Ways: as_is (as the weapon in the hands makes it), unshaded, no_layer (not on the weapon's
## render layer), unshaded_no_layer, vertex_lit (lit per vertex), no_ramp (one colour, no ramp),
## keep_scale (the material keeps a particle's size); and, joined to any with "+": burst (made for
## 0.18 s only, as after a shot), moving (set in its place every frame, as the weapon's is),
## scaled (under a squeezed parent, as the weapon's holder).
## `sun=front`: the sun ahead of the eye (the smoke's faces turned from it); `fill`: with the
## weapon's own fill light (as Viewmodel adds it); `near`: 0.7 m from the eye, as a muzzle is.
## Prints each way's middle colour on the picture (and the wall's beside it).


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0]
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	var ways: Array[String] = []
	var sun_front := false
	var fill_on := false
	var at := 0.75
	var near := false
	for a in args.slice(1):
		if a == "sun=front":
			sun_front = true
		elif a == "sun=back":
			sun_front = false
		elif a == "fill":
			fill_on = true
		elif a.begins_with("at="):
			at = float(a.trim_prefix("at="))
		elif a == "near":
			near = true
		else:
			ways.append(a)
	if ways.is_empty():
		ways = ["as_is"]
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("9aa3ad")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("c9cdd2")
	env.environment.ambient_light_energy = 0.6
	env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	# Shining from behind the eye onto the wall, or from ahead of it into the eye.
	sun.rotation = Vector3(deg_to_rad(-45), deg_to_rad(160 if sun_front else -30), 0)
	sun.light_energy = 1.4
	world.add_child(sun)
	var wall := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(12.0, 6.0, 0.2)
	wall.mesh = box
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color("c9b98f")
	wall.material_override = wall_mat
	wall.position = Vector3(0.0, 0.0, -4.0)
	world.add_child(wall)
	var cam := Camera3D.new()
	cam.fov = 50
	world.add_child(cam)
	cam.current = true
	if fill_on:
		var fill := DirectionalLight3D.new()
		fill.rotation = Vector3(deg_to_rad(-55), deg_to_rad(-35), 0)
		fill.light_energy = 0.5
		fill.light_cull_mask = Viewmodel.VIEWMODEL_LAYER
		fill.shadow_enabled = false
		cam.add_child(fill)
	var spots: Array[Vector3] = []
	var smokes: Array[CPUParticles3D] = []
	var bursts: Array[CPUParticles3D] = []
	var movers: Array[CPUParticles3D] = []
	for i in ways.size():
		var p: CPUParticles3D = Viewmodel.muzzle_smoke()
		var mat := (p.mesh as QuadMesh).material as StandardMaterial3D
		var parent: Node3D = world
		for part: String in ways[i].split("+"):
			match part:
				"unshaded":
					mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				"no_layer":
					p.layers = 1
				"unshaded_no_layer":
					mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					p.layers = 1
				"vertex_lit":
					mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
				"no_ramp":
					p.color_ramp = null
					p.color = Color(0.7, 0.69, 0.67, 0.28)
				"keep_scale":
					mat.billboard_keep_scale = true
				"burst":
					bursts.append(p)
				"moving":
					movers.append(p)
				"scaled":
					# Under a parent squeezed as the weapon's holder is (NetPlayer.viewmodel_squeeze).
					parent = Node3D.new()
					parent.scale = Vector3(0.9, 0.9, 1.0)
					world.add_child(parent)
		var spot := Vector3((i - (ways.size() - 1) * 0.5) * 0.55, -0.1, -1.6) * (0.45 if near else 1.0)
		spots.append(spot)
		parent.add_child(p)
		p.global_position = spot
		smokes.append(p)
		p.emitting = true
	# Seconds of the game's time, not frames (a software renderer's frames are long): a `burst`
	# is made for the first 0.18 s only (as after a shot, SMOKE_AFTER); a `moving` one is set in
	# its place again every frame, a hair off (as the weapon's is); the picture at `at` seconds.
	var t := 0.0
	var f := 0
	while t < at:
		for p in smokes:
			if p in bursts and t >= 0.18:
				p.emitting = false
			if p in movers:
				p.global_position = spots[smokes.find(p)] + Vector3(0.0, 0.001 * sin(f * 0.7), 0.0)
		await process_frame
		t += root.get_process_delta_time()
		f += 1
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(out)
	var size := Vector2(img.get_size())
	for i in ways.size():
		# A little above the emitter, where the smoke stands thickest.
		var s := cam.unproject_position(spots[i] + Vector3(0.0, 0.12, -0.1)) / root.get_visible_rect().size * size
		var c := img.get_pixel(clampi(int(s.x), 0, int(size.x) - 1), clampi(int(s.y), 0, int(size.y) - 1))
		print("SMOKE %s: colour (%.2f, %.2f, %.2f)" % [ways[i], c.r, c.g, c.b])
	var w := img.get_pixel(20, int(size.y * 0.5))
	print("SMOKE wall: colour (%.2f, %.2f, %.2f)" % [w.r, w.g, w.b])
	quit()
