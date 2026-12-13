extends SceneTree
## The rifle in the hands firing a burst at a plastered wall 6 m off, as on the range: what the
## burst costs to draw and of the shot and of the wall just after (the owner, Dec 13: the fire button felt weak).
##   xvfb-run -a godot --path . --resolution 1280x720 --rendering-driver opengl3 --script res://tools/fire_feel_probe.gd -- <out_dir>
## Writes shot.png (the frame after the first shot, from the eye), hit.png (the wall 0.1 s after a
## shot, from 2.5 m) and prints the numbers.

const WALL := 6.0
const BURST := 10


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _info() -> Vector2i:
	return Vector2i(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))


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
	env.environment.ambient_light_energy = 0.6
	env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-45), deg_to_rad(-30), 0)
	sun.light_energy = 1.4
	world.add_child(sun)
	for spec in [[Vector3(40, 0.2, 40), Vector3(0, -1.7, -10), Color("b59f7c")], [Vector3(10, 4, 0.4), Vector3(0, 0.3, -WALL - 0.2), Color("c9c2b4")]]:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = spec[0]
		shape.shape = box
		body.add_child(shape)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = spec[0]
		mi.mesh = bm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = spec[2]
		mi.material_override = mat
		body.add_child(mi)
		body.position = spec[1]
		world.add_child(body)
	var cam := Camera3D.new()
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.fov = 90
	cam.near = 0.03
	world.add_child(cam)
	cam.current = true
	var vm: Node3D = load("res://scenes/range/viewmodel.gd").new()
	cam.add_child(vm)
	var fx: RangeFx = load("res://scenes/range/range_fx.gd").new()
	world.add_child(fx)
	await _frames(3)
	vm._use(0)
	vm.position = vm._hip_pose
	vm.rotation = vm._hip_rot
	vm.place_arms()
	await _frames(20)
	var rest := _info()
	var data: WeaponData = load("res://data/weapons/rifle.tres")
	var flash: MeshInstance3D = vm._flash
	# A burst at the wall, one shot every 5 frames (about 11 a second at 60).
	var peak := Vector2i.ZERO
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for s in BURST:
		var end := Vector3(rng.randf_range(-0.4, 0.4), rng.randf_range(-0.2, 0.3), -WALL + 0.01)
		fx.shot(vm.muzzle_global(), end, RangeFx.Surface.CONCRETE, Vector3.BACK, 1)
		fx.gunshot(data.sound_kind(), Vector3.ZERO, true, data.sound_pitch)
		vm.fire(data, 0.0)
		# (The flash is shown by Viewmodel.update_pose, which a player drives: here by hand.)
		flash.visible = true
		for i in 5:
			await process_frame
			peak = Vector2i(maxi(peak.x, _info().x), maxi(peak.y, _info().y))
			if s == 0 and i == 0:
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png(out.path_join("shot.png"))
			flash.visible = false
	for i in 40:
		await process_frame
		peak = Vector2i(maxi(peak.x, _info().x), maxi(peak.y, _info().y))
	# The wall from 2.5 m, a shot into it, 0.1 s on.
	vm.visible = false
	cam.fov = 60
	cam.position = Vector3(0.6, 0.2, -WALL + 2.5)
	cam.look_at(Vector3(0, 0, -WALL))
	await _frames(30)
	fx.shot(Vector3(0.3, 0.1, -WALL + 3.0), Vector3(0, 0, -WALL + 0.01), RangeFx.Surface.CONCRETE, Vector3.BACK, 1)
	Engine.max_fps = 60
	await _frames(6)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join("hit.png"))
	print("fire feel probe:")
	print("  at rest:      %d draw calls, %d primitives" % [rest.x, rest.y])
	print("  during burst: %d draw calls, %d primitives (most, %d shots at a wall)" % [peak.x, peak.y, BURST])
	print("  sounds: %s" % fx.played)
	quit()
