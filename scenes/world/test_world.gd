extends Node3D
## Milestone B test environment: a desert valley with a starting camp, a training ground,
## a small village and surrounding dunes. Everything is greybox geometry built in code so it
## can be swapped for licensed art without touching gameplay (see docs/ASSETS.md).

const HALF_SIZE := 140.0
const SPAWN := Vector3(0, 0.1, 6)
const TRAINING := Vector3(-30, 0, -22)
const VILLAGE := Vector3(42, 0, -48)
const OASIS := Vector3(34, 0, 30)
const ROCK_HILLS := [Vector3(-62, 0, 38), Vector3(70, 0, 52), Vector3(-75, 0, -80)]

## The phone controls (null on a computer), and what they showed last frame.
static var _dune_noise: FastNoiseLite
var touch: TouchControls
var _was_firing := false
var _was_crouching := false
var _touch_held := {}
var player: Player
var hud: HUD
var pause_menu: PauseMenu
var sun: DirectionalLight3D
var moon: DirectionalLight3D
var env: Environment
var sky_mat: ProceduralSkyMaterial
var campfire: Campfire
var supplies: SuppliesPanel
var _palm_count := 0
var _fade: ColorRect
var _sleeping := false
var _rng := RandomNumberGenerator.new()
var _mats := {}
var _details := {}  # Material -> SurfaceTool (see _detail)
## Ground drawn on top of the sand: {"a", "b", "width", "surface"} segments and {"center", "half", "surface"} boxes.
var _surface_paths: Array = []
var _surface_areas: Array = []
var _palm_sways: Array = []
var _flag_pivot: Node3D
var _dust: CPUParticles3D
var _daylight := 1.0
var night_vision: NightVisionView


func _ready() -> void:
	_rng.seed = 7
	if GameState.character == null:
		GameState.go_to.call_deferred(GameState.MAIN_MENU)
		return
	_build_environment()
	_build_ground()
	_build_camp(Vector3.ZERO)
	_build_training_ground(TRAINING)
	_build_village(VILLAGE)
	_build_oasis(OASIS)
	_build_rock_hills()
	_build_dunes()
	_build_ground_cover()
	_build_bounds()
	_build_dust()

	player = Player.new()
	player.setup(GameState.character, GameState.config)
	player.spawn_point = SPAWN
	player.surface_resolver = surface_at
	add_child(player)
	player.restore(GameState.world_state)

	add_child(FilmLayer.new())
	night_vision = NightVisionView.new()
	add_child(night_vision)
	hud = HUD.new()
	add_child(hud)
	hud.bind(player)
	pause_menu = PauseMenu.new()
	add_child(pause_menu)
	supplies = SuppliesPanel.new()
	add_child(supplies)
	# The Living World's people (docs/LIVING_WORLD.md): talking needs the backend (LivingLink).
	var living := LivingWorld.new()
	living.setup({"camp": Vector3.ZERO, "village": VILLAGE, "oasis": OASIS}, player)
	add_child(living)

	var fire_state: Variant = GameState.world_flags.get("campfire", {})
	if fire_state is Dictionary:
		campfire.restore(fire_state)
	GameState.world_state_provider = _snapshot
	_build_fade()
	GameState.time_running = true
	Settings.changed.connect(_apply_graphics)
	_apply_graphics()
	_update_sky(0.0)
	if TouchControls.wanted():
		_add_touch()
	elif not GameState.cli.has("no-capture"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Phones: the on-screen controls of the online range, with life mode's buttons only (strike,
## jump, crouch, use, pause); the stick and the look drag drive the player through its usual
## input actions, so walking, running, crouching and using work as on a keyboard.
func _add_touch() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	touch = TouchControls.new()
	touch.shown = ["fire", "jump", "crouch", "use", "pause"]
	layer.add_child(touch)
	touch.pause_pressed.connect(func() -> void: pause_menu.open())
	# The buttons step aside while the pause menu is open (they showed through behind it, the
	# fire button under its middle buttons), as in a match.
	pause_menu.visibility_changed.connect(func() -> void: touch.visible = not pause_menu.visible)
	player.touch_mode = true


func _process_touch() -> void:
	if touch == null:
		return
	if pause_menu.visible:
		for a in ["move_left", "move_right", "move_forward", "move_back", "sprint"]:
			_set_action(a, 0.0)
		return
	var m := touch.move
	_set_action("move_left", maxf(-m.x, 0.0))
	_set_action("move_right", maxf(m.x, 0.0))
	_set_action("move_forward", maxf(-m.y, 0.0))
	_set_action("move_back", maxf(m.y, 0.0))
	# Pushed all the way forward: run, as in the phone shooters.
	_set_action("sprint", 1.0 if m.y < -0.92 else 0.0)
	_tap("jump", touch.take_jump())
	_tap("interact", touch.take_use())
	_tap("attack", touch.firing and not _was_firing)
	_was_firing = touch.firing
	if touch.crouching != _was_crouching:
		_was_crouching = touch.crouching
		var ev := InputEventAction.new()
		ev.action = "crouch"
		ev.pressed = true
		Input.parse_input_event(ev)
	player.turn_view(touch.take_look())


## Presses `action` for the stick (or lets go of it): only what the stick itself pressed is let
## go, so a keyboard or pad used on the same device still works.
func _set_action(action: String, strength: float) -> void:
	if strength > 0.01:
		Input.action_press(action, strength)
		_touch_held[action] = true
	elif _touch_held.get(action, false):
		Input.action_release(action)
		_touch_held[action] = false


## A press this frame and the release the next (a button seen as just pressed once).
func _tap(action: String, now: bool) -> void:
	if now:
		Input.action_press(action)
		# (Held a moment: the player reads it in its physics step, which may not come this frame.)
		get_tree().create_timer(0.1).timeout.connect(func() -> void: Input.action_release(action))


## A phone's Back button: the pause menu (or back out of it), not leaving the game.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and pause_menu:
		if pause_menu.visible:
			pause_menu.close()
		else:
			pause_menu.open()


func _exit_tree() -> void:
	GameState.time_running = false
	RenderingServer.global_shader_parameter_set("daylight", 1.0)  # (the cities and the menu are lit by day)
	if GameState.world_state_provider.is_valid() and GameState.world_state_provider.get_object() == self:
		GameState.world_state_provider = Callable()


func _snapshot() -> Dictionary:
	var s := player.snapshot()
	GameState.world_flags["campfire"] = campfire.snapshot()
	s["flags"] = GameState.world_flags.duplicate(true)
	return s


## Once-per-day world resources (dates on a palm, the camp ration crate).
func _available_today(flag: String) -> bool:
	return int(GameState.world_flags.get(flag, -1)) != GameState.today()


func _use_today(flag: String) -> void:
	GameState.world_flags[flag] = GameState.today()


func sleep_in_tent() -> void:
	if _sleeping:
		return
	_sleeping = true
	player.input_enabled = false
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, 0.6)
	await tw.finished
	var hours := GameState.sleep_until_morning()
	if hours > 0.0:
		player.vitals.reset(player.ch, player.cfg)
		_update_sky(0.0)
		await get_tree().create_timer(0.5).timeout
	tw = create_tween()
	tw.tween_property(_fade, "color:a", 0.0, 0.8)
	await tw.finished
	player.input_enabled = true
	_sleeping = false


