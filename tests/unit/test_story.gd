extends TestCase
## Story missions: the first mission's file is sound and every text in it is translated; a run goes
## through its steps in order (reach, clear, hold, extract) with the radio lines at their times; a
## hold pauses while the player is away; it goes to clients and back unchanged.


func test_first_mission_data_is_sound() -> void:
	var m := StoryMission.load_mission("m1_dirah_sunset")
	check(m != null, "m1 loads")
	if m == null:
		return
	check_eq(m.problems(), PackedStringArray(), "no problems in the data")
	check_eq(m.map_name, "riyadh", "set in Riyadh")
	var kinds := []
	for s in m.steps:
		kinds.append(s["kind"])
	check_eq(kinds, ["goto", "clear", "hold", "extract"], "reach, clear, hold, extract")
	var k2 := []
	for st in StoryMission.load_mission("m2_cairo_dawn").steps:
		k2.append(st["kind"])
	check_eq(k2, ["goto", "clear", "hold", "plant", "extract"], "Cairo's: then the last charge to set")


func test_every_text_is_translated() -> void:
	for id: String in StoryMission.order():
		_translated(StoryMission.load_mission(id))


func _translated(m: StoryMission) -> void:
	var keys: Array[String] = [m.title_key]
	keys.append_array(Array(m.briefing))
	keys.append_array(Array(m.allies))
	for s in m.steps:
		keys.append(String(s["objective"]))
		for l: Dictionary in s.get("lines", []):
			keys.append(String(l["who"]))
			keys.append(String(l["say"]))
	var table := {}
	var f := FileAccess.open("res://localization/strings.csv", FileAccess.READ)
	while not f.eof_reached():
		var row := f.get_csv_line()
		if row.size() >= 3:
			table[row[0]] = [row[1], row[2]]
	var missing := []
	for k in keys:
		if not table.has(k) or String(table[k][0]).is_empty() or String(table[k][1]).is_empty():
			missing.append(k)
	check_eq(missing, [], "%s: every key has English and Arabic (%d keys)" % [m.id, keys.size()])


## The order: Riyadh at sunset, then Cairo at dawn; each is sound; the next one is the first not
## done, the last once all are.
func test_order_and_next() -> void:
	check_eq(StoryMission.order(), ["m1_dirah_sunset", "m2_cairo_dawn", "m3_jeddah_noon", "m4_damascus_dusk"], "four missions, in order: Riyadh, Cairo, Jeddah, Damascus")
	for id: String in StoryMission.order():
		var m := StoryMission.load_mission(id)
		check(m != null and m.problems().is_empty(), "%s: loads, no problems" % id)
	var m2 := StoryMission.load_mission("m2_cairo_dawn")
	check(m2.map_name == "cairo" and m2.time_name == "morning", "the second is in Cairo, at dawn")
	check_eq(StoryMission.next_id(PackedStringArray()), "m1_dirah_sunset", "nothing done: the first")
	check_eq(StoryMission.next_id(PackedStringArray(["m1_dirah_sunset"])), "m2_cairo_dawn", "the first done: the second")
	check_eq(StoryMission.next_id(PackedStringArray(["m1_dirah_sunset", "m2_cairo_dawn"])), "m3_jeddah_noon", "two done: the third")
	check_eq(StoryMission.next_id(PackedStringArray(["m1_dirah_sunset", "m2_cairo_dawn", "m3_jeddah_noon"])), "m4_damascus_dusk", "three done: the fourth")
	check_eq(StoryMission.next_id(PackedStringArray(["m1_dirah_sunset", "m2_cairo_dawn", "m3_jeddah_noon", "m4_damascus_dusk"])), "m4_damascus_dusk", "all done: the last again")


## Open to play: the first at the start; every one done and the next; all once all are done.
func test_open_missions() -> void:
	check_eq(StoryMission.open_ids(PackedStringArray()), ["m1_dirah_sunset"], "at the start: the first only")
	check_eq(StoryMission.open_ids(PackedStringArray(["m1_dirah_sunset"])), ["m1_dirah_sunset", "m2_cairo_dawn"], "the first done: it and the second")
	check_eq(StoryMission.open_ids(PackedStringArray(["m1_dirah_sunset", "m2_cairo_dawn", "m3_jeddah_noon", "m4_damascus_dusk"])), ["m1_dirah_sunset", "m2_cairo_dawn", "m3_jeddah_noon", "m4_damascus_dusk"], "all done: all")


