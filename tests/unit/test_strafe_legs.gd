extends TestCase
## Moving sideways or backwards facing ahead (StrafeLegs): the legs turn the way the body goes.


func test_legs_turn_the_way_it_goes() -> void:
	var ahead := StrafeLegs.legs(0.0)
	check_near(float(ahead["turn"]), 0.0, "straight ahead: legs with the facing")
	check(not bool(ahead["backward"]), "and walking forwards")
	var left := StrafeLegs.legs(PI * 0.5)
	var right := StrafeLegs.legs(-PI * 0.5)
	check(float(left["turn"]) > 1.0 and float(right["turn"]) < -1.0, "sideways: the legs turned well round to that side (%.2f, %.2f)" % [left["turn"], right["turn"]])
	check(absf(float(left["turn"])) <= StrafeLegs.LEG_MAX, "no further than the waist turns")
	var back := StrafeLegs.legs(PI)
	check(bool(back["backward"]) and absf(float(back["turn"])) < 0.01, "straight back: legs ahead, the walk played backwards")
	var back_left := StrafeLegs.legs(PI * 0.8)
	check(bool(back_left["backward"]) and float(back_left["turn"]) < 0.0, "back and to the left: legs ahead, turned a little the other way (%.2f)" % back_left["turn"])
