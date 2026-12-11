extends TestCase
## Each soldier carries himself his own way (the owner: "everyone moves the same").


func test_manner_is_the_same_everywhere_and_differs_between_soldiers() -> void:
	check_eq(SoldierModel.manner_for(7), SoldierModel.manner_for(7), "the same soldier: the same manner on every machine")
	var leans := {}
	for id in range(1, 41):
		var m := SoldierModel.manner_for(id)
		check(float(m["lean"]) >= -0.02 and float(m["lean"]) <= 0.12, "a small lean (%.3f)" % m["lean"])
		check(absf(float(m["head"])) <= 0.06 and absf(float(m["carry"])) <= 0.1, "the head and the carry kept small")
		check(float(m["breath"]) >= 0.82 and float(m["breath"]) <= 1.22, "the breath's rate near a man's")
		check(float(m["glance"]) > SoldierModel.GLANCE_TIME, "a glance ends before the next")
		leans[snappedf(float(m["lean"]), 0.01)] = true
	check(leans.size() >= 8, "forty soldiers do not all lean alike (%d kinds)" % leans.size())


func test_glance_turns_and_comes_back() -> void:
	check_near(SoldierModel.glance_turn(0.0, 6.0, 0.5), 0.0, "a glance starts from straight ahead")
	check_near(absf(SoldierModel.glance_turn(SoldierModel.GLANCE_TIME * 0.5, 6.0, 0.5)), 0.5, "half way, the head turned all the way")
	check_near(SoldierModel.glance_turn(SoldierModel.GLANCE_TIME + 0.5, 6.0, 0.5), 0.0, "then straight ahead until the next")
	var first := SoldierModel.glance_turn(SoldierModel.GLANCE_TIME * 0.5, 6.0, 0.5)
	var second := SoldierModel.glance_turn(6.0 + SoldierModel.GLANCE_TIME * 0.5, 6.0, 0.5)
	check(signf(first) != signf(second), "one way, then the other")
