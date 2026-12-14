class_name LobbyStage
extends SubViewportContainer
## The lobby's 3D backdrop (as Call of Duty Mobile's and PUBG Mobile's lobbies stand the player's
## soldier in the middle of a lit place): the soldier at ease on sand before a mud-brick fort at
## dusk, a little turned, idling. Its own world, drawn behind the lobby's buttons.
##
## Dec 14, the owner: "the lobby feels primitive, the player stands and nothing happens". Now: lit as
## a stage (a warm pool of light on him, a rim of light from behind, glow), the camera drifting
## slowly, the squad's places beside him marked on the ground, the game's flag on the fort waving,
## smoke rising far off, the lantern flickering, dust in the low sun.

var soldier: Node3D
## How many soldiers stand on the stage (the results' team: up to four side by side, as PUBG's
## end screen puts the squad on a stage), their team's uniform, and all of them.
var count := 1
## A small strip (the results' squad line, part 46): the sun's shadow in one pass, not two
## cascades; at 136 px high the second cascade's detail does not show.
var strip := false
var team := 0
## The player's own clothes (Outfits), worn by a lone soldier (the lobby); empty: the team's.
var outfit := {}
var soldiers: Array[Node3D] = []
var _view: SubViewport
## Metres between soldiers in a line-up.
const LINE_GAP := 1.5
var _cam: Camera3D
## Where the squad's other three stand (as PUBG's lobby puts the squad beside you): left, right,
## and further left, a step back. Their places are marked on the ground while empty.
## How far the sun's shadows reach: the fort's wall and towers, no further.
const SUN_SHADOW_REACH := 45.0
const SQUAD_AT: Array[Vector3] = [Vector3(-1.75, 0, -0.55), Vector3(1.75, 0, -0.55), Vector3(-3.3, 0, -1.3)]
## How many of the squad's places are shown (the lobby's squad size less you).
var places := 0
var _place_marks: Array[Node3D] = []
## The camera's resting place in the lobby, and its slow drift (metres; seconds a sway).
## (Closer, Dec 14, part 43: he filled half the screen's height; the phone shooters' lobbies
## stand their soldier near three quarters of it, the fort soft behind.)
const REST_AT := Vector3(0.0, 1.02, 3.95)
const REST_LOOK := Vector3(-0.34, 1.0, 0.0)
## The lens over the stage's picture (lobby_lens.gdshader): the fort and the sky soft behind the
## soldier, as a lobby's long lens shows them (gl_compatibility has no depth of field of its own).
const LENS_SHADER := preload("res://ui/lobby_lens.gdshader")
var _lens: ShaderMaterial
const DRIFT := Vector3(0.26, 0.07, 0.12)
const DRIFT_PERIOD := 18.0
var _t := 0.0
var _lantern: OmniLight3D
var _flag: MeshInstance3D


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
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.98
	env.fog_enabled = true
	env.fog_light_color = Color("b9785a")
	# Haze by distance only (part 43): none on the soldier and what stands by him, more and more
	# from the yard's end to the fort and beyond, so the fort sits back in the warm air.
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 9.0
	env.fog_depth_end = 110.0
	env.fog_depth_curve = 0.8
	env.fog_density = 0.42
	env.fog_sky_affect = 0.25
	# The light's glow (the sun on the sky, the lantern, the gold): a lobby lit as a stage.
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.06
	env.glow_hdr_threshold = 0.9
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.08
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)

	# A low warm sun from the side behind, and a cooler fill from the front.
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-14), deg_to_rad(-130), 0)
	sun.light_color = Color("ffb27a")
	sun.light_energy = 1.6
	sun.shadow_enabled = true
	# Two cascades out to the fort, not four out to 100 m (Dec 14: the sun's shadow passes were
	# 120 of the stage's 215 draw calls; the stage is 45 m deep).
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if strip else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = SUN_SHADOW_REACH
	sun.directional_shadow_split_1 = 0.25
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
	# (Further back than before, Dec 14: the wall filled the screen; now the sky shows over it.)
	_part(world, "modular_fort_01", "modular_fort_01_wall_thin_gate_01", Vector3(1.5, 0, -32.0), 90.0)
	_part(world, "modular_fort_01", "modular_fort_01_wall_thick_straight_01", Vector3(-9.5, 0, -32.0), 90.0)
	_part(world, "modular_fort_01", "modular_fort_01_wall_thick_straight_02", Vector3(12.0, 0, -32.0), 90.0)
	_part(world, "modular_fort_01", "modular_fort_01_tower_round", Vector3(-17.0, 0, -36.0), 0.0)
	_part(world, "modular_fort_01", "modular_fort_01_tower_round", Vector3(21.0, 0, -36.0), 0.0)
	_part(world, "sandbag_wall_01", "", Vector3(-8.8, 0, -5.6), 18.0)
	_part(world, "sandbag_wall_01", "", Vector3(-10.5, 0, -4.2), 70.0)
	_part(world, "old_military_crate", "old_military_crate_a", Vector3(3.9, 0, -3.6), -20.0)
	_part(world, "ammo_box", "", Vector3(3.3, 0, -2.7), 25.0)
	_part(world, "ammo_box", "", Vector3(3.55, 0.0, -3.05), -10.0)
	_part(world, "metal_jerrycan", "", Vector3(-4.6, 0, -3.4), 40.0)
	_part(world, "Barrel_01", "", Vector3(5.4, 0, -7.6), 0.0)
	_part(world, "barrel_03", "", Vector3(4.7, 0, -7.9), 30.0)
	var pick: PackedScene = load(CarModel.PICKUP_SCENE)
	if pick:
		var car: Node3D = pick.instantiate()
		car.position = Vector3(7.4, 0, -5.4)
		car.rotation.y = deg_to_rad(-120)
		world.add_child(car)
	var palm := CityMap._palm_mesh()
	for at: Vector3 in [Vector3(-4.6, 0, -35.5), Vector3(5.4, 0, -36.2), Vector3(-12.0, 0, -36.5), Vector3(13.5, 0, -37.0), Vector3(-1.0, 0, -38.0), Vector3(9.0, 0, -22.0)]:
		var mi := MeshInstance3D.new()
		mi.mesh = palm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = at
		mi.rotation.y = at.x
		world.add_child(mi)
	# The lantern on the crate, lit warm.
	_part(world, "Lantern_01", "", Vector3(2.85, 0.0, -3.0), 0.0)
	var glow := OmniLight3D.new()
	glow.position = Vector3(2.85, 0.35, -2.9)
	glow.light_color = Color("ffb35c")
	glow.light_energy = 1.6
	glow.omni_range = 3.0
	world.add_child(glow)
	_lantern = glow
	# Dust in the air, slow, lit by the sun.
	world.add_child(_dust())
	# The game's flag on a pole by the gate, waving; smoke rising far off, over the wall.
	_flag = _flag_pole(world, Vector3(-5.2, 0, -28.5))
	world.add_child(_smoke(Vector3(22.0, 0.0, -70.0)))
	world.add_child(_smoke(Vector3(-34.0, 0.0, -95.0)))

	for i in count:
		var s: Node3D = load("res://scenes/range/soldier_model.gd").new()
		s.set("team", -1 if count == 1 and not outfit.is_empty() else team)
		if count == 1 and not outfit.is_empty():
			s.set_outfit(outfit)
		world.add_child(s)
		# Facing the camera (the model faces -Z), a little turned; side by side, LINE_GAP apart.
		# Each his own manner (a lean, a tilt of the head, looks round now and then).
		s.set("manner", s.manner_for(i + 7))
		s.position.x = (i - (count - 1) * 0.5) * LINE_GAP
		if count == 1:
			s.position.z = 0.3
		s.rotation.y = PI - deg_to_rad(18) + (i - (count - 1) * 0.5) * 0.12
		soldiers.append(s)
	soldier = soldiers[0]

	# A soft warm light on the soldier from the camera's side, as a lobby lights its hero.
	var key := OmniLight3D.new()
	key.position = Vector3(1.4, 2.3, 2.4)
	key.light_color = Color("ffd2a8")
	key.light_energy = 1.9
	key.omni_range = 6.0
	world.add_child(key)
	# A pool of light from above on where the squad stands, and a rim of light from behind that
	# draws his outline against the fort (the phone shooters' lobbies light their soldiers so).
	var pool := SpotLight3D.new()
	pool.position = Vector3(0.4, 7.0, 2.2)
	pool.look_at_from_position(pool.position, Vector3(-0.6, 0.0, -0.4))
	pool.light_color = Color("ffd9b0")
	pool.light_energy = 1.3
	pool.spot_range = 12.0
	pool.spot_angle = 30.0
	pool.spot_attenuation = 0.6
	# (No shadow of its own: the sun's already lays one under him, and this one cost 62 draw calls.)
	pool.shadow_enabled = false
	world.add_child(pool)
	var rim := SpotLight3D.new()
	rim.position = Vector3(-1.2, 2.6, -3.4)
	rim.look_at_from_position(rim.position, Vector3(0.0, 1.3, 0.3))
	rim.light_color = Color("ffb070")
	rim.light_energy = 6.0
	rim.spot_range = 7.0
	rim.spot_angle = 35.0
	world.add_child(rim)
	if count == 1:
		for i in SQUAD_AT.size():
			var mark := _place_mark(SQUAD_AT[i])
			mark.visible = i < places
			world.add_child(mark)
			_place_marks.append(mark)

	_cam = Camera3D.new()
	_cam.fov = 38.0
	world.add_child(_cam)
	# One soldier full length in the lobby; a line-up framed waist-up-ish, closer and wider.
	if count == 1:
		_cam.position = REST_AT
		_look = REST_LOOK
		_cam.look_at(REST_LOOK)
	else:
		_cam.fov = 30.0
		_cam.position = Vector3(0.0, 1.45, 3.4 + count * 0.8)
		_cam.look_at(Vector3(0.0, 1.15, 0.0))
	_cam.current = true
	# The lens (part 43): one pass over the picture, only for the lone soldier's lobby.
	_lens = ShaderMaterial.new()
	_lens.shader = LENS_SHADER
	_lens.set_shader_parameter("strength", 1.0 if count == 1 else 0.0)
	material = _lens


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
	_t += dt
	if _lantern:
		_lantern.light_energy = lantern_energy(_t)
	for i in _place_marks.size():
		_place_marks[i].visible = i < places and not close
	if count == 1 and _cam:
		var want := 1.0 if close else 0.0
		var to: Array = FOCUS.get(focus, FOCUS[""]) if close else [REST_AT + drift(_t), REST_LOOK + drift(_t) * 0.35]
		if _close_t != want:
			_close_t = move_toward(_close_t, want, dt * 2.5)
		if _cam.position.distance_to(to[0]) > 0.002 or _look.distance_to(to[1]) > 0.002:
			# Eased: quick at first, settling (about a third of a second).
			var k := 1.0 - exp(-dt * 6.0)
			_cam.position = _cam.position.lerp(to[0], k)
			_look = _look.lerp(to[1], k)
			_cam.look_at(_look)
	_aim_lens(dt)
	_idle_t += dt
	for i in soldiers.size():
		var s: Node3D = soldiers[i]
		if not s.has_method("animate"):
			continue
		if count == 1 and not close:
			_play_beat(s, beat(_idle_t))
		else:
			# A line-up, or the wardrobe's closer look: at ease, the rifle at the low ready.
			_play_beat(s, beat(-1.0))


