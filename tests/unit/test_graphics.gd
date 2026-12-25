extends TestCase
## Light presets (env/time_of_day.gd) and quality tiers (env/quality.gd): every preset has its
## sky and a sun placed on it, the base environment loads, and the tiers only ever add quality.


func test_every_time_of_day_has_a_sky_and_a_sun() -> void:
	check(TimeOfDay.NAMES.all(func(t: String) -> bool: return TimeOfDay.PRESETS.has(t)), "every listed time has a preset")
	for t in TimeOfDay.NAMES:
		var p: Dictionary = TimeOfDay.PRESETS[t]
		check(ResourceLoader.exists(p["hdri"]), "%s: sky panorama %s is in the project" % [t, p["hdri"]])
		var up := TimeOfDay.panorama_direction(p["sun_uv"]).y
		check(up > 0.0, "%s: the sun (or moon) is above the horizon (%.2f)" % [t, up])
	check(TimeOfDay.PRESETS["night"]["sun"] < TimeOfDay.PRESETS["noon"]["sun"] * 0.3, "night light is far dimmer than noon")


func test_presets_build_from_the_main_environment() -> void:
	var sun := DirectionalLight3D.new()
	var env := TimeOfDay.environment("sunset", sun)
	check(env.tonemap_mode == Environment.TONE_MAPPER_AGX, "main_env.tres: AgX tonemap")
	check(env.fog_enabled and env.adjustment_enabled, "main_env.tres: haze and grade on")
	var sky := env.sky.sky_material as ShaderMaterial
	check(sky != null and sky.get_shader_parameter("panorama") != null, "sunset sky loaded (through the hazy sky shader)")
	check(sun.light_color.r > sun.light_color.b * 2.0, "the sunset sun is warm (%s)" % sun.light_color)
	var noon := TimeOfDay.environment("noon", sun).sky.sky_material as ShaderMaterial
	# (The owner, 2026-10-29: far walls must show and the sky must not be the buildings' colour; it
	# was drawn grey, saturation 0.55 and haze 0.65.) Nearly its own blue, a little haze low down.
	check(float(noon.get_shader_parameter("saturation")) >= 0.85 and float(noon.get_shader_parameter("haze_amount")) > 0.1 \
			and float(noon.get_shader_parameter("haze_amount")) < 0.4, "the noon sky its own blue, a little haze low down")
	check(float(noon.get_shader_parameter("land_haze")) > 0.3, "the noon desert's far mountains behind haze, not black (2026-12-12)")
	# From the plane the flat ground's square edge stood out against the dark panorama under the
	# horizon (every city, 2026-12-13): under the horizon the sky is the fog's colour.
	check(is_equal_approx(float(noon.get_shader_parameter("ground_haze")), 1.0) \
			and float(noon.get_shader_parameter("ground_energy")) > 1.0, "the far ground fades into the haze from the plane")
	for t: String in ["morning", "noon", "noon_city", "sunset"]:
		check(float(TimeOfDay.PRESETS[t]["fog_density"]) <= 0.0025, "%s: thin haze, far walls seen" % t)
	# The resource on disk is not changed by a preset.
	check(is_equal_approx((load(TimeOfDay.MAIN_ENV) as Environment).tonemap_exposure, 0.95), "presets work on a copy")
	sun.free()


func test_riyadh_grade_keeps_the_low_and_other_city_looks() -> void:
	var sun := DirectionalLight3D.new()
	var env := TimeOfDay.environment("noon_city", sun)
	var before := _look(env)
	for city: String in ["riyadh", "riyadh_olaya", "cairo"]:
		for tier: int in [Quality.LOW, Quality.ULTRA]:
			Grade.apply_riyadh(env, city, "noon_city", tier)
			check_eq(_look(env), before, "no grade for %s tier %d" % [city, tier])
	Grade.apply_riyadh(env, "cairo", "noon_city", Quality.HIGH)
	check_eq(_look(env), before, "no other city changed")
	Grade.apply_riyadh(env, "riyadh", "noon_city", Quality.HIGH)
	check(_look(env) != before, "the capital uses its own curve")
	Grade.apply_riyadh(env, "riyadh", "noon_city", Quality.LOW)
	check_eq(_look(env), before, "Low recovers the exact original curve and lighting")
	check(not env.has_meta("riyadh_grade"), "no saved grade left on Low")
	sun.free()


