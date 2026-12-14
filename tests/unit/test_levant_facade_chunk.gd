extends TestCase
## The Levant's facades in 50 m squares (DamasceneStyle.FACADE_CHUNK), the other styles in the city's.

func test_levant_facade_chunk() -> void:
	check(is_equal_approx(DamasceneStyle.FACADE_CHUNK, 50.0), "50 m squares")
	check(DamasceneStyle.FACADE_CHUNK < CityMap.CHUNK, "smaller than the city's squares")
	check(DamasceneStyle.FACADE_SHADOW_REACH > DamasceneStyle.FACADE_CHUNK, "shadows reach past a square's own half diagonal")
