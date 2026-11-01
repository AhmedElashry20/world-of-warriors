extends TestCase
## A body aiming up or down bends at the spine too (SoldierModel.look_bend), not only at the arms.


func test_the_spine_takes_part_of_the_look() -> void:
	check_near(SoldierModel.look_bend(0.0, false, 0.0), 0.0, "level: upright")
	var up := SoldierModel.look_bend(0.6, false, 0.0)
	var down := SoldierModel.look_bend(-0.6, false, 0.0)
	check(up > 0.1 and up < 0.6, "aiming up: leans back, by part of the look (%.2f of 0.6)" % up)
	check_near(down, -up, "aiming down: forward as much")
	check_near(SoldierModel.look_bend(1.5, false, 0.0), SoldierModel.BEND_MAX, "straight up: within what a back bends")
	check_near(SoldierModel.look_bend(0.6, true, 0.0), 0.0, "lying down: the body does not bend")
	check(absf(SoldierModel.look_bend(0.6, false, 1.0)) < 1e-6, "sliding: none")
