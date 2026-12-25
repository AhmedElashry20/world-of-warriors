extends TestCase


func test_wind_is_deterministic_and_bounded() -> void:
	var c := cfg()
	var a := Wind.new()
	var b := Wind.new()
	for t in [0.0, 3.3, 47.0, 600.0]:
		a.time = t
		b.time = t
		check_eq(a.vector(c), b.vector(c), "same time gives same wind")
		var s := a.speed(c)
		check(s >= c.wind_min_speed - 0.001 and s <= c.wind_max_speed + 0.001, "speed within 3..17 m/s")


func test_headwind_slows_and_tires() -> void:
	var c := cfg()
	var north := Vector3(0, 0, -1)
	var head := Vector2(0, 10)    # blowing south, into a north-moving walker
	var tail := Vector2(0, -10)
	check(Wind.move_factor(north, head, c) < 1.0, "headwind slows")
	check(Wind.move_factor(north, tail, c) > 1.0, "tailwind helps a little")
	check(Wind.effort(north, head, c) > 1.0, "headwind costs effort")
	check_near(Wind.effort(north, tail, c), 1.0, "tailwind costs nothing")
	check_near(Wind.move_factor(north, Vector2(10, 0), c), 1.0, "pure crosswind neither helps nor hinders")
	check_near(Wind.move_factor(north, Vector2(0, 17), c), 0.68, "full headwind: -32%")
	check_near(Wind.move_factor(north, Vector2(0, -17), c), 1.06, "full tailwind: +6%")
	check_near(Wind.move_factor(north, Vector2(0, 1000), c), 0.68, "headwind penalty capped")
	check_near(Wind.move_factor(north, Vector2(0, 3), c), 1.0, "a 3 m/s breeze does nothing")
	check_near(Wind.effort(north, Vector2(0, 17), c), 1.6, "full headwind effort")


func test_fixed_wind_override() -> void:
	var c := cfg()
	var w := Wind.new()
	w.set_fixed(Vector2(3, 4))
	check_near(w.speed(c), 5.0, "fixed speed")
	w.time = 0.0
	w.release()
	check_eq(w.vector(c), Wind.new().vector(c), "release returns to the natural wind")


func test_surfaces() -> void:
	var c := cfg()
	var expected := {"road": [1.0, 1.0], "gravel": [0.95, 1.05], "grass": [0.95, 1.0], "rock": [0.9, 1.15], "sand": [0.86, 1.25], "water": [0.7, 1.3]}
	for s in expected:
		check_near(Terrain.speed_factor(s, 0.0, c), expected[s][0], s + " speed")
		check_near(Terrain.effort(s, 0.0, c), expected[s][1], s + " stamina")
	check_near(Terrain.speed_factor("lava", 0.0, c), 0.86, "unknown surface falls back to sand")


func test_slopes() -> void:
	var c := cfg()
	var up_normal := Vector3(0, 1, 1).normalized()   # ground rising toward -Z
	var north := Vector3(0, 0, -1)
	check_near(Terrain.grade(north, up_normal), 1.0, "45 degree climb is grade 1")
	check_near(Terrain.grade(-north, up_normal), -1.0, "descending is negative")
	check_near(Terrain.grade(Vector3(1, 0, 0), up_normal), 0.0, "traversing is flat")
	check(Terrain.speed_factor(Terrain.ROAD, 0.3, c) < Terrain.speed_factor(Terrain.ROAD, 0.0, c), "uphill slower")
	check(Terrain.speed_factor(Terrain.ROAD, -0.3, c) > Terrain.speed_factor(Terrain.ROAD, 0.0, c), "downhill a little faster")
	check(Terrain.effort(Terrain.ROAD, 0.3, c) > Terrain.effort(Terrain.ROAD, -0.3, c), "climbing costs more than descending")
	check_near(Terrain.speed_factor(Terrain.ROAD, 0.2, c), 1.0 - 0.2 * 1.8, "uphill -(grade x 1.8)")
	check_near(Terrain.speed_factor(Terrain.ROAD, 50.0, c), 0.35, "uphill penalty capped at 65%")
	check_near(Terrain.speed_factor(Terrain.ROAD, -50.0, c), 1.12, "downhill bonus capped at 12%")


