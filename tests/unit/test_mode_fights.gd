extends TestCase
## What keeps the modes with a place to hold a fight to the end: which flag a bot is sent to
## (FlagRun), Domination's last point, Hardpoint's next zone and double stretch, the way back for a
## side behind (TdmMatch.respawn_wait, ZoneStarts). (The bots' ways mended, ClearWays: tests/run_hp_tests.gd.)


func _dom(owners: Array) -> Domination:
	var d := Domination.new()
	for i in 3:
		d.flags[i] = [float(i - 1) * 80.0, 0.0, owners[i], 0.0]
	return d


func _nobody() -> Array:
	return [[0, 0], [0, 0], [0, 0]]


func test_flags_are_shared_out() -> void:
	var d := _dom([-1, -1, -1])
	check_eq(FlagRun.choose(d, 0, Vector2(-100, 0), _nobody(), _nobody(), -1, false), 0, "the nearest first")
	check_eq(FlagRun.choose(d, 0, Vector2(-50, 0), [[2, 0], [0, 0], [0, 0]], _nobody(), -1, false), 1, "two on their way there: the next one")
	check_eq(FlagRun.choose(d, 0, Vector2(2, 1), [[0, 0], [3, 0], [0, 0]], _nobody(), 0, false), 1, "standing at one not taken yet: that one")


func test_a_bot_half_way_keeps_its_flag() -> void:
	var d := _dom([-1, -1, 0])
	for x: float in [-41.0, -39.0, -42.0, -38.0]:
		check_eq(FlagRun.choose(d, 0, Vector2(x, 0), _nobody(), _nobody(), 0, false), 0, "kept at %.0f" % x)


func test_ones_own_flag_is_gone_back_to_for_an_enemy() -> void:
	var d := _dom([0, 0, 1])
	check_eq(FlagRun.choose(d, 0, Vector2(-20, 0), _nobody(), _nobody(), -1, false), 2, "quiet ones of its own: the enemy's flag")
	check_eq(FlagRun.choose(d, 0, Vector2(-20, 0), _nobody(), [[0, 0], [0, 1], [0, 0]], -1, false), 1, "an enemy at one of them: back to it")


func test_the_last_point_waits_for_two_flags() -> void:
	var d := _dom([0, -1, 1])
	var got := d.closing(PackedInt32Array([1, 1]), PackedInt32Array([149, 100]), 150)
	check(got[0] == 0 and got[1] == 1, "149 with one flag: held there; the other side earns on")
	d.flags[1][2] = 0
	got = d.closing(PackedInt32Array([1, 0]), PackedInt32Array([149, 100]), 150)
	check_eq(got[0], 1, "with two it ends")


func test_flags_stand_along_the_line_between_the_sides() -> void:
	var at := Domination.line(Vector2(10, 10), Vector2(-90, 10), Vector2(110, 10), 80.0)
	check(at[0].is_equal_approx(Vector2(-70, 10)) and at[1].is_equal_approx(Vector2(10, 10)) and at[2].is_equal_approx(Vector2(90, 10)), "one by each side, one between (%s)" % str(at))


func test_the_next_zone_is_nearer_the_side_behind() -> void:
	var h := Hardpoint.new()
	h.places.assign([Vector2.ZERO, Vector2(50, 0), Vector2(-50, 0), Vector2(0, 60)])
	h.index = 0
	h.choose_next(Vector2(-90, 0))
	check(h.next_position() == Vector2(-50, 0), "the one by them (%s)" % str(h.next_position()))
	check_eq(h.places.size(), 4, "none lost")


func test_double_in_the_last_stretch_and_the_way_back() -> void:
	var m := TdmMatch.new()
	m.rules.team_size = 4
	m.rules.score_limit = 150
	m.stretch_from = 0.66
	m.phase = TdmMatch.Phase.PLAYING
	m.scores = PackedInt32Array([98, 40])
	check(not m.in_stretch(), "98 of 150: not yet")
	check(m.respawn_wait(1) < m.respawn_wait(0), "the side behind is back sooner (%.1f, %.1f s)" % [m.respawn_wait(1), m.respawn_wait(0)])
	m.scores = PackedInt32Array([99, 90])
	check(m.in_stretch(), "99: the last third")
	check_eq(m.respawn_wait(1), m.respawn_wait(0), "close: alike")


func test_starts_are_weighed_by_the_walk_to_the_zone() -> void:
	var z := ZoneStarts.new()
	var at := Vector2.ZERO
	var round_about := Vector3(60, 0, 0)
	var straight := Vector3(-70, 0, 0)
	var way := func(from: Vector3, to: Vector3) -> Array:
		return [Vector3(60, 0, 150), to] if from.x > 0.0 else [to]
	for i in 3:
		z.step(at, [round_about, straight], way)
	check(z.score(at, straight, 60.0) > z.score(at, round_about, 60.0), "70 m of street before 60 m through a wall")
	check(z.score(at, straight, 60.0) > z.score(at, straight, 20.0), "not beside an enemy")
	check(z.close_to(at, PackedVector3Array([Vector3(50, 0, 5), Vector3(5, 0, 0), Vector3(200, 0, 0)])).is_empty(), "a street point not walked yet is not used")
	for i in 3:
		z.step(at, [], func(_from: Vector3, to: Vector3) -> Array: return [to])
	check_eq(z.close_to(at, PackedVector3Array()).size(), 1, "the one 50 m off is, the one in the zone and the far one are not")


