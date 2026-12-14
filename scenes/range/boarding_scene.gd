class_name BoardingScene
extends SubViewportContainer
## The squad boarding the transport before a round (the owner, Dec 14: "when the game starts, a moment
## of them getting on the plane, then the loading, then them jumping out as we agreed: it gives more
## realism"): an airfield apron at dawn, the transport with its rear ramp down on the concrete, the
## squad (1 to 4) walking up the ramp into the lit hold, the camera following them in from behind.
## About DURATION seconds, skippable (skip()); `finished` once, at its end or on a skip. Its own
## world, drawn full screen by the lobby's start (UI) before the loading screen.
##   var b := BoardingScene.new(); add_child(b); b.start([{}, {}, {}]); await b.finished

signal finished

## Seconds from the first step to the end (the owner's "a moment"; a skip ends it sooner).
const DURATION := 6.0
## The ramp's slope down to the concrete (radians about the plane's X, down positive).
const RAMP_GROUND := 0.21
## Walking pace up the ramp (m/s: a brisk walk with the rifle carried).
const PACE := 2.6
## Seconds between one soldier's start and the next (a file, not a line abreast).
const STAGGER := 0.45
## Where the file starts behind the ramp's foot, and where each stops inside the hold (plane frame
## z, nose to -Z).
const START_BEHIND := 3.0
const STOP_FROM := -1.0
const STOP_GAP := 1.1
const MAX_SQUAD := 4

var squad_size := 1
var _view: SubViewport
var _world: Node3D
var _plane: PlaneModel
var _cam: Camera3D
var _soldiers: Array[Node3D] = []
var _t := -1.0
var _done := false
## Plane frame: the ramp's hinge and foot on the ground, the hold's floor over the ground.
var _hinge_z := 0.0
var _foot_z := 0.0
var _floor_y := 0.0


## Starts the scene for `squad` (one entry a soldier, 1 to 4: an entry a Dictionary may carry
## "outfit" (Outfits) and "team"); `finished` after DURATION seconds or a skip.
func start(squad: Array) -> void:
	squad_size = clampi(squad.size(), 1, MAX_SQUAD)
	if _view == null:
		_build()
	for i in squad_size:
		var e: Variant = squad[i] if i < squad.size() else {}
		var s := _soldier(e if e is Dictionary else {})
		_soldiers.append(s)
	_t = 0.0
	_place(0.0)


## Ends it now (the "تخطي" button): `finished` once.
func skip() -> void:
	_finish()


func is_running() -> bool:
	return _t >= 0.0 and not _done


func _process(delta: float) -> void:
	if _t < 0.0 or _done:
		return
	_t += delta
	_place(_t)
	if _t >= DURATION:
		_finish()


func _finish() -> void:
	if _done:
		return
	_done = true
	finished.emit()


## The height of the way up at plane-frame z: the concrete, the ramp's slope, the hold's floor.
func path_y(z: float) -> float:
	if z >= _foot_z:
		return 0.0
	if z <= _hinge_z:
		return _floor_y
	return lerpf(_floor_y, 0.0, (z - _hinge_z) / (_foot_z - _hinge_z))


## Soldier `i`'s spot along the way at `t` seconds: its plane-frame z, and whether it is still
## walking.
func walk_z(i: int, t: float) -> Vector2:
	var from := _foot_z + START_BEHIND + i * 1.2
	var to := STOP_FROM - i * STOP_GAP
	var gone := maxf(t - i * STAGGER, 0.0) * PACE
	var z := maxf(from - gone, to)
	return Vector2(z, 1.0 if z > to and t >= i * STAGGER else 0.0)


