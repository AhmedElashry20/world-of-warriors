extends TestCase
## Domination (Call of Duty): three flags across the area; one player alone takes a neutral flag in
## CAPTURE_TIME, two take it in half; a contested flag does not move; held flags earn points;
## taking an enemy flag first makes it nobody's; it goes to clients and back unchanged.


func test_flags_across_the_area() -> void:
	var d := Domination.new(Rect2(0, 0, 300, 100))
	check_eq(d.flags.size(), 3, "three flags")
	check(d.position(0).x < d.position(1).x and d.position(1).x < d.position(2).x and is_equal_approx(d.position(1).y, 50.0), "A, B, C along the long side")


func test_capture_contest_and_points() -> void:
	var d := Domination.new()
	var alone := [[1, 0], [0, 0], [0, 0]]
	for i in int(Domination.CAPTURE_TIME * 10.0) + 1:
		d.tick(0.1, alone)
	check_eq(int(d.flags[0][2]), 0, "one player alone takes a neutral flag in CAPTURE_TIME")
	var d2 := Domination.new()
	for i in int(Domination.CAPTURE_TIME * 5.0) + 1:
		d2.tick(0.1, [[2, 0], [0, 0], [0, 0]])
	check_eq(int(d2.flags[0][2]), 0, "two take it in half the time")
	var before := float(d.flags[1][3])
	for i in 50:
		d.tick(0.1, [[0, 0], [1, 1], [0, 0]])
	check_near(float(d.flags[1][3]), before, "a contested flag does not move")
	var points := 0
	for i in 300:
		points += d.tick(0.1, [[0, 0], [0, 0], [0, 0]])[0]
	check_eq(points, 10, "one flag held for 30 s earns 10 points")


func test_taking_an_enemy_flag_and_round_trip() -> void:
	var d := Domination.new()
	for i in 100:
		d.tick(0.1, [[0, 0], [0, 0], [0, 1]])
	check_eq(int(d.flags[2][2]), 1, "team 1 holds C")
	for i in int(Domination.CAPTURE_TIME * 10.0 * 1.2):
		d.tick(0.1, [[0, 0], [0, 0], [1, 0]])
	check_eq(int(d.flags[2][2]), -1, "pulled past the middle by team 0, C is nobody's")
	var copy := Domination.from_array(d.to_array())
	check(copy.flags == d.flags, "sent and rebuilt, the flags are the same")
