extends TestCase
## The High-only road join used by CityMap._streets.


## High's street pieces meet at one miter instead of overlapping coplanar rectangles. Low keeps
## the former half-width end extension exactly, so this visual fix cannot change its geometry.
func test_high_street_pieces_share_a_join_and_low_is_unchanged() -> void:
	var pts := [[0.0, 0.0], [10.0, 0.0], [10.0, 10.0]]
	var first := CityMap.street_quad(pts, 0, 2.0, true)
	var second := CityMap.street_quad(pts, 1, 2.0, true)
	check(first[1].is_equal_approx(second[0]) and first[2].is_equal_approx(second[3]),
		"High: both road pieces share the bend's two edge points (%s / %s)" % [first, second])
	check(first[1].is_equal_approx(Vector2(8.0, 2.0)) and first[2].is_equal_approx(Vector2(12.0, -2.0)),
		"High: the right-angle bend has a two-metre miter (%s)" % [first])
	var low := CityMap.street_quad(pts, 0, 2.0, false)
	check(low == [Vector2(-1.0, 2.0), Vector2(11.0, 2.0), Vector2(11.0, -2.0), Vector2(-1.0, -2.0)],
		"Low: the former half-width cap remains byte-for-byte in place (%s)" % [low])


func test_duplicate_neighbour_does_not_make_a_spike() -> void:
	var pts := [[0.0, 0.0], [10.0, 0.0], [10.0, 0.0], [20.0, 0.0]]
	var side_before := CityMap.street_join_side(pts, 1, 3.0)
	var side_after := CityMap.street_join_side(pts, 2, 3.0)
	check(side_before.is_equal_approx(Vector2(0.0, -3.0)) and side_after.is_equal_approx(Vector2(0.0, -3.0)),
		"a duplicate OSM point keeps a finite three-metre side (%s / %s)" % [side_before, side_after])
