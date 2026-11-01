extends TestCase
## Over a wall the left hand leaves the weapon for the edge and comes back (Viewmodel.vault_hand).


func test_the_hand_goes_down_on_the_edge_and_back() -> void:
	check_near(float(Viewmodel.vault_hand(0.0, false)["weight"]), 0.0, "before: on the weapon")
	check_near(float(Viewmodel.vault_hand(0.4, false)["weight"]), 1.0, "half way up: on the edge")
	check_near(float(Viewmodel.vault_hand(0.95, false)["weight"]), 0.0, "at the top: back on the weapon")
	check_near(float(Viewmodel.vault_hand(0.4, true)["weight"]), 0.0, "diving through a window: both hands stay on it")
	# Smooth: no frame jumps the hand.
	var worst := 0.0
	var was := 0.0
	var t := 0.0
	while t <= 1.0:
		var w := float(Viewmodel.vault_hand(t, false)["weight"])
		worst = maxf(worst, absf(w - was))
		was = w
		t += 1.0 / 60.0 / FpsMovement.VAULT_TIME
	check(worst < 0.35, "at 60 frames a second through the quickest vault, no jump (largest %.2f)" % worst)
	# The body goes up past the hand: the press grows while it is down.
	check(float(Viewmodel.vault_hand(0.5, false)["press"]) > float(Viewmodel.vault_hand(0.25, false)["press"]), "pushed down as the body rises")
