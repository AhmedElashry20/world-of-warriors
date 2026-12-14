extends TestCase
## A grenade knocks on what it bounced off (part 13): its own knock on stone, a clink on steel, a
## hollow knock on wood, a thud on sand; harder hits louder, up to a cap.


func test_each_surface_its_knock() -> void:
	var sounds := RangeFx.load_sounds()
	for surface: int in [RangeFx.Surface.CONCRETE, RangeFx.Surface.METAL, RangeFx.Surface.WOOD, RangeFx.Surface.SAND]:
		var b := RangeFx.bounce_sound(surface)
		for i in int(b[1]):
			check(sounds.has(String(b[0]) % (i + 1)), "%s: %s" % [surface, String(b[0]) % (i + 1)])
	check(float(RangeFx.bounce_sound(RangeFx.Surface.METAL)[2]) > 1.0, "steel: higher")
	check(float(RangeFx.bounce_sound(RangeFx.Surface.SAND)[2]) < 1.0 and float(RangeFx.bounce_sound(RangeFx.Surface.SAND)[3]) < float(RangeFx.bounce_sound(RangeFx.Surface.CONCRETE)[3]), "sand: lower and quieter")
	check_eq(RangeFx.bounce_sound(RangeFx.Surface.FLESH), RangeFx.bounce_sound(RangeFx.Surface.CONCRETE), "anything else: the stone knock")


func test_harder_is_louder_to_a_cap() -> void:
	check(RangeFx.bounce_db(-4.0, 16.0) > RangeFx.bounce_db(-4.0, 4.0), "a hard throw louder than a roll")
	check_eq(RangeFx.bounce_db(-4.0, RangeFx.BOUNCE_SPEED), -4.0, "the base level at the base speed")
	check(RangeFx.bounce_db(-4.0, 200.0) <= -4.0 + RangeFx.BOUNCE_MAX_DB + 0.001, "capped")