## Companions: Hana and Yasser come along; Rashid's section holds Masmak's gate.
func test_allies_follow() -> void:
	check(not StoryMission.load_mission("m1_dirah_sunset").allies_follow, "Riyadh: Rashid's men hold the gate")
	check(StoryMission.load_mission("m2_cairo_dawn").allies_follow and StoryMission.load_mission("m3_jeddah_noon").allies_follow, "Cairo and Jeddah: Hana and Yasser come along")


func test_a_run_through_the_steps() -> void:
	var m := StoryMission.load_mission("m1_dirah_sunset")
	check_eq(m.state, StoryMission.State.BRIEFING, "starts on the briefing")
	check(not m.tick(1.0, 0.0, 0)["done"], "nothing happens during the briefing")
	m.begin()
	# Reach: far away nothing; the first line after 1 s, the second after 7 s.
	var r := m.tick(1.5, 100.0, 0)
	check(not r["done"] and (r["lines"] as Array).size() == 1, "far off: not done, the first radio line")
	r = m.tick(6.0, 50.0, 0)
	check_eq((r["lines"] as Array).size(), 1, "the second line at its time")
	r = m.tick(0.1, 3.0, 0)
	check(r["done"] and m.index == 1, "at the gate: on to clearing the square")
	# Clear: not while enemies are near.
	check(not m.tick(1.0, 20.0, 3)["done"], "three enemies left: not clear")
	check(m.tick(1.0, 20.0, 0)["done"] and m.index == 2, "none left: on to holding")
	# Hold: time counts only inside; away pauses it.
	for i in 30:
		m.tick(1.0, 5.0, 2)
	check(is_equal_approx(m.hold_left(), 30.0), "30 s held, 30 left (%.1f)" % m.hold_left())
	for i in 10:
		m.tick(1.0, 50.0, 2)
	check(is_equal_approx(m.hold_left(), 30.0), "away: the hold pauses")
	for i in 30:
		m.tick(1.0, 5.0, 2)
	check_eq(m.index, 3, "held: on to the car")
	check(not m.tick(1.0, 30.0, 0)["done"], "not at the car yet")
	check(m.tick(1.0, 2.0, 0)["done"] and m.state == StoryMission.State.WON, "in the car: won")


## Holding: away from the place while three enemies take it, the mission is lost after
## OVERRUN_TIME; coming back in time it recovers; two enemies alone never take it.
func test_overrun() -> void:
	var m := StoryMission.load_mission("m1_dirah_sunset")
	m.begin()
	m.tick(1.0, 3.0, 0)
	m.tick(1.0, 20.0, 0)
	check_eq(String(m.step()["kind"]), "hold", "on to holding")
	for i in 8:
		m.tick(1.0, 40.0, 3)
	check(m.state == StoryMission.State.PLAYING and is_equal_approx(m.overrun, 8.0), "8 s away with 3 in it: not lost yet")
	for i in 5:
		m.tick(1.0, 5.0, 3)
	check(is_equal_approx(m.overrun, 3.0), "back at it: it recovers (%.1f)" % m.overrun)
	for i in 20:
		m.tick(1.0, 40.0, 2)
	check(m.state == StoryMission.State.PLAYING, "two enemies alone never take it")
	for i in 12:
		m.tick(1.0, 40.0, 4)
	check_eq(m.state, StoryMission.State.FAILED, "away while four take it: the mission is lost")
	var copy := StoryMission.load_mission("m1_dirah_sunset")
	copy.set_from_array(m.to_array())
	check(copy.state == StoryMission.State.FAILED and copy.overrun >= StoryMission.OVERRUN_TIME, "a client sees it lost")


## Planting: only within reach and holding use; what is set stays set when let go.
func test_plant() -> void:
	var m := StoryMission.from_dict({"id": "p", "title": "t", "map": "riyadh", "xp": 10, "steps": [
		{"kind": "plant", "at": "landmark", "radius": 4, "seconds": 6, "objective": "o"},
		{"kind": "extract", "at": "extract", "radius": 6, "objective": "o"}]})
	check(m.problems().is_empty(), "a plant step is sound data")
	m.begin()
	m.tick(3.0, 10.0, 0, true)
	check(is_equal_approx(m.held, 0.0), "out of reach: nothing set")
	m.tick(3.0, 2.0, 0, false)
	check(is_equal_approx(m.held, 0.0), "in reach, not holding use: nothing set")
	m.tick(4.0, 2.0, 0, true)
	m.tick(1.0, 2.0, 0, false)
	check(is_equal_approx(m.held, 4.0) and m.index == 0, "4 s held, let go: kept (%.1f left)" % m.hold_left())
	check(m.tick(2.5, 2.0, 0, true)["done"] and m.index == 1, "the rest: set, on to the car")


