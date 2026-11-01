extends TestCase
## The weapon's kick and recovery (RecoilFeel): a burst builds, the gun settles after.


## Runs a spring from a kick `v0` for `secs`: [peak, overshoot past home (opposite sign), settled time].
func _run(v0: float, stiff: float, damp: float, secs: float) -> Array:
	var x := Vector3.ZERO
	var v := Vector3(v0, 0, 0)
	var peak := 0.0
	var over := 0.0
	var settled := secs
	var t := 0.0
	var h := 1.0 / 120.0
	while t < secs:
		var r := RecoilFeel.spring(x, v, stiff, damp, h)
		x = r[0]
		v = r[1]
		peak = maxf(peak, x.x)
		over = maxf(over, -x.x)
		if absf(x.x) > 0.02 * peak:
			settled = t + h
		t += h
	return [peak, over, settled]


func test_a_shot_snaps_back() -> void:
	var r := _run(1.0, RecoilFeel.KICK_STIFF, RecoilFeel.KICK_DAMP, 1.0)
	check(float(r[2]) < 0.25, "one kick is home within a quarter second (%.3f s)" % r[2])
	check(float(r[1]) > 0.0 and float(r[1]) < 0.25 * float(r[0]),
		"a small push past home, the shoulder putting it back (%.0f%% of the kick)" % (100.0 * r[1] / r[0]))


func test_a_burst_builds_and_settles() -> void:
	# Ten shots at 600 a minute.
	var heat := 0.0
	var gains: Array[float] = []
	for i in 10:
		gains.append(RecoilFeel.gain(heat, 0.0))
		heat = RecoilFeel.cool(heat + 1.0, 0.1)
	check_near(gains[0], 1.0, "the first shot as it always was")
	check(gains[9] > gains[1] and gains[9] > 1.25, "the tenth kicks harder (%.2f)" % gains[9])
	check(gains[9] <= 1.0 + RecoilFeel.HEAT_GAIN + 1e-6, "but never past the cap")
	check(RecoilFeel.gain(heat, 1.0) < RecoilFeel.gain(heat, 0.0), "aimed, the burst builds less")
	var later := RecoilFeel.gain(RecoilFeel.cool(heat, 1.0), 0.0)
	check(later < 1.03, "a second after the trigger is let go, cold again (%.3f)" % later)
	# Hot, the climb comes back slower, but still comes back.
	var cold := _run(1.0, RecoilFeel.climb_stiff(0.0), RecoilFeel.CLIMB_DAMP, 3.0)
	var hot := _run(1.0, RecoilFeel.climb_stiff(RecoilFeel.HEAT_FULL), RecoilFeel.CLIMB_DAMP, 3.0)
	check(float(hot[2]) > float(cold[2]), "the climb settles slower after a long burst (%.2f vs %.2f s)" % [hot[2], cold[2]])
	check(float(hot[2]) < 1.0, "within a second all the same")