func _build_fade() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 15
	add_child(layer)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_fade)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("night_vision") and not get_tree().paused:
		set_night_vision(not night_vision.visible)
		get_viewport().set_input_as_handled()
		return
	# Clicking the game view recaptures the mouse after it was released (e.g. alt-tab).
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not get_tree().paused:
		if not GameState.cli.has("no-capture"):
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Puts the goggles on or off (only when carried; NightVision). Off by themselves when gone.
func set_night_vision(on: bool) -> void:
	if on and not NightVision.owns(GameState.character):
		GameState.notify(tr("toast.nvg_none"))
		return
	if on == night_vision.visible:
		return
	night_vision.visible = on
	GameState.notify(tr("toast.nvg_on" if on else "toast.nvg_off"))


func _update_night_vision() -> void:
	if not night_vision.visible:
		return
	if not NightVision.owns(GameState.character):
		set_night_vision(false)
		return
	# The scene's light: the moon's at night, rising to daylight with the sun.
	var cfg := GameState.config
	night_vision.apply(NightVision.look(lerpf(cfg.sun_night_light, 1.0, _daylight), cfg))


func _process(dt: float) -> void:
	_update_sky(dt)
	_update_wind_visuals()
	_update_night_vision()
	_process_touch()


## Surface under a point: roads and yards drawn on the sand override the sand collider.
func surface_at(pos: Vector3, base: String) -> String:
	if base != Terrain.SAND:
		return base
	var p := Vector2(pos.x, pos.z)
	for seg in _surface_paths:
		var a := Vector2(seg["a"].x, seg["a"].z)
		var b := Vector2(seg["b"].x, seg["b"].z)
		var closest := Geometry2D.get_closest_point_to_segment(p, a, b)
		if p.distance_to(closest) <= float(seg["width"]) / 2.0:
			return seg["surface"]
	for area in _surface_areas:
		var c: Vector3 = area["center"]
		var h: Vector2 = area["half"]
		if absf(pos.x - c.x) <= h.x and absf(pos.z - c.z) <= h.y:
			return area["surface"]
	return base


func _update_wind_visuals() -> void:
	var w := GameState.wind_vector()
	var spd := w.length()
	var d := w / maxf(spd, 0.001)
	var t := Time.get_ticks_msec() / 1000.0
	var axis := Vector3(d.y, 0.0, -d.x)
	FX.water_material().set_shader_parameter("wind", w)
	if axis.length() > 0.01:
		for i in _palm_sways.size():
			var node: Node3D = _palm_sways[i]
			var lean := spd / 14.0 * 0.12 + sin(t * (1.4 + 0.1 * i) + i) * 0.02 * spd / 8.0
			node.basis = Basis(axis.normalized(), lean)
	if _flag_pivot:
		_flag_pivot.rotation = Vector3(sin(t * (2.0 + spd * 0.6)) * 0.12 * clampf(spd / 6.0, 0.2, 1.0),
			atan2(-d.y, d.x), -lerpf(1.25, 0.06, clampf(spd / 8.0, 0.0, 1.0)))
	if _dust and player:
		_dust.global_position = player.global_position + Vector3(-d.x, 0.0, -d.y) * 10.0
		_dust.direction = Vector3(d.x, 0.05, d.y)
		_dust.initial_velocity_min = spd * 0.6
		_dust.initial_velocity_max = spd * 1.1
		_dust.gravity = Vector3(w.x * 0.15, -0.15, w.y * 0.15)
		# Dust in the air glows with the light round it: the horizon's colour, with some sand in it.
		var tone := sky_mat.sky_horizon_color.lerp(Color(0.66, 0.54, 0.4) * lerpf(0.12, 1.0, _daylight), 0.45)
		_dust.color = Color(tone, clampf((spd - 2.0) / 10.0, 0.0, 0.75))


## Sun position, light colour and sky follow the in-game hour.
func _update_sky(_dt: float) -> void:
	var h := GameState.calendar.hour()
	var angle := (h - 6.0) / 24.0 * TAU
	var elev := sin(angle)
	sun.rotation = Vector3(-asin(clampf(elev, -1.0, 1.0)) if elev > -0.2 else 0.2, deg_to_rad(-35.0) + angle * 0.5, 0.0)
	var day := clampf(elev * 3.0, 0.0, 1.0)
	var dusk := clampf(1.0 - absf(elev) * 4.0, 0.0, 1.0)
	sun.light_energy = day * 0.95
	sun.visible = elev > -0.05
	sun.light_color = Color("ffe2b8").lerp(Color("ff9a5a"), dusk)
	moon.light_energy = (1.0 - day) * 0.22
	moon.visible = day < 0.95
	sky_mat.sky_top_color = Color("0b1020").lerp(Color("4a7bb5"), day)
	sky_mat.sky_horizon_color = Color("1a1c2a").lerp(Color("c9b59a"), day).lerp(Color("e08a52"), dusk * 0.6)
	sky_mat.ground_horizon_color = sky_mat.sky_horizon_color
	sky_mat.ground_bottom_color = Color("2a2118").darkened(1.0 - day * 0.7)
	# At night part of the ambient is the moonlit blue, not only the near-black sky: walls showed
	# as pure black shapes while the ground beside them could still be seen.
	env.ambient_light_energy = lerpf(0.45, 0.55, day)
	env.ambient_light_sky_contribution = lerpf(0.35, 1.0, day)
	_daylight = day
	RenderingServer.global_shader_parameter_set("daylight", day)
	env.fog_light_color = sky_mat.sky_horizon_color
	campfire.set_daylight(day)


func _apply_graphics() -> void:
	var q := Settings.graphics
	sun.shadow_enabled = q >= 1
	sun.directional_shadow_max_distance = 60.0 if q == 1 else 110.0
	get_viewport().msaa_3d = Viewport.MSAA_2X if q == 2 else Viewport.MSAA_DISABLED
	get_viewport().scaling_3d_scale = 0.75 if q == 0 else 1.0
	env.glow_enabled = q >= 1
	env.ssao_enabled = false


func _build_environment() -> void:
	sky_mat = ProceduralSkyMaterial.new()
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color("b4bccb")  # (the moonlit share at night, see _update_sky)
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	Grade.apply(env, "day")
	env.tonemap_exposure = 0.9
	env.fog_enabled = true
	env.fog_density = 0.0035
	env.fog_sky_affect = 0.4
	env.glow_intensity = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(sun)
	moon = DirectionalLight3D.new()
	moon.light_color = Color("9fb3d9")
	moon.rotation = Vector3(deg_to_rad(-50.0), deg_to_rad(140.0), 0.0)
	moon.shadow_enabled = false
	moon.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(moon)


## The ground: a heightmap of dunes and rocky rises (the online maps' terrain, with their photo
## sand and rock and the slope-rock shader), flat where the camp, training ground, village and
## oasis stand and along the paths between them, rising towards the edge. It replaced a flat
## plane with sphere "dunes" and cone hills that read as toy shapes (the owner, on a phone).
func _build_ground() -> void:
	var body := MapKit.build_terrain(self, HALF_SIZE + 30.0, ground_height, false, MapKit.terrain_material())
	body.set_meta("surface", Terrain.SAND)
	_mats["sand"] = MapKit.terrain_material()
	# Packed-earth paths between the areas.
	_path(Vector3(0, 0, 0), TRAINING, 3.0, Terrain.GRAVEL)
	_path(Vector3(0, 0, 0), VILLAGE, 4.0, Terrain.ROAD)
	_path(Vector3(0, 0, 0), OASIS, 2.5, Terrain.GRAVEL)
	# Distant mountains (scenery only, outside the play bounds): one ring of ridges.
	var ring := MeshInstance3D.new()
	ring.mesh = _mountain_ring()
	ring.material_override = MapKit.terrain_material()
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)


