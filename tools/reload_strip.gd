extends SceneTree
## The rifle's magazine reload in first person, through the real Viewmodel.update_pose with a real
## NetPlayer standing still (as tools/recoil_strip.gd), at a fifth, two fifths... of the way:
##   godot --path . --resolution 1280x720 --script res://tools/reload_strip.gd -- <out.png>
## Five frames side by side, a tactical reload (rounds left). The owner's phone is wider
## (--resolution 1280x562 for its 2460x1080).

const MOMENTS := [0.15, 0.3, 0.5, 0.7, 0.9]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := OS.get_cmdline_user_args()[0]
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("b59a78")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("c9cdd2")
	env.environment.ambient_light_energy = 0.6
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-45), deg_to_rad(-30), 0)
	world.add_child(sun)
	var player: Node = load("res://scenes/range/net_player.gd").new()
	player.setup(80, BalanceConfig.new(), load("res://data/weapons/rifle.tres"), false)
	world.add_child(player)
	player.grounded = true
	# (Its own body stood before the camera.)
	player.position = Vector3(0.0, -20.0, 0.0)
	var cam := Camera3D.new()
	cam.fov = 75
	cam.near = 0.03
	world.add_child(cam)
	cam.current = true
	var vm: Node3D = load("res://scenes/range/viewmodel.gd").new()
	cam.add_child(vm)
	var dt := 1.0 / 60.0
	for i in 30:
		vm.update_pose(player, dt)
		await process_frame
	var w: WeaponSim = player.weapon
	w.ammo = 9
	var total: float = w.data.reload_time
	w.reload_left = total
	var shots: Array[Image] = []
	var next := 0
	while w.reload_left > 0.0 and next < MOMENTS.size():
		w.reload_left = maxf(w.reload_left - dt, 0.0001)
		vm.update_pose(player, dt)
		await process_frame
		if 1.0 - w.reload_left / total >= MOMENTS[next]:
			await RenderingServer.frame_post_draw
			shots.append(root.get_texture().get_image())
			print("RELOAD %.2f pos %s rot %s" % [MOMENTS[next], vm.position.snapped(Vector3.ONE * 0.001), vm.rotation.snapped(Vector3.ONE * 0.001)])
			next += 1
	var sw := shots[0].get_width() / 2
	var sh := shots[0].get_height() / 2
	var strip := Image.create(sw * shots.size(), sh, false, Image.FORMAT_RGBA8)
	for i in shots.size():
		shots[i].resize(sw, sh)
		strip.blit_rect(shots[i], Rect2i(0, 0, sw, sh), Vector2i(i * sw, 0))
	strip.save_png(out)
	quit()
