extends SceneTree
## Moments of the soldier's clips side by side on the Rocketbox body, seen from the side, for picking
## a pose out of a clip (a jump's, a landing's):
##   godot --path . --resolution 1600x420 --script res://tools/animation/pose_strip.gd -- <out.png> <clip>@<seconds> ...
## Clips by file: a baked UAL clip's ("jump_start"), a 100STYLE one's ("swat_run") or a Rocketbox
## motion-capture file's ("m_run_fast_01"), up to 8. (Standalone: SoldierModel needs the autoloads.)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var specs := args.slice(1)
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("b9a88c")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("8f8a80")
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-40), deg_to_rad(30), 0)
	world.add_child(sun)
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	ground.mesh.size = Vector2(40, 10)
	world.add_child(ground)
	var lib := AnimationLibrary.new()
	var n := specs.size()
	for i in n:
		var parts: PackedStringArray = String(specs[i]).split("@")
		var body: Node3D = (load("res://assets/characters/military_male_01/military_male_01.fbx") as PackedScene).instantiate()
		world.add_child(body)
		body.position = Vector3((i - (n - 1) * 0.5) * 1.2, 0, 0)
		body.rotation.y = PI * 0.5
		var ap: AnimationPlayer = body.find_children("*", "AnimationPlayer", true, false)[0]
		if not lib.has_animation(parts[0]):
			lib.add_animation(parts[0], _clip(parts[0]))
		ap.add_animation_library("soldier", lib)
		ap.play("soldier/" + parts[0])
		ap.seek(float(parts[1]) if parts.size() > 1 else 0.0, true)
		ap.pause()
		var label := Label3D.new()
		label.text = String(specs[i])
		label.font_size = 24
		label.position = Vector3((i - (n - 1) * 0.5) * 1.2, 1.95, 0)
		world.add_child(label)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.current = true
	cam.fov = 30.0
	cam.position = Vector3(0, 1.0, maxf(3.0, n * 0.62))
	cam.look_at(Vector3(0, 0.95, 0))
	for f in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(args[0])
	quit()


func _clip(name: String) -> Animation:
	for path: String in ["res://assets/characters/animations/ual/%s.res", "res://assets/characters/animations/style100/%s.res"]:
		if ResourceLoader.exists(path % name):
			return load(path % name)
	var scene: Node = (load("res://assets/characters/animations/%s.fbx" % name) as PackedScene).instantiate()
	var ap: AnimationPlayer = scene.find_children("*", "AnimationPlayer", true, false)[0]
	var anim: Animation = ap.get_animation(ap.get_animation_list()[0]).duplicate(true)
	scene.free()
	return anim