func test_strain_builds_fatigue() -> void:
	var c := cfg()
	var ch := make_character(c)
	var v := Vitals.new()
	v.strain(ch, 1.0, 10.0, c)
	check_near(ch.fatigue, 0.0, "easy going adds no fatigue")
	v.strain(ch, 1.6, 10.0, c)
	check(ch.fatigue > 0.0, "hard going adds fatigue")
	var tough := make_character(c)
	tough.attributes["endurance"] = 65.0
	v.strain(tough, 1.6, 10.0, c)
	check(tough.fatigue < ch.fatigue, "endurance reduces strain fatigue")


## The bounce light: by day a weak warm light from below on the side away from the sun (it lights
## walls in shade), no shadows; none at night.
func test_bounce_light() -> void:
	var sun := DirectionalLight3D.new()
	var bounce := DirectionalLight3D.new()
	TimeOfDay.set_bounce("noon", sun, bounce)
	var travel := -bounce.global_basis.z if bounce.is_inside_tree() else -bounce.basis.z
	var to_sun := TimeOfDay.panorama_direction(TimeOfDay.PRESETS["noon"]["sun_uv"])
	check(travel.y > 0.2, "it shines upwards (%.2f)" % travel.y)
	check(Vector2(travel.x, travel.z).dot(Vector2(to_sun.x, to_sun.z)) > 0.0, "towards the sun's side, onto the walls in shade")
	check(bounce.light_energy > 0.0 and bounce.light_energy < 0.6 and not bounce.shadow_enabled, "weak, no shadows (%.2f)" % bounce.light_energy)
	TimeOfDay.set_bounce("night", sun, bounce)
	check(not bounce.visible, "none at night")
	sun.free()
	bounce.free()


## The shade's fill on phones: a colour for every time of day, not black and not brighter than day.
func test_shade_fill_colours() -> void:
	for preset: String in TimeOfDay.PRESETS:
		var c := TimeOfDay.shade_color(preset)
		var lum := c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
		check(lum > 0.2 and lum < 0.85, "%s: the shade has a colour of its own (%.2f)" % [preset, lum])
	check(TimeOfDay.shade_color("night") == TimeOfDay.PRESETS["night"]["ambient_color"], "night keeps its moonlit blue")
	check(TimeOfDay.SHADE_ENERGY * 2.0 > 1.0 and TimeOfDay.SHADE_ENERGY < float(TimeOfDay.PRESETS["noon"]["sun"]), "the fill is under the sun's own strength")


## The sky's light on flat ground: a little blue under any clear day's sky, the most at noon; a
## glimmer by night; nothing in the rain.
func test_ground_sky() -> void:
	for preset: String in ["noon", "noon_city", "morning", "sunset"]:
		var s := TimeOfDay.ground_sky_of(preset)
		check(not TimeOfDay.plain_shade() or (s.x > 0.0 and s.z > 0.0 and maxf(s.x, s.z) < 1.5), "%s: the ground sees the sky (%s)" % [preset, s])
		# (Dec 25: bluer than this, Riyadh's sand-coloured paving read as blue tiles in every shade.)
		check(preset == "sunset" or s.z <= s.x, "%s: no blue laid over the paving (%s)" % [preset, s])
		check(s.length() <= TimeOfDay.ground_sky_of("noon").length(), "%s: no more than noon's" % preset)
	check(TimeOfDay.ground_sky_of("night").length() < 0.4, "night: a glimmer")
	for preset: String in ["rain", "night_rain"]:
		check(TimeOfDay.ground_sky_of(preset) == Vector3.ZERO, "%s: none" % preset)


## The plain shade fill is used wherever the sky's light does not reach the shade: phones, and the
## compatibility renderer on every desktop (Riyadh door view, Nov 27: wall 31 -> 54 sRGB with it).
func test_shade_fill_where() -> void:
	check(TimeOfDay.plain_shade_on("gl_compatibility", false), "the desktop on the compatibility renderer fills the shade")
	check(TimeOfDay.plain_shade_on("gl_compatibility", true), "a phone fills the shade")
	check(TimeOfDay.plain_shade_on("forward_plus", true), "a phone fills the shade on any renderer")
	check(TimeOfDay.plain_shade_on("forward_plus", false), "Forward+ on the desktop fills the shade too (its sky left walls black)")
	check(not TimeOfDay.plain_shade_on("mobile", false), "a renderer whose sky lights the shade keeps the sky's light")