func test_fail_and_to_clients() -> void:
	var m := StoryMission.load_mission("m1_dirah_sunset")
	m.begin()
	m.tick(1.0, 3.0, 0)
	m.tick(1.0, 3.0, 0)
	m.tick(4.0, 5.0, 1)
	var copy := StoryMission.load_mission("m1_dirah_sunset")
	copy.set_from_array(m.to_array())
	check(copy.index == m.index and is_equal_approx(copy.held, m.held) and copy.state == m.state, "a client gets the same step and hold")
	m.fail()
	check_eq(m.state, StoryMission.State.FAILED, "failed")
	check(not m.tick(1.0, 0.0, 0)["done"], "nothing more after failing")


func test_bad_data_is_reported() -> void:
	var m := StoryMission.from_dict({"id": "x", "title": "t", "map": "riyadh", "steps": [{"kind": "hold", "at": "a", "objective": "o"}]})
	var p := m.problems()
	check(p.size() >= 2, "a hold without seconds and no extract at the end are reported (%s)" % [p])
	check(StoryMission.from_dict({"steps": [{"kind": "fly"}]}).steps.is_empty(), "unknown step kinds are dropped")


func test_every_mission_has_a_reward_paid_once() -> void:
	var c := BalanceConfig.new()
	var ch := CharacterData.create("Hamad", CharacterData.default_appearance(), CharacterData.default_attributes(c), c, 0)
	var ids := {}
	for id: String in StoryMission.order():
		var m := StoryMission.load_mission(id)
		check(m.xp > 0, "%s: a reward (%d xp)" % [id, m.xp])
		var txn := StoryMission.reward_txn(id)
		check(txn.length() <= 80 and not ids.has(txn), "%s: its own short id (%s)" % [id, txn])
		ids[txn] = true
		check(ch.take_match_xp(txn, float(m.xp), c) >= 0, "%s: paid the first time" % id)
		var xp := ch.xp
		var lv := ch.level
		check(ch.take_match_xp(txn, float(m.xp), c) == -1 and ch.xp == xp and ch.level == lv, "%s: the same message again pays nothing" % id)
		var back := CharacterData.from_dict(JSON.parse_string(JSON.stringify(ch.to_dict())), c)
		check(back.take_match_xp(txn, float(m.xp), c) == -1, "%s: nor after a save and a load" % id)


## The fourth mission (Damascus, the caravan khan): its own data, on its own map, no charge to set.
func test_damascus_mission() -> void:
	var m := StoryMission.load_mission("m4_damascus_dusk")
	check(m != null and m.problems().is_empty(), "m4 loads, no problems")
	check_eq(m.map_name, "damascus", "set in Damascus")
	var kinds := []
	for st in m.steps:
		kinds.append(st["kind"])
	check_eq(kinds, ["goto", "clear", "hold", "extract"], "reach, clear, hold, extract")
	m.begin()
	check(not m.tick(1.0, 50.0, 0)["done"], "far from the khan: not reached")
	check(m.tick(1.0, 3.0, 0)["done"] and m.index == 1, "at the khan: on to the lane")
	m.tick(1.0, 3.0, 4)
	check(m.index == 1, "four in the lane: not cleared")
	m.tick(1.0, 3.0, 0)
	check(m.index == 2, "none left: on to holding the gate")
	m.tick(40.0, 3.0, 0)
	check(m.index == 3, "held: on to the car")
	m.tick(1.0, 3.0, 0)
	check_eq(m.state, StoryMission.State.WON, "in the car: won")
	var f := StoryMission.load_mission("m4_damascus_dusk")
	f.begin()
	f.tick(1.0, 3.0, 0)
	f.tick(1.0, 3.0, 0)
	for i in 20:
		f.tick(1.0, 90.0, 5)
	check_eq(f.state, StoryMission.State.FAILED, "away while four or more hold the khan: failed")


func test_enemies_sharpen_with_the_players_level() -> void:
	check_eq(StoryMission.enemy_skill(1), StoryMission.BASE_SKILL, "a new character meets the easy aim")
	check(StoryMission.enemy_skill(10) > StoryMission.enemy_skill(5), "a higher level, a better aim")
	check_eq(StoryMission.enemy_skill(500), StoryMission.MAX_SKILL, "never past the cap")
	check_eq(StoryMission.enemy_skill(-3), StoryMission.BASE_SKILL, "a bad level is the first")
