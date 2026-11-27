extends TestCase
## Navigating by the stars (SkyNav, docs/IDEAS.md 7): the pole star, the moon, being lost.


func test_the_pole_star_stands_over_north() -> void:
	var p := SkyNav.pole_star()
	var alt := rad_to_deg(asin(p.y))
	check(absf(alt - SkyNav.LATITUDE) < 0.01, "as high as the latitude (%.2f deg)" % alt)
	check(SkyNav.north_from(p).is_equal_approx(SkyNav.NORTH), "straight over north")
	for h in [-6.0, 0.0, 5.0]:
		check(SkyNav.star(90.0, h).is_equal_approx(p), "and it does not move (%.0f h)" % h)


func test_the_moon_crosses_the_sky() -> void:
	var rise := SkyNav.moon(18.0)
	var midnight := SkyNav.moon(0.0)
	var set := SkyNav.moon(6.0)
	check(absf(rise.y) < 0.01 and rise.x > 0.99, "it rises in the east at 18:00 (%s)" % rise)
	check(midnight.z > 0.0 and absf(rad_to_deg(asin(midnight.y)) - (90.0 - SkyNav.LATITUDE)) < 0.01, "at midnight it is south, %.0f deg up" % (90.0 - SkyNav.LATITUDE))
	check(absf(set.y) < 0.01 and set.x < -0.99, "it sets in the west at 06:00")
	check(SkyNav.moon(21.0).y > 0.4 and SkyNav.moon(21.0).x > 0.0, "at 21:00 it is up in the south-east")


func test_lost_in_the_dark_away_from_the_lamps() -> void:
	check(SkyNav.lost(false, 999.0, false) == 0.0, "by day: never")
	check(SkyNav.lost(true, 10.0, false) == 0.0, "at night under a lamp: he knows his place")
	check(SkyNav.lost(true, 80.0, false) == 1.0, "far from the lamps: lost")
	var half := SkyNav.lost(true, (SkyNav.LIT_NEAR + SkyNav.LIT_FAR) * 0.5, false)
	check(half > 0.3 and half < 0.7, "between: fading (%.2f)" % half)
	check(SkyNav.lost(true, 999.0, true) == 0.0, "with a compass: never")
