extends SceneTree
## Another player leaning left, upright and right, seen from behind (as from a corner he is
## leaning out of) and from the front:
##   godot --path . --resolution 1200x600 --script res://tools/lean_preview.gd -- <out_dir> [before]
## `before`: tipped 0.21 rad from the feet, as it was. `crouch`: crouched; `pistol`: with the pistol. Writes lean_back.png and lean_front.png.

const LEANS := [-1.0, 0.0, 1.0]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0]
	var before := args.has("before")
	var np: Script = load("res://scenes/range/net_player.gd")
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
	var floor_ := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(20, 20)
	floor_.mesh = pm
	world.add_child(floor_)
	var models: Array = []
	for i in LEANS.size():
		var holder := Node3D.new()
		world.add_child(holder)
		holder.position = Vector3((i - 1) * 1.3, 0, 0)
		var m: Node3D = load("res://scenes/range/soldier_model.gd").new()
		holder.add_child(m)
		if args.has("pistol"):
			m.set_weapon(1)
		models.append([holder, m])
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.current = true
	cam.fov = 40
	for view in ["back", "front"]:
		cam.position = Vector3(0, 1.3, 5.2 if view == "back" else -5.2)
		cam.look_at(Vector3(0, 1.0, 0))
		for f in 12:
			for i in LEANS.size():
				var lean: float = LEANS[i]
				var holder: Node3D = models[i][0]
				var m: Node3D = models[i][1]
				holder.rotation = Vector3(0.0, 0.0, -lean * (0.21 if before else np.LEAN_TILT))
				m.side_bend = 0.0 if before else lean * np.LEAN_BEND
				m.animate(0.0, 1.0 if args.has("crouch") else 0.0, 0.0, 0.0, 1.0)
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("lean_%s.png" % view))
	quit()