func _place(t: float) -> void:
	for i in _soldiers.size():
		var s := _soldiers[i]
		var w := walk_z(i, t)
		var side := 0.45 if i % 2 == 0 else -0.45
		s.position = Vector3(side, path_y(w.x), w.x)
		# (A step's lean is the clip's: up the slope the body stays upright, as a man walks up one.)
		if s.is_inside_tree():
			s.call("animate", PACE * w.y, 0.0, 0.0, 0.0, 0.25)
	# The camera: low behind the file at first, rising and closing on the ramp as they go in.
	var k := ease(clampf(t / DURATION, 0.0, 1.0), -1.6)
	var lead := walk_z(0, t).x
	var at := Vector3(lerpf(2.8, 1.5, k), lerpf(1.55, 2.35, k), lerpf(_foot_z + 12.5, _foot_z + 6.0, k))
	var look := Vector3(0.0, path_y(lead) + 1.2, minf(lead, _foot_z + 2.0) - 1.5)
	_cam.transform = Transform3D(Basis.looking_at(look - at), at)


func _soldier(e: Dictionary) -> Node3D:
	var s: Node3D = load("res://scenes/range/soldier_model.gd").new()
	var outfit: Dictionary = e.get("outfit", {})
	s.set("team", -1 if not outfit.is_empty() else int(e.get("team", 0)))
	_world.add_child(s)
	if not outfit.is_empty():
		s.call("set_outfit", outfit)
	# (Facing the nose, -Z, up the ramp: the model's own facing.)
	s.rotation.y = 0.0
	return s


func _build() -> void:
	# The whole screen: as the current scene itself (GameState.go_boarding) it has no parent to size it.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_2X if not OS.has_feature("mobile") else Viewport.MSAA_DISABLED
	add_child(_view)
	_world = Node3D.new()
	_view.add_child(_world)
	_build_light()
	# The transport: its ramp's hinge RAMP_HINGE.y over its floor, the ramp RAMP_GROUND down to the
	# concrete; the plane raised so the ramp's lip rests on it.
	_plane = PlaneModel.new()
	_world.add_child(_plane)
	var drop := PlaneModel.RAMP_LENGTH * sin(RAMP_GROUND)
	_plane.position.y = -PlaneModel.RAMP_HINGE.y + drop
	_plane.ground_ramp(RAMP_GROUND)
	_hinge_z = PlaneModel.RAMP_HINGE.z
	_foot_z = _hinge_z + PlaneModel.RAMP_LENGTH * cos(RAMP_GROUND)
	_floor_y = _plane.position.y + PlaneModel.FLOOR
	_build_gear()
	_build_hold_light()
	_build_apron()
	_cam = Camera3D.new()
	_cam.fov = 52.0
	_world.add_child(_cam)


func _build_light() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var hdr: Texture2D = load("res://assets/hdri/industrial_sunset_puresky_1k.hdr")
	if hdr:
		var pano := PanoramaSkyMaterial.new()
		pano.panorama = hdr
		pano.energy_multiplier = 0.85
		sky.sky_material = pano
	else:
		var sky_mat := ProceduralSkyMaterial.new()
		sky_mat.sky_top_color = Color("1d2740")
		sky_mat.sky_horizon_color = Color("d08a5c")
		sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.fog_enabled = true
	env.fog_light_color = Color("c08868")
	env.fog_density = 0.0035
	env.fog_sky_affect = 0.3
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_hdr_threshold = 0.95
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	var we := WorldEnvironment.new()
	we.environment = env
	_world.add_child(we)
	# The sun low over the field, from the side ahead: the plane's flank lit, its tail in shadow.
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-11), deg_to_rad(-60), 0)
	sun.light_color = Color("ffb784")
	sun.light_energy = 1.5
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 60.0
	_world.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation = Vector3(deg_to_rad(-30), deg_to_rad(140), 0)
	fill.light_color = Color("9fb3d6")
	fill.light_energy = 0.35
	_world.add_child(fill)


## The hold lit from inside, warm, so the file walks out of the dawn into it (as the jump light
## and the hold's lamps in PlaneHold).
func _build_hold_light() -> void:
	for z in [-6.0, 0.0]:
		var o := OmniLight3D.new()
		o.position = Vector3(0.0, _floor_y + 2.1, z)
		o.light_color = Color("ffcf96")
		o.light_energy = 1.3
		o.omni_range = 6.5
		_world.add_child(o)
	var red := OmniLight3D.new()
	red.position = Vector3(1.4, _floor_y + 2.2, _hinge_z - 0.4)
	red.light_color = Color(1.0, 0.25, 0.15)
	red.light_energy = 0.8
	red.omni_range = 3.0
	_world.add_child(red)


