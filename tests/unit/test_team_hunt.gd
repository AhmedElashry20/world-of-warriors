extends TestCase
## Team matches with bots (the probe, Dec 19): a near enemy is hunted at its own spot, a far one
## within a few metres; and the teams start round a landmark, not at the districts' far ends.

const RangeScene := preload("res://scenes/range/range.gd")


func test_a_near_hunt_goes_to_the_enemy_itself() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for d: float in [5.0, 20.0, 39.0]:
		check_eq(RangeScene.hunt_miss(d, rng), Vector3.ZERO, "no miss at %.0f m" % d)


func test_a_far_hunt_is_off_by_at_most_the_miss() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var widest := 0.0
	for i in 200:
		var m := RangeScene.hunt_miss(300.0, rng)
		check(absf(m.x) <= RangeScene.HUNT_MISS and absf(m.z) <= RangeScene.HUNT_MISS and m.y == 0.0, "within the miss")
		widest = maxf(widest, absf(m.x))
	check(widest > RangeScene.HUNT_MISS * 0.5, "a far hunt is really off (%.1f m)" % widest)
	var mid := RangeScene.hunt_miss(RangeScene.HUNT_NEAR * 1.25, rng)
	check(absf(mid.x) <= RangeScene.HUNT_MISS * 0.25 + 0.001, "between, a share of the miss")
