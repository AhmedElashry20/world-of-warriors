extends Node
## Scripted end-to-end smoke run with the real renderer:
##   godot --path . -- --wow-autoplay --wow-save-dir=<dir> --wow-shots=<dir> [--wow-lang=en]
## Walks through menu -> character creation -> world, moves, sprints, jumps, strikes a dummy,
## switches camera, saves, reloads and checks the result. Prints AUTOPLAY PASS/FAIL and exits.

var _shots := ""
var _failures: PackedStringArray = []
var _last_effort := 1.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_shots = String(GameState.cli.get("shots", ""))
	if _shots != "":
		DirAccess.make_dir_recursive_absolute(_shots)
	_run()


func _run() -> void:
	await _wait(1.5)
	await _shot("01_menu")
	GameState.active_slot = 1
	GameState.go_to(GameState.CREATION)
	await _wait(1.0)
	var creation := get_tree().current_scene
	creation.name_edit.text = "سيف" if Settings.language == "ar" else "Saif"
	creation.look = {"body_type": 1, "skin_tone": 3, "hair_style": 2, "hair_color": 1, "outfit_color": 1}
	creation._adjust("tactical", -5.0)
	creation._adjust("agility", 5.0)
	creation._refresh()
	await _wait(0.6)
	await _shot("02_creation")
	_check(not creation.begin_button.disabled, "begin button enabled for a valid character")
	creation._on_begin()
	await _wait(2.0)

	var ch := GameState.character
	_check(ch != null, "character created")
	if ch == null:
		return _finish()
	_check(GameState.current_age() == 18, "starts at age 18 (got %d)" % GameState.current_age())
	_check(is_equal_approx(ch.combat_proficiency(), 50.0), "starts at 50%% proficiency (got %.2f)" % ch.combat_proficiency())
	var world := get_tree().current_scene
	var player: Player = world.player
	player.look_enabled = false
	var start := player.global_position
	await _fps("day, camp, third person")
	await _shot("03_third_person")

	Input.action_press("move_forward")
	await _wait(1.2)
	Input.action_press("sprint")
	await _wait(2.5)
	Input.action_release("sprint")
	Input.action_release("move_forward")
	await _wait(0.4)
	_check(player.global_position.distance_to(start) > 6.0, "player moved (%.1f m)" % player.global_position.distance_to(start))
	_check(player.stamina_ratio() < 1.0, "sprinting used stamina")
	var jumps := float(ch.stats.get("jumps", 0.0))
	Input.action_press("jump")
	await _wait(0.1)
	Input.action_release("jump")
	await _wait(1.0)
	_check(float(ch.stats.get("jumps", 0.0)) == jumps + 1.0, "jump counted")

	# Walk up to a training dummy and strike it.
	var dummy: Node3D = get_tree().get_nodes_in_group("training_dummy")[0]
	player.global_position = dummy.global_position + Vector3(0, 0.05, 1.1)
	player._yaw = 0.0
	player.model.rotation.y = 0.0
	await _wait(0.5)
	var melee := float(ch.skills["melee"])
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Input.action_press("attack")
	await _wait(0.1)
	Input.action_release("attack")
	await _wait(0.8)
	_check(float(ch.skills["melee"]) > melee, "strike trained melee (%.3f -> %.3f)" % [melee, float(ch.skills["melee"])])
	await _shot("04_training")

	# Terrain and wind: same input, different ground and wind.
	var road_dir := (Vector3(42, 0, -48)).normalized()
	var yaw := atan2(-road_dir.x, -road_dir.z)
	GameState.wind.set_fixed(Vector2.ZERO)
	var on_road := await _run_from(player, Vector3(10.5, 0.2, -12.0), yaw, 1.6)
	_check(player.surface == Terrain.ROAD, "paved road detected (%s)" % player.surface)
	var perp := Vector3(road_dir.z, 0, -road_dir.x)
	var on_sand := await _run_from(player, Vector3(10.5, 0.2, -12.0) - perp * 9.0, yaw, 1.6)
	_check(player.surface == Terrain.SAND, "soft sand detected (%s)" % player.surface)
	_check(on_sand < on_road * 0.95, "sand slower than road (%.1f m vs %.1f m)" % [on_sand, on_road])
	GameState.wind.set_fixed(Vector2(road_dir.x, road_dir.z) * 12.0)
	var with_wind := await _run_from(player, Vector3(10.5, 0.2, -12.0), yaw, 1.6)
	GameState.wind.set_fixed(-Vector2(road_dir.x, road_dir.z) * 12.0)
	var into_wind := await _run_from(player, Vector3(10.5, 0.2, -12.0), yaw, 1.6)
	_check(into_wind < with_wind * 0.85, "headwind slower than tailwind (%.1f m vs %.1f m)" % [into_wind, with_wind])
	_check(_last_effort > 1.0, "headwind raises effort (x%.2f)" % _last_effort)
	# Strong wind across the oasis for the screenshot.
	GameState.wind.set_fixed(Vector2(1, 0.3).normalized() * 14.0)
	player.global_position = Vector3(34, 0.2, 48)
	player._yaw = 0.0
	player._pitch = -0.08
	await _wait(1.8)
	await _fps("oasis, strong wind")
	await _shot("05b_oasis_wind")
	GameState.wind.release()
	# The village, from its road (its mud houses).
	player.global_position = Vector3(40, 0.2, -26)
	player._yaw = 0.15
	player._pitch = -0.05
	await _wait(1.2)
	await _shot("05e_village")

	# Food, water, fire and sleep.
	ch.thirst = 40.0
	ch.hunger = 30.0
	_use("oasis_water", player)
	_check(is_equal_approx(ch.thirst, 100.0) and is_equal_approx(ch.flask_ml, GameState.config.flask_capacity_ml), "drank at the oasis and filled the flask")
	var dates := int(ch.supplies.get("item.dates", 0))
	_use("palm_0", player)
	_check(int(ch.supplies.get("item.dates", 0)) == dates + GameState.config.dates_per_palm, "picked dates")
	_check(_find("palm_0").get_interaction_key() == "", "palm is bare for the rest of the day")
	GameState.eat("item.dates")
	_check(ch.hunger > 30.0, "ate dates (hunger %.0f)" % ch.hunger)
	_use("rations", player)
	_check(int(ch.supplies.get("item.meat_raw", 0)) == 2, "took camp rations")
	var fire: Campfire = world.campfire
	_use("campfire", player)
	_check(fire.is_cooking(), "meat is cooking")
	# Game time can lag the wall clock on a slow GPU, so wait on the fire's own state.
	var waited := 0.0
	while fire.is_cooking() and waited < GameState.config.cook_seconds * 2.5:
		await _wait(0.25)
		waited += 0.25
	_check(fire.dish() == "item.meat_cooked", "meat cooked on the fire (%s)" % fire.dish())
	_use("campfire", player)
	_check(int(ch.supplies.get("item.meat_cooked", 0)) == 1, "took the cooked meat")
	var night := float(GameState.calendar.day()) * GameCalendar.SECONDS_PER_DAY + 21.5 * 3600.0
	GameState.calendar.total_seconds = night
	player.global_position = Vector3(0.0, 0.2, 2.2)
	player._yaw = 0.0
	player._pitch = -0.32
	await _wait(1.5)
	_check(player._interact_target != null and player._interact_target is Interactable and (player._interact_target as Interactable).id == "campfire", "looking at the fire targets it")
	await _fps("night, campfire")
	await _shot("05c_campfire_night")
	_use("tent", player)
	await _wait(3.0)
	var h := GameState.calendar.hour()
	_check(absf(h - GameState.config.wake_hour) < 0.2, "slept until morning (%.2f h)" % h)
	_check(ch.fatigue == 0.0 and float(ch.stats.get("nights_slept", 0.0)) == 1.0, "sleep cleared fatigue")
	world.supplies.toggle()
	await _wait(0.5)
	await _shot("05d_supplies")
	world.supplies.toggle()

	player.set_first_person(true)
	await _wait(1.2)
	await _shot("05_first_person")
	player.set_first_person(false)
	await _wait(1.0)

	var pos := player.global_position
	_check(GameState.save_game(), "save succeeded")
	var saved_melee := float(ch.skills["melee"])
	world.pause_menu.open()
	await _wait(0.4)
	await _shot("06_pause")
	world.pause_menu._show_sheet()
	await _wait(0.4)
	await _shot("07_character_sheet")
	world.pause_menu.close()

	var err := GameState.load_game(1)
	_check(err == "", "reload succeeded (%s)" % err)
	_check(is_equal_approx(float(GameState.character.skills["melee"]), saved_melee), "melee skill persisted")
	var wp: Variant = GameState.world_state.get("position", [])
	_check(wp is Array and Vector3(wp[0], wp[1], wp[2]).distance_to(pos) < 0.05, "position persisted")
	GameState.go_to(GameState.MAIN_MENU)
	await _wait(1.0)
	await _shot("08_menu_continue")
	_finish()