## A ring of rocky ridges from 250 to 360 m out, all round the world, in one mesh: heights from a
## ridged noise along the ring, rising from below the ground at its inner edge to the crests
## (45-95 m) and down a little behind them, so its foot meets the terrain's climb and no
## edge shows. Drawn with the terrain's own material, so its steep sides are rock and its gentle
## ones sand. It replaced nine seven-sided cones (the owner: "toy shapes").
static func _mountain_ring() -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = 7171
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	noise.fractal_octaves = 4
	noise.frequency = 0.012
	var seg := 220
	var rows := 10
	var r0 := 250.0
	var r1 := 360.0
	var height := func(a: float, r: float) -> float:
		var t := (r - r0) / (r1 - r0)
		var p := Vector2(cos(a), sin(a)) * r
		var ridge := (noise.get_noise_2dv(p) * 0.5 + 0.5)
		var crest := lerpf(45.0, 95.0, ridge)
		# Up from 6 m under the ground at the inner edge to the crest at 60%, a little down behind.
		var env := smoothstep(0.0, 0.6, t) * (1.0 - 0.35 * smoothstep(0.6, 1.0, t))
		return -6.0 + (crest + 6.0) * env
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in seg:
		for j in rows:
			var corners: Array[Vector3] = []
			for c: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var a := TAU * float(i + c.x) / seg
				var r := lerpf(r0, r1, float(j + c.y) / rows)
				corners.append(Vector3(cos(a) * r, height.call(a, r), sin(a) * r))
			for k in [0, 2, 1, 0, 3, 2]:
				st.set_uv(Vector2(corners[k].x, corners[k].z) / 2.5)
				st.add_vertex(corners[k])
	st.generate_normals()
	return st.commit()


## Ground height at (x, z): pure and the same every run. Dunes from smooth noise, the rock hills
## as broad rises, a climb towards the edge, all eased to 0 over the flat places.
static func ground_height(x: float, z: float) -> float:
	if _dune_noise == null:
		_dune_noise = FastNoiseLite.new()
		_dune_noise.seed = 4242
		_dune_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_dune_noise.frequency = 0.022
		_dune_noise.fractal_octaves = 3
	var p := Vector2(x, z)
	# Dunes: rounded crests, never below the flat ground (no pits to fall into).
	var h := maxf(_dune_noise.get_noise_2d(x, z), -0.2) * 7.0 + 1.4
	for c: Vector3 in ROCK_HILLS:
		var d := p.distance_to(Vector2(c.x, c.z))
		h += 13.0 * (1.0 - smoothstep(0.0, 34.0, d))
	var r := maxf(absf(x), absf(z))
	h += smoothstep(HALF_SIZE - 30.0, HALF_SIZE + 20.0, r) * 16.0
	return maxf(h, 0.0) * (1.0 - _flatness(p))


## 1 on the flat places (the areas and the paths), easing to 0 over 10 m around them.
static func _flatness(p: Vector2) -> float:
	var f := 0.0
	for a: Array in [[Vector2.ZERO, 24.0], [Vector2(TRAINING.x, TRAINING.z), 24.0], [Vector2(VILLAGE.x, VILLAGE.z), 30.0], [Vector2(OASIS.x, OASIS.z), 22.0]]:
		f = maxf(f, 1.0 - smoothstep(0.0, 10.0, maxf(p.distance_to(a[0]) - float(a[1]), 0.0)))
	for b: Vector3 in [TRAINING, VILLAGE, OASIS]:
		var seg := Geometry2D.get_closest_point_to_segment(p, Vector2.ZERO, Vector2(b.x, b.z))
		f = maxf(f, 1.0 - smoothstep(2.5, 9.0, p.distance_to(seg)))
	return f


func _build_camp(at: Vector3) -> void:
	_sign(at + Vector3(4, 0, 10), "zone.camp")
	for t in [[Vector3(-6, 0, -2), 0.3], [Vector3(6, 0, -3), -0.4], [Vector3(0, 0, -8), 0.0]]:
		_tent(at + t[0], t[1])
	campfire = Campfire.new()
	campfire.position = at
	add_child(campfire)
	for p in [Vector3(3, 0, 2), Vector3(3.8, 0, 2.6), Vector3(-4, 0, 3)]:
		_solid_box(at + p + Vector3(0, 0.35, 0), Vector3(0.7, 0.7, 0.7), _crate_material(), _rng.randf())
	var box := BoxShape3D.new()
	box.size = Vector3(1.0, 1.0, 1.0)
	var rations := Interactable.make("rations", box,
		func() -> String: return "prompt.take_rations" if _available_today("rations") else "",
		func(_p: Node) -> void:
			if not _available_today("rations"):
				return
			_use_today("rations")
			var got := PackedStringArray()
			for id in GameState.config.daily_rations:
				Needs.add_item(GameState.character, id, int(GameState.config.daily_rations[id]))
				got.append(Loc.num(int(GameState.config.daily_rations[id])) + " " + tr(id))
			GameState.notify(tr("toast.rations") + ": " + "، ".join(got) if Loc.is_rtl() else tr("toast.rations") + ": " + ", ".join(got)))
	rations.position = at + Vector3(3, 0.5, 2)
	add_child(rations)
	_bench(at + Vector3(-2.4, 0, 1.6), PI * 0.5)
	_flagpole(at + Vector3(4.5, 0, -6.0))


func _build_training_ground(at: Vector3) -> void:
	_sign(at + Vector3(10, 0, 9), "zone.training")
	var wood := _mat("fence", Color("6e5236"), 0.9)
	var w := 22.0
	var d := 16.0
	for i in range(0, int(w) + 1, 2):
		for z in [-d / 2.0, d / 2.0]:
			if z > 0.0 and absf(i - w / 2.0) < 2.5:
				continue  # entrance facing the camp
			_merged_solid_box(at + Vector3(i - w / 2.0, 0.55, z), Vector3(0.14, 1.1, 0.14), wood)
	for j in range(0, int(d) + 1, 2):
		for x in [-w / 2.0, w / 2.0]:
			_merged_solid_box(at + Vector3(x, 0.55, j - d / 2.0), Vector3(0.14, 1.1, 0.14), wood)
	for z in [-d / 2.0, d / 2.0]:
		_merged_solid_box(at + Vector3(-w / 4.0 - 1.2, 0.9, z), Vector3(w / 2.0 - 2.4, 0.08, 0.06), wood)
		if z < 0.0:
			_merged_solid_box(at + Vector3(w / 4.0 + 1.2, 0.9, z), Vector3(w / 2.0 - 2.4, 0.08, 0.06), wood)
		else:
			_merged_solid_box(at + Vector3(w / 4.0 + 1.2, 0.9, z), Vector3(w / 2.0 - 2.4, 0.08, 0.06), wood)
	for x in [-w / 2.0, w / 2.0]:
		_merged_solid_box(at + Vector3(x, 0.9, 0), Vector3(0.06, 0.08, d), wood)
	var ground := MeshInstance3D.new()
	var gm := PlaneMesh.new()
	gm.size = Vector2(w, d)
	ground.mesh = gm
	ground.position = at + Vector3(0, 0.01, 0)
	_surface_areas.append({"center": at, "half": Vector2(w / 2.0, d / 2.0), "surface": Terrain.GRAVEL})
	ground.material_override = _mat("packed", Color("a7845a"), 1.0)
	add_child(ground)
	for p in [Vector3(-6, 0, -3), Vector3(-1, 0, -4), Vector3(4, 0, -3)]:
		var dummy := TrainingDummy.new()
		dummy.position = at + p
		add_child(dummy)
	_bench(at + Vector3(7.5, 0, 4.5), PI)
	# Sprint track markers around the yard.
	for i in 16:
		var a := TAU * float(i) / 16.0
		var cm := CylinderMesh.new()
		cm.top_radius = 0.02
		cm.bottom_radius = 0.18
		cm.height = 0.45
		_detail(cm, Transform3D(Basis(), at + Vector3(cos(a) * 19.0, 0.22, sin(a) * 14.0)), _mat("cone", Color("d9783a"), 0.7))
	_flush_details()


