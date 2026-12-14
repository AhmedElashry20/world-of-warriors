extends TestCase
## The Levant's windows, doors and mashrabiyas end at 120 m down the street on every tier
## (styles/damascene.gd facade_reach), nearer when the tier's own view distance is nearer.


func test_facade_reach() -> void:
	check(is_equal_approx(DamasceneStyle.facade_reach(260.0), 120.0), "260 m tier: 120 m")
	check(is_equal_approx(DamasceneStyle.facade_reach(400.0), 120.0), "400 m tier: 120 m")
	check(is_equal_approx(DamasceneStyle.facade_reach(90.0), 90.0), "90 m tier: 90 m")
	check(DamasceneStyle.facade_reach(0.0) > 0.0, "no view distance: still ends")