## Noon's shade is filled brighter and cooler than the other times of day (the Riyadh door view,
## Nov 27: wall in shade 54 -> 77 sRGB with the sunlit street 145 -> 151), within reason everywhere.
func test_shade_fill_strength() -> void:
	check(TimeOfDay.shade_energy("noon_city") > TimeOfDay.SHADE_ENERGY, "noon's shade is filled brighter")
	check(TimeOfDay.shade_energy("rain") == TimeOfDay.SHADE_ENERGY, "a preset with no \"shade\" keeps SHADE_ENERGY")
	for preset: String in TimeOfDay.PRESETS:
		var e := TimeOfDay.shade_energy(preset)
		check(e >= 0.5 and e <= 3.5, "%s: the shade fill %.2f is within reason" % [preset, e])
	# (Dec 13: noon's shade now carries the sand's warm bounce, not the sky's blue: Riyadh's shaded
	# wall read purple murk, sRGB 65,54,57; with the warm fill it reads mud-brick, 98,70,50.)
	var noon := TimeOfDay.shade_color("noon_city")
	check(noon.r >= noon.b, "noon's shade carries the sand's warm bounce")


## Riyadh's plaster in shade (2026-12-04): the door view read sRGB 86,59,38 (orange-brown); with a
## cooler, brighter noon fill, a neutral bounce and the mud plaster's chroma halved it reads beige,
## 74,68,60. The numbers are pinned: the shade colour leans to blue, the bounce is nearly neutral.
func test_noon_shade_reads_beige() -> void:
	for preset: String in ["noon", "noon_city"]:
		var p: Dictionary = TimeOfDay.PRESETS[preset]
		# (Less green and a little bluer than 0.6, 0.67, 0.76 on 2026-12-12: the town's beige walls in
		# shade read olive, sRGB 91,82,52.)
		# (Dec 13: warmer and a little stronger, the sand's bounce: the shaded wall reads mud-brick, not murk.)
		check(TimeOfDay.shade_color(preset) == Color(0.76, 0.72, 0.72), "%s: the shade's fill is the sand's warm bounce" % preset)
		check(is_equal_approx(TimeOfDay.shade_energy(preset), 3.4), "%s: shade energy 3.4" % preset)
		check(is_equal_approx(float(p["bounce"]), 0.24), "%s: bounce 0.24" % preset)
		var bc: Color = p["bounce_color"]
		check(bc.b / bc.r > 0.78, "%s: the bounce is nearly neutral, not orange (b/r %.2f)" % [preset, bc.b / bc.r])
	var sun := DirectionalLight3D.new()
	var bounce := DirectionalLight3D.new()
	TimeOfDay.set_bounce("noon_city", sun, bounce)
	check(bounce.light_color == Color(1.0, 0.92, 0.82), "noon's bounce takes the preset's colour")
	TimeOfDay.set_bounce("sunset", sun, bounce)
	check(bounce.light_color == Color(1.0, 0.84, 0.64), "sunset keeps the warm bounce")
	sun.free()
	bounce.free()
	check(is_equal_approx(CityMap.NAJDI_CHROMA, 0.5) and is_equal_approx(CityMap.NAJDI_CHROMA_SUN, 0.85), "the Najdi mud plaster keeps half its chroma in shade, 0.85 in the sun")
	var m := MapKit.building("najdi_mud_plaster", 2.2, "2k", Color.WHITE, "", 0.0, 0.0, Color(0.88, 0.88, 0.88), CityMap.NAJDI_CHROMA, CityMap.NAJDI_CHROMA_SUN)
	check(is_equal_approx(float(m.get_shader_parameter("chroma")), 0.5), "the material carries it")
	check(is_equal_approx(float(m.get_shader_parameter("chroma_sun")), 0.85), "and the sunlit share")
