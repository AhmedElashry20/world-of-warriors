extends TestCase
## A phone's 3D resolution a step lower while it runs slow, back up after a calm while (DynRes).


func test_slow_frames_lower_the_resolution_to_a_floor() -> void:
	var s := 1.0
	for i in 20:
		s = float(DynRes.step(s, 50.0, 0)[0])
	check_near(s, DynRes.LOWEST, "never below the floor", 0.001)
	check_near(float(DynRes.step(1.0, 40.0, 2)[0]), 0.95, "a step down at once", 0.001)


func test_fast_frames_raise_it_only_after_a_calm_while() -> void:
	var r := DynRes.step(0.8, 20.0, 0)
	check_near(float(r[0]), 0.8, "not at the first fast window", 0.001)
	r = DynRes.step(0.8, 20.0, DynRes.CALM - 1)
	check_near(float(r[0]), 0.85, "after CALM fast windows", 0.001)
	check_near(float(DynRes.step(1.0, 20.0, 9)[0]), 1.0, "never above the tier", 0.001)
	check_eq(int(DynRes.step(0.8, 30.0, 2)[1]), 0, "a middling window starts the calm over")


func test_a_slow_processor_keeps_the_resolution() -> void:
	# (v28 in Riyadh: a 66 ms frame, 69 of it scripts and physics: fewer pixels would not help.)
	var r := DynRes.step(1.0, 66.0, 0, 69.0)
	check_near(float(r[0]), 1.0, "no step down when the processor alone is slow", 0.001)
	check_near(float(DynRes.step(1.0, 66.0, 0, 20.0)[0]), 0.95, "a step down when the pixels are the cost", 0.001)
	check_near(float(DynRes.step(0.7, 66.0, 0, 69.0)[0]), 0.75, "a lowered resolution comes back while the processor is the cost", 0.001)
