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


## Steering under the canopy (NetPlayer.steer_pull): drifting right or turning right pulls the
## right line (positive), left the left; nothing going straight; never past a full pull.
func test_steering_pull() -> void:
	var yaw := 0.3
	var right := Basis(Vector3.UP, yaw) * Vector3.RIGHT
	var ahead := Basis(Vector3.UP, yaw) * Vector3.FORWARD
	check(is_zero_approx(NetPlayer.steer_pull(Vector2(ahead.x, ahead.z) * 7.0, yaw, 0.0)), "straight ahead: no pull")
	check(NetPlayer.steer_pull(Vector2(right.x, right.z) * 3.5, yaw, 0.0) > 0.4, "drifting right: the right line")
	check(NetPlayer.steer_pull(Vector2(-right.x, -right.z) * 3.5, yaw, 0.0) < -0.4, "drifting left: the left line")
	check(NetPlayer.steer_pull(Vector2.ZERO, yaw, -0.6) > 0.4, "turning right (yaw falling): the right line")
	check(NetPlayer.steer_pull(Vector2(right.x, right.z) * 20.0, yaw, -5.0) == 1.0, "never past a full pull")


## The canopy turns about where its lines meet (NetPlayer.CANOPY_PIVOT, ChuteModel.RISERS' height):
## banked or flared, the lines' ends stay on the shoulders.
func test_canopy_turns_about_the_risers() -> void:
	var riser: Vector3 = (load("res://scenes/range/chute_model.gd") as GDScript).RISERS[1]
	check(is_equal_approx(NetPlayer.CANOPY_PIVOT.y, riser.y), "the pivot at the risers' height")
	var turned := Basis.from_euler(Vector3(NetPlayer.FLARE_PITCH, 0.0, -NetPlayer.CANOPY_BANK))
	var t := Transform3D(turned, NetPlayer.CANOPY_PIVOT - turned * NetPlayer.CANOPY_PIVOT)
	check((t * riser).distance_to(riser) < 0.12, "a riser stays within 12 cm of its shoulder (%.2f m)" % (t * riser).distance_to(riser))


## In a turn the body swings out on its lines (NetPlayer.body_swing): rolled into the turn about
## the risers, so the shoulders stay under the lines and the feet go out of the turn.
func test_body_swings_out() -> void:
	var none := NetPlayer.body_swing(0.0)
	check(is_zero_approx(float(none[0])) and (none[1] as Vector3).is_zero_approx(), "straight: no swing")
	var right := NetPlayer.body_swing(1.0)
	var turned := Basis(Vector3.BACK, float(right[0]))
	var riser := turned * NetPlayer.CANOPY_PIVOT + (right[1] as Vector3)
	check(riser.is_equal_approx(NetPlayer.CANOPY_PIVOT), "the risers stay where the lines meet")
	var feet := turned * Vector3.ZERO + (right[1] as Vector3)
	check(feet.x < -0.25, "turning right, the feet swing out to the left (%.2f m)" % feet.x)
	check(float(right[0]) < 0.0, "the body rolls into the turn, as the canopy banks")


## A hard landing (NetPlayer.hard_landing): nothing at a jump's or the parachute's touchdown, all of
## it from a fall of about 5 m (10 m/s), when the body pitches forward and a hand goes down.
func test_hard_landing() -> void:
	check(NetPlayer.hard_landing(1.0) == 0.0, "the parachute's touchdown (1 m/s): none")
	check(NetPlayer.hard_landing(5.0) == 0.0, "a jump's landing: none")
	check(NetPlayer.hard_landing(10.0) == 1.0, "a 5 m fall (10 m/s): all of it")
	check(NetPlayer.hard_landing(8.5) > 0.0 and NetPlayer.hard_landing(8.5) < 1.0, "between: part of it")
	check(NetPlayer.LAND_HAND.y < 0.1 and NetPlayer.LAND_HAND.z < 0.0, "the hand down on the ground ahead")


## A leg-breaking landing (NetPlayer.broken_curve): down at once, still down a second later (an
## ordinary hard landing is back up by 0.6 s), up again by LAND_BROKEN_HOLD + LAND_BROKEN_RISE.
func test_broken_landing_stays_down() -> void:
	check(NetPlayer.broken_curve(0.1) > 0.9, "down at once")
	check(NetPlayer.broken_curve(1.0) > 0.9 and NetPlayer.land_curve(1.0) == 0.0, "still down after a second, where a hard landing is back up")
	check(NetPlayer.broken_curve(NetPlayer.LAND_BROKEN_HOLD + NetPlayer.LAND_BROKEN_RISE + 0.01) == 0.0, "back up in the end")


## A roll out of a fast landing (NetPlayer.rolls_on_landing): from 6 m/s down with 2.5 m/s across,
## not on a broken leg's 10 m/s; one turn over 0.7 s.
func test_roll_on_a_fast_landing() -> void:
	var fracture := BalanceConfig.new().fall_fracture_speed
	check(not NetPlayer.rolls_on_landing(1.0, 5.0, fracture), "the parachute's touchdown (1 m/s) does not roll")
	check(not NetPlayer.rolls_on_landing(5.0, 5.0, fracture), "a jump's landing (5 m/s) does not")
	check(NetPlayer.rolls_on_landing(6.0, 5.0, fracture), "a 6 m/s landing at a run rolls")
	check(NetPlayer.rolls_on_landing(9.5, 3.0, fracture), "so does a 9.5 m/s one at a jog")
	check(not NetPlayer.rolls_on_landing(7.5, 1.0, fracture), "dropping straight down (1 m/s across) does not")
	check(not NetPlayer.rolls_on_landing(fracture, 5.0, fracture), "a landing that breaks a leg (10 m/s) crumples, no roll")
	check(NetPlayer.roll_progress(0.0) == 0.0 and NetPlayer.roll_progress(NetPlayer.ROLL_TIME) == 0.0, "no turn before or after it")
	check_near(NetPlayer.roll_progress(NetPlayer.ROLL_TIME * 0.5), 0.5, "half way round at half the time")
	check(NetPlayer.roll_progress(NetPlayer.ROLL_TIME * 0.99) > 0.99, "all the way round at its end")
	check(NetPlayer.roll_tuck(0.3) > 0.8 and NetPlayer.roll_tuck(0.69) < 0.1, "curled up in the middle, open at the end")