func _build_village(at: Vector3) -> void:
	_sign(at + Vector3(-14, 0, 14), "zone.village")
	_surface_areas.append({"center": at, "half": Vector2(16, 16), "surface": Terrain.GRAVEL})
	var walls := [Color("b89a72"), Color("c4a57c"), Color("a88a63")]
	var layout := [
		[Vector3(-10, 0, -6), Vector3(7, 3.6, 6)], [Vector3(-1, 0, -9), Vector3(6, 4.4, 7)],
		[Vector3(9, 0, -7), Vector3(8, 3.4, 6)], [Vector3(-11, 0, 7), Vector3(6, 3.2, 7)],
		[Vector3(10, 0, 6), Vector3(7, 5.6, 7)], [Vector3(1, 0, 11), Vector3(5, 3.4, 5)],
	]
	for i in layout.size():
		_house(at + layout[i][0], layout[i][1], walls[i % walls.size()], i)
	_flush_details()
	var well := StaticBody3D.new()
	var wc := CollisionShape3D.new()
	var ws := CylinderShape3D.new()
	ws.radius = 1.0
	ws.height = 0.9
	wc.shape = ws
	wc.position.y = 0.45
	well.add_child(wc)
	var wm := MeshInstance3D.new()
	var wmesh := CylinderMesh.new()
	wmesh.top_radius = 1.0
	wmesh.bottom_radius = 1.05
	wmesh.height = 0.9
	wm.mesh = wmesh
	wm.position.y = 0.45
	wm.material_override = MapKit.pbr("large_sandstone_blocks_01", 1.4, "1k", Color(0.95, 0.85, 0.72))
	well.add_child(wm)
	# The well's frame: two posts, a beam with its pulley, a rope down and a leather bucket on the rim.
	var post := _mat("beam", Color("4a3523"), 0.95)
	for x in [-0.95, 0.95]:
		_detail_box(at + Vector3(x, 1.25, 0), Vector3(0.14, 2.5, 0.14), post)
	_detail_box(at + Vector3(0, 2.45, 0), Vector3(2.2, 0.14, 0.16), post)
	var pulley := CylinderMesh.new()
	pulley.top_radius = 0.16
	pulley.bottom_radius = 0.16
	pulley.height = 0.08
	_detail(pulley, Transform3D(Basis(Vector3.FORWARD, PI / 2.0), at + Vector3(0, 2.25, 0)), post)
	_detail_box(at + Vector3(0.16, 1.6, 0), Vector3(0.02, 1.3, 0.02), _mat("rope", Color("a08660"), 1.0))
	var pail := CylinderMesh.new()
	pail.top_radius = 0.17
	pail.bottom_radius = 0.12
	pail.height = 0.26
	_detail(pail, Transform3D(Basis(), at + Vector3(0.55, 1.03, 0.62)), _mat("leather", Color("5b3a22"), 0.8))
	well.position = at
	add_child(well)
	var ring := CylinderShape3D.new()
	ring.radius = 1.4
	ring.height = 1.4
	var bucket := Interactable.make("well", ring,
		func() -> String: return "prompt.drink_refill",
		func(_p: Node) -> void:
			Needs.drink_from_source(GameState.character)
			Needs.refill_flask(GameState.character, GameState.config)
			GameState.notify(tr("toast.drank_full")))
	bucket.position = at + Vector3(0, 0.6, 0)
	add_child(bucket)
	# Market stall frame (the shop arrives in Milestone 2; this is scenery for now).
	var stall := at + Vector3(4, 0, 1.5)
	for x in [-1.4, 1.4]:
		for z in [-0.8, 0.8]:
			_solid_box(stall + Vector3(x, 1.1, z), Vector3(0.1, 2.2, 0.1), _mat("fence", Color("6e5236"), 0.9))
	_solid_box(stall + Vector3(0, 0.85, 0), Vector3(3.0, 0.1, 1.7), _mat("crate", Color("8b6a42"), 0.9))
	var cloth := _mat("cloth", Color("8f3b2c"), 0.8)
	_solid_box(stall + Vector3(0, 2.25, 0), Vector3(3.2, 0.06, 2.0), cloth, 0.0, false)
	_village_life(at)


## What makes the village lived in: an areesh (a shade of palm fronds on poles) by the well with a
## mat under it, two palms between the houses, clay water jars by the doors (`_house` adds those).
func _village_life(at: Vector3) -> void:
	var pole := _mat("beam", Color("4a3523"), 0.95)
	var shade := at + Vector3(-3.5, 0, 2.5)
	for x in [-1.6, 1.6]:
		for z in [-1.2, 1.2]:
			_merged_solid_box(shade + Vector3(x, 1.2, z), Vector3(0.12, 2.4, 0.12), pole)
	for z in [-1.2, 1.2]:
		_detail_box(shade + Vector3(0, 2.42, z), Vector3(3.5, 0.1, 0.1), pole)
	var fronds := MapKit.pbr("ThatchedRoof001A", 1.6, "1k", Color(0.85, 0.75, 0.58))
	_detail_box(shade + Vector3(0, 2.52, 0), Vector3(3.9, 0.08, 3.0), fronds, 0.04)
	var rug := MeshInstance3D.new()  # (the tents' sadu rug)
	rug.mesh = _shared_rug()
	rug.scale = Vector3(2.4, 1.0, 1.7)
	rug.position = shade + Vector3(0, 0.01, 0)
	add_child(rug)
	for p: Vector3 in [Vector3(4.5, 0, -2.5), Vector3(-5.5, 0, -1.0)]:
		var palm := StaticBody3D.new()
		var col := CollisionShape3D.new()
		var cs := CylinderShape3D.new()
		cs.radius = 0.25
		cs.height = 6.0
		col.shape = cs
		col.position.y = 3.0
		palm.add_child(col)
		var mi := MeshInstance3D.new()
		mi.mesh = _shared_palm()
		mi.rotation.y = _rng.randf() * TAU
		mi.scale = Vector3.ONE * (_rng.randf_range(5.5, 7.0) / 6.8)
		palm.add_child(mi)
		palm.position = at + p
		add_child(palm)
	_flush_details()


