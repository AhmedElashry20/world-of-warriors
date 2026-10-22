extends SceneTree
## Renders townspeople in traditional dress from the front, side and back, standing or walking,
## for quick checks of the Garment parts.
##   godot --path . --resolution 1280x720 --script res://tools/dress_preview.gd -- <out_dir> [speed]

const LOOKS := [
	["male_adult_01", {"robe": Color(0.86, 0.86, 0.84), "head": "ghutra", "bisht": Color(0.035, 0.03, 0.028)}],
	["male_adult_02", {"robe": Color(0.86, 0.86, 0.84), "head": "shemagh"}],
	["female_adult_01", {"robe": Color(0.03, 0.03, 0.035), "head": "tarha", "female": true}],
	["male_adult_03", {"robe": Color(0.86, 0.86, 0.84), "head": "shemagh", "bisht": Color(0.5, 0.37, 0.2)}],
	["female_adult_02", {"robe": Color(0.03, 0.03, 0.035), "head": "tarha", "female": true}],
	["male_adult_04", {"robe": Color(0.86, 0.86, 0.84), "head": "ghutra"}],
	["female_adult_04", {"robe": Color(0.03, 0.03, 0.035), "head": "tarha", "female": true}],
	["male_adult_05", {"robe": Color(0.5, 0.52, 0.55), "head": "shemagh"}],
	["male_adult_08", {"robe": Color(0.8, 0.78, 0.72), "head": "ghutra", "bisht": Color(0.22, 0.14, 0.08)}],
]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://"
	var speed := float(args[1]) if args.size() > 1 else 0.0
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
	var people: Array[SoldierModel] = []
	for i in LOOKS.size():
		var m := SoldierModel.new()
		m.avatar_name = LOOKS[i][0]
		m.dress = LOOKS[i][1].duplicate()
		m.female = LOOKS[i][1].get("female", false)
		m.armed = false
		m.variant = i
		m.position = Vector3((i - (LOOKS.size() - 1) * 0.5) * 0.85, 0, 0)
		world.add_child(m)
		people.append(m)
	var cam := Camera3D.new()
	cam.fov = 38
	world.add_child(cam)
	cam.current = true
	for i in 40:
		for m in people:
			m.act(speed, "move")
		await process_frame
	var views := {"front": Vector3(0.0, 1.3, -11.0), "side": Vector3(8.0, 1.3, -0.5), "back": Vector3(0.0, 1.5, 11.0),
		"close": Vector3(-1.1, 1.6, -1.6), "close2": Vector3(0.0, 1.6, -1.6), "close_back": Vector3(-0.85, 1.6, 1.6)}
	for v in views:
		cam.position = views[v]
		cam.look_at(Vector3(cam.position.x, 1.5, 0) if v.begins_with("close") else Vector3(0, 0.95, 0))
		for i in 4:
			for m in people:
				m.act(speed, "move")
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("dress_%s.png" % v))
	quit()