func test_riyadh_grade_follows_the_sky_without_accumulation() -> void:
	var sun := DirectionalLight3D.new()
	var curves := []
	for time: String in TimeOfDay.NAMES:
		var preset := "noon_city" if time == "noon" else time
		var env := TimeOfDay.environment(preset, sun)
		Quality.apply_rich(Quality.MEDIUM, env, true)
		var before := _look(env)
		Grade.apply_riyadh(env, "riyadh_olaya", preset, Quality.MEDIUM)
		var medium := _look(env)
		check(medium != before, "grade for " + preset)
		check(not curves.has(medium[0]), "distinct curve for " + preset)
		curves.append(medium[0])
		check_eq(medium.slice(4), before.slice(4), "preserve renderer exposure and fill strength")
		Grade.apply_riyadh(env, "riyadh", preset, Quality.HIGH)
		check_eq(_look(env), medium, "reuse curve without stacking")
		Grade.apply_riyadh(env, "riyadh", preset, Quality.LOW)
		check_eq(_look(env), before, "restore " + preset)
	sun.free()


func _look(env: Environment) -> Array:
	return [env.adjustment_color_correction, env.tonemap_agx_contrast, env.adjustment_saturation,
			env.ambient_light_color, env.tonemap_exposure, env.ambient_light_energy, env.adjustment_contrast]


func test_quality_tiers_only_add() -> void:
	check(Quality.TIERS.size() == Quality.NAMES.size(), "a name for every tier")
	for i in range(1, Quality.TIERS.size()):
		var a: Dictionary = Quality.TIERS[i - 1]
		var b: Dictionary = Quality.TIERS[i]
		check(b["shadows"] >= a["shadows"] and b["far"] >= a["far"] and b["scale"] >= a["scale"] and b["lod"] <= a["lod"],
			"%s gives at least what %s gives" % [Quality.NAMES[i], Quality.NAMES[i - 1]])
	check(Quality.tier(99) == Quality.TIERS[-1] and Quality.tier(-5) == Quality.TIERS[0], "out-of-range tiers clamp")


func test_materials_load_their_maps() -> void:
	var wall := MapKit.building("clay_plaster", 2.2, "2k")
	for p in ["albedo_tex", "normal_tex", "rough_tex", "ao_tex", "sand_tex"]:
		check(wall.get_shader_parameter(p) != null, "building material has %s" % p)
	check(MapKit.pbr("old_planks_02", 1.2).ao_enabled, "PBR sets with an AO map use it")
	var ground := MapKit.terrain_material("dirt", 76.0)
	check(ground.get_shader_parameter("use_rock") and ground.get_shader_parameter("rock_albedo") != null, "terrain has rock for the high slopes")
	# The open desert is the wind-rippled sand (desert_sand_ripples); settled terrain keeps the gravel.
	var desert := MapKit.terrain_material()
	check(desert.get_shader_parameter("albedo_tex").resource_path.contains("desert_sand_ripples")
		and desert.get_shader_parameter("normal_tex").resource_path.contains("desert_sand_ripples")
		and desert.get_shader_parameter("rough_tex").resource_path.contains("desert_sand_ripples"),
		"the open desert's sand, normal and roughness are the wind-rippled scan")
	check(ground.get_shader_parameter("albedo_tex").resource_path.contains("gravelly_sand"),
		"the settled terrain keeps the walked gravel sand")
	for set_name in ["ThatchedRoof001A", "corrugated_iron", "rusty_metal_02", "brown_mud_dry", "dry_riverbed_rock"]:
		check(ResourceLoader.exists("res://assets/textures/%s/%s_diff_1k.jpg" % [set_name, set_name]), "%s is in the project" % set_name)


