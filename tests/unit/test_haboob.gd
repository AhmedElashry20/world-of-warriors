extends TestCase
## The haboob (HaboobSim, docs/IDEAS.md 2): where its front is, how thick the dust, how long.


func test_front_rolls_across_at_speed() -> void:
	var h := HaboobSim.across(Vector2.ZERO, 200.0, Vector2(1, 0))
	check(is_equal_approx(h.front(10.0), 10.0 * HaboobSim.SPEED), "the front comes SPEED m a second")
	var edge := Vector3(-200.0, 0.0, 0.0)
	var arrives := HaboobSim.WARN
	check(absf(h.ahead_of_front(edge, arrives)) < 0.01, "it reaches the upwind edge WARN s after it starts (%.1f m)" % h.ahead_of_front(edge, arrives))
	check(h.ahead_of_front(Vector3(200.0, 0.0, 0.0), arrives) > 0.0, "the far edge later")


func test_thick_behind_the_front_clear_ahead() -> void:
	var h := HaboobSim.across(Vector2.ZERO, 200.0, Vector2(0, 1))
	var t := HaboobSim.WARN + 20.0
	# The front is then 200 m into the map along +z: z = -200 + 200 = 0.
	check(h.density_at(Vector3(0, 0, 30), t) == 0.0, "ahead of the front: clear air")
	check(is_equal_approx(h.density_at(Vector3(0, 0, -HaboobSim.SOFT - 5.0), t), 1.0), "SOFT m behind it: the thick of it")
	var mid := h.density_at(Vector3(0, 0, -HaboobSim.SOFT * 0.5), t)
	check(mid > 0.2 and mid < 0.8, "between: thickening (%.2f)" % mid)
	check(h.density_at(Vector3(0, 0, -100), -1.0) == 0.0, "nothing before it starts")


func test_stays_then_clears() -> void:
	var h := HaboobSim.across(Vector2.ZERO, 200.0, Vector2(1, 0))
	var across := h.span / HaboobSim.SPEED
	var p := Vector3(150, 0, 0)
	check(is_equal_approx(h.density_at(p, across + HaboobSim.STAY * 0.5), 1.0), "the whole map in it while it stays")
	var half := h.density_at(p, across + HaboobSim.STAY + HaboobSim.CLEAR * 0.5)
	check(absf(half - 0.5) < 0.01, "half cleared halfway through CLEAR (%.2f)" % half)
	check(h.done(h.duration()) and h.density_at(p, h.duration()) == 0.0, "then gone")


func test_sight_and_hearing() -> void:
	check(is_equal_approx(HaboobSim.sight(0.0, 120.0), 120.0), "clear air: as far as ever")
	check(is_equal_approx(HaboobSim.sight(1.0, 120.0), HaboobSim.SIGHT_IN), "the thick of it: SIGHT_IN")
	check(is_equal_approx(HaboobSim.sight(1.0, 8.0), 8.0), "never further than before")
	check(is_equal_approx(HaboobSim.hearing(1.0), HaboobSim.HEARING_IN) and is_equal_approx(HaboobSim.hearing(0.0), 1.0), "sounds carry a share")


func test_the_same_storm_everywhere() -> void:
	var h := HaboobSim.across(Vector2(30, -40), 300.0, Vector2(-1, 2))
	h.tick = 9876
	var g := HaboobSim.from_array(h.to_array())
	check(g.tick == 9876 and g.dir.is_equal_approx(h.dir) and g.origin.is_equal_approx(h.origin), "as sent")
	for k in 5:
		var p := Vector3(k * 37.0 - 80.0, 0.0, 50.0 - k * 21.0)
		var at := HaboobSim.WARN + k * 13.0
		check(is_equal_approx(g.density_at(p, at), h.density_at(p, at)), "alike at %s, %.0f s" % [p, at])
	check(HaboobSim.from_array([1, 2]) == null, "a bad message makes no storm")
