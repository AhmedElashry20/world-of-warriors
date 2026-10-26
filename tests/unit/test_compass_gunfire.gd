extends TestCase
## Gunfire on the compass: an enemy firing straight ahead is in the middle, one to the east when
## facing north is 90 degrees right (beyond the band, shown at its right edge), behind is 180.


func test_gunfire_bearing() -> void:
	check(is_equal_approx(HudCompass.gunfire_offset(0.0, Vector2(0, -20)), 0.0), "facing north, a shot to the north is dead ahead")
	check(is_equal_approx(HudCompass.gunfire_offset(0.0, Vector2(20, 0)), 90.0), "facing north, a shot to the east is 90 degrees right")
	check(absf(HudCompass.gunfire_offset(0.0, Vector2(0, 20))) > 179.0, "facing north, a shot to the south is behind")
	check(is_equal_approx(HudCompass.gunfire_offset(90.0, Vector2(20, 0)), 0.0), "facing east, a shot to the east is dead ahead")
	check(absf(HudCompass.gunfire_offset(0.0, Vector2(20, 0))) > HudCompass.SPAN * 0.5, "90 degrees off is beyond the band: shown at its edge")
