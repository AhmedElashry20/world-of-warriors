extends SceneTree
## Renders every man's avatar in his own clothes, one picture each, from the front (to choose
## bodies, as for the life-mode player).
##   godot --path . --resolution 1280x720 --script res://tools/avatar_lineup.gd -- <out_dir>

const LOOKS := [
	["male_adult_01", {}], ["male_adult_02", {}], ["male_adult_03", {}], ["male_adult_04", {}],
	["male_adult_05", {}], ["male_adult_08", {}], ["military_male_01", {}],
]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://"
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("b9a88c")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("c9c4bb")
	env.environment.ambient_light_energy = 0.6
	env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-40), deg_to_rad(200), 0)
	sun.shadow_enabled = true
	world.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 30
	world.add_child(cam)
	cam.current = true
	cam.position = Vector3(0.0, 1.2, -4.2)
	cam.look_at(Vector3(0, 1.0, 0))
	# One at a time, each picture named after the avatar (a row's left and right depend on which
	# way the camera looks).
	for i in LOOKS.size():
		var m := SoldierModel.new()
		m.avatar_name = LOOKS[i][0]
		m.armed = false
		world.add_child(m)
		for f in 30:
			m.act(0.0, "move")
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("avatar_%s.png" % LOOKS[i][0]))
		m.queue_free()
		await process_frame
	quit()