## Loose rocks about the open desert, sitting on the ground (the dunes themselves are the
## terrain's): weathered lumps of four shapes (_rock_meshes), sunk a little, sand settled on their
## tops (the building shader), all drawn as one mesh; each collides as its own lump.
func _build_dunes() -> void:
	var shapes := _rock_meshes()
	var mat := MapKit.building("rock_face_03", 2.4, "1k", Color("b49a80"))
	var body := StaticBody3D.new()
	body.set_meta("surface", Terrain.ROCK)
	add_child(body)
	# Outcrops: a big boulder with smaller ones fallen round it, and a few loose stones between.
	var placed := 0
	for i in 60:
		var at := Vector3(_rng.randf_range(-HALF_SIZE, HALF_SIZE), 0, _rng.randf_range(-HALF_SIZE, HALF_SIZE))
		if at.distance_to(Vector3.ZERO) < 14.0 or at.distance_to(TRAINING) < 18.0 or at.distance_to(VILLAGE) < 24.0 or at.distance_to(OASIS) < 18.0 or _near_path(at, 4.0):
			continue
		var outcrop := placed % 3 != 2
		placed += 1
		var n := _rng.randi_range(3, 6) if outcrop else 1
		for k in n:
			var s := _rng.randf_range(1.6, 3.2) if k == 0 and outcrop else _rng.randf_range(0.35, 1.3)
			var off := Vector3.ZERO if k == 0 else Vector3(_rng.randf_range(-1.0, 1.0), 0, _rng.randf_range(-1.0, 1.0)).normalized() * _rng.randf_range(1.2, 2.6)
			var pos := at + off
			var basis := Basis(Vector3.UP, _rng.randf() * TAU) * Basis(Vector3.RIGHT, _rng.randf_range(-0.2, 0.2))
			basis = basis.scaled(Vector3(s * 1.3, s * _rng.randf_range(0.6, 0.95), s * 1.05) * 0.5)
			var xf := Transform3D(basis, pos + Vector3(0, ground_height(pos.x, pos.z) + s * 0.12, 0))
			var mesh: ArrayMesh = shapes[(i + k) % shapes.size()]
			_detail(mesh, xf, mat)
			var col := CollisionShape3D.new()
			var hull := ConvexPolygonShape3D.new()
			var pts := PackedVector3Array()
			for v: Vector3 in mesh.get_faces():
				pts.append(xf * v)
			hull.points = pts
			col.shape = hull
			body.add_child(col)
	_flush_details()


## Dry grass over the open desert (it was bare sand round the camp, village and oasis): clumps
## where a slow noise says (as desert grass gathers in hollows and lee sides), none on the steep dune
## faces, the areas or the paths; one multimesh (one draw call), swaying with the wind.
func _build_ground_cover() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 913
	noise.frequency = 0.035
	var keep := func(x: float, z: float) -> float:
		var p := Vector3(x, 0, z)
		if p.distance_to(Vector3.ZERO) < 13.0 or p.distance_to(TRAINING) < 15.0 or p.distance_to(VILLAGE) < 21.0 or p.distance_to(OASIS) < 13.0:
			return 0.0
		if _near_path(p, 1.0):
			return 0.0
		var slope := absf(ground_height(x + 1.0, z) - ground_height(x - 1.0, z)) + absf(ground_height(x, z + 1.0) - ground_height(x, z - 1.0))
		if slope > 0.9:
			return 0.0
		return clampf(noise.get_noise_2d(x, z) * 2.4 + 0.1, 0.0, 1.0)
	# (bigger clumps than the maps': at 0.45 m they read as specks across open sand; fewer on Low)
	MapKit.grass(self, 77, 16000 if Settings.graphics >= 1 else 6000, HALF_SIZE - 6.0, ground_height, keep, 1.9)


## Whether `p` is within `margin` metres of a path's side.
func _near_path(p: Vector3, margin: float) -> bool:
	for path: Dictionary in _surface_paths:
		var a := Vector2(path["a"].x, path["a"].z)
		var b := Vector2(path["b"].x, path["b"].z)
		var q := Geometry2D.get_closest_point_to_segment(Vector2(p.x, p.z), a, b)
		if q.distance_to(Vector2(p.x, p.z)) < float(path["width"]) / 2.0 + margin:
			return true
	return false


## Four rock shapes: a low-poly ball pushed in and out by noise, its underside flattened.
func _rock_meshes() -> Array[ArrayMesh]:
	var out: Array[ArrayMesh] = []
	var noise := FastNoiseLite.new()
	noise.frequency = 1.6
	noise.fractal_octaves = 2
	for k in 4:
		noise.seed = 77 + k
		var sphere := SphereMesh.new()
		sphere.radial_segments = 12
		sphere.rings = 7
		var arrays := sphere.get_mesh_arrays()
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for j in verts.size():
			var v := verts[j]
			var d := v.normalized() if v.length() > 0.001 else Vector3.UP
			v = d * (1.0 + noise.get_noise_3dv(d * 1.3) * 0.38)
			v.y = maxf(v.y, -0.35)  # (a flat underside, sunk into the sand)
			verts[j] = v
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for j in idx:
			st.add_vertex(verts[j])
		st.generate_normals()
		out.append(st.commit())
	return out


## The rock hills are rises of the terrain now (see ground_height); its shader turns their steep
## faces to rock.
func _build_rock_hills() -> void:
	pass


func _build_oasis(at: Vector3) -> void:
	_sign(at + Vector3(-9, 0, -9), "zone.oasis")
	# The pond: rippled water drifting with the wind, sunk a little below a ring of wet, dark mud.
	var water := MeshInstance3D.new()
	var wm := CylinderMesh.new()
	wm.top_radius = 7.0
	wm.bottom_radius = 6.6
	wm.height = 0.3
	wm.radial_segments = 48
	water.mesh = wm
	water.position = at + Vector3(0, -0.115, 0)  # (its top 3.5 cm above the sand)
	water.material_override = FX.water_material()
	add_child(water)
	var mud := MeshInstance3D.new()
	var mm := PlaneMesh.new()
	mm.size = Vector2(17.5, 17.5)
	mud.mesh = mm
	mud.position = at + Vector3(0, 0.025, 0)
	mud.material_override = FX.ground_patch(Color("4a4130"), Color("3a3326"), 0.78, 2)
	add_child(mud)
	var pool := CylinderShape3D.new()
	pool.radius = 7.2
	pool.height = 0.8
	var spring := Interactable.make("oasis_water", pool,
		func() -> String: return "prompt.drink_refill",
		func(_p: Node) -> void:
			Needs.drink_from_source(GameState.character)
			Needs.refill_flask(GameState.character, GameState.config)
			GameState.notify(tr("toast.drank_full")))
	spring.position = at + Vector3(0, 0.2, 0)
	add_child(spring)
	# The green: patchy, fraying into the sand instead of ending in a circle.
	var grass := MeshInstance3D.new()
	var gm := PlaneMesh.new()
	gm.size = Vector2(28.0, 28.0)
	grass.mesh = gm
	grass.position = at + Vector3(0, 0.015, 0)
	grass.material_override = FX.ground_patch(Color("77733f"), Color("575a2e"), 0.55, 1)
	add_child(grass)
	for i in 9:
		var a := TAU * float(i) / 9.0 + _rng.randf_range(-0.25, 0.25)
		var d := _rng.randf_range(8.0, 11.0)
		_palm(at + Vector3(cos(a) * d, 0, sin(a) * d), _rng.randf_range(5.5, 8.5), _rng.randf_range(-0.12, 0.12))
	# Grass on the oasis's green (round the 7 m pool), thick at the water's edge.
	var holder := Node3D.new()
	holder.position = at
	add_child(holder)
	MapKit.grass(holder, 31, 900, 12.0, func(_x: float, _z: float) -> float: return 0.0, func(x: float, z: float) -> float:
		var r := Vector2(x, z).length()
		return 0.0 if r < 7.4 or r > 11.8 else 1.0 - (r - 7.4) / 6.0)