## Auto graphics: five seconds under 48 fps drop one tier; at 60 fps nothing changes; never below
## low; off when the player has chosen a tier by hand.
func test_auto_quality() -> void:
	var saved_tier := Settings.graphics
	var saved_auto := Settings.auto_graphics
	# set_value saves the player's settings file: keep it as it was.
	var had_file := FileAccess.file_exists(Settings.PATH)
	var file_before := FileAccess.get_file_as_bytes(Settings.PATH) if had_file else PackedByteArray()
	var aq := AutoQuality.new()
	aq.persist = false
	Settings.auto_graphics = true
	Settings.graphics = Quality.HIGH
	aq._wait = 0.0
	for i in 60 * 6:
		aq._process(1.0 / 60.0)
	check_eq(Settings.graphics, Quality.HIGH, "60 fps: the tier stays")
	for i in 30 * 6:
		aq._process(1.0 / 30.0)
	check_eq(Settings.graphics, Quality.MEDIUM, "30 fps for 6 s: one tier down")
	aq._wait = 0.0
	for i in 30 * 30:
		aq._process(1.0 / 30.0)
	check_eq(Settings.graphics, Quality.LOW, "still slow: down to low, and no further")
	Settings.graphics = Quality.HIGH
	Settings.set_value("graphics", Quality.HIGH)
	check(not Settings.auto_graphics, "choosing a tier by hand turns auto off")
	aq._wait = 0.0
	for i in 30 * 6:
		aq._process(1.0 / 30.0)
	check_eq(Settings.graphics, Quality.HIGH, "auto off: the tier stays")
	aq.free()
	Settings.graphics = saved_tier
	Settings.auto_graphics = saved_auto
	if had_file:
		var f := FileAccess.open(Settings.PATH, FileAccess.WRITE)
		f.store_buffer(file_before)
		f.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.PATH))


## A city's noon sky has no land in it; its sun is where the panorama's sun is, as noon's.
func test_city_noon_sky() -> void:
	var p: Dictionary = TimeOfDay.PRESETS["noon_city"]
	check(String(p["hdri"]).contains("puresky") and ResourceLoader.exists(p["hdri"]), "a pure sky that is there")
	var a := TimeOfDay.panorama_direction(p["sun_uv"])
	var b := TimeOfDay.panorama_direction(TimeOfDay.PRESETS["noon"]["sun_uv"])
	check(a.angle_to(b) < deg_to_rad(5.0) and a.y > 0.6, "the sun high, as at noon (%.1f° from noon's)" % rad_to_deg(a.angle_to(b)))
	check(not "noon_city" in TimeOfDay.NAMES, "not a time of day to choose")


## With no glow the picture is kept darker in its buffer and brought back by the grade's curve: a grey
## comes out as it did, one past the buffer's end goes on to white, and taken off, all is as before.
func test_room_for_bright_things() -> void:
	var sun := DirectionalLight3D.new()
	var env := TimeOfDay.environment("morning", sun)
	var exposure := env.tonemap_exposure
	var contrast := env.adjustment_contrast
	var grad := env.adjustment_color_correction as GradientTexture1D
	var film := func(light: float) -> float: return Color(minf(Grade.film_curve(light, env.tonemap_agx_contrast, env.tonemap_agx_white), 1.0), 0, 0).linear_to_srgb().r
	Grade.give_room(env, true)
	var im: Image = env.adjustment_color_correction.get_image()
	check(is_equal_approx(env.tonemap_exposure, exposure * Grade.ROOM) and env.adjustment_contrast == 1.0, "kept darker")
	var worst := 0.0
	for light: float in [0.02, 0.05, 0.1, 0.18, 0.3, 0.6, 0.9, 1.5, 2.0]:
		var was := grad.gradient.sample(clampf(lerpf(0.5, film.call(light), contrast), 0.0, 1.0))
		var now: Color = im.get_pixel(roundi(float(film.call(light * Grade.ROOM)) * (im.get_width() - 1)), 0)
		worst = maxf(worst, maxf(absf(was.r - now.r), absf(was.b - now.b)))
	check(worst < 0.012, "every grey comes out as it did (worst %.3f)" % worst)
	check(im.get_pixel(roundi(0.8 * (im.get_width() - 1)), 0).g > 0.87, "what was cut at 0.80 goes on")
	Grade.give_room(env, true)
	check(is_equal_approx(env.tonemap_exposure, exposure * Grade.ROOM), "given twice, once")
	Grade.give_room(env, false)
	check(env.tonemap_exposure == exposure and env.adjustment_contrast == contrast and env.adjustment_color_correction == grad, "taken off, as before")
	sun.free()
