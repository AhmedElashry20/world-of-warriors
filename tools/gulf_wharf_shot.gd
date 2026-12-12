extends SceneTree
## A picture of Dubai Creek's moored boats (styles/gulf.gd boats()) from a little way off:
##   godot --path . --resolution 1280x720 --script res://tools/gulf_wharf_shot.gd -- <city> <out.png> [which boat] [model | "street:Name" | "at:ex,ey,ez,tx,ty,tz"]

var _map: Node3D
var _out := ""
var _frames := 0
var _cam: Camera3D


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var city := args[0] if args.size() > 0 else "dubai"
	_out = args[1] if args.size() > 1 else "/tmp/wharf.png"
	var which := int(args[2]) if args.size() > 2 else 0
	var model := args[3] if args.size() > 3 else "gulf_dhow_01"
	_map = (load("res://scenes/maps/city_map.gd") as GDScript).new()
	root.add_child(_map)
	_map.build(city, false)
	# (Or down a street by its name, "street:Gold Souk": from eye height at its point `which`.)
	if model.begins_with("street:"):
		_street_view(model.substr(7), which)
		return
	# (Or from any point at any point, "at:ex,ey,ez,tx,ty,tz": a landmark from the air.)
	if model.begins_with("at:"):
		var q := model.substr(3).split(",")
		var eye := Vector3(float(q[0]), float(q[1]), float(q[2]))
		_cam = Camera3D.new()
		root.add_child(_cam)
		_cam.far = 4000.0
		_cam.transform = Transform3D(Basis.looking_at(Vector3(float(q[3]), float(q[4]), float(q[5])) - eye), eye)
		_cam.current = true
		_light()
		return
	var mesh := MapKit.merged_mesh(model)
	var spots: Array[Transform3D] = []
	for mmi: MultiMeshInstance3D in _map.find_children("*", "MultiMeshInstance3D", true, false):
		if mmi.multimesh and mmi.multimesh.mesh == mesh:
			for i in mmi.multimesh.instance_count:
				spots.append(mmi.global_transform * mmi.multimesh.get_instance_transform(i))
	print("WHARF %s: %d of %s" % [city, spots.size(), model])
	if spots.is_empty():
		quit(1)
		return
	spots.sort_custom(func(a: Transform3D, b: Transform3D) -> bool:
		return Vector2(a.origin.x, a.origin.z).distance_to(_map.play_centre()) < Vector2(b.origin.x, b.origin.z).distance_to(_map.play_centre()))
	var at := spots[mini(which, spots.size() - 1)].origin
	var side := spots[mini(which, spots.size() - 1)].basis.z.normalized()
	_cam = Camera3D.new()
	root.add_child(_cam)
	_cam.far = 2000.0
	# (From over the water, out from the bank.)
	if not _map._in_water(Vector2(at.x + side.x * 40.0, at.z + side.z * 40.0)):
		side = -side
	var along := spots[mini(which, spots.size() - 1)].basis.x.normalized()
	var eye := at + side * 38.0 + along * 22.0 + Vector3(0, 12.0, 0)
	_cam.transform = Transform3D(Basis.looking_at(at + Vector3(0, 1.5, 0) - eye), eye)
	print("WHARF boat at %s, camera at %s" % [at, eye])
	_cam.current = true
	_light()


func _street_view(name: String, which: int) -> void:
	for st: Dictionary in _map.data["streets"]:
		if String(st["name"]) != name:
			continue
		var pts: Array = st["pts"]
		var i := clampi(which, 0, pts.size() - 2)
		var a := Vector3(pts[i][0], 1.7, pts[i][1])
		var b := Vector3(pts[i + 1][0], 1.7, pts[i + 1][1])
		_cam = Camera3D.new()
		root.add_child(_cam)
		_cam.far = 2000.0
		_cam.transform = Transform3D(Basis.looking_at(b - a + Vector3(0, 0.6, 0)), a)
		_cam.current = true
		print("WHARF street %s from %s" % [name, a])
		_light()
		return
	print("WHARF no street ", name)
	quit(1)


func _light() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	sun.shadow_enabled = true
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_SKY
	env.environment.sky = Sky.new()
	env.environment.sky.sky_material = ProceduralSkyMaterial.new()
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	root.add_child(env)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 40 or (_map and _map.get("facades_pending")):
		return false
	if _frames < 60:
		return false
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(_out)
	print("WHARF saved ", _out)
	return true