## The lone soldier's idle in the lobby (the owner, Dec 14: "اللاعب واقف وشكله قديم"), as the phone
## shooters' lobbies keep their soldier alive: over a cycle of IDLE_CYCLE seconds he stands at ease
## shifting his weight and looking round (his manner's glances), checks his rifle (up, looked down
## at, turned), puts it on his back and folds his arms, talks with a hand, and takes it back.
const IDLE_CYCLE := 30.0
## [from, to] seconds into the cycle: the rifle checked; the arms folded (the rifle on the back
## a little inside it); the hand talking (inside the fold).
const CHECK := [7.0, 10.5]
const FOLD := [16.0, 24.0]
const TALK := [20.0, 22.6]
## How long a pose eases in or out (s).
const POSE_EASE := 0.6
## The rifle's raise standing at ease (0 the low ready, 1 at the eye).
const AT_EASE_RAISED := 0.28
## The chest's turn standing easy (radians), over the upright idle.
const AT_EASE_TWIST := -0.45
var _idle_t := 2.0


## The idle at `t` seconds (negative: plain at ease): "raised" the rifle (0 the low ready),
## "pitch" the look (radians, + up), "side" the weight on one leg (side bend, radians), "pose" the
## folded arms or the talk over all (0..1), "which" 0 folded, 1 talking, "armed" the rifle in hand.
static func beat(t: float) -> Dictionary:
	var out := {"raised": AT_EASE_RAISED, "pitch": 0.0, "side": 0.0, "pose": 0.0, "which": 0.0, "armed": true}
	if t < 0.0:
		return out
	var c := fposmod(t, IDLE_CYCLE)
	# The weight from leg to leg, slowly (a sway of some 11 s).
	out["side"] = 0.035 * sin(c * TAU / 11.0)
	var check := _bump(c, CHECK[0], CHECK[1], 0.7)
	# (At ease the rifle a little up, held across the body: at the full low ready over the upright
	# idle the right arm hung out to the side, the gun off the hands.)
	out["raised"] = lerpf(AT_EASE_RAISED, 0.55, check)
	out["pitch"] = -0.32 * check
	out["side"] = float(out["side"]) * (1.0 - check)
	var fold := _bump(c, FOLD[0], FOLD[1], POSE_EASE)
	out["pose"] = fold
	out["which"] = _bump(c, TALK[0], TALK[1], 0.5)
	out["armed"] = not (c > FOLD[0] + POSE_EASE * 0.5 and c < FOLD[1] - POSE_EASE * 0.5)
	return out


