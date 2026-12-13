extends SceneTree
## The first-person rifle firing a burst (10 a second, half a second) and settling, through the
## real Viewmodel.update_pose with a real NetPlayer standing still:
##   godot --path . --resolution 640x360 --script res://tools/recoil_strip.gd -- <out.png> [shotgun]
## (With "shotgun": the pump gun, one shot at the start.)
## The weapon's offset from its hip pose printed each 1/30 s (the numbers are the check: the
## pictures it also saves show the stand-in player's own body before the camera).

const MOMENTS := [0, 2, 4, 8, 14, 22, 30, 44]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := OS.get_cmdline_user_args()[0]
	var pump := OS.get_cmdline_user_args().has("shotgun")
	var data: WeaponData = load("res://data/weapons/shotgun.tres" if pump else "res://data/weapons/rifle.tres")
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("9aa3ad")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("c9cdd2")
	env.environment.ambient_light_energy = 0.6
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-45), deg_to_rad(-30), 0)
	world.add_child(sun)
	var player: Node = load("res://scenes/range/net_player.gd").new()
	player.setup(80, BalanceConfig.new(), data, false)
	world.add_child(player)
	player.grounded = true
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
	var shots: Array[Image] = []
	for f in 46:
		# A shot every 6 frames (10 a second) for the first 30.
		if (f == 0) if pump else (f < 30 and f % 6 == 0):
			vm.fire(data, 0.0)
		vm.update_pose(player, dt)
		if f % 2 == 0:
			print("RECOIL f%02d pos %s rot %s" % [f, (vm.position - vm._hip_pose).snapped(Vector3.ONE * 0.001), vm.rotation.snapped(Vector3.ONE * 0.001)])
		await process_frame
		if f in MOMENTS:
			await RenderingServer.frame_post_draw
			shots.append(root.get_texture().get_image())
	var w := shots[0].get_width() / 2
	var h := shots[0].get_height() / 2
	var strip := Image.create(w * 4, h * 2, false, Image.FORMAT_RGBA8)
	for i in shots.size():
		shots[i].resize(w, h)
		strip.blit_rect(shots[i], Rect2i(0, 0, w, h), Vector2i((i % 4) * w, (i / 4) * h))
	strip.save_png(out)
	quit()
