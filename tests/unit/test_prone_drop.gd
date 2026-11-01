extends TestCase
## Going prone as the eye sees it (ProneDrop): two moves, not a lift.


func test_two_moves_down() -> void:
	check_near(ProneDrop.height(0.0), 0.0, "upright")
	check_near(ProneDrop.height(1.0), 1.0, "lying")
	check_near(ProneDrop.height(ProneDrop.KNEES_AT), ProneDrop.DOWN_KNEES, "on the knees first")
	check(ProneDrop.ahead(ProneDrop.KNEES_AT - 0.1) < 0.01 and ProneDrop.ahead(1.0) > 0.99, "forward over the hands only on the second move")
	# Smooth at 60 frames a second through the move down.
	var worst := 0.0
	var was := 0.0
	var p := 0.0
	while p <= 1.0:
		var h := ProneDrop.height(p)
		worst = maxf(worst, absf(h - was))
		was = h
		p += 1.0 / 60.0 / ProneDrop.DOWN_TIME
	check(worst < 0.06, "no jump between frames (largest %.3f of the drop)" % worst)
	check(ProneDrop.DOWN_TIME >= 0.6, "takes a body's time, not a fifth of a second")


func test_the_head_and_the_weapon() -> void:
	check(ProneDrop.pitch(0.75, true) < -0.1, "falling onto the front: the head dips")
	check(ProneDrop.pitch(0.6, false) > 0.0, "pushing up: the head lifts")
	for p in [0.0, 1.0]:
		check_near(ProneDrop.pitch(p, true) + ProneDrop.roll(p) + ProneDrop.away(p), 0.0, "at rest (%.0f): level, the weapon held" % p)
	check(ProneDrop.away(0.5) > 0.5, "half way: the weapon out of the way")


func test_the_body_seen_by_others() -> void:
	check(ProneDrop.tip(ProneDrop.KNEES_AT - 0.1) < 0.01, "on the way to the knees: still upright, not tipping over")
	check(ProneDrop.kneel(ProneDrop.KNEES_AT) > 0.95, "on the knees half way")
	check_near(ProneDrop.tip(1.0), 1.0, "then flat")
	check_near(ProneDrop.kneel(1.0), 0.0, "lying flat: the legs out straight, not crouched")
	check_near(ProneDrop.kneel(0.0) + ProneDrop.tip(0.0), 0.0, "upright: neither")


func test_a_hand_down_first() -> void:
	check_near(ProneDrop.brace(0.1), 0.0, "on the way to the knees: both hands on the weapon")
	check(ProneDrop.brace(0.6) > 0.8, "tipping forward: the left hand down on the ground")
	check(ProneDrop.brace(0.6) > ProneDrop.tip(0.6), "down before the chest is")
	check_near(ProneDrop.brace(1.0), 0.0, "flat: back on the weapon")
