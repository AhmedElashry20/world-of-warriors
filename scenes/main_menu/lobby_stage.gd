class_name LobbyStage
extends SubViewportContainer
## The lobby's 3D backdrop (as Call of Duty Mobile's and PUBG Mobile's lobbies stand the player's
## soldier in the middle of a lit place): the soldier at ease on sand before a mud-brick wall at
## dusk, a little turned, idling. Its own world, drawn behind the lobby's buttons.

var soldier: Node3D
## How many soldiers stand on the stage (the results' team: up to four side by side, as PUBG's
## end screen puts the squad on a stage), their team's uniform, and all of them.
var count := 1
var team := 0
## The player's own clothes (Outfits), worn by a lone soldier (the lobby); empty: the team's.
var outfit := {}
var soldiers: Array[Node3D] = []
var _view: SubViewport
## Metres between soldiers in a line-up.
const LINE_GAP := 1.5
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
	# The real sky at sunset (Poly Haven's industrial_sunset_puresky, CC0), as the battle's.
	var sky := Sky.new()
	var hdr: Texture2D = load("res://assets/hdri/industrial_sunset_puresky_1k.hdr")
	if hdr:
		var pano := PanoramaSkyMaterial.new()
		pano.panorama = hdr
		pano.energy_multiplier = 0.9
		sky.sky_material = pano
	else:
		var sky_mat := ProceduralSkyMaterial.new()
		sky_mat.sky_top_color = Color("1b2235")
		sky_mat.sky_horizon_color = Color("c8805a")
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

	# An outpost at the day's end (the owner, Dec 12: better than PUBG's lobby): sand underfoot, the
	# fort's wall and its gate behind, a sandbag post and stacked ammunition on one side, the pickup
	# on the other, palms over the wall, a lantern lit, dust drifting in the low sun.
	_box(world, Vector3(60, 0.2, 60), Vector3(0, -0.1, 0), MapKit.pbr("gravelly_sand", 3.0))
	_part(world, "modular_fort_01", "modular_fort_01_wall_thin_gate_01", Vector3(1.5, 0, -17.0), 90.0)
	_part(world, "modular_fort_01", "modular_fort_01_wall_thick_straight_01", Vector3(-9.5, 0, -17.0), 90.0)
	_part(world, "modular_fort_01", "modular_fort_01_wall_thick_straight_02", Vector3(12.0, 0, -17.0), 90.0)
	_part(world, "modular_fort_01", "modular_fort_01_tower_round", Vector3(-14.0, 0, -24.0), 0.0)
	_part(world, "sandbag_wall_01", "", Vector3(-3.1, 0, -2.4), 18.0)
	_part(world, "sandbag_wall_01", "", Vector3(-4.6, 0, -1.2), 70.0)
	_part(world, "old_military_crate", "old_military_crate_a", Vector3(2.5, 0, -2.6), -20.0)
	_part(world, "ammo_box", "", Vector3(1.9, 0, -1.7), 25.0)
	_part(world, "ammo_box", "", Vector3(2.15, 0.0, -2.05), -10.0)
	_part(world, "metal_jerrycan", "", Vector3(-2.0, 0, -1.6), 40.0)
	_part(world, "Barrel_01", "", Vector3(4.4, 0, -6.6), 0.0)
	_part(world, "barrel_03", "", Vector3(3.7, 0, -6.9), 30.0)
	var pick: PackedScene = load(CarModel.PICKUP_SCENE)
	if pick:
		var car: Node3D = pick.instantiate()
		car.position = Vector3(6.6, 0, -4.2)
		car.rotation.y = deg_to_rad(-120)
		world.add_child(car)
	var palm := CityMap._palm_mesh()
	for at: Vector3 in [Vector3(-4.6, 0, -20.5), Vector3(5.4, 0, -21.2), Vector3(-15.0, 0, -21.5), Vector3(13.5, 0, -22.0), Vector3(-1.0, 0, -23.0)]:
		var mi := MeshInstance3D.new()
		mi.mesh = palm
		mi.position = at
		mi.rotation.y = at.x
		world.add_child(mi)
	# The lantern on the crate, lit warm.
	_part(world, "Lantern_01", "", Vector3(1.45, 0.0, -2.0), 0.0)
	var glow := OmniLight3D.new()
	glow.position = Vector3(1.45, 0.35, -1.9)
	glow.light_color = Color("ffb35c")
	glow.light_energy = 1.6
	glow.omni_range = 3.0
	world.add_child(glow)
	# Dust in the air, slow, lit by the sun.
	world.add_child(_dust())

	for i in count:
		var s: Node3D = load("res://scenes/range/soldier_model.gd").new()
		s.set("team", -1 if count == 1 and not outfit.is_empty() else team)
		if count == 1 and not outfit.is_empty():
			s.set_outfit(outfit)
		world.add_child(s)
		# Facing the camera (the model faces -Z), a little turned; side by side, LINE_GAP apart.
		s.position.x = (i - (count - 1) * 0.5) * LINE_GAP
		s.rotation.y = PI - deg_to_rad(18) + (i - (count - 1) * 0.5) * 0.12
		soldiers.append(s)
	soldier = soldiers[0]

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
	# One soldier full length in the lobby; a line-up framed waist-up-ish, closer and wider.
	if count == 1:
		_cam.position = Vector3(0.0, 1.3, 4.6)
		_cam.look_at(Vector3(0.0, 1.25, 0.0))
	else:
		_cam.fov = 30.0
		_cam.position = Vector3(0.0, 1.45, 3.4 + count * 0.8)
		_cam.look_at(Vector3(0.0, 1.15, 0.0))
	_cam.current = true


