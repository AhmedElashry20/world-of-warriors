extends TestCase
## The weapon through a jump (Viewmodel.air_float): low rising, floating up falling, limited.


func test_the_weapon_in_the_air() -> void:
	check(Viewmodel.air_float(3.0) < 0.0, "rising: the weapon rides low (%.3f m)" % Viewmodel.air_float(3.0))
	check(Viewmodel.air_float(-3.0) > 0.0, "falling: it floats up")
	check_near(Viewmodel.air_float(0.0), 0.0, "at the top of the jump: where it is held")
	check_near(Viewmodel.air_float(-30.0), Viewmodel.AIR_MAX, "a long fall: no further than AIR_MAX")
	check(Viewmodel.land_dip(3.2) > 0.0 and Viewmodel.land_dip(1.5) == 0.0, "landing a jump dips it; a step down does not")
