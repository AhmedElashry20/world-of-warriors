extends TestCase
## Aim assist on touch (core/weapons/aim_assist.gd): the look slows over an enemy, aiming in draws it
## onto them, and none of it reaches past REACH.


func test_the_look_slows_over_an_enemy_and_is_whole_away_from_them() -> void:
	var r := AimAssist.radius(20.0)
	check(r > AimAssist.MIN_RADIUS and r < AimAssist.MAX_RADIUS, "at 20 m the radius is the body's width (%.3f rad)" % r)
	check(AimAssist.radius(200.0) == AimAssist.MIN_RADIUS and AimAssist.radius(1.0) == AimAssist.MAX_RADIUS, "never past its limits")
	check_eq(AimAssist.slow_factor(0.0, 20.0), AimAssist.SLOW, "on the enemy the look turns at SLOW")
	check_eq(AimAssist.slow_factor(3.0 * r, 20.0), 1.0, "well off them, all of it")
	var mid := AimAssist.slow_factor(1.5 * r, 20.0)
	check(mid > AimAssist.SLOW and mid < 1.0, "in between, in between (%.2f)" % mid)
	check_eq(AimAssist.slow_factor(0.0, AimAssist.REACH + 1.0), 1.0, "beyond REACH no help")
	check_eq(AimAssist.slow_factor(NAN, 20.0), 1.0, "a bad number changes nothing")


func test_aiming_in_draws_the_aim_part_way_onto_a_near_enemy_then_follows() -> void:
	var off := Vector2(0.05, -0.02)
	check(AimAssist.pull(off, 20.0, true, true, 1.0 / 60.0).is_equal_approx(off * AimAssist.SNAP), "aiming in takes SNAP of the way")
	check_eq(AimAssist.pull(off, 20.0, false, false, 1.0 / 60.0), Vector2.ZERO, "not aimed in: nothing")
	check_eq(AimAssist.pull(Vector2(0.2, 0.0), 20.0, true, true, 1.0 / 60.0), Vector2.ZERO, "an enemy far off the crosshair is not snapped to")
	var small := Vector2(0.01, 0.0)
	var held := AimAssist.pull(small, 20.0, false, true, 1.0 / 60.0)
	check(held.x > 0.0 and held.x < small.x * 0.1, "held in, it follows slowly (%.4f of %.4f)" % [held.x, small.x])
	check_eq(AimAssist.pull(off, AimAssist.REACH + 1.0, true, true, 1.0 / 60.0), Vector2.ZERO, "beyond REACH no pull")
