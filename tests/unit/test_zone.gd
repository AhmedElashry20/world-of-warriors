extends TestCase
## The combat operation's shrinking circle: it starts round the whole area, each next circle lies
## inside the current one and inside the area, it closes smoothly, hurts only outside, ends at
## nothing, and the same seed gives the same circles (server and clients agree).


func test_starts_round_the_whole_area() -> void:
	var area := Rect2(-180, -180, 360, 360)
	var z := ShrinkingZone.new(area, 7)
	for corner in [area.position, area.end, Vector2(area.position.x, area.end.y), Vector2(area.end.x, area.position.y)]:
		check(z.contains(corner), "corner %s is inside the first circle" % corner)
	check_eq(z.state, ShrinkingZone.State.WAITING, "it waits first")


func test_next_circles_nest() -> void:
	var area := Rect2(100, -300, 360, 360)
	var z := ShrinkingZone.new(area, 3)
	var phases := 0
	while z.state != ShrinkingZone.State.DONE and phases < 10:
		check(z.next_centre.distance_to(z.centre) + z.next_radius <= z.radius + 0.01, "phase %d: the next circle lies inside this one" % z.phase)
		check(area.grow(0.5).has_point(z.next_centre), "phase %d: its centre is inside the area" % z.phase)
		var was := z.phase
		while z.phase == was and z.state != ShrinkingZone.State.DONE:
			z.tick(0.5)
		phases += 1
	check_eq(z.state, ShrinkingZone.State.DONE, "after the last phase it is over")
	check_near(z.radius, 0.0, "it ends at nothing")


func test_closes_smoothly_and_hurts_outside() -> void:
	var z := ShrinkingZone.new(Rect2(-180, -180, 360, 360), 11)
	var r0 := z.radius
	var wait: float = ShrinkingZone.PHASES[0][0]
	var close: float = ShrinkingZone.PHASES[0][1]
	z.tick(wait + 0.01)
	check_eq(z.state, ShrinkingZone.State.SHRINKING, "after the wait it closes")
	z.tick(close * 0.5)
	check_near(z.radius, lerpf(r0, z.next_radius, 0.5), "half way through the close, half way in radius", 0.5)
	var outside := z.centre + Vector2(z.radius + 5.0, 0)
	check(not z.contains(outside) and z.contains(z.centre), "outside is outside, the middle is safe")
	check(z.damage_per_second() > 0.0, "outside hurts (%.0f per second)" % z.damage_per_second())
	var later := ShrinkingZone.PHASES[ShrinkingZone.PHASES.size() - 1][3] as float
	check(later > z.damage_per_second(), "later phases hurt more")


func test_same_seed_same_circles_and_round_trip() -> void:
	var a := ShrinkingZone.new(Rect2(0, 0, 300, 300), 42)
	var b := ShrinkingZone.new(Rect2(0, 0, 300, 300), 42)
	for i in 300:
		a.tick(0.25)
		b.tick(0.25)
	check(a.centre.is_equal_approx(b.centre) and is_equal_approx(a.radius, b.radius) and a.next_centre.is_equal_approx(b.next_centre), "the same seed gives the same circles")
	var c := ShrinkingZone.from_array(a.to_array())
	check(c.centre.is_equal_approx(a.centre) and is_equal_approx(c.radius, a.radius) and c.phase == a.phase and c.state == a.state, "sent and rebuilt, the circle is the same")
	c.tick(1.0)
	a.tick(1.0)
	check(is_equal_approx(c.radius, a.radius), "and goes on closing the same way")


## Bots in a combat operation patrol inside the circle being closed to (or go to its centre).
func test_bot_patrol_inside_circle() -> void:
	var range_script: GDScript = load("res://scenes/range/range.gd")
	var pts := PackedVector3Array([Vector3(0, 0, 0), Vector3(50, 0, 0), Vector3(100, 0, 0)])
	var inside: PackedVector3Array = range_script._inside_circle(pts, Vector2(0, 0), 60.0)
	check_eq(inside.size(), 2, "the two points within the circle are kept")
	var none: PackedVector3Array = range_script._inside_circle(pts, Vector2(500, 500), 10.0)
	check(none.size() == 1 and Vector2(none[0].x, none[0].z).is_equal_approx(Vector2(500, 500)), "none inside: they head for its centre")


## The first wait holds while anyone is still in the air (the owner, Dec 12), and runs from the
## landing; later waits are never held.
func test_first_wait_holds_until_landing() -> void:
	var z := ShrinkingZone.new(Rect2(0, 0, 300, 300), 3)
	var full := z.clock
	z.hold = true
	for i in 2000:
		z.tick(0.25)
	check(z.state == ShrinkingZone.State.WAITING and is_equal_approx(z.clock, full), "held: still waiting, the clock untouched after 500 s")
	z.hold = false
	z.tick(10.0)
	check_near(z.clock, full - 10.0, "let go: the wait counts down", 0.01)
