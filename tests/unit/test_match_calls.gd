extends TestCase
## What a match calls out as it builds to its end (MatchCalls), the last minute's double kills and
## overtime (TdmMatch), and a battle's pace by who still stands (ShrinkingZone.pace).


func _now(mine: int, theirs: int, clock: float, more := {}) -> Dictionary:
	var d := {"playing": true, "round": 1, "op": false, "clock": clock, "mine": mine, "theirs": theirs, "limit": 30}
	d.merge(more, true)
	return d


func _keys(calls: Array) -> Array:
	return calls.map(func(c: Dictionary) -> String: return c["key"])


func test_the_lead_is_called_when_it_passes() -> void:
	var c := MatchCalls.new()
	check(c.look(_now(6, 8, 300.0), 0.1).is_empty(), "joining says nothing")
	check(c.look(_now(8, 8, 299.0), 0.1).is_empty(), "level says nothing")
	check_eq(_keys(c.look(_now(9, 8, 298.0), 20.0)), ["call.lead_ours"], "through a draw to in front: said")
	check(c.look(_now(9, 10, 297.0), 1.0).is_empty(), "back again a second later: not said (LEAD_EVERY)")
	c.look(_now(10, 10, 280.0), 15.0)
	check_eq(_keys(c.look(_now(11, 10, 279.0), 1.0)), ["call.lead_ours"], "later it is")
	var early := MatchCalls.new()
	early.look(_now(0, 1, 470.0), 0.1)
	check(early.look(_now(2, 1, 460.0), 20.0).is_empty(), "nor in a match's first few kills")


func test_how_few_to_go() -> void:
	var c := MatchCalls.new()
	c.look(_now(24, 20, 200.0), 0.1)
	var said := c.look(_now(25, 20, 199.0), 0.1)
	check(_keys(said) == ["call.near_win"] and int(said[0]["args"]["n"]) == 5, "five to go for us")
	check(c.look(_now(26, 20, 198.0), 0.1).is_empty(), "four: no mark there")
	c.look(_now(26, 23, 190.0), 0.1)
	said = c.look(_now(26, 27, 189.0), 0.1)
	check("call.near_loss" in _keys(said) and int(said[-1]["args"]["n"]) == 3, "a jump past a mark says what is left (%s)" % str(said))
	check(c.look(_now(26, 27, 188.0), 0.1).is_empty(), "once each")
	var late := MatchCalls.new()
	late.look(_now(28, 20, 100.0), 0.1)
	check(not "call.near_win" in _keys(late.look(_now(28, 21, 99.0), 0.1)), "marks passed before joining are not called late")


func test_last_minute_countdown_and_overtime() -> void:
	var c := MatchCalls.new()
	c.look(_now(20, 20, 60.4, {"minute_sub": "call.double_kills"}), 0.1)
	var said := c.look(_now(20, 20, 59.9, {"minute_sub": "call.double_kills"}), 0.1)
	check(_keys(said) == ["call.last_minute"] and said[0]["sub"] == "call.double_kills" and said[0]["tone"] == MatchCalls.Tone.BIG, "the last minute, big, with what changes")
	var ticks := 0
	var clock := 12.0
	c.look(_now(20, 20, clock), 0.1)
	while clock > 0.05:
		clock -= 0.1
		for k: Dictionary in c.look(_now(20, 20, clock), 0.1):
			ticks += 1 if k["sound"] == "call_tick" else 0
	check_eq(ticks, 10, "the last ten seconds each tick once")
	check_eq(_keys(c.look(_now(20, 20, -0.01), 0.1)), ["call.overtime"], "level at the end: overtime")
	check(MatchCalls.drums(_now(20, 21, 50.0)) and not MatchCalls.drums(_now(20, 29, 50.0)), "the drums play for a close last minute, not a lost one")
	check(MatchCalls.drums(_now(27, 26, 200.0)) and not MatchCalls.drums(_now(10, 10, 200.0)), "and for the last points of a close match")


func test_a_battles_last_squads() -> void:
	var b := func(squads: int, wait: float) -> Dictionary:
		return {"playing": true, "round": 1, "op": true, "clock": 900.0, "mine": 3, "theirs": 9, "limit": 0,
			"squads": squads, "mine_up": true, "zone_wait": wait, "zone_phase": 1}
	var c := MatchCalls.new()
	c.look(b.call(12, 100.0), 0.1)
	check(c.look(b.call(11, 99.9), 0.1).is_empty(), "eleven left: nothing")
	check_eq(_keys(c.look(b.call(10, 99.8), 0.1)), ["call.squads_left"], "ten left")
	check_eq(_keys(c.look(b.call(10, 80.0), 0.1)), ["call.zone_forward"], "the wait cut by 20 s: the circle comes early")
	var said := c.look(b.call(4, 79.0), 0.1)
	check(_keys(said) == ["call.squads_left"] and int(said[0]["args"]["n"]) == 4, "a drop past five says how many are left")
	said = c.look(b.call(2, 78.0), 0.1)
	check(_keys(said) == ["call.last_two"] and said[0]["tone"] == MatchCalls.Tone.BIG, "two left: the last stand")
	check(MatchCalls.drums(b.call(2, 70.0)) and not MatchCalls.drums(b.call(3, 70.0)), "with the drums")


