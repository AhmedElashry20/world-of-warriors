extends TestCase
## Each match its own drop (the owner: "every time I land there it should be different").


func _range(seed: int) -> Node:
	var r: Node = load("res://scenes/range/range.gd").new()
	r.match_seed = seed
	return r


func test_each_match_its_own_drop() -> void:
	var a := _range(11)
	var b := _range(12)
	var a2 := _range(11)
	for k in [3, 5, 7, 13]:
		check(a.round_seed(k) != b.round_seed(k), "two matches: another plane, loot, airdrop and circle (use %d)" % k)
		check_eq(a.round_seed(k), a2.round_seed(k), "the same seed again: the same drop (use %d)" % k)
	check(a.round_seed(3) != a.round_seed(7), "in one match the plane's seed is not the loot's")
	var fixed := _range(0)
	check_eq(fixed.round_seed(7), 7, "seed 0 (the tests): the fixed layout of before, round 0")
	for r in [a, b, a2, fixed]:
		r.free()
