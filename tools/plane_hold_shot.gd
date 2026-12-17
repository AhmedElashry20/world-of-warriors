extends Node
## The transport's hold as the rider sees it from his seat, looking aft to the ramp (the owner's
## v28 picture, Dec 17): the plane and its hold (PlaneHold) with its riders seated, under the
## hold's own lamps. For before/after pictures of the hold.
##   godot --path . --resolution 1230x540 --rendering-driver opengl3 res://tools/plane_hold_shot.tscn -- <out_dir> [name]
## (A scene, not a --script tool: the game's autoloads are needed by the plane and the bodies.)
## Writes hold_<name>.png.


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://"
	var label := args[1] if args.size() > 1 else "now"
	var world := Node3D.new()
	add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("8fb0d0")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("6a7078")
	env.environment.ambient_light_energy = 0.5
	env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-50), deg_to_rad(20), 0)
	world.add_child(sun)
	var plane := PlaneModel.new()
	world.add_child(plane)
	for i in 30:
		await get_tree().process_frame
	var hold := PlaneHold.new()
	plane.add_child(hold)
	await get_tree().process_frame
	hold.show_riders(6, [], false)
	var cam := Camera3D.new()
	cam.fov = 75
	world.add_child(cam)
	cam.current = true
	var eye := NetPlayer.plane_spot(0.0) + Vector3(0.0, 1.6, -1.0)
	cam.global_position = plane.to_global(eye)
	cam.look_at(plane.to_global(eye + Vector3(0.0, -0.35, 6.0)))
	for i in 20:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(out)
	img.save_png(out.path_join("hold_%s.png" % label))
	print("HOLD SHOT ", out.path_join("hold_%s.png" % label))
	get_tree().quit()
