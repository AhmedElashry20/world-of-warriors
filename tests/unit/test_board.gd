extends TestCase
## The match's table sent on its own (range.gd pack_board / unpack_board): five numbers a row; the
## near players cut to the nearest (nearest).


const RangeScript := preload("res://scenes/range/range.gd")

func test_round_trip() -> void:
	var teams := {7: 0, -3: 1, 123456789: 1}
	var stats := {7: [4, 2, 650], -3: [0, 5, 40], 123456789: [12, 0, 2100]}
	var board := RangeScript.pack_board(teams, stats)
	check(board.size() == 15, "five numbers a row")
	var t2 := {99: 0}
	var s2 := {99: [1, 1, 1]}
	RangeScript.unpack_board(board, t2, s2)
	check(t2 == teams, "teams back, an old row gone")
	check(s2 == stats, "kills, deaths, points back")


func test_row_without_stats_is_zero() -> void:
	var t2 := {}
	var s2 := {}
	RangeScript.unpack_board(RangeScript.pack_board({5: 1}, {}), t2, s2)
	check(t2 == {5: 1} and s2 == {5: [0, 0, 0]}, "a player with no stats yet: zeros")


func test_hundred_players_fit() -> void:
	var teams := {}
	var stats := {}
	for i in 100:
		teams[i - 50] = i % 2
		stats[i - 50] = [i, i, i * 10]
	check(var_to_bytes(RangeScript.pack_board(teams, stats)).size() < 2100, "100 players in about 2 KB, once a second")


func test_empty() -> void:
	var t2 := {1: 0}
	var s2 := {1: [0, 0, 0]}
	RangeScript.unpack_board(PackedInt32Array(), t2, s2)
	check(t2.is_empty() and s2.is_empty(), "an empty table empties")


func test_nearest_keeps_all_when_few() -> void:
	check(RangeScript.nearest([[9.0, 3], [1.0, 4]], 12) == [3, 4], "fewer than the most: all, as they were")


func test_nearest_cuts_the_crowd() -> void:
	var near: Array = []
	for i in 30:
		near.append([float((i * 7) % 30), i])
	var got := RangeScript.nearest(near, 12)
	check(got.size() == 12, "a crowd of 30: the 12 nearest")
	var worst := 0.0
	for i: int in got:
		worst = maxf(worst, float((i * 7) % 30))
	check(worst == 11.0, "and only the nearest (squared distances 0 to 11)")


func test_far_turns_grow_with_the_match() -> void:
	check(RangeScript.far_every(16) == RangeScript.FAR_EVERY, "a team match: a sixth at a time, as before")
	check(RangeScript.far_every(100) == 10, "100 players: in ten turns")
	var worst := 0
	for n in range(1, 160):
		worst = maxi(worst, ceili(n / float(RangeScript.far_every(n))))
	check(worst <= RangeScript.FAR_TURN_MOST, "never more than %d a turn (%d)" % [RangeScript.FAR_TURN_MOST, worst])
	var own := 200
	check(own + (RangeScript.FAR_TURN_MOST + RangeScript.NEAR_MOST) * BriefState.SIZE + 120 < 1392, "own, a turn and the nearest in one packet")
