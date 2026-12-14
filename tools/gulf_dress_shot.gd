extends SceneTree
## Pictures of the street dress (styles/gulf.gd street_dress) close up, nearest the fighting area:
## a street-name plate, a bin and a row of shades, from a person's height:
##   godot --path . --resolution 1280x720 --script res://tools/gulf_dress_shot.gd -- <city> <out prefix> [which]

var _map: Node3D
var _cam: Camera3D
var _frames := 0
var _shots: Array = []
var _prefix := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var city := args[0] if args.size() > 0 else "dubai"
	_prefix = args[1] if args.size() > 1 else "/tmp/dress"
	var which := int(args[2]) if args.size() > 2 else 0
	_map = (load("res://scenes/maps/city_map.gd") as GDScript).new()
	root.add_child(_map)
	_map.build(city, false)
	print("DRESS %s: %s" % [city, _map.props.get("street_dress")])
	var centre: Vector2 = _map.play_centre()
	var plates: Array = _map.find_children("StreetPlate_*", "Label3D", true, false)
	plates.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return Vector2(a.position.x, a.position.z).distance_to(centre) < Vector2(b.position.x, b.position.z).distance_to(centre))
	if not plates.is_empty():
		var p: Node3D = plates[mini(which, plates.size() - 1)]
		var face := p.transform.basis.z
		var eye := p.position + face * 6.0 - Vector3(0, 0.8, 0) + p.transform.basis.x * 2.0
		_shots.append(["plate", eye, p.position - Vector3(0, 0.6, 0)])
	var body: Node = _map.get_node_or_null("GulfStreetBins")
	if body:
		var bins: Array = body.get_children()
		bins.sort_custom(func(a: Node3D, b: Node3D) -> bool:
			return Vector2(a.position.x, a.position.z).distance_to(centre) < Vector2(b.position.x, b.position.z).distance_to(centre))
		if not bins.is_empty():
			var b: Node3D = bins[mini(which, bins.size() - 1)]
			var out := -b.transform.basis.z
			var eye := b.position + out * 4.5 + b.transform.basis.x * 2.5 + Vector3(0, 1.1, 0)
			_shots.append(["bin", eye, b.position + Vector3(0, 0.4, 0)])
	_cam = Camera3D.new()
	_cam.far = 2000.0
	root.add_child(_cam)
	_cam.current = true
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
	if _shots.is_empty():
		return true
	var shot: Array = _shots[0]
	if _frames == 1:
		_cam.transform = Transform3D(Basis.looking_at(shot[2] - shot[1]), shot[1])
	if _frames < 50 or (_map and _map.get("facades_pending")):
		return false
	var img := root.get_viewport().get_texture().get_image()
	img.save_png("%s_%s.png" % [_prefix, shot[0]])
	print("DRESS saved %s_%s.png at %s" % [_prefix, shot[0], shot[1]])
	_shots.pop_front()
	_frames = 0
	return _shots.is_empty()
