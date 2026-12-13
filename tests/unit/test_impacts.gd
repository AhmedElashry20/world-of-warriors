extends TestCase
## Rounds into water stop on its face; rounds glancing off metal and stone fly on (2026-12-13).


## A pond: its face at y 1.0 over x in 0..20, nothing elsewhere.
func _pond(x: float, _z: float) -> float:
	return 1.0 if x >= 0.0 and x <= 20.0 else -INF


func test_a_round_into_water_stops_on_its_face() -> void:
	var h := _pond
	# From a bank 2 m up, down into the pond: the ray found the bed at y -1.
	var from := Vector3(-10.0, 3.0, 0.0)
	var to := Vector3(10.0, -1.0, 0.0)
	var cut := RangeFx.water_cut(from, to, h)
	check(cut.is_finite(), "it meets the water")
	check_near(cut.y, 1.0, "on the face", 0.0001)
	var along := (cut - from).length() / (to - from).length()
	check_near(along, 0.5, "where the line crosses y 1 (%.3f of the way)" % along, 0.002)
	# Over the pond and out on the far bank: stays above.
	check(not RangeFx.water_cut(from, Vector3(30.0, 2.0, 0.0), h).is_finite(), "a round over the water is not stopped")
	# Off the water altogether.
	check(not RangeFx.water_cut(Vector3(-30.0, 3.0, 0.0), Vector3(-5.0, 0.0, 0.0), h).is_finite(), "no water, no cut")
	# From under the face (swimming): left as it is.
	check(not RangeFx.water_cut(Vector3(5.0, 0.5, 0.0), Vector3(10.0, -1.0, 0.0), h).is_finite(), "fired from under the face: no cut")


func test_glancing_rounds_fly_on() -> void:
	var wall := Vector3(0.0, 0.0, 1.0)
	var graze := Vector3(1.0, 0.0, -0.2)
	var square := Vector3(0.0, 0.0, -1.0)
	check(RangeFx.ricochet_odds(graze, wall, RangeFx.Surface.METAL) > RangeFx.ricochet_odds(square, wall, RangeFx.Surface.METAL), "a graze off metal flies on more than a square hit")
	check(RangeFx.ricochet_odds(graze, wall, RangeFx.Surface.METAL) > RangeFx.ricochet_odds(graze, wall, RangeFx.Surface.CONCRETE), "metal more than stone")
	check(RangeFx.ricochet_odds(square, wall, RangeFx.Surface.CONCRETE) <= 0.05, "a square hit on stone hardly ever")
	for s in [RangeFx.Surface.SAND, RangeFx.Surface.FLESH, RangeFx.Surface.WATER, RangeFx.Surface.NONE]:
		check_eq(RangeFx.ricochet_odds(graze, wall, s), 0.0, "never off %s" % RangeFx.Surface.keys()[s])
	var out := RangeFx.ricochet_dir(graze, wall)
	check(out.dot(wall) > 0.0, "it leaves off the face, not into it")
	check(out.dot(wall) < graze.normalized().bounce(wall).dot(wall), "flatter than a ball would")
	check(out.x > 0.8, "and on the way it was going (%.2f)" % out.x)
	# The normal given from either side.
	check(RangeFx.ricochet_dir(graze, -wall).dot(wall) > 0.0, "the face's side found from the round")


func test_the_sounds_are_there() -> void:
	var sounds := RangeFx.load_sounds()
	for i in 3:
		check(sounds.has("impact_water_%d" % (i + 1)), "a round into water %d" % (i + 1))
	for i in 4:
		var s: AudioStream = sounds.get("ricochet_%d" % (i + 1))
		check(s != null and s.get_length() > 0.3 and s.get_length() < 0.7, "ricochet %d, a short whine" % (i + 1))


func test_holes_by_surface() -> void:
	var stone := StandardMaterial3D.new()
	stone.albedo_texture = ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RGBA8))
	var mats := RangeFx.hole_materials(stone)
	check(mats[RangeFx.Surface.CONCRETE] == stone, "stone keeps the crater as drawn")
	var metal: StandardMaterial3D = mats[RangeFx.Surface.METAL]
	var sand: StandardMaterial3D = mats[RangeFx.Surface.SAND]
	check(metal.metallic > 0.2 and metal.albedo_color.v > 1.0, "metal: bright bare steel")
	check(sand.albedo_color.v < 0.85, "sand: a dull pock")
	check(metal.albedo_texture == stone.albedo_texture and sand.albedo_texture == stone.albedo_texture, "one texture shared")
	check(RangeFx.HOLE_SAND < 1.0, "smaller in sand")


## A shotgun's eight pellets: two heard hitting, smaller holes and puffs for all but the first.
func test_pellets_are_quieter() -> void:
	var heard := 0
	for k in 8:
		heard += 1 if RangeFx.pellet_heard(k) else 0
	check_eq(heard, 2, "two of eight pellets heard hitting")
	check(RangeFx.pellet_heard(0), "the first always")
	check(RangeFx.PELLET_HOLE < 1.0 and RangeFx.PELLET_HOLE > 0.3, "a pellet's hole smaller than a bullet's")
	check(RangeFx.MAX_PUFFS >= 8 * 2, "room in the pool for eight pellets in a body (two puffs each)")