## 0 outside [from, to], 1 inside, eased in and out over `ramp` seconds.
static func _bump(c: float, from: float, to: float, ramp: float) -> float:
	if c <= from or c >= to:
		return 0.0
	return smoothstep(0.0, 1.0, minf((c - from) / ramp, (to - c) / ramp))


var _rifle_data: WeaponData


func _play_beat(s: Node3D, b: Dictionary) -> void:
	var armed: bool = b["armed"]
	if s.has_method("set_carried") and bool(s.get_meta("armed", true)) != armed:
		s.set_meta("armed", armed)
		if _rifle_data == null:
			_rifle_data = load("res://data/weapons/rifle.tres")
		s.set_empty_handed(not armed)
		s.set_carried(null if armed else _rifle_data, null, null)
	s.set("pose", b["pose"])
	s.set("pose_which", b["which"])
	s.set("side_bend", b["side"])
	# Upright and easy, not the fight's ready stance (its knees bent, the chest turned over the gun).
	s.set("relaxed", 1.0 - float(b["raised"]) * 0.6)
	# (The chest turned so: the rifle across the body, both hands on it; facing square the right
	# arm reached out for it.)
	s.set("twist", AT_EASE_TWIST * float(s.get("relaxed")))
	s.animate(0.0, 0.0, float(b["pitch"]), 0.0, float(b["raised"]))


