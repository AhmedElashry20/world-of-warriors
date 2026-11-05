extends SceneTree
## Another player going prone, as you see him: from the side, a strip of frames from the moment he
## goes down until he lies still (for the move down: ProneDrop):
##   godot --path . --resolution 640x480 --script res://tools/prone_preview.gd -- <out.png> [knocked]
## `knocked`: knocked down (waiting for a revive) and lying there.

const FRAMES := 8
const EVERY := 0.12


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := OS.get_cmdline_user_args()[0]
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("b9a88c")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("c9c4bb")
	env.environment.ambient_light_energy = 0.7
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-50), deg_to_rad(30), 0)
	world.add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	floor_mesh.mesh.size = Vector2(30, 30)
	world.add_child(floor_mesh)
	var p: Node = load("res://scenes/range/net_player.gd").new()
	p.setup(10, BalanceConfig.new(), load("res://data/weapons/rifle.tres"), false)
	world.add_child(p)
	p.global_position = Vector3.ZERO
	p.yaw = PI * 0.5
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.current = true
	cam.fov = 50
	cam.position = Vector3(0.0, 1.0, 3.6)
	cam.look_at(Vector3(0.0, 0.7, 0.0))
	for i in 60:
		await process_frame
	p.set_stance(FpsMovement.PRONE)
	if OS.get_cmdline_user_args().has("knocked"):
		p.knocked = true
	var shots: Array[Image] = []
	var t := 0.0
	var next := 0.0
	while shots.size() < FRAMES:
		await process_frame
		t += 1.0 / 60.0
		if t >= next:
			await RenderingServer.frame_post_draw
			shots.append(root.get_texture().get_image())
			next += EVERY
	var w := shots[0].get_width()
	var h := shots[0].get_height()
	var sheet := Image.create(w * 4, h * 2, false, shots[0].get_format())
	for k in FRAMES:
		sheet.blit_rect(shots[k], Rect2i(0, 0, w, h), Vector2i(w * (k % 4), h * (k / 4)))
	sheet.save_png(out)
	quit()
