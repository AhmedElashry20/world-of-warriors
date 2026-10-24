extends TestCase
## Hardpoint (Call of Duty): one zone that moves every ROTATE_TIME in order; one team alone in it
## earns a point a second, both teams contest it, nobody earns nothing; it goes to clients and back
## unchanged.


func test_places_over_the_area() -> void:
	var area := Rect2(0, 0, 300, 100)
	var h := Hardpoint.new(area)
	check_eq(h.places.size(), 4, "four places")
	check(h.position().is_equal_approx(Vector2(150, 50)), "the first is the middle")
	var spread := true
	for p in h.places:
		spread = spread and area.has_point(p)
	check(spread and absf(h.places[1].x - h.places[2].x) > 100.0, "all inside, spread along the long side")


func test_hold_contest_and_move() -> void:
	var h := Hardpoint.new()
	var points := PackedInt32Array([0, 0])
	# (101 ticks: a hundred tenths add up to a hair under 10 in floating point.)
	for i in 101:
		var e := h.tick(0.1, 1, 0)
		points[0] += e[0]
		points[1] += e[1]
	check_eq(points[0], 10, "one team alone for 10 s earns 10 points")
	check_eq(h.holder, 0, "and holds it")
	var e2 := PackedInt32Array([0, 0])
	for i in 50:
		var e := h.tick(0.1, 2, 1)
		e2[0] += e[0]
		e2[1] += e[1]
	check(e2[0] == 0 and e2[1] == 0 and h.holder == Hardpoint.CONTESTED, "contested: nobody earns")
	h.tick(0.1, 0, 0)
	check_eq(h.holder, Hardpoint.NOBODY, "empty: nobody holds it")
	var first := h.position()
	var next := h.next_position()
	var ticks := 0
	while h.position().is_equal_approx(first) and ticks < 1000:
		h.tick(0.1, 0, 0)
		ticks += 1
	check(h.position().is_equal_approx(next), "when its time is up it moves to the next place")
	check(absf(ticks * 0.1 + 15.2 - Hardpoint.ROTATE_TIME) < 0.15, "after ROTATE_TIME in all (%.1f s)" % (ticks * 0.1 + 15.2))
	check(h.clock > Hardpoint.ROTATE_TIME - 0.15, "with a fresh clock")


func test_round_trip() -> void:
	var h := Hardpoint.new(Rect2(-50, -20, 100, 40))
	h.tick(70.0, 0, 1)
	var back := Hardpoint.from_array(h.to_array())
	check(back.index == h.index and is_equal_approx(back.clock, h.clock) and back.holder == h.holder and back.places == h.places, "to clients and back unchanged")