## The camera's slow drift at `t` seconds (as the phone shooters' lobbies never hold still): a sway
## across, a breath up and down, in and out, each on its own beat.
static func drift(t: float) -> Vector3:
	var w := TAU / DRIFT_PERIOD
	return Vector3(sin(t * w) * DRIFT.x, sin(t * w * 1.7 + 1.0) * DRIFT.y, sin(t * w * 0.6 + 2.0) * DRIFT.z)


## The lantern's light at `t`: a flame's flicker round its 1.6.
static func lantern_energy(t: float) -> float:
	return 1.6 + 0.18 * sin(t * 9.1) + 0.11 * sin(t * 23.7 + 1.3) + 0.07 * sin(t * 4.3)


## Shows the squad's empty places beside the soldier: `n` of them (0 to 3).
func show_places(n: int) -> void:
	places = clampi(n, 0, SQUAD_AT.size())
	for i in _place_marks.size():
		_place_marks[i].visible = i < places and not close


## Where the squad's place `i` is on this view (its ground mark, a little over it), in this
## control's own pixels; Vector2.INF while it is not seen.
func place_on_screen(i: int) -> Vector2:
	if _cam == null or _view == null or i >= SQUAD_AT.size() or i >= places or close:
		return Vector2.INF
	var at := SQUAD_AT[i] + Vector3(0, 0.95, 0)
	if _cam.is_position_behind(at):
		return Vector2.INF
	var p := _cam.unproject_position(at)
	var vs := Vector2(_view.size)
	return p * (size / vs) if vs.x > 0.0 and vs.y > 0.0 else p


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