## Its wheels on the concrete: the main gear in fairings low on each side and the nose wheel (the
## model is the plane in flight, gear up).
func _build_gear() -> void:
	var tyre := StandardMaterial3D.new()
	tyre.albedo_color = Color(0.07, 0.07, 0.075)
	tyre.roughness = 0.9
	var strut := StandardMaterial3D.new()
	strut.albedo_color = Color(0.42, 0.44, 0.45)
	strut.metallic = 0.5
	strut.roughness = 0.45
	for side in [-1.0, 1.0]:
		for z in [-1.4, 0.2]:
			_wheel(Vector3(side * 1.55, 0.55, z), 0.55, 0.42, tyre)
			_block(Vector3(side * 1.55, (_floor_y + 0.55) * 0.5 + 0.2, z), Vector3(0.16, _floor_y - 0.2, 0.16), strut)
	_wheel(Vector3(0.0, 0.42, -11.2), 0.42, 0.3, tyre)
	_block(Vector3(0.0, (_floor_y + 0.42) * 0.5 + 0.25, -11.2), Vector3(0.14, _floor_y, 0.14), strut)


func _wheel(at: Vector3, r: float, w: float, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = w
	c.radial_segments = 16
	mi.mesh = c
	mi.material_override = mat
	mi.position = at
	mi.rotation.z = PI * 0.5
	_world.add_child(mi)


func _block(at: Vector3, size: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = at
	_world.add_child(mi)


## The apron: concrete to the horizon, its painted lines, chocks, a fuel bowser's barrels and crates
## by the ramp; a low hangar row far off.
func _build_apron() -> void:
	_block(Vector3(0, -0.1, 0), Vector3(400, 0.2, 400), MapKit.pbr("concrete_wall_008", 4.0, "1k", Color(0.62, 0.61, 0.6)))
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.78, 0.62, 0.16)
	paint.roughness = 0.85
	# The taxi line under the plane's nose and its stand's edge lines.
	_block(Vector3(0, 0.005, -20.0), Vector3(0.25, 0.01, 80.0), paint)
	for x in [-9.0, 9.0]:
		_block(Vector3(x, 0.005, 2.0), Vector3(0.18, 0.01, 44.0), paint)
	_block(Vector3(0, 0.005, 24.0), Vector3(18.0, 0.01, 0.18), paint)
	# Wheel chocks, crates and fuel drums by the ramp.
	var chock := StandardMaterial3D.new()
	chock.albedo_color = Color(0.85, 0.7, 0.1)
	for side in [-1.0, 1.0]:
		_block(Vector3(side * 1.55, 0.12, 0.95), Vector3(0.45, 0.24, 0.3), chock)
	_part("old_military_crate", "old_military_crate_a", Vector3(4.2, 0, _foot_z + 1.5), -24.0)
	_part("ammo_box", "", Vector3(3.6, 0, _foot_z + 2.6), 15.0)
	_part("Barrel_01", "", Vector3(-4.4, 0, _foot_z + 0.8), 0.0)
	_part("barrel_03", "", Vector3(-5.1, 0, _foot_z + 1.4), 40.0)
	_part("metal_jerrycan", "", Vector3(-3.7, 0, _foot_z + 2.2), 70.0)
	# Hangars far off behind the plane's nose.
	var shed := MapKit.pbr("corrugated_iron", 6.0, "1k", Color(0.75, 0.74, 0.72))
	for i in 4:
		_block(Vector3(-60.0 + i * 38.0, 7.0, -140.0), Vector3(32.0, 14.0, 26.0), shed)


func _part(model: String, node_name: String, at: Vector3, yaw_deg: float) -> void:
	var m: Mesh = MapKit.merged_mesh(model) if node_name == "" else MapKit.mesh(model, node_name)
	if m == null:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.position = at
	mi.rotation.y = deg_to_rad(yaw_deg)
	_world.add_child(mi)