func test_the_next_case_waits_nearer_the_side_behind() -> void:
	var c := CaseRun.new(Vector2.ZERO, Vector2(-100, 0), Vector2(100, 0))
	check(c.next_start(Vector2.ZERO, PackedInt32Array([1, 1])) == Vector2.ZERO, "level: at the landmark")
	check(is_equal_approx(c.next_start(Vector2.ZERO, PackedInt32Array([2, 1])).x, 15.0), "one behind: a little towards their home")
	check(is_equal_approx(c.next_start(Vector2.ZERO, PackedInt32Array([0, 4])).x, -45.0), "never half way")


func test_a_far_home_is_brought_in() -> void:
	var at := Vector3.ZERO
	var homes := CaseRun.fair_homes(at, [Vector3(-60, 0, 0), Vector3(-60, 0, 190)], [Vector3(100, 0, 0)])
	check(homes[0].is_equal_approx(Vector2(-60, 40)), "along its way, as far as the other's (%s)" % str(homes[0]))
	check(homes[1].is_equal_approx(Vector2(100, 0)), "the near one stays")
	homes = CaseRun.fair_homes(at, [Vector3(-120, 0, 0)], [Vector3(100, 0, 0)])
	check(homes[0].is_equal_approx(Vector2(-120, 0)), "a little further is fair")


func test_the_last_run_holds_the_time() -> void:
	var m := TdmMatch.new()
	m.phase = TdmMatch.Phase.PLAYING
	m.overtime = 120.0
	m.clock = 0.1
	m.scores = PackedInt32Array([2, 3])
	var c := CaseRun.new(Vector2.ZERO, Vector2(-100, 0), Vector2(100, 0))
	check(not c.holds_time(0, m.scores), "lying on the ground: no")
	c.holder = 7
	check(c.holds_time(0, m.scores) and not c.holds_time(1, m.scores), "carried for the side one behind only")
	check(not c.holds_time(0, PackedInt32Array([1, 3])), "nor two behind")
	m.last_run = true
	m.tick(0.2)
	check(m.is_overtime(), "play goes on")
	m.last_run = false
	m.tick(0.2)
	check(m.phase == TdmMatch.Phase.RESULTS and m.winner == 1, "dropped: over")


func test_the_case_near_a_home_is_called() -> void:
	var calls := MatchCalls.new()
	var now := {"playing": true, "round": 1, "op": false, "clock": 200.0, "mine": 1, "theirs": 1, "limit": 5, "case_near": -1}
	calls.look(now.duplicate(), 0.1)
	now["case_near"] = 1
	var said := calls.look(now.duplicate(), 0.1)
	check(said.size() == 1 and said[0]["key"] == "call.case_near_theirs", "by theirs")
	check(calls.look(now.duplicate(), 0.1).is_empty(), "once")
	now["case_near"] = -1
	now["clock"] = 0.05
	calls.look(now.duplicate(), 0.1)
	now.merge({"clock": -0.001, "theirs": 1, "mine": 1}, true)
	check_eq(calls.look(now.duplicate(), 0.1)[0]["key"], "call.overtime", "level at the end: overtime")
	var last := MatchCalls.new()
	now.merge({"clock": 0.05, "mine": 1, "theirs": 2}, true)
	last.look(now.duplicate(), 0.1)
	now.merge({"clock": -0.001, "last_run": true}, true)
	check_eq(last.look(now.duplicate(), 0.1)[0]["key"], "call.last_run", "one behind with the case in hand: the last run")


func test_the_wars_chapters_differ() -> void:
	check_eq(WarRules.limit(1), 100, "the first is short")
	check_eq(WarRules.limit(5), 200, "the last is long")
	check_eq(WarRules.extra(4, false), [0, 1] as Array[int], "the counter-attack: one more of them")
	check_eq(WarRules.extra(1, false), [0, 0] as Array[int], "the first: alike ...")
	check_eq(WarRules.extra(1, true), [1, 0] as Array[int], "... till help arrives")
	check(WarRules.legion_wait(3, 100.0, WarRules.SHIELD) > WarRules.legion_wait(3, 100.0, WarRules.LEGION), "supplies cut: they come back slowly")
	check(WarRules.legion_wait(1, 100.0, WarRules.SHIELD) < 0.0, "elsewhere as in any match")
	var a := 300.0 - WarRules.legion_wait(4, 300.0, 0)
	var b := 291.0 - WarRules.legion_wait(4, 291.0, 0)
	check(absf(fposmod(a, WarRules.WAVE)) < 0.01 and absf(fposmod(b, WarRules.WAVE)) < 0.01, "fallen at any time they come back on the wave")
	check(WarRules.legion_wait(4, 0.5, 0) >= WarRules.WAVE_LEAST, "never at once")


func test_extra_bots() -> void:
	var m := TdmMatch.new()
	m.rules.team_size = 4
	m.extra = [0, 2]
	m.balance_bots(-1)
	check(m._count(0) == 4 and m._count(1) == 6, "two more of theirs (%d, %d)" % [m._count(0), m._count(1)])
	m.extra = [0, 0]
	m.balance_bots(-20)
	check_eq(m._count(1), 4, "and away again")


func test_what_a_chapter_says() -> void:
	var c := MatchCalls.new()
	var now := {"playing": true, "round": 1, "op": false, "clock": 470.0, "mine": 0, "theirs": 0, "limit": 150, "war": 3, "holder": -1, "wave": 5.0}
	c.look(now.duplicate(), 0.1)
	now["holder"] = 0
	check(c.look(now.duplicate(), 7.0)[0]["key"] == "call.war_3", "its rule first")
	check(c.look(now.duplicate(), 1.0)[0]["key"] == "call.war_cut", "then the supplies cut")
	now["holder"] = 1
	check(c.look(now.duplicate(), 2.0).is_empty(), "not back and forth every second")
	check(c.look(now.duplicate(), 20.0)[0]["key"] == "call.war_fed", "later: through again")
