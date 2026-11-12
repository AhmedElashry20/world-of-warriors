extends TestCase
## The match's table sent on its own (range.gd pack_board / unpack_board): five numbers a row.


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
