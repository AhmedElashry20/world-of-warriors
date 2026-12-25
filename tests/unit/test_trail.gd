extends TestCase
## The prints in the sand (Trail): what is kept, what the wind takes, what a tracker reads.


func _all(_who: int) -> bool:
	return true


func test_the_wind_and_the_storm_take_them() -> void:
	var t := Trail.new()
	t.add(Vector3.ZERO, 0.0, Trail.Gait.WALK, 1, 1)
	for i in 60:
		t.tick(1.0, 2.0, 0.0)
	check(absf(t.worn(t.cells[Vector2i.ZERO][0]) - 60.0 / Trail.LIFE) < 0.01, "in still air, by the clock")
	check(Trail.pace(17.0, 0.0) > 2.0, "a hard wind takes them twice as fast and more")
	for i in 5:
		t.tick(1.0, 10.0, 1.0)
	check(t.cells.is_empty() and t.count == 0, "the haboob takes them in seconds")


func test_what_is_read() -> void:
	var t := Trail.new()
	check(t.read(Vector3.ZERO, 1.3, _all).is_empty(), "nothing on bare sand")
	# Two went east, one after the other; long before, one went north.
	for k in 4:
		t.add(Vector3(0.1 * k, 0, -0.4 * k), 0.0, Trail.Gait.WALK, 7, 1)
	t.tick(50.0, 0.0, 0.0)
	for who in [8, 9]:
		for k in 5:
			t.add(Vector3(-0.8 + 0.4 * k, 0, 0.2 * (who - 8)), -PI * 0.5, Trail.Gait.RUN, who, 1 if k % 2 == 0 else -1)
		t.tick(4.0, 0.0, 0.0)
	t.tick(10.0, 0.0, 0.0)
	var r := t.read(Vector3.ZERO, 1.3, _all)
	check_eq(r["who"], 9, "the last to go by")
	check_eq(r["gait"], Trail.Gait.RUN, "running")
	check(absf(float(r["age"]) - 14.0) < 0.1, "14 s ago")
	check(absf(wrapf(float(r["way"]) + PI * 0.5, -PI, PI)) < 0.05, "east")
	check_eq(r["many"], 2, "two of them")
	check_eq(t.read(Vector3.ZERO, 1.3, func(who: int) -> bool: return who == 7)["who"], 7, "or of those that count")


func test_only_so_many_are_kept() -> void:
	var t := Trail.new()
	for i in Trail.MOST + 4000:
		t.add(Vector3(i % 200, 0, 0), 0.0, Trail.Gait.WALK, 1, 1)
		if i % 100 == 0:
			t.tick(0.5, 0.0, 0.0)
	for i in 20:
		t.tick(1.0, 0.0, 0.0)
	check(t.count <= Trail.MOST + 2500, "not without end (%d)" % t.count)


func test_the_bytes_drawn() -> void:
	var t := Trail.new()
	var v := TrailView.new()
	v.setup(t, 1)
	for k in 3:
		v.put(t.add(Vector3(k, 0.5, 2), 0.0, Trail.Gait.RUN, 1234567890, 1 if k % 2 == 0 else -1))
	v.step(1.0, Vector3(1, 1.6, 1))
	check_eq(v.multimesh.visible_instance_count, 3, "three prints near the eye")
	var b := v.multimesh.buffer
	check(b.size() == TrailView.MOST[1] * TrailView.FLOATS and b[3] == 0.0 and b[7] == 0.5 and b[11] == 2.0, "each where it is")
	v.step(1.0, Vector3(500, 1.6, 1))
	check_eq(v.multimesh.visible_instance_count, 0, "none far off")
	v.free()