func test_last_minute_counts_twice_and_overtime_is_won_by_a_kill() -> void:
	var r := MatchRules.new()
	r.team_size = 1
	r.score_limit = 30
	r.warmup = 0.1
	r.time_limit = 100.0
	var m := TdmMatch.new(r)
	m.double_last = true
	m.overtime = 30.0
	m.join(1)
	m.join(2)
	m.tick(0.2)
	m.on_kill(1, 2)
	check_eq(m.scores[m.team_of(1)], 1, "a kill is a point")
	m.tick(50.0)
	m.on_kill(2, 1)
	check_eq(m.scores[m.team_of(2)], 2, "in the last minute it is two")
	m.scores = PackedInt32Array([2, 2])
	check_eq(m.tick(51.0), -1, "level at the end: play goes on")
	check(m.is_overtime() and m.phase == TdmMatch.Phase.PLAYING and m.can_damage(1, 2), "in overtime, still played")
	var seen := TdmMatch.new(r)
	seen.from_array(m.to_array())
	check(seen.is_overtime(), "and a client knows it from the clock")
	check(m.on_kill(1, 2) and m.phase == TdmMatch.Phase.RESULTS and m.winner == m.team_of(1), "the next kill wins it")
	var d := TdmMatch.new(r)
	d.overtime = 30.0
	d.join(1)
	d.join(2)
	d.tick(0.2)
	d.tick(101.0)
	check_eq(d.tick(15.0), -1, "half way through overtime")
	check(d.tick(20.0) == TdmMatch.Phase.RESULTS and d.winner == TdmMatch.DRAW, "nobody by its end: a draw")
	var plain := TdmMatch.new(r)
	plain.tick(0.2)
	check_eq(plain.tick(101.0), TdmMatch.Phase.RESULTS, "without overtime a level match ends as before")


func test_the_circle_keeps_pace_with_who_stands() -> void:
	var full := ShrinkingZone.new(Rect2(-180, -180, 360, 360), 5)
	full.pace(60, 60)
	check_near(full.clock, float(ShrinkingZone.PHASES[0][0]), "everyone standing: the whole wait")
	var thin := ShrinkingZone.new(Rect2(-180, -180, 360, 360), 5)
	thin.hold = true
	thin.pace(10, 60)
	check_near(thin.clock, float(ShrinkingZone.PHASES[0][0]), "not while people are still coming down")
	thin.hold = false
	thin.pace(10, 60)
	check_near(thin.clock, float(ShrinkingZone.PHASES[0][0]) * ShrinkingZone.WAIT_LEAST, "most gone early: the wait cut, never under its least")
	var secs := 0.0
	while thin.state != ShrinkingZone.State.DONE and secs < 3000.0:
		thin.pace(6, 60)
		thin.tick(0.25)
		secs += 0.25
	check(secs > 480.0 and secs < 900.0, "a thinned match closes in 8 to 15 minutes (%.0f s)" % secs)
	var whole := ShrinkingZone.new(Rect2(-180, -180, 360, 360), 5)
	secs = 0.0
	while whole.state != ShrinkingZone.State.DONE and secs < 3000.0:
		whole.pace(60, 60)
		whole.tick(0.25)
		secs += 0.25
	check_near(secs, 1500.0, "a full one keeps its 25 minutes", 3.0)


func test_squads_land_apart_and_follow_their_leader() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var places := PackedVector3Array()
	for x in range(-400, 401, 20):
		for z in range(-400, 401, 20):
			places.append(Vector3(x, 0.0, z))
	var taken: Array[Vector2] = []
	for i in 15:
		var over := Vector2(-400.0 + i * 55.0, 0.0)
		var at := BattleDrop.landing(rng, over, places, taken)
		check(at.distance_to(over) <= BattleDrop.REACH, "squad %d's place is in reach of its jump" % i)
		taken.append(at)
	var near := INF
	for i in taken.size():
		for k in range(i + 1, taken.size()):
			near = minf(near, taken[i].distance_to(taken[k]))
	check(near > 50.0, "fifteen squads land apart (nearest two %.0f m)" % near)
	check_eq(BattleDrop.leader([-4, 7, -1, 3]), 3, "the first player leads")
	check_eq(BattleDrop.leader([-4, -9]), -4, "else the first bot")
	check_eq(BattleDrop.leader([]), 0, "nobody up: nobody")