func _palm(pos: Vector3, height: float, lean: float) -> void:
	var root := StaticBody3D.new()
	root.position = pos
	var col := CollisionShape3D.new()
	var cs := CylinderShape3D.new()
	cs.radius = 0.25
	cs.height = height
	col.shape = cs
	col.position.y = height / 2.0
	root.add_child(col)
	add_child(root)
	var flag := "palm_%d" % _palm_count
	_palm_count += 1
	var trunk := CylinderShape3D.new()
	trunk.radius = 0.9
	trunk.height = 2.6
	var picker := Interactable.make(flag, trunk,
		func() -> String: return "prompt.pick_dates" if _available_today(flag) else "",
		func(_p: Node) -> void:
			if not _available_today(flag):
				return
			_use_today(flag)
			Needs.add_item(GameState.character, "item.dates", GameState.config.dates_per_palm)
			GameState.notify(Loc.fmt("toast.picked", {"n": GameState.config.dates_per_palm, "item": tr("item.dates")})))
	picker.position.y = 1.3
	root.add_child(picker)
	# The date palm the city districts plant (bark of old leaf bases, leaflet fronds, a skirt of
	# dead ones; CityMap._palm_mesh), at this one's height, turned its own way. The whole palm
	# leans a little with the wind (from its foot: the old one bent its top half).
	var sway := Node3D.new()
	root.add_child(sway)
	_palm_sways.append(sway)
	var mi := MeshInstance3D.new()
	mi.mesh = _shared_palm()
	mi.rotation = Vector3(0.0, _rng.randf() * TAU, lean)
	mi.scale = Vector3.ONE * (height / 6.8)
	sway.add_child(mi)


## One palm mesh for every oasis palm (built once).
var _palm_mesh: ArrayMesh
func _shared_palm() -> ArrayMesh:
	if _palm_mesh == null:
		_palm_mesh = CityMap._palm_mesh()
	return _palm_mesh


func _flagpole(pos: Vector3) -> void:
	_solid_box(pos + Vector3(0, 3.0, 0), Vector3(0.1, 6.0, 0.1), _mat("pole", Color("3e3a35"), 0.6))
	_flag_pivot = Node3D.new()
	_flag_pivot.position = pos + Vector3(0, 5.6, 0)
	add_child(_flag_pivot)
	var cloth := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(1.6, 0.9, 0.02)
	cloth.mesh = cm
	cloth.position = Vector3(0.82, -0.45, 0)
	var m := _mat("flag", Color("8f3b2c"), 0.8)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	cloth.material_override = m
	_flag_pivot.add_child(cloth)


func _build_dust() -> void:
	_dust = CPUParticles3D.new()
	_dust.amount = 420
	_dust.lifetime = 2.6
	_dust.preprocess = 2.6  # (particles not yet emitted show as black discs on this renderer)
	_dust.local_coords = false
	_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_dust.emission_box_extents = Vector3(16.0, 1.0, 16.0)
	_dust.spread = 12.0
	_dust.scale_amount_min = 0.6
	_dust.scale_amount_max = 1.8
	# (unlit: lit billboards turned dark grey with the sun behind them, smudges on the sky; the colour
	# follows the sky's horizon instead, see _update_wind_visuals)
	_dust.mesh = FX.sprite_mesh(Vector2(0.6, 0.35), false, false)
	_dust.position.y = 0.6
	add_child(_dust)
	_dust.top_level = true


func _build_bounds() -> void:
	for spec in [[Vector3(0, 10, -HALF_SIZE), Vector3(HALF_SIZE * 2, 20, 1)], [Vector3(0, 10, HALF_SIZE), Vector3(HALF_SIZE * 2, 20, 1)],
			[Vector3(-HALF_SIZE, 10, 0), Vector3(1, 20, HALF_SIZE * 2)], [Vector3(HALF_SIZE, 10, 0), Vector3(1, 20, HALF_SIZE * 2)]]:
		var body := StaticBody3D.new()
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = spec[1]
		col.shape = shape
		body.add_child(col)
		body.position = spec[0]
		add_child(body)


func _tent(pos: Vector3, yaw: float) -> void:
	var body := StaticBody3D.new()
	# A Bedouin tent of woven goat hair (bayt al-sha'r): see _tent_mesh. A sadu rug inside.
	var mi := MeshInstance3D.new()
	mi.mesh = _shared_tent()
	body.add_child(mi)
	var rug := MeshInstance3D.new()
	rug.mesh = _shared_rug()
	rug.scale = Vector3(2.4, 1.0, 1.6)
	rug.position = Vector3(0.0, 0.0, 0.2)
	body.add_child(rug)
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(TENT_W, 1.8, TENT_D)
	col.shape = box
	col.position.y = 0.9
	body.add_child(col)
	var door := BoxShape3D.new()
	door.size = Vector3(3.4, 2.4, 3.8)
	var sleep := Interactable.make("tent", door,
		func() -> String: return "prompt.sleep",
		func(_p: Node) -> void: sleep_in_tent())
	sleep.position.y = 1.1
	body.add_child(sleep)
	body.position = pos
	body.rotation.y = yaw
	add_child(body)


const TENT_W := 3.6
const TENT_D := 3.6
var _tent_mesh_cache: ArrayMesh
var _rug_mesh_cache: Mesh


func _shared_tent() -> ArrayMesh:
	if _tent_mesh_cache == null:
		_tent_mesh_cache = _tent_mesh()
	return _tent_mesh_cache


func _shared_rug() -> Mesh:
	if _rug_mesh_cache == null:
		_rug_mesh_cache = CityMap._rug_mesh()
	return _rug_mesh_cache


## A Bedouin "house of hair": a low, wide roof of dark woven cloth on three rows of poles (2.0 m
## at the front, 2.2 in the middle, 1.4 at the back), sagging between them; a back wall and side
## walls hanging to the ground, flaring a little; the front open; the poles.
## The cloth is our own weave: dark browns in strips with a pale thread between.
static func _tent_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cloth := StandardMaterial3D.new()
	cloth.albedo_texture = _tent_weave()
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	cloth.roughness = 1.0
	st.set_material(cloth)
	var hw := TENT_W * 0.5
	var hd := TENT_D * 0.5
	var nx := 12
	var nz := 8
	var roof := func(x: float, z: float) -> float:
		# Front (z +hd) 2.0, middle 2.2, back (z -hd) 1.4, sagging 0.16 between the pole rows
		# across (x) and 0.1 between them along.
		var t := (z + hd) / TENT_D
		var h := lerpf(1.4, 2.2, t / 0.5) if t < 0.5 else lerpf(2.2, 2.0, (t - 0.5) / 0.5)
		var across := absf(sin(PI * (x + hw) / (TENT_W * 0.5)))
		var along := absf(sin(PI * t * 2.0))
		return h - 0.16 * across - 0.1 * along
	var grid := func(i: int, j: int) -> Vector3:
		var x := -hw + TENT_W * float(i) / nx
		var z := -hd + TENT_D * float(j) / nz
		return Vector3(x, roof.call(x, z), z)
	for i in nx:
		for j in nz:
			var a: Vector3 = grid.call(i, j)
			var b: Vector3 = grid.call(i + 1, j)
			var c: Vector3 = grid.call(i + 1, j + 1)
			var d: Vector3 = grid.call(i, j + 1)
			var n := (c - a).cross(b - a).normalized()
			if n.y < 0.0:
				n = -n
			for v in [a, b, c, a, c, d]:
				st.set_normal(n)
				st.set_uv(Vector2((v.x + hw) / 1.2, (v.z + hd) / 1.2))
				st.add_vertex(v)
	# Walls: the back (z -hd) and both sides, from the roof's edge to the ground 0.15 m further out.
	var wall := func(p0: Vector3, p1: Vector3, out: Vector3) -> void:
		var g0 := Vector3(p0.x, 0.0, p0.z) + out * 0.15
		var g1 := Vector3(p1.x, 0.0, p1.z) + out * 0.15
		var q := [p0, p1, g1, g0]
		var u0 := (p0.x + p0.z) / 1.2
		var u1 := (p1.x + p1.z) / 1.2
		var uv := [Vector2(u0, 0.0), Vector2(u1, 0.0), Vector2(u1, p1.y / 1.2), Vector2(u0, p0.y / 1.2)]
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_normal(out)
			st.set_uv(uv[k])
			st.add_vertex(q[k])
	for i in nx:
		wall.call(grid.call(i, 0), grid.call(i + 1, 0), Vector3(0, 0, -1))
	for j in nz:
		wall.call(grid.call(0, j), grid.call(0, j + 1), Vector3(-1, 0, 0))
		wall.call(grid.call(nx, j), grid.call(nx, j + 1), Vector3(1, 0, 0))
	var mesh := st.commit()
	# The poles.
	var wood := SurfaceTool.new()
	wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.42, 0.32, 0.22)
	wm.roughness = 0.9
	wood.set_material(wm)
	for zi in 3:
		var z := -hd + TENT_D * zi * 0.5
		for xi in 3:
			var x := -hw * 0.66 + hw * 0.66 * xi
			var top: float = roof.call(x, z)
			CityMap._box(wood, Vector3(x - 0.04, 0.0, z - 0.04), Vector3(x + 0.04, top, z + 0.04), Color.WHITE)
	return wood.commit(mesh)


