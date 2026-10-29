extends SceneTree
## A baked clip (tools/bake_ual.gd) on the soldiers' Rocketbox body, seen from the side at four
## points through it, for checking the bake:
##   godot --path . --resolution 1280x420 --script res://tools/anim_preview.gd -- <out.png> <clip name> [<clip name> ...]
## One row of four per clip, stacked; prints the body's lowest and highest point.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0]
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
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	ground.mesh.size = Vector2(30, 30)
	world.add_child(ground)
	var bodies: Array[Node3D] = []
	var players: Array[AnimationPlayer] = []
	for i in 4:
		var body: Node3D = (load("res://assets/characters/military_male_01/military_male_01.fbx") as PackedScene).instantiate()
		world.add_child(body)
		body.position = Vector3((i - 1.5) * 1.6, 0, 0)
		# Facing +X: seen from the side by a camera on +Z.
		body.rotation.y = PI * 0.5
		var ap: AnimationPlayer = body.find_children("*", "AnimationPlayer", true, false)[0]
		var lib := AnimationLibrary.new()
		ap.add_animation_library("ual", lib)
		bodies.append(body)
		players.append(ap)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.current = true
	cam.position = Vector3(0, 1.0, 7.2)
	cam.look_at(Vector3(0, 0.8, 0))
	var rows: Array[Image] = []
	for name: String in args.slice(1):
		var anim: Animation = load("res://assets/characters/animations/ual/%s.res" % name)
		for i in 4:
			var lib: AnimationLibrary = players[i].get_animation_library("ual")
			if lib.has_animation(name):
				lib.remove_animation(name)
			lib.add_animation(name, anim)
			players[i].play("ual/" + name)
			players[i].seek(anim.length * i / 4.0, true)
			players[i].pause()
		for f in 6:
			await process_frame
		await RenderingServer.frame_post_draw
		rows.append(root.get_texture().get_image())
		var sk: Skeleton3D = bodies[0].find_children("*", "Skeleton3D", true, false)[0]
		var lo := INF
		var hi := -INF
		for b in sk.get_bone_count():
			var y := (sk.global_transform * sk.get_bone_global_pose(b)).origin.y
			lo = minf(lo, y)
			hi = maxf(hi, y)
		print("PREVIEW %s: %.2f s, speed %.2f, bones from %.2f to %.2f m" % [name, anim.length, float(anim.get_meta("speed", 0.0)), lo, hi])
	var w := rows[0].get_width()
	var h := rows[0].get_height()
	var sheet := Image.create(w, h * rows.size(), false, rows[0].get_format())
	for k in rows.size():
		sheet.blit_rect(rows[k], Rect2i(0, 0, w, h), Vector2i(0, h * k))
	sheet.save_png(out)
	quit()