func _part(parent: Node3D, model: String, node_name: String, at: Vector3, yaw_deg: float) -> MeshInstance3D:
	var m: Mesh = MapKit.merged_mesh(model) if node_name == "" else MapKit.mesh(model, node_name)
	if m == null:
		return null
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.position = at
	mi.rotation.y = deg_to_rad(yaw_deg)
	# (The fort and what stands by it are past the sun's shadow reach: no shadow pass for them.)
	if -at.z > SUN_SHADOW_REACH * 0.5:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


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


## An empty squad place on the ground: a thin gold ring, softly lit, and a faint disc in it.
func _place_mark(at: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = at + Vector3(0, 0.015, 0)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.5
	tm.outer_radius = 0.56
	tm.rings = 48
	tm.ring_segments = 6
	ring.mesh = tm
	ring.scale = Vector3(1, 0.04, 1)
	var gold := StandardMaterial3D.new()
	gold.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gold.albedo_color = Color(1.0, 0.8, 0.42, 1.0)
	gold.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring.material_override = gold
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(ring)
	var disc := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.5
	cm.bottom_radius = 0.5
	cm.height = 0.005
	cm.radial_segments = 40
	disc.mesh = cm
	var soft := StandardMaterial3D.new()
	soft.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	soft.albedo_color = Color(1.0, 0.8, 0.45, 0.16)
	soft.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	disc.material_override = soft
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(disc)
	return n


const FLAG_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D emblem : source_color, filter_linear_mipmap;
uniform vec4 cloth : source_color = vec4(0.13, 0.15, 0.11, 1.0);
void vertex() {
	// The free edge (UV.x 1) swings, the edge on the pole (UV.x 0) holds.
	float k = UV.x;
	VERTEX.z += k * (sin(TIME * 3.1 - UV.x * 6.0) * 0.16 + sin(TIME * 5.3 - UV.x * 9.0 + UV.y * 2.0) * 0.05);
	VERTEX.y += k * sin(TIME * 2.3 - UV.x * 4.0) * 0.04;
}
void fragment() {
	// The game's emblem in the middle of dark olive cloth.
	vec2 e = (UV - vec2(0.5)) * vec2(1.55, 1.0) + vec2(0.5);
	vec4 em = texture(emblem, clamp(e, vec2(0.0), vec2(1.0)));
	float inside = step(0.0, e.x) * step(e.x, 1.0) * step(0.0, e.y) * step(e.y, 1.0);
	ALBEDO = mix(cloth.rgb, em.rgb, em.a * inside);
	ROUGHNESS = 0.9;
	// Folds: a little darker where the cloth turns away.
	ALBEDO *= 0.85 + 0.15 * sin(UV.x * 14.0 - TIME * 3.1);
}
"""


## A flagpole with the game's flag at its top, waving (a shader, no physics).
func _flag_pole(parent: Node3D, at: Vector3) -> MeshInstance3D:
	var pole := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.045
	pm.bottom_radius = 0.06
	pm.height = 8.0
	pole.mesh = pm
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.32, 0.3, 0.28)
	metal.metallic = 0.7
	metal.roughness = 0.45
	pole.material_override = metal
	pole.position = at + Vector3(0, 4.0, 0)
	parent.add_child(pole)
	var flag := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(2.4, 1.5)
	plane.orientation = PlaneMesh.FACE_Z
	plane.subdivide_width = 24
	plane.subdivide_depth = 10
	flag.mesh = plane
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = FLAG_SHADER
	mat.shader = sh
	if ResourceLoader.exists(OwnerArt.LOGO_CUT):
		mat.set_shader_parameter("emblem", load(OwnerArt.LOGO_CUT))
	flag.material_override = mat
	flag.position = at + Vector3(1.25, 7.15, 0)
	flag.rotation.y = deg_to_rad(-15)
	parent.add_child(flag)
	return flag


## Smoke rising far off (a fire beyond the wall), slow and wide, lit by the low sun.
func _smoke(at: Vector3) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 26
	p.lifetime = 14.0
	p.preprocess = 14.0
	p.position = at
	p.visibility_aabb = AABB(Vector3(-20, -2, -20), Vector3(40, 60, 40))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 1.5
	pm.direction = Vector3(0.25, 1, 0)
	pm.spread = 8.0
	pm.initial_velocity_min = 2.0
	pm.initial_velocity_max = 2.8
	pm.gravity = Vector3(0.35, 0.0, 0)
	pm.scale_min = 3.0
	pm.scale_max = 4.5
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.4))
	grow.add_point(Vector2(1, 2.6))
	var gc := CurveTexture.new()
	gc.curve = grow
	pm.scale_curve = gc
	var fade := Gradient.new()
	fade.set_color(0, Color(0.25, 0.22, 0.2, 0.0))
	fade.set_color(1, Color(0.55, 0.5, 0.46, 0.0))
	fade.add_point(0.12, Color(0.22, 0.2, 0.18, 0.55))
	fade.add_point(0.6, Color(0.42, 0.38, 0.34, 0.3))
	var gt := GradientTexture1D.new()
	gt.gradient = fade
	pm.color_ramp = gt
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(4, 4)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = _puff()
	q.material = mat
	p.draw_pass_1 = q
	return p


## A soft round puff (a radial gradient) for the smoke.
static func _puff() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	t.width = 64
	t.height = 64
	return t


## Keeps the lens's sharp oval on the soldier and its soft line on the horizon as the camera
## drifts; eases it away in the wardrobe's close look (there the soldier fills the picture).
func _aim_lens(dt: float) -> void:
	if _lens == null or _cam == null or soldier == null or count != 1:
		return
	var vs := Vector2(_view.size)
	if vs.x <= 0.0 or vs.y <= 0.0:
		return
	var p := lens_keep(_cam.global_transform, _cam.fov, soldier.global_position, vs)
	_lens.set_shader_parameter("keep", p[0])
	_lens.set_shader_parameter("horizon", p[1])
	var want := 0.0 if close else 1.0
	var now: float = _lens.get_shader_parameter("strength")
	_lens.set_shader_parameter("strength", move_toward(now, want, dt * 3.0))


## The lens's sharp oval (middle and half size, in the picture's 0..1) round a soldier standing
## at `at`, and the horizon's height (0..1 down), seen from `eye` (a camera's place and facing,
## its vertical field `fov_deg`) in a picture `view` big.
static func lens_keep(eye: Transform3D, fov_deg: float, at: Vector3, view: Vector2) -> Array:
	var head := screen_at(eye, fov_deg, view, at + Vector3(0, 1.95, 0))
	var feet := screen_at(eye, fov_deg, view, at + Vector3(0, -0.05, 0))
	var side := screen_at(eye, fov_deg, view, at + eye.basis.x * 0.62 + Vector3(0, 0.9, 0))
	var mid := (head + feet) * 0.5
	var half_h := absf(feet.y - head.y) * 0.5
	var half_w := absf(side.x - (head.x + feet.x) * 0.5)
	var far := screen_at(eye, fov_deg, view, Vector3(at.x, 0.0, at.z - 14.0))
	return [Vector4(mid.x, mid.y, half_w, half_h), clampf(far.y, 0.1, 0.95)]


## Where a point shows in the picture (0..1 across and down), as a camera at `eye` with a
## vertical field of `fov_deg` sees it.
static func screen_at(eye: Transform3D, fov_deg: float, view: Vector2, p: Vector3) -> Vector2:
	var l := eye.affine_inverse() * p
	var depth := maxf(-l.z, 0.01)
	var t := tan(deg_to_rad(fov_deg) * 0.5)
	var aspect := view.x / maxf(view.y, 1.0)
	return Vector2(0.5 + l.x / (depth * t * aspect) * 0.5, 0.5 - l.y / (depth * t) * 0.5)
