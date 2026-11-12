extends TestCase
## A client's own prediction against the server's state (NetPlayer.same_state): equal ones skip the
## rewind and replay of pending inputs (Range._reconcile).

const GUESS := [7, 1.0, 2.0, 3.0, 0.5, 0.0, -0.5, 1.2, -0.1, 1, 0, 100, 1, [2, 30, 0.0],
	0.0, 0.0, [], [0, 0, 0, 0, 0, 0.0, 0], 0, [0, 0.0], [0.0, 0.0, 80.0, 0, 0.0]]


func _server(changes := {}) -> Array:
	var s := GUESS.duplicate(true)
	for i: int in changes:
		s[i] = changes[i]
	s.append(41)
	return s


func test_same_with_ack() -> void:
	check(NetPlayer.same_state(GUESS, _server()), "the server's state, its ack after it, is the guess")


func test_float_noise_is_same() -> void:
	check(NetPlayer.same_state(GUESS, _server({1: 1.0004})), "0.4 mm apart: the same")


func test_moved_is_not_same() -> void:
	check(not NetPlayer.same_state(GUESS, _server({1: 1.05})), "5 cm apart: rewound")


func test_hit_is_not_same() -> void:
	check(not NetPlayer.same_state(GUESS, _server({11: 76})), "hp lower on the server (a hit): rewound")


func test_nested_change_is_not_same() -> void:
	check(not NetPlayer.same_state(GUESS, _server({13: [2, 29, 0.0]})), "a round fewer in the magazine: rewound")
	check(not NetPlayer.same_state(GUESS, _server({16: [0.3, 1.0, 2.0, 1.5, 0, 0.6]})), "a vault on the server only: rewound")


func test_short_state_is_not_same() -> void:
	check(not NetPlayer.same_state(GUESS, GUESS.slice(0, 10)), "a cut state: rewound")
