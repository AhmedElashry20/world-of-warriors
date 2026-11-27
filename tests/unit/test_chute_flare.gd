extends TestCase

## The parachute's flare (NetPlayer.FLARE_*): the last metres slow the touchdown, higher up
## nothing changes.


## Down from 20 m at `sink` m/s, stepped at 30 Hz: the speed down when the feet touch.
func _touchdown(sink: float) -> float:
	var vy := -sink
	var y := 20.0
	while y > 0.0:
		vy = NetPlayer.chute_down(vy, sink, y, 9.8, 1.0 / 30.0)
		y += vy / 30.0
	return -vy


func test_flare_slows_the_touchdown() -> void:
	for sink: float in [NetPlayer.CHUTE_FALL_SLOW, NetPlayer.CHUTE_FALL, NetPlayer.CHUTE_FALL_FAST]:
		var at := _touchdown(sink)
		check(at < 1.3, "coming down at %.1f m/s, the feet touch at %.2f m/s" % [sink, at])


func test_no_flare_higher_up() -> void:
	check(NetPlayer.flare(NetPlayer.FLARE_HEIGHT + 0.1) == 0.0, "no flare above its height")
	check(NetPlayer.flare(0.0) == 1.0, "the whole flare on the ground")
	for vy: float in [-7.0, -3.5, -1.0]:
		var old := move_toward(vy, -3.5, 4.0 * 0.05) if vy < -3.5 else maxf(vy - 9.8 * 0.05, -3.5)
		check(is_equal_approx(NetPlayer.chute_down(vy, 3.5, 30.0, 9.8, 0.05), old), "30 m up the sink is as before (from %.1f m/s)" % vy)


## The legs through the drop (SoldierModel.legs_pose): the free fall's box position while falling,
## the flare's landing legs under the canopy (feet together, a little ahead, knees a little bent).
func test_flare_legs() -> void:
	var off := SoldierModel.legs_pose(0.0, 0.0)
	check(float(off[0]) == 0.0, "standing: the legs' own reach off")
	var falling := SoldierModel.legs_pose(0.8, 0.0)
	check(falling[1] == SoldierModel.FALL_RIGHT_FOOT and is_equal_approx(float(falling[0]), 0.8), "falling free: the box position's legs")
	var flaring := SoldierModel.legs_pose(0.0, 0.6)
	check(flaring[1] == SoldierModel.FLARE_RIGHT_FOOT and is_equal_approx(float(flaring[0]), 0.6), "in the flare: the landing legs")
	var foot: Vector3 = SoldierModel.FLARE_RIGHT_FOOT
	check(foot.z < 0.0 and foot.y > 0.05 and absf(foot.x) < 0.15, "the feet together, a little ahead and raised (knees bent)")
	check(SoldierModel.FLARE_RIGHT_HAND.y < 1.2, "the steering lines pulled down to the hips")


## Under the canopy before the flare the legs hang relaxed, side by side under the hips; the
## flare takes them over nearer the ground; the free fall's box position wins while falling.
func test_hanging_legs() -> void:
	var hang := SoldierModel.legs_pose(0.0, 0.0, 1.0)
	check(hang[1] == SoldierModel.HANG_RIGHT_FOOT and is_equal_approx(float(hang[0]), 1.0), "hanging: the relaxed legs")
	var foot: Vector3 = SoldierModel.HANG_RIGHT_FOOT
	check(absf(foot.x) < 0.15 and absf(foot.z) < 0.12 and foot.y < 0.12, "side by side under the hips, hanging low")
	var landing := SoldierModel.legs_pose(0.0, 1.0, 1.0)
	check(landing[1] == SoldierModel.FLARE_RIGHT_FOOT, "the full flare: the landing legs")
	var half := SoldierModel.legs_pose(0.0, 0.5, 1.0)
	check((half[1] as Vector3).is_equal_approx(SoldierModel.HANG_RIGHT_FOOT.lerp(SoldierModel.FLARE_RIGHT_FOOT, 0.5)), "half into the flare: between the two")
	check(SoldierModel.legs_pose(1.0, 0.0, 0.0)[1] == SoldierModel.FALL_RIGHT_FOOT, "falling free: the box position")
