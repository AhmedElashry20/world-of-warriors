extends TestCase
## The lobby's lone soldier is alive (the owner, Dec 14: "اللاعب واقف وشكله قديم"): over his cycle
## he shifts his weight, checks his rifle, folds his arms with it on his back and talks with a hand.


func test_idle_cycle() -> void:
	var still: Dictionary = SoldierModel.lobby_beat(-1.0)
	check(bool(still["armed"]) and float(still["pose"]) == 0.0 and float(still["side"]) == 0.0, "a line-up stands still at ease")
	check(is_equal_approx(float(still["raised"]), SoldierModel.LOBBY_EASE_RAISED), "the rifle held across the body at ease")
	check(is_equal_approx(SoldierModel.lobby_slung(float(still["raised"])), 1.0), "at ease the rifle hangs across the body, muzzle down")
	check(SoldierModel.SLUNG_ROT.x < -0.3 and SoldierModel.SLUNG_ROT.y > 0.3, "slung: the muzzle down and to the left, across the body")
	# The weight from leg to leg standing.
	var sides := []
	for t in [2.75, 19.25]:
		sides.append(float(SoldierModel.lobby_beat(t)["side"]))
	check(sides.max() > 0.01 and sides.min() < -0.01, "the weight goes from leg to leg (%s)" % [sides])
	var mid_check: Dictionary = SoldierModel.lobby_beat((SoldierModel.LOBBY_CHECK[0] + SoldierModel.LOBBY_CHECK[1]) * 0.5)
	check(float(mid_check["raised"]) > 0.5 and float(mid_check["pitch"]) < -0.25, "checking the rifle: up and looked down at")
	check(SoldierModel.lobby_slung(float(mid_check["raised"])) < 0.2, "checking it, the rifle comes off the sling's hang")
	var mid_fold: Dictionary = SoldierModel.lobby_beat(SoldierModel.LOBBY_FOLD[0] + 2.0)
	check(not bool(mid_fold["armed"]) and is_equal_approx(float(mid_fold["pose"]), 1.0) and float(mid_fold["which"]) == 0.0, "the arms folded, the rifle on his back")
	var mid_talk: Dictionary = SoldierModel.lobby_beat((SoldierModel.LOBBY_TALK[0] + SoldierModel.LOBBY_TALK[1]) * 0.5)
	check(not bool(mid_talk["armed"]) and is_equal_approx(float(mid_talk["which"]), 1.0), "talking with a hand")
	check(bool(SoldierModel.lobby_beat(SoldierModel.LOBBY_FOLD[1] + 1.0)["armed"]), "the rifle back in his hands after")
	# Eased: no pose jumps more than a little in a frame.
	var last: Dictionary = SoldierModel.lobby_beat(0.0)
	var worst := 0.0
	for f in range(1, int(SoldierModel.LOBBY_CYCLE * 60.0)):
		var b: Dictionary = SoldierModel.lobby_beat(f / 60.0)
		for k: String in ["raised", "pitch", "side", "pose", "which"]:
			worst = maxf(worst, absf(float(b[k]) - float(last[k])))
		last = b
	check(worst < 0.08, "eased in and out, no snap (%.3f a frame at most)" % worst)


## A squad side by side (PUBG's lobby): each place out of step with the others.
func test_squad_out_of_step() -> void:
	var same := 0
	var n := 0
	for f in range(0, 30 * 4):
		var t := f * 0.25
		var armed := []
		for v in 4:
			armed.append(bool(SoldierModel.lobby_beat(t, v)["armed"]))
		n += 1
		if not armed[0] and not armed[1] and not armed[2] and not armed[3]:
			same += 1
	check(same == 0, "never the whole squad with arms folded at once (%d of %d)" % [same, n])
	check(not is_equal_approx(float(SoldierModel.lobby_beat(3.0, 0)["side"]), float(SoldierModel.lobby_beat(3.0, 1)["side"])), "each his own sway")
