extends TestCase
## The weapon's steps (WeaponBob): on the footsteps, each step its own, no jumps, still when still.


func test_on_the_footsteps() -> void:
	# The footsteps' stride (range.gd _footsteps: 0.7 + 0.08 x speed).
	check_near(WeaponBob.stride(0.0), 0.7, "standing: the shortest stride")
	check_near(WeaponBob.stride(5.0), 1.1, "at 5 m/s: 1.1 m a step, as the footsteps")
	# The dip lands with the foot: none at the step's start, deepest a fifth into it.
	check_near(WeaponBob.landing(0.0), 0.0, "the moment the foot lands")
	check_near(WeaponBob.landing(0.2), 1.0, "a fifth into the step: the weight down")
	check(WeaponBob.landing(0.6) < 1.0 and WeaponBob.landing(0.6) > WeaponBob.landing(0.95), "and back up slowly")


func test_each_step_its_own() -> void:
	var sizes := {}
	for n in 12:
		var k := WeaponBob.step_scale(n)
		check(k > 0.7 and k < 1.3, "step %d's size within reason (%.2f)" % [n, k])
		sizes[snappedf(k, 0.01)] = true
	check(sizes.size() >= 8, "the steps differ from one another (%d sizes in 12)" % sizes.size())
	check_near(WeaponBob.step_scale(5), WeaponBob.step_scale(5), "the same step the same every time")


func test_smooth_and_still() -> void:
	var worst := 0.0
	var was: Vector3 = WeaponBob.offset(0.0, 1.0, false)["pos"]
	var s := 0.0
	while s < 8.0:
		var p: Vector3 = WeaponBob.offset(s, 1.0, false)["pos"]
		worst = maxf(worst, p.distance_to(was))
		was = p
		s += 0.01
	check(worst < 0.003, "no jump between frames a hundredth of a step apart (largest %.4f m)" % worst)
	var still: Dictionary = WeaponBob.offset(3.3, 0.0, false)
	check((still["pos"] as Vector3).is_zero_approx() and (still["rot"] as Vector3).is_zero_approx(), "standing still: no swing")
	check(WeaponBob.amount(0.0, false, 0.0, true) == 0.0, "no speed, no swing")
	check(WeaponBob.amount(4.6, true, 0.0, true) > WeaponBob.amount(4.6, false, 0.0, true), "sprinting swings more")
	check(WeaponBob.amount(4.6, false, 1.0, true) < 0.2 * WeaponBob.amount(4.6, false, 0.0, true), "aimed: almost still")
	# Across the body once per two steps: the left foot's step swings it one way, the right's the other.
	var l: Vector3 = WeaponBob.offset(0.5, 1.0, false)["pos"]
	var r: Vector3 = WeaponBob.offset(1.5, 1.0, false)["pos"]
	check(l.x * r.x < 0.0, "the two feet swing it to opposite sides (%.3f, %.3f)" % [l.x, r.x])