## Measures frames over two seconds of wall-clock time and logs FPS and the slowest frame.
func _fps(label: String) -> void:
	var start_frames := Engine.get_process_frames()
	var t0 := Time.get_ticks_usec()
	var worst := 0.0
	var last := t0
	while Time.get_ticks_usec() - t0 < 2000000:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		worst = maxf(worst, (now - last) / 1000.0)
		last = now
	var fps := float(Engine.get_process_frames() - start_frames) / ((Time.get_ticks_usec() - t0) / 1000000.0)
	print("  perf %-28s %5.1f fps  worst frame %6.1f ms  draw calls %d" % [label, fps, worst, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])


func _find(id: String) -> Interactable:
	for n in get_tree().get_nodes_in_group("interactable"):
		if (n as Interactable).id == id:
			return n
	return null


func _use(id: String, player: Node) -> void:
	var n := _find(id)
	if n == null:
		_check(false, "interactable exists: " + id)
		return
	n.interact(player)


func _run_from(player: Player, at: Vector3, yaw: float, sec: float) -> float:
	player.global_position = at
	player.velocity = Vector3.ZERO
	player._yaw = yaw
	await _wait(0.4)
	var start := player.global_position
	Input.action_press("move_forward")
	await _physics_wait(sec * 0.5)
	print("    debug: surface=%s effort=%.2f along=%.2f vel=%s wind=%s" % [player.surface, player.effort, player.wind_along, player.velocity, GameState.wind_vector()])
	_last_effort = player.effort
	await _physics_wait(sec * 0.5)
	Input.action_release("move_forward")
	var d := Vector2(player.global_position.x - start.x, player.global_position.z - start.z).length()
	await _wait(0.3)
	return d


