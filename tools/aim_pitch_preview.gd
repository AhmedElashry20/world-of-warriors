extends SceneTree
## A soldier aiming down, level and up, seen from the side, as another player sees him (for how
## the body bends with the look):
##   godot --path . --resolution 1200x600 --script res://tools/aim_pitch_preview.gd -- <out.png> [nobend] [low] [close]
## `nobend`: the spine and head stay upright (the look before); `low`: at the low ready instead of
## aimed; `close`: the head and shoulders, three-quarters from the front (for the cheek on the stock).
## Prints the spine's bend and the muzzle's height for each.

const PITCHES := [-0.6, 0.0, 0.6]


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
	var model := SoldierModel.new()
	world.add_child(model)
	model.rotation.y = PI * 0.5
	model.bend_with_look = not args.has("nobend")
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.current = true
	cam.fov = 40
	cam.position = Vector3(0, 1.25, 3.6)
	cam.look_at(Vector3(0, 1.15, 0))
	if args.has("close"):
		model.rotation.y = PI * 0.8
		cam.fov = 30
		cam.position = Vector3(0.0, 1.6, 2.2)
		cam.look_at(Vector3(0.0, 1.45, 0.0))
	var shots: Array[Image] = []
	for p: float in PITCHES:
		for f in 40:
			model.animate(0.0, 0.0, p, 0.0, 0.0 if args.has("low") else 1.0)
			await process_frame
		await RenderingServer.frame_post_draw
		shots.append(root.get_texture().get_image())
		print("  pitch %+.1f  spine bend %+.2f rad  head %s  muzzle y %.3f" % [p, model._bend, model._head, model.muzzle_global().y])
	var w := shots[0].get_width() / 3
	var h := shots[0].get_height()
	var sheet := Image.create(w * 3, h, false, shots[0].get_format())
	for k in 3:
		sheet.blit_rect(shots[k], Rect2i(shots[k].get_width() / 2 - w / 2, 0, w, h), Vector2i(w * k, 0))
	sheet.save_png(out)
	quit()
