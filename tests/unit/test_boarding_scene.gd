extends TestCase
## The squad boarding the transport before a round (the owner, Dec 14): the file walks from the
## concrete up the ramp into the hold and stops there, the scene ends once, at its end or on a skip.


func test_way_up_the_ramp() -> void:
	var b := BoardingScene.new()
	b.start([{}, {}, {}, {}])
	check_eq(b.squad_size, 4, "one soldier an entry")
	var foot := PlaneModel.RAMP_HINGE.z + PlaneModel.RAMP_LENGTH * cos(BoardingScene.RAMP_GROUND)
	check_near(b.path_y(foot + 3.0), 0.0, "behind the ramp, on the concrete")
	var floor_y := b.path_y(PlaneModel.RAMP_HINGE.z - 2.0)
	check(floor_y > 0.6 and floor_y < 1.6, "the hold's floor a step up off the concrete, as a real one (%.2f m)" % floor_y)
	var mid := b.path_y((foot + PlaneModel.RAMP_HINGE.z) * 0.5)
	check(mid > 0.0 and mid < floor_y, "half way up the ramp, half way up (%.2f)" % mid)
	# Every one of a full squad is in the hold by the end, the first stood still at his place.
	for i in 4:
		var w := b.walk_z(i, BoardingScene.DURATION - 0.1)
		check(w.x < PlaneModel.RAMP_HINGE.z, "soldier %d inside the hold by the end (z %.1f)" % [i, w.x])
	check(b.walk_z(0, BoardingScene.DURATION - 0.1).y == 0.0, "the first in, stood at his place")
	check(b.walk_z(2, 0.1).y == 0.0 and b.walk_z(0, 0.1).y == 1.0, "a file: the first walking, the last waiting his turn")
	b.free()


func test_ends_once() -> void:
	var b := BoardingScene.new()
	var ends := [0]
	b.finished.connect(func() -> void: ends[0] += 1)
	b.start([{}, {}, {}, {}, {}])
	check_eq(b.squad_size, BoardingScene.MAX_SQUAD, "four at most")
	for f in int(BoardingScene.DURATION * 30.0) + 10:
		b._process(1.0 / 30.0)
	check_eq(ends[0], 1, "it ends by itself, once")
	b.skip()
	check_eq(ends[0], 1, "a skip after the end does nothing")
	b.free()
	var c := BoardingScene.new()
	var c_ends := [0]
	c.finished.connect(func() -> void: c_ends[0] += 1)
	c.start([{}])
	c._process(0.5)
	c.skip()
	c.skip()
	check(c_ends[0] == 1 and not c.is_running(), "skipped: ends at once, once")
	c.free()
