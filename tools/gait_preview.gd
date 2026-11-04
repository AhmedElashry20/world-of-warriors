extends SceneTree
## A soldier (NIMR, armed) walking or running in place, seen from the side at eight moments through
## its stride, as another player sees it (for how the rifle and the arms move with the body):
##   godot --path . --resolution 1280x480 --script res://tools/gait_preview.gd -- <out.png> [speed m/s] [front] [twist=<radians>] [raised] [quarter] [crouch] [pistol]
## Prints the rifle's height and the chest's height at each moment (how much each moves).


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0]
	var speed := float(args[1]) if args.size() > 1 else 3.6
	var front := args.has("front")
	# "twist=<radians>": the chest turned from the hips (turning on the spot).
	var twist := 0.0
	for a in args:
		if a.begins_with("twist="):
			twist = float(a.substr(6))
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
	var model: Node3D = load("res://scenes/range/soldier_model.gd").new()
	world.add_child(model)
	if args.has("pistol"):
		model.set_weapon(1)
	model.rotation.y = 0.0 if front else PI * 0.5
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.current = true
	cam.position = Vector3(0, 1.2, 3.2) if front else Vector3(0, 1.2, 3.2)
	cam.look_at(Vector3(0, 1.0, 0))
	if args.has("quarter"):
		# Three-quarters from the front, closer (facing -Z: the camera ahead of him and to his right).
		model.rotation.y = 0.0
		cam.fov = 45
		cam.position = Vector3(1.3, 1.45, -2.6)
		cam.look_at(Vector3(0, 1.1, 0))
	var chest: int = model.skeleton.find_bone("Bip01 Spine2")
	var shots: Array[Image] = []
	var t := 0.0
	var dt := 1.0 / 60.0
	while shots.size() < 8:
		await process_frame
		t += dt
		model.twist = twist
		model.animate(speed, 1.0 if args.has("crouch") else 0.0, 0.0, 0.0, 1.0 if args.has("raised") else 0.0)
		if t > 1.5 and fmod(t - 1.5, 0.09) < dt:
			await RenderingServer.frame_post_draw
			shots.append(root.get_texture().get_image())
			var rifle: Node3D = model._rifle
			var c: Vector3 = model.skeleton.global_transform * model.skeleton.get_bone_global_pose(chest).origin if chest >= 0 else Vector3.ZERO
			print("  t %.2f  rifle y %.3f  chest y %.3f  rifle x %.3f  chest x %.3f" % [t, rifle.global_position.y, c.y, rifle.global_position.z, c.z])
	var w := shots[0].get_width() / 4
	var h := shots[0].get_height()
	var sheet := Image.create(w * 4, h * 2, false, shots[0].get_format())
	for k in 8:
		sheet.blit_rect(shots[k], Rect2i(shots[k].get_width() / 2 - w / 2, 0, w, h), Vector2i(w * (k % 4), h * (k / 4)))
	sheet.save_png(out)
	quit()
