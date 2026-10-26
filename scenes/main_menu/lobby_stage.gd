class_name LobbyStage
extends SubViewportContainer
## The lobby's 3D backdrop (as Call of Duty Mobile's and PUBG Mobile's lobbies stand the player's
## soldier in the middle of a lit place): the soldier at ease on sand before a mud-brick wall at
## dusk, a little turned, idling. Its own world, drawn behind the lobby's buttons.

var soldier: Node3D
var _view: SubViewport
var _cam: Camera3D


func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_2X if not OS.has_feature("mobile") else Viewport.MSAA_DISABLED
	add_child(_view)
	var world := Node3D.new()
	_view.add_child(world)

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("1b2235")
	sky_mat.sky_horizon_color = Color("c8805a")
	sky_mat.ground_horizon_color = Color("8a5a3e")
	sky_mat.ground_bottom_color = Color("2a1d17")
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color("b9785a")
	env.fog_density = 0.005
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)

	# A low warm sun from the side behind, and a cooler fill from the front.
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-14), deg_to_rad(-130), 0)
	sun.light_color = Color("ffb27a")
	sun.light_energy = 1.6
	sun.shadow_enabled = true
	world.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation = Vector3(deg_to_rad(-25), deg_to_rad(20), 0)
	fill.light_color = Color("9fb3d6")
	fill.light_energy = 0.45
	world.add_child(fill)

	# Sand underfoot, a plastered mud-brick wall with its crenellations behind (the cities' own
	# textures), date palms over it, crates by it.
	_box(world, Vector3(40, 0.2, 40), Vector3(0, -0.1, 0), MapKit.pbr("gravelly_sand", 3.0))
	var mud := MapKit.building("grey_plaster_03", 2.0, "1k", Color(0.93, 0.84, 0.7))
	_box(world, Vector3(18, 3.2, 0.7), Vector3(0, 1.6, -4.5), mud)
	for i in 16:
		_box(world, Vector3(0.55, 0.55, 0.7), Vector3(-8.6 + i * 1.15, 3.45, -4.5), mud)
	var door := StandardMaterial3D.new()
	door.albedo_color = Color("4a2e1d")
	door.roughness = 0.8
	_box(world, Vector3(1.5, 2.4, 0.2), Vector3(3.4, 1.2, -4.1), door)
	var palm := CityMap._palm_mesh()
	for at: Vector3 in [Vector3(-4.6, 0, -6.5), Vector3(5.4, 0, -7.2), Vector3(1.8, 0, -9.0)]:
		var mi := MeshInstance3D.new()
		mi.mesh = palm
		mi.position = at
		mi.rotation.y = at.x
		world.add_child(mi)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color("6b4a2e")
	wood.roughness = 0.9
	_box(world, Vector3(1.0, 0.8, 0.8), Vector3(-2.6, 0.4, -3.2), wood)
	_box(world, Vector3(0.8, 0.6, 0.8), Vector3(-1.7, 0.3, -3.5), wood)
	_box(world, Vector3(0.7, 0.7, 0.7), Vector3(-2.5, 1.15, -3.25), wood)

	soldier = load("res://scenes/range/soldier_model.gd").new()
	soldier.set("team", 0)
	world.add_child(soldier)
	# Facing the camera (the model faces -Z), a little turned.
	soldier.rotation.y = PI - deg_to_rad(18)

	# A soft warm light on the soldier from the camera's side, as a lobby lights its hero.
	var key := OmniLight3D.new()
	key.position = Vector3(1.4, 2.3, 2.4)
	key.light_color = Color("ffd2a8")
	key.light_energy = 1.4
	key.omni_range = 7.0
	world.add_child(key)

	_cam = Camera3D.new()
	_cam.fov = 38.0
	world.add_child(_cam)
	_cam.position = Vector3(0.0, 1.3, 4.6)
	_cam.look_at(Vector3(0.0, 1.25, 0.0))
	_cam.current = true


func _process(_dt: float) -> void:
	if soldier and soldier.has_method("animate"):
		# Standing at ease, the rifle at the low ready.
		soldier.animate(0.0, 0.0, 0.0, 0.0, 0.0)


func _box(parent: Node3D, size: Vector3, at: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = at
	parent.add_child(mi)
