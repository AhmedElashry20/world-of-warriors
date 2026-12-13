extends TestCase
## The ping box (HudPing): its colour level and bars for a round trip, and a dash with no link.


func test_ping_levels() -> void:
	check_eq(HudPing.level(-1), 0, "no link (against bots on the phone): no level")
	check_eq(HudPing.level(35), 1, "under 60 ms: good (green)")
	check_eq(HudPing.level(60), 2, "60 ms: fair (yellow)")
	check_eq(HudPing.level(120), 2, "120 ms: still fair")
	check_eq(HudPing.level(121), 3, "over 120 ms: bad (red)")
	check_eq(HudPing.bars(-1), 0, "no bars lit offline")
	check_eq(HudPing.bars(20), 4, "all four bars when good")
	check_eq(HudPing.bars(90), 3, "three when fair")
	check_eq(HudPing.bars(200), 2, "two when bad")
	check_eq(HudPing.bars(400), 1, "one when very poor")
	check(HudPing.level_color(1) != HudPing.level_color(2) and HudPing.level_color(2) != HudPing.level_color(3), "three colours")



func test_ping_reads_the_link() -> void:
	var p := HudPing.new()
	p.fake_ms = -1
	p._read()
	check_eq(p._ms, -1, "offline: no number (a dash)")
	p.fake_ms = 48
	p._read()
	check_eq(p._ms, 48, "a round trip read")
	p.free()