## Dark goat-hair cloth woven in strips (warm blacks and browns), a pale thread between strips.
static func _tent_weave() -> ImageTexture:
	var w := 64
	var img := Image.create(w, w, false, Image.FORMAT_RGBA8)
	var strips := [Color(0.13, 0.1, 0.08), Color(0.19, 0.14, 0.1), Color(0.1, 0.08, 0.07), Color(0.24, 0.18, 0.12)]
	for y in w:
		var strip: Color = strips[(y / 16) % strips.size()]
		var seam := y % 16 == 0
		for x in w:
			var c := Color(0.62, 0.56, 0.46) if seam else strip
			var j := float(hash(Vector2i(x, y)) % 100) / 100.0 * 0.05
			img.set_pixel(x, y, c.lightened(j))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## A Najdi mud house, as Riyadh's old town builds them (and the city districts draw): walls of the
## districts' clay plaster (its dust band at the foot, each house's own tint), a low parapet round
## the flat roof with a row of triangular crenellations on it, a wooden door in a frame and small
## dark windows. It was a coloured box with an overhanging slab on top.
## One house of the village. Everything but the walls' solid box goes into `_details` (merged
## per material by `_flush_details`: a house was about 60 draw calls, the village is now ~10).
func _house(pos: Vector3, size: Vector3, wall: Color, idx: int) -> void:
	var m := MapKit.building("clay_plaster", 2.2, "2k", wall.lightened(0.15))
	_solid_box(pos + Vector3(0, size.y / 2.0, 0), size, m)
	var parapet := 0.45
	var t := 0.18
	for side: Array in [[Vector3(0, 0, size.z / 2.0 - t / 2.0), Vector3(size.x, parapet, t)], [Vector3(0, 0, -size.z / 2.0 + t / 2.0), Vector3(size.x, parapet, t)],
			[Vector3(size.x / 2.0 - t / 2.0, 0, 0), Vector3(t, parapet, size.z)], [Vector3(-size.x / 2.0 + t / 2.0, 0, 0), Vector3(t, parapet, size.z)]]:
		_detail_box(pos + Vector3(0, size.y + parapet / 2.0, 0) + side[0], side[1], m)
	# The crenellations: small triangles along the parapet, 0.7 m apart.
	var tri := PrismMesh.new()
	tri.size = Vector3(0.42, 0.38, t)
	for along: Array in [[size.x, Vector3(0, 0, size.z / 2.0 - t / 2.0), 0.0], [size.x, Vector3(0, 0, -size.z / 2.0 + t / 2.0), 0.0],
			[size.z, Vector3(size.x / 2.0 - t / 2.0, 0, 0), PI / 2.0], [size.z, Vector3(-size.x / 2.0 + t / 2.0, 0, 0), PI / 2.0]]:
		var n := int(float(along[0]) / 0.7)
		for k in n:
			var off := -float(along[0]) / 2.0 + (float(k) + 0.5) * float(along[0]) / n
			var dir := Vector3(1, 0, 0) if along[2] == 0.0 else Vector3(0, 0, 1)
			_detail(tri, Transform3D(Basis(Vector3.UP, along[2]), pos + Vector3(0, size.y + parapet + 0.19, 0) + along[1] + dir * off), m)
	var wood := _mat("door_wood", Color("5a3d24"), 0.85)
	var frame := _mat("door_frame", Color("3a2717"), 0.9)
	var dark := _mat("window", Color("221811"), 0.9)
	var gypsum := _mat("gypsum", Color("d9cfbd"), 0.95)
	# (the same plaster as the wall, darker: a flat colour read lighter than the textured wall)
	var plinth := MapKit.building("clay_plaster", 2.2, "2k", wall.darkened(0.3))
	var face := 1.0 if idx % 2 == 0 else -1.0
	var front := face * (size.z / 2.0 + 0.02)
	# A Najdi mud house: a darker footing where the rain and the sand wear the wall, a band of
	# gypsum under the parapet, palm-trunk beam ends (marazim) along the roof line, triangular
	# vents high up and shuttered windows with a white surround, a door in a deep frame.
	_detail_box(pos + Vector3(0, 0.3, 0), Vector3(size.x + 0.08, 0.6, size.z + 0.08), plinth)
	for side: Array in [[Vector3(0, 0, size.z / 2.0 + 0.015), Vector3(size.x, 0.14, 0.03)], [Vector3(0, 0, -size.z / 2.0 - 0.015), Vector3(size.x, 0.14, 0.03)],
			[Vector3(size.x / 2.0 + 0.015, 0, 0), Vector3(0.03, 0.14, size.z)], [Vector3(-size.x / 2.0 - 0.015, 0, 0), Vector3(0.03, 0.14, size.z)]]:
		_detail_box(pos + Vector3(0, size.y - 0.12, 0) + side[0], side[1], gypsum)
	var beam := CylinderMesh.new()
	beam.top_radius = 0.07
	beam.bottom_radius = 0.07
	beam.height = 0.45
	beam.radial_segments = 6
	var beam_mat := _mat("beam", Color("4a3523"), 0.95)
	# (on all four walls: the roof's beams run through them)
	for side in 4:
		var along := size.x if side < 2 else size.z
		var out := (size.z if side < 2 else size.x) / 2.0 + 0.12
		var sgn := 1.0 if side % 2 == 0 else -1.0
		var n_beams := int(along / 1.1)
		for k in n_beams:
			var a := -along / 2.0 + (float(k) + 0.5) * along / n_beams
			var at := Vector3(a, size.y - 0.38, sgn * out) if side < 2 else Vector3(sgn * out, size.y - 0.38, a)
			var turn := Basis(Vector3.RIGHT, PI / 2.0) if side < 2 else Basis(Vector3.FORWARD, PI / 2.0)
			_detail(beam, Transform3D(turn, pos + at), beam_mat)
	var vent := PrismMesh.new()
	vent.size = Vector3(0.28, 0.3, 0.05)
	for k in int(size.x / 1.6):
		var vx := -size.x / 2.0 + (float(k) + 0.5) * size.x / int(size.x / 1.6)
		if absf(vx) < 0.8:
			continue
		_detail(vent, Transform3D(Basis(), pos + Vector3(vx, size.y - 0.75, front)), dark)
	_detail_box(pos + Vector3(0, 1.2, front), Vector3(1.55, 2.4, 0.08), gypsum)
	_detail_box(pos + Vector3(0, 1.1, front + face * 0.02), Vector3(1.3, 2.2, 0.08), frame)
	_detail_box(pos + Vector3(0, 1.0, front + face * 0.045), Vector3(1.0, 2.0, 0.06), wood)
	for x in [-0.25, 0.25]:
		_detail_box(pos + Vector3(x, 1.0, front + face * 0.08), Vector3(0.04, 1.9, 0.02), frame)
	_detail_box(pos + Vector3(0, 0.06, front + face * 0.3), Vector3(1.6, 0.12, 0.5), plinth)
	if idx % 3 != 1:
		var jar := SphereMesh.new()
		jar.radius = 0.24
		jar.height = 0.62
		var neck := CylinderMesh.new()
		neck.top_radius = 0.1
		neck.bottom_radius = 0.08
		neck.height = 0.12
		var clay := _mat("jar", Color("9a5a38"), 0.9)
		var jx := 1.05 if idx % 2 == 0 else -1.05
		_detail(jar, Transform3D(Basis(), pos + Vector3(jx, 0.3, front + face * 0.32)), clay)
		_detail(neck, Transform3D(Basis(), pos + Vector3(jx, 0.66, front + face * 0.32)), clay)
	for x in [-size.x / 3.0, size.x / 3.0]:
		var wy := minf(size.y * 0.5, 2.0)
		_detail_box(pos + Vector3(x, wy, front), Vector3(0.95, 1.05, 0.05), gypsum)
		_detail_box(pos + Vector3(x, wy, front + face * 0.02), Vector3(0.7, 0.8, 0.05), dark)
		for sx in [-0.17, 0.17]:
			# (shutters half open, swung out from the window's sides)
			_detail_box(pos + Vector3(x + sx * 2.25, wy, front + face * 0.11), Vector3(0.32, 0.76, 0.04), wood, -face * signf(sx) * 0.5)
		if size.y > 5.0:
			_detail_box(pos + Vector3(x, wy + 2.4, front), Vector3(0.6, 0.75, 0.05), dark)