## The wardrobe's closer look (as the phone shooters' wardrobes come up to the soldier): the
## camera eases in to the soldier, a little to the side so the panels leave him clear.
var close := false
var _close_t := 0.0
## In the wardrobe, the part being dressed (as PUBG's wardrobe comes up to what you pick): the
## camera eases to the head, the shirt, the trousers or the boots. Empty: the whole soldier.
var focus := ""
## Where the camera stands and what it looks at, for each part ("" is the wardrobe's whole view).
const FOCUS := {"": [Vector3(0.0, 1.15, 3.3), Vector3(0.0, 1.0, 0.0)],
	"head": [Vector3(0.0, 1.62, 1.55), Vector3(0.0, 1.55, 0.0)],
	"top": [Vector3(0.0, 1.35, 2.2), Vector3(0.0, 1.25, 0.0)],
	"pants": [Vector3(0.0, 0.85, 2.3), Vector3(0.0, 0.7, 0.0)],
	"shoes": [Vector3(0.0, 0.45, 1.75), Vector3(0.0, 0.2, 0.0)],
	"face": [Vector3(0.0, 1.62, 1.35), Vector3(0.0, 1.58, 0.0)]}
var _look := Vector3(0.0, 1.25, 0.0)


func _process(dt: float) -> void:
	if count == 1 and _cam:
		var want := 1.0 if close else 0.0
		var to: Array = FOCUS.get(focus, FOCUS[""]) if close else [Vector3(0.0, 1.3, 4.6), Vector3(0.0, 1.25, 0.0)]
		if _close_t != want:
			_close_t = move_toward(_close_t, want, dt * 2.5)
		if _cam.position.distance_to(to[0]) > 0.002 or _look.distance_to(to[1]) > 0.002:
			# Eased: quick at first, settling (about a third of a second).
			var k := 1.0 - exp(-dt * 6.0)
			_cam.position = _cam.position.lerp(to[0], k)
			_look = _look.lerp(to[1], k)
			_cam.look_at(_look)
	_idle_t += dt
	for i in soldiers.size():
		var s: Node3D = soldiers[i]
		if not s.has_method("lobby_idle"):
			continue
		# Each place his own idle (the squad side by side, out of step); the wardrobe's closer look
		# still, at ease.
		s.lobby_idle(-1.0 if close else _idle_t, i)


## (The soldiers' idle in the lobby: SoldierModel.lobby_idle.)
var _idle_t := 2.0


## Turns the lone soldier by a finger's drag across the screen (`px` pixels; a full turn is
## about half the screen's width, as the phone shooters' wardrobes turn theirs).
func spin(px: float) -> void:
	if soldier:
		soldier.rotation.y += px * 0.009


## Dresses the lone soldier in `o` (the wardrobe's choice, shown as it is picked).
func dress(o: Dictionary) -> void:
	outfit = o
	if soldier:
		soldier.set("team", -1)
		soldier.set_outfit(o)


## The share of this view's width between two soldiers of a line-up (to put their names under
## them): LINE_GAP over the width seen at their depth.
func gap_share() -> float:
	if _cam == null:
		return 0.25
	var aspect := size.x / maxf(size.y, 1.0) if size.y > 0.0 else custom_minimum_size.x / maxf(custom_minimum_size.y, 1.0)
	var half_w := tan(deg_to_rad(_cam.fov) * 0.5) * aspect * _cam.position.z
	return LINE_GAP / (2.0 * half_w)


func _part(parent: Node3D, model: String, node_name: String, at: Vector3, yaw_deg: float) -> void:
	var m: Mesh = MapKit.merged_mesh(model) if node_name == "" else MapKit.mesh(model, node_name)
	if m == null:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.position = at
	mi.rotation.y = deg_to_rad(yaw_deg)
	parent.add_child(mi)


func _dust() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 90
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.visibility_aabb = AABB(Vector3(-8, -1, -8), Vector3(16, 6, 12))
	p.position = Vector3(0, 1.4, -2.0)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(6, 1.4, 3)
	pm.direction = Vector3(1, 0.15, 0)
	pm.spread = 25.0
	pm.initial_velocity_min = 0.08
	pm.initial_velocity_max = 0.25
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 0.85, 0.6, 0.0))
	fade.set_color(1, Color(1, 0.85, 0.6, 0.0))
	fade.add_point(0.3, Color(1, 0.85, 0.6, 0.55))
	fade.add_point(0.7, Color(1, 0.85, 0.6, 0.55))
	var gt := GradientTexture1D.new()
	gt.gradient = fade
	pm.color_ramp = gt
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.018, 0.018)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	q.material = mat
	p.draw_pass_1 = q
	return p


func _box(parent: Node3D, size: Vector3, at: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = at
	parent.add_child(mi)
