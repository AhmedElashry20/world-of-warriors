extends SceneTree
## A picture of the Living World's three people as the test bed's Life world shows them (their
## avatars and dress from LivingWorld.PEOPLE), talking:  Godot --path . --script res://tools/living_people_shot.gd -- <out.png>

var _out := ""
var _frames := 0
var _models: Array = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else "user://living_people.png"
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.78, 0.7, 0.58)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.7, 0.66, 0.6)
	env.environment.ambient_light_energy = 0.6
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	sun.light_energy = 1.1
	root.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(30, 30)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.72, 0.6, 0.44)
	ground.material_override = gm
	root.add_child(ground)
	# (loaded here, not named: the autoloads these scripts use exist only once the tree runs)
	var people: Array = load("res://scenes/world/living_world.gd").PEOPLE
	var model: Script = load("res://scenes/range/soldier_model.gd")
	var i := 0
	for p: Dictionary in people:
		var m: Node3D = model.new()
		m.avatar_name = String(p["avatar"])
		m.dress = p["dress"]
		m.armed = false
		m.manual_animation = true
		m.position = Vector3((i - 1) * 1.3, 0, 0)
		m.rotation.y = PI
		root.add_child(m)
		_models.append(m)
		i += 1
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.5, 4.2), Vector3(0, 1.0, 0))
	cam.make_current()


func _process(dt: float) -> bool:
	_frames += 1
	for m in _models:
		if m.is_inside_tree():
			m.act(0.0, "talk")
			m.step_animation(0.05)
	if _frames == 30:
		root.get_texture().get_image().save_png(_out)
		print("saved ", _out)
		return true
	return false