## A mesh added to the merged details (drawn once per material; no collision).
func _detail(mesh: Mesh, xf: Transform3D, mat: Material) -> void:
	if not _details.has(mat):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_details[mat] = st
	(_details[mat] as SurfaceTool).append_from(mesh, 0, xf)


func _detail_box(pos: Vector3, size: Vector3, mat: Material, yaw: float = 0.0) -> void:
	var box := BoxMesh.new()
	box.size = size
	_detail(box, Transform3D(Basis(Vector3.UP, yaw), pos), mat)


## A solid box whose look goes into the merged details (its collision stays its own).
func _merged_solid_box(pos: Vector3, size: Vector3, mat: Material) -> void:
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	body.position = pos
	add_child(body)
	_detail_box(pos, size, mat)


func _flush_details() -> void:
	for mat: Material in _details:
		var mi := MeshInstance3D.new()
		mi.mesh = (_details[mat] as SurfaceTool).commit()
		mi.material_override = mat
		add_child(mi)
	_details.clear()


func _bench(pos: Vector3, yaw: float) -> void:
	var b := RestBench.new()
	b.position = pos
	b.rotation.y = yaw
	add_child(b)


func _sign(pos: Vector3, key: String) -> void:
	_solid_box(pos + Vector3(0, 1.0, 0), Vector3(0.12, 2.0, 0.12), _mat("fence", Color("6e5236"), 0.9))
	var board := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(2.2, 0.7, 0.08)
	board.mesh = bm
	board.position = pos + Vector3(0, 2.1, 0)
	board.material_override = _mat("board", Color("4a3826"), 0.9)
	add_child(board)
	for side in [1.0, -1.0]:
		var l := Label3D.new()
		l.text = key
		l.font = UITheme.font(true)
		l.font_size = 64
		l.pixel_size = 0.0045
		l.modulate = Color("ebdfc8")
		l.outline_size = 0
		l.shaded = true  # (painted on the board: dark at night like the board, not glowing)
		l.position = pos + Vector3(0, 2.1, 0.05 * side)
		l.rotation.y = 0.0 if side > 0.0 else PI
		add_child(l)


func _path(a: Vector3, b: Vector3, width: float, surface: String) -> void:
	_surface_paths.append({"a": a, "b": b, "width": width, "surface": surface})
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	var len := a.distance_to(b)
	pm.size = Vector2(width * 1.5, len)  # (the frayed edges take the extra half)
	mi.mesh = pm
	mi.position = (a + b) / 2.0 + Vector3(0, 0.005, 0)
	mi.rotation.y = atan2(b.x - a.x, b.z - a.z)
	# (graded dirt with wheel ruts for the road, trodden earth for the footpaths; both fray into the sand)
	if surface == Terrain.ROAD:
		mi.material_override = FX.track(MobileRes.pick("res://assets/textures/dirt/dirt_diff_1k.jpg"), Color(1.0, 0.92, 0.82), 1.0)
	else:
		mi.material_override = FX.track(MobileRes.pick("res://assets/textures/brown_mud_dry/brown_mud_dry_diff_1k.jpg"), Color(1.05, 0.95, 0.82), 0.0)
	add_child(mi)


func _solid_box(pos: Vector3, size: Vector3, mat: Material, yaw: float = 0.0, collide: bool = true) -> StaticBody3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	if not collide:
		mi.position = pos
		mi.rotation.y = yaw
		add_child(mi)
		return null
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	body.add_child(mi)
	body.position = pos
	body.rotation.y = yaw
	add_child(body)
	return body


## Wooden crates: our own drawn face on every side of the box (a BoxMesh lays its six faces out
## in a 3 x 2 grid of its UVs, so the texture repeats 3 x 2): planks with dark gaps and grain, a
## darker frame round the edge and a diagonal brace. They were plain brown boxes.
func _crate_material() -> StandardMaterial3D:
	if _mats.has("crate_wood"):
		return _mats["crate_wood"]
	var w := 64
	var img := Image.create(w, w, false, Image.FORMAT_RGBA8)
	var plank := Color(0.62, 0.46, 0.28)
	var frame := Color(0.42, 0.3, 0.18)
	var gap := Color(0.18, 0.12, 0.07)
	for y in w:
		for x in w:
			var c := plank
			var edge := mini(mini(x, y), mini(w - 1 - x, w - 1 - y))
			# The diagonal brace, bottom left to top right, 6 px wide.
			var brace := absi(x - (w - 1 - y)) < 4
			if edge < 7:
				c = frame
			elif brace:
				c = frame.lightened(0.08)
			elif (y - 7) % 10 == 0:
				c = gap
			# Grain: thin streaks along the boards.
			var g := sin(float(x) * 0.9 + sin(float(y) * 0.35) * 3.0) * 0.04 + float(hash(Vector2i(x, y)) % 100) / 100.0 * 0.05
			if edge == 7 or (brace and absi(x - (w - 1 - y)) == 3):
				c = c.darkened(0.35)
			img.set_pixel(x, y, c.lightened(g))
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.uv1_scale = Vector3(3.0, 2.0, 1.0)
	m.roughness = 0.9
	_mats["crate_wood"] = m
	return m


func _mat(key: String, color: Color, roughness: float) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	_mats[key] = m
	return m


func _noise_texture(a: Color, b: Color) -> Texture2D:
	var noise := FastNoiseLite.new()
	noise.frequency = 0.08
	noise.fractal_octaves = 3
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.noise = noise
	var g := Gradient.new()
	g.set_color(0, b)
	g.set_color(1, a)
	tex.color_ramp = g
	return tex