func _finish() -> void:
	if _failures.is_empty():
		print("AUTOPLAY PASS")
		get_tree().quit(0)
	else:
		for f in _failures:
			printerr("AUTOPLAY FAIL: " + f)
		get_tree().quit(1)


func _check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		_failures.append(what)


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout


## Waits a fixed number of physics steps, so distances measured across it don't depend on
## frame rate (a slow frame can otherwise drop steps past max_physics_steps_per_frame).
func _physics_wait(sec: float) -> void:
	for i in roundi(sec * Engine.physics_ticks_per_second):
		await get_tree().physics_frame


func _shot(name: String) -> void:
	if _shots == "":
		return
	# macOS stops drawing a hidden or minimised window, so frame_post_draw may never come.
	var drawn := [false]
	RenderingServer.frame_post_draw.connect(func() -> void: drawn[0] = true, CONNECT_ONE_SHOT)
	var t0 := Time.get_ticks_msec()
	while not drawn[0] and Time.get_ticks_msec() - t0 < 3000:
		await get_tree().process_frame
	if not drawn[0]:
		print("  skip screenshot %s (window not drawing)" % name)
		return
	var img := get_viewport().get_texture().get_image()
	img.save_png(_shots.path_join("%s_%s.png" % [Settings.language, name]))


func _process(_dt: float) -> void:
	# Watchdog: a broken step must fail the run instead of hanging it.
	if Time.get_ticks_msec() > 170000:
		_failures.append("timed out")
		set_process(false)
		_finish()
