extends TestCase
const ALL := ["m1_dirah_sunset", "m2_cairo_dawn", "m3_jeddah_noon", "m4_damascus_dusk", "m5_baghdad_night", "m6_tripoli_morning", "m7_algiers_rain", "m8_riyadh_tower", "m9_beirut_noon", "m10_khartoum_sunset", "m11_amman_rain", "m12_deira_night", "m13_olaya_morning", "m14_hamra_noon", "m15_abudhabi_sunset", "m16_dubai_rain"]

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
		if s.has("lost"):
			keys.append(String(s["lost"]))
		if s.has("escort"):
			keys.append(String(s["escort"]["lost"]))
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
	check_eq(StoryMission.order(), ALL, "sixteen missions, in order: Riyadh, Cairo, Jeddah, Damascus, Baghdad, Tripoli, Algiers, Riyadh, then Beirut, Khartoum, Amman, Deira, then Al-Olaya, Al-Hamra, Abu Dhabi, Dubai")
	for id: String in StoryMission.order():
		var m := StoryMission.load_mission(id)
		check(m != null and m.problems().is_empty(), "%s: loads, no problems" % id)
	var m2 := StoryMission.load_mission("m2_cairo_dawn")
	check(m2.map_name == "cairo" and m2.time_name == "morning", "the second is in Cairo, at dawn")
	check_eq(StoryMission.next_id(PackedStringArray()), "m1_dirah_sunset", "nothing done: the first")
	check_eq(StoryMission.next_id(PackedStringArray(["m1_dirah_sunset"])), "m2_cairo_dawn", "the first done: the second")
	check_eq(StoryMission.next_id(PackedStringArray(["m1_dirah_sunset", "m2_cairo_dawn"])), "m3_jeddah_noon", "two done: the third")
	check_eq(StoryMission.next_id(PackedStringArray(["m1_dirah_sunset", "m2_cairo_dawn", "m3_jeddah_noon"])), "m4_damascus_dusk", "three done: the fourth")
	check_eq(StoryMission.next_id(PackedStringArray(["m1_dirah_sunset", "m2_cairo_dawn", "m3_jeddah_noon", "m4_damascus_dusk"])), "m5_baghdad_night", "four done: the fifth (Chapter 2)")
	check_eq(StoryMission.next_id(PackedStringArray(ALL)), "m16_dubai_rain", "all done: the last again")


## Open to play: the first at the start; every one done and the next; all once all are done.
func test_open_missions() -> void:
	check_eq(StoryMission.open_ids(PackedStringArray()), ["m1_dirah_sunset"], "at the start: the first only")
	check_eq(StoryMission.open_ids(PackedStringArray(["m1_dirah_sunset"])), ["m1_dirah_sunset", "m2_cairo_dawn"], "the first done: it and the second")
	check_eq(StoryMission.open_ids(PackedStringArray(["m1_dirah_sunset", "m2_cairo_dawn", "m3_jeddah_noon", "m4_damascus_dusk"])), ["m1_dirah_sunset", "m2_cairo_dawn", "m3_jeddah_noon", "m4_damascus_dusk", "m5_baghdad_night"], "Chapter 1 done: it and the first of Chapter 2")
	check_eq(StoryMission.open_ids(PackedStringArray(ALL)), ALL, "all done: all")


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


## After the last mission there is no "next": the end screen offers the menu, not the last again
## (and a lost mission offers itself again).
func test_end_screen_after_the_last_mission() -> void:
	check_eq(StoryMission.next_after("m1_dirah_sunset"), "m2_cairo_dawn", "after the first: the second")
	check_eq(StoryMission.next_after("m3_jeddah_noon"), "m4_damascus_dusk", "after the third: the fourth")
	check_eq(StoryMission.next_after("m4_damascus_dusk"), "m5_baghdad_night", "after the fourth: Chapter 2's first")
	check_eq(StoryMission.next_after("m8_riyadh_tower"), "m9_beirut_noon", "after the eighth: Chapter 3's first")
	check_eq(StoryMission.next_after("m12_deira_night"), "m13_olaya_morning", "after Deira: Chapter 4's first")
	check_eq(StoryMission.next_after("m16_dubai_rain"), "", "after the last: none")
	check_eq(StoryMission.next_after("nonsense"), "", "an unknown id: none")
	var last := StoryMission.order().back() as String
	var won := StoryMission.end_plan(last, false)
	check(String(won["play"]).is_empty() and String(won["key"]).is_empty(), "the last won: no mission to play next, not itself again")
	check_eq(won["head"], "story.campaign_complete", "the last won: the heading says the campaign is complete")
	var first := StoryMission.end_plan("m1_dirah_sunset", false)
	check(first["play"] == "m2_cairo_dawn" and first["key"] == "story.next", "the first won: next mission is the second")
	var lost := StoryMission.end_plan(last, true)
	check(lost["play"] == last and lost["key"] == "story.retry", "the last lost: try again plays it")
	var table := {}
	var f := FileAccess.open("res://localization/strings.csv", FileAccess.READ)
	while not f.eof_reached():
		var row := f.get_csv_line()
		if row.size() >= 3:
			table[row[0]] = [row[1], row[2]]
	var m4end := StoryMission.end_plan("m4_damascus_dusk", false)
	check(m4end["play"] == "m5_baghdad_night" and m4end["key"] == "story.next" and m4end["head"] == "story.chapter_done.1", "the fourth won: Chapter 1 is done, and the next mission is offered")
	check_eq(StoryMission.end_plan("m6_tripoli_morning", false)["head"], "story.won", "inside a chapter: the plain heading")
	var m8end := StoryMission.end_plan("m8_riyadh_tower", false)
	check(m8end["play"] == "m9_beirut_noon" and m8end["head"] == "story.chapter_done.2", "the eighth won: Chapter 2 is done, and Chapter 3 is offered")
	check_eq(StoryMission.end_plan("m12_deira_night", false)["head"], "story.chapter_done.3", "the twelfth won: Chapter 3 is done, and Chapter 4 is offered")
	check_eq(StoryMission.end_plan("m16_dubai_rain", false)["head"], "story.campaign_complete", "the sixteenth won: the campaign is complete")
	for k: String in ["story.campaign_complete", "story.resume", "story.start_over", "story.chapter_done.1", "story.chapter_name.1", "story.chapter_name.2", "story.chapter_short.1", "story.chapter_short.2", "story.chapter_done.2", "story.chapter_name.3", "story.chapter_short.3", "story.chapter_done.3", "story.chapter_name.4", "story.chapter_short.4", "story.who.jaber", "story.time_left", "story.unseen", "story.lost_spotted", "story.lost_time", "story.search_count", "story.card_time.rain", "story.card_time.night_rain"]:
		check(table.has(k) and not String(table[k][0]).is_empty() and not String(table[k][1]).is_empty(), "%s: English and Arabic" % k)


## Checkpoints: signed by the server for a character and a mission; any change, another
## character, another mission or a step it did not issue is refused.
func test_checkpoints_are_signed_and_checked() -> void:
	var m := StoryMission.load_mission("m2_cairo_dawn")
	var key := PackedByteArray([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16])
	var cp := StoryCheckpoint.issue(key, "char-a", m, 2, {"hp": 63.4, "armor": 40.0, "armor_level": 2})
	check(StoryCheckpoint.verify(key, "char-a", cp, m), "a checkpoint the server issued is accepted")
	check(cp["s"] == 2 and cp["hp"] == 63 and cp["ar"] == 40 and cp["al"] == 2, "it holds the step and what was carried")
	var again: Variant = JSON.parse_string(JSON.stringify(cp))
	check(StoryCheckpoint.verify(key, "char-a", again, m), "and after a save as JSON (numbers come back as floats)")
	check(not StoryCheckpoint.verify(key, "char-b", cp, m), "another character's: refused")
	check(not StoryCheckpoint.verify(PackedByteArray([9, 9, 9, 9]), "char-a", cp, m), "another server's key: refused")
	check(not StoryCheckpoint.verify(key, "char-a", cp, StoryMission.load_mission("m1_dirah_sunset")), "another mission: refused")
	var skip := cp.duplicate()
	skip["s"] = m.steps.size() - 1
	check(not StoryCheckpoint.verify(key, "char-a", skip, m), "the step edited to the last: refused")
	var healed := cp.duplicate()
	healed["hp"] = 100
	check(not StoryCheckpoint.verify(key, "char-a", healed, m), "health edited: refused")
	var armed := cp.duplicate()
	armed["ar"] = 500
	check(not StoryCheckpoint.verify(key, "char-a", armed, m), "armour edited: refused")
	var forged := {"m": m.id, "s": 3, "n": m.steps.size(), "hp": 100, "ar": 0, "al": 0, "sig": "0".repeat(64)}
	check(not StoryCheckpoint.verify(key, "char-a", forged, m), "one made up with a wrong signature: refused")
	check(not StoryCheckpoint.verify(key, "char-a", {}, m) and not StoryCheckpoint.verify(key, "char-a", "x", m) and not StoryCheckpoint.verify(key, "", cp, m), "empty, wrong type, no character: refused")
	# Steps that cannot be resumed from, even signed: the first (that is just starting), and past the end.
	check(not StoryCheckpoint.verify(key, "char-a", StoryCheckpoint.issue(key, "char-a", m, 0, {}), m), "step 0 is not a checkpoint")
	check(not StoryCheckpoint.verify(key, "char-a", StoryCheckpoint.issue(key, "char-a", m, m.steps.size(), {}), m), "a step past the end: refused")
	# A mission whose steps changed does not honour an old token.
	var longer := StoryMission.load_mission("m2_cairo_dawn")
	longer.steps.append(longer.steps.back())
	check(not StoryCheckpoint.verify(key, "char-a", cp, longer), "the mission changed since: refused")
	check_eq(StoryCheckpoint.carry_of(StoryCheckpoint.issue(key, "char-a", m, 1, {"hp": 4.0})), {"hp": 50.0, "armor": 0.0, "armor_level": 0}, "a resumed player has at least %d hp" % int(StoryCheckpoint.MIN_HP))


## Kept with the character through a save and a load; what is not a checkpoint is dropped.
func test_checkpoint_saved_with_the_character() -> void:
	var c := BalanceConfig.new()
	var ch := CharacterData.create("Hamad", CharacterData.default_appearance(), CharacterData.default_attributes(c), c, 0)
	var m := StoryMission.load_mission("m1_dirah_sunset")
	var key := PackedByteArray([7, 7, 7, 7])
	ch.story_checkpoints[m.id] = StoryCheckpoint.issue(key, ch.id, m, 2, {"hp": 80.0})
	var back := CharacterData.from_dict(JSON.parse_string(JSON.stringify(ch.to_dict())), c)
	check(back.story_checkpoints.has(m.id) and StoryCheckpoint.verify(key, back.id, back.story_checkpoints[m.id], m), "the checkpoint survives a save and a load, still valid")
	var d := ch.to_dict()
	d["story_checkpoints"] = {m.id: {"m": m.id, "s": "two"}, "x": 5}
	check(CharacterData.from_dict(d, c).story_checkpoints.is_empty(), "junk in a save is dropped")
	var old := ch.to_dict()
	old.erase("story_checkpoints")
	check(CharacterData.from_dict(old, c).story_checkpoints.is_empty(), "a save from before has none")
	# A mission's begin(at) starts from that step.
	var run := StoryMission.load_mission("m1_dirah_sunset")
	run.begin(2)
	check(run.index == 2 and run.state == StoryMission.State.PLAYING and run.held == 0.0, "begin(2) starts at the third step")


## A second way to lose, from the data: the ally a step has to keep alive falls.
func test_escort_ally_falling_loses_the_mission() -> void:
	var m := StoryMission.load_mission("m2_cairo_dawn")
	check(m.problems().is_empty(), "m2 with its escort step has no problems")
	check(m.escort_ally() == -1, "the first step has no escort")
	m.begin()
	m.tick(0.1, 0.0, 0, false, true)
	check(m.state == StoryMission.State.PLAYING, "an ally falling in a step with no escort loses nothing")
	m = StoryMission.load_mission("m2_cairo_dawn")
	m.begin(2)
	check(m.escort_ally() == 0, "the hold step escorts Hana (ally 0)")
	var r := m.tick(0.1, 0.0, 0, false, false)
	check(m.state == StoryMission.State.PLAYING and not r["done"], "she stands: still playing")
	m.tick(0.1, 0.0, 0, false, true)
	check(m.state == StoryMission.State.FAILED and m.fail_key == "story.m2.escort_lost", "she falls: lost, and the reason is hers")
	var seen := StoryMission.new()
	seen.set_from_array(m.to_array())
	check(seen.state == StoryMission.State.FAILED and seen.fail_key == "story.m2.escort_lost", "the client is told why")
	check_eq(StoryMission.end_plan(m.id, true, m.fail_key)["head"], "story.m2.escort_lost", "the end screen gives that reason")
	check_eq(StoryMission.end_plan(m.id, true)["head"], "story.failed_overrun", "overrun keeps its own heading")
	var bad := StoryMission.load_mission("m2_cairo_dawn")
	bad.steps[2]["escort"] = {"ally": 5, "lost": "x"}
	check(not bad.problems().is_empty(), "an escort naming an ally the mission does not have is reported")
	var table := {}
	var f := FileAccess.open("res://localization/strings.csv", FileAccess.READ)
	while not f.eof_reached():
		var row := f.get_csv_line()
		if row.size() >= 3:
			table[row[0]] = [row[1], row[2]]
	for id: String in StoryMission.order():
		var mm := StoryMission.load_mission(id)
		for st: Dictionary in mm.steps:
			if st.has("escort"):
				var k := String(st["escort"]["lost"])
				check(table.has(k) and not String(table[k][0]).is_empty() and not String(table[k][1]).is_empty(), "%s: %s has English and Arabic" % [id, k])


func _search_mission(count := 3) -> StoryMission:
	return StoryMission.from_dict({"id": "s", "title": "t", "map": "riyadh", "xp": 10, "steps": [
		{"kind": "search", "at": "landmark", "radius": 60, "count": count, "objective": "o"},
		{"kind": "extract", "at": "extract", "radius": 6, "objective": "o"}]})


## The new "search" step: points collected in any order, once each; done with the last; the
## client sees what was found; a step begun again starts over.
func test_search_step() -> void:
	var m := _search_mission()
	check(m.problems().is_empty(), "a search step is sound data")
	check("search" in StoryMission.KINDS and "rescue" in StoryMission.KINDS, "both new kinds are in KINDS")
	check(not m.mark_found(0), "nothing is found before the mission begins")
	m.begin()
	check_eq(m.found_count(), 0, "none found at first")
	check(not m.tick(1.0, 0.0, 0)["done"], "standing at the place does nothing: it is the points that count")
	check(m.mark_found(2) and not m.mark_found(2), "a point is found once (any order)")
	check(not m.mark_found(3) and not m.mark_found(-1), "a point the step does not have is refused")
	check_eq(m.found_count(), 1, "one of three")
	var seen := StoryMission.from_dict({"id": "s", "title": "t", "map": "riyadh", "xp": 10, "steps": m.steps})
	seen.set_from_array(m.to_array())
	check(seen.found == m.found and seen.found_count() == 1, "the client is told what was found")
	check(m.mark_found(0) and not m.tick(0.1, 0.0, 0)["done"], "two of three: not done")
	check(m.mark_found(1), "the third")
	check(m.tick(0.1, 99.0, 0)["done"] and m.index == 1, "all found: on, wherever the player stands")
	check_eq(m.found, 0, "and the next step starts with none")
	# A step entered again (a resumed checkpoint) starts over: progress is not in the signed token.
	var again := _search_mission()
	again.begin()
	again.mark_found(0)
	var restart := _search_mission()
	restart.begin(0)
	check_eq(restart.found, 0, "a mission resumed at a search step starts the search over")
	var bad := StoryMission.from_dict({"id": "s", "title": "t", "map": "riyadh", "xp": 10, "steps": [
		{"kind": "search", "at": "landmark", "radius": 60, "count": 0, "objective": "o"},
		{"kind": "search", "at": "landmark", "radius": 5, "count": 3, "objective": "o"},
		{"kind": "search", "at": "landmark", "radius": 60, "count": 99, "objective": "o"},
		{"kind": "extract", "at": "extract", "radius": 6, "objective": "o"}]})
	check_eq(bad.problems().size(), 3, "a search with no count, a tiny radius or too many points is reported (%s)" % [bad.problems()])
	var wild := StoryMission.new()
	wild.set_from_array([1, 0, 0.0, 0.0, "", 1e12])
	check(wild.found >= 0 and wild.found < (1 << StoryMission.SEARCH_MAX), "a wild found mask from the network is clamped")


## The "rescue" step: the captive's guards down and the player at it; the captive is shielded
## until then, and the mission knows who it is.
func test_rescue_step() -> void:
	var m := StoryMission.load_mission("m7_algiers_rain")
	check(m != null and m.problems().is_empty(), "m7 loads, no problems")
	check_eq(m.map_name, "algiers", "set in Algiers")
	check_eq(m.captive(), 1, "from the start, Munir (ally 1) is the captive")
	m.begin()
	check(not m.tick(1.0, 50.0, 0)["done"], "far from the compound: not reached")
	check(m.tick(1.0, 3.0, 0)["done"] and m.index == 1, "at the compound: on to the rescue")
	check_eq(String(m.step()["kind"]), "rescue", "the rescue step")
	check(not m.tick(1.0, 3.0, 2)["done"], "at him with two guards left: not freed")
	check(not m.tick(1.0, 40.0, 0)["done"], "the guards down but the player far: not freed")
	check_eq(m.captive(), 1, "still held")
	check(m.tick(1.0, 3.0, 0)["done"] and m.index == 2, "guards down and at him: freed, on to holding")
	check_eq(m.captive(), -1, "no longer a captive")
	check_eq(m.escort_ally(), 1, "and now Munir is the one to keep alive")
	m.tick(0.1, 0.0, 0, false, true)
	check(m.state == StoryMission.State.FAILED and m.fail_key == "story.m7.escort_lost", "Munir falling loses the mission, with his reason")
	var bad := StoryMission.load_mission("m7_algiers_rain")
	bad.steps[1]["ally"] = 7
	check(not bad.problems().is_empty(), "a rescue naming an ally the mission does not have is reported")
	var r := StoryMission.load_mission("m7_algiers_rain")
	r.begin(2)
	check_eq(r.captive(), -1, "resumed after the rescue: Munir is with the player")


## Chapter 2: four missions on maps the first chapter did not use, each in its own light, with
## the reward rising, the last one the climax; all sound data with every text translated.
func test_chapter_two() -> void:
	var maps := {}
	var times := {}
	var last_xp := 250
	for id: String in ALL.slice(4, 8):
		var m := StoryMission.load_mission(id)
		check(m != null and m.problems().is_empty(), "%s: loads, no problems" % id)
		check_eq(m.chapter, 2, "%s: Chapter 2" % id)
		check(m.xp > last_xp, "%s: pays more than the one before (%d)" % [id, m.xp])
		last_xp = m.xp
		check(not maps.has(m.map_name), "%s: its own map (%s)" % [id, m.map_name])
		maps[m.map_name] = true
		check(m.time_name in TimeOfDay.NAMES and not times.has(m.time_name), "%s: its own light (%s)" % [id, m.time_name])
		times[m.time_name] = true
	for id: String in ALL.slice(0, 4):
		check_eq(StoryMission.chapter_of(id), 1, "%s: Chapter 1" % id)
		check(not maps.has(StoryMission.load_mission(id).map_name), "%s: Chapter 2 does not return to its map" % id)
	var kinds := {}
	for id: String in ALL.slice(4, 8):
		var ks := []
		for st in StoryMission.load_mission(id).steps:
			ks.append(st["kind"])
		kinds[id] = ks
	check_eq(kinds["m5_baghdad_night"], ["goto", "search", "clear", "extract"], "Baghdad: search the lanes, then the guards")
	check_eq(kinds["m6_tripoli_morning"], ["goto", "search", "plant", "hold", "extract"], "Tripoli: find the crates, beacon, hold")
	check_eq(kinds["m7_algiers_rain"], ["goto", "rescue", "hold", "extract"], "Algiers: free Munir, keep him alive")
	check_eq(kinds["m8_riyadh_tower"], ["goto", "search", "clear", "plant", "hold", "extract"], "Riyadh: the climax uses everything")
	var beacon := StoryMission.load_mission("m6_tripoli_morning").steps[2]
	check(beacon["kind"] == "plant" and beacon["blast"] == false, "Tripoli's plant is a beacon: nothing goes up at the end")
	check(StoryMission.load_mission("m8_riyadh_tower").steps[3].get("blast", true) == true, "Riyadh's charge does go up")
	# Only one new voice: Munir.
	var who := {}
	for id: String in ALL.slice(4, 8):
		for st in StoryMission.load_mission(id).steps:
			for l: Dictionary in st.get("lines", []):
				who[String(l["who"])] = true
	var known := ["story.who.salem", "story.who.rashid", "story.who.hana", "story.who.yasser", "story.who.munir"]
	var extra := []
	for w: String in who.keys():
		if not w in known:
			extra.append(w)
	check_eq(extra, [], "Chapter 2's radio is Salem, Rashid, Hana, Yasser and the one new voice, Munir")
	check(who.has("story.who.munir"), "Munir speaks")


## Chapter 3 ("the unpaid"): four missions on four more maps, each its own light, rising in pay and
## tier, with one new voice (Colonel Jaber); the stealth and the time limit are used.
func test_chapter_three() -> void:
	var used := {}
	for id: String in ALL.slice(0, 8):
		used[StoryMission.load_mission(id).map_name] = true
	var times := {}
	var last_xp := 400
	var last_tier := 7
	for id: String in ALL.slice(8, 12):
		var m := StoryMission.load_mission(id)
		check(m != null and m.problems().is_empty(), "%s: loads, no problems (%s)" % [id, m.problems() if m else "none"])
		check_eq(m.chapter, 3, "%s: Chapter 3" % id)
		check(m.xp > last_xp, "%s: pays more than the one before (%d)" % [id, m.xp])
		check_eq(m.tier, last_tier + 1, "%s: the next tier" % id)
		last_xp = m.xp
		last_tier = m.tier
		check(not used.has(m.map_name) and CityMap.load_data(m.map_name).size() > 0, "%s: a map no mission used yet (%s)" % [id, m.map_name])
		used[m.map_name] = true
		check(m.time_name in TimeOfDay.NAMES and not times.has(m.time_name), "%s: its own light (%s)" % [id, m.time_name])
		times[m.time_name] = true
		check_eq(m.briefing.size(), 3, "%s: three briefing lines" % id)
		check_eq(m.allies_follow, true, "%s: the allies come along" % id)
		for st: Dictionary in m.steps:
			check(not (st.get("lines", []) as Array).is_empty(), "%s: %s has radio lines" % [id, st["kind"]])
	var kinds := {}
	for id: String in ALL.slice(8, 12):
		var ks := []
		for st in StoryMission.load_mission(id).steps:
			ks.append(st["kind"])
		kinds[id] = ks
	check_eq(kinds["m9_beirut_noon"], ["goto", "clear", "search", "extract"], "Beirut: clear the house, then the ledgers against the fire")
	check_eq(kinds["m10_khartoum_sunset"], ["goto", "rescue", "hold", "extract"], "Khartoum: free Rashid, hold, run")
	check_eq(kinds["m11_amman_rain"], ["goto", "goto", "plant", "hold", "extract"], "Amman: sneak in, tracker, hold")
	check_eq(kinds["m12_deira_night"], ["goto", "search", "clear", "plant", "hold", "extract"], "Deira: the climax")
	# The new mechanics are in play.
	var timed := []
	var stealth := []
	for id: String in ALL.slice(8, 12):
		for st in StoryMission.load_mission(id).steps:
			if st.has("limit"):
				timed.append(id)
			if st.get("unseen", false):
				stealth.append(id)
	check_eq(timed, ["m9_beirut_noon", "m10_khartoum_sunset", "m12_deira_night"], "time limits: Beirut's search, Khartoum's run, Deira's charge")
	check_eq(stealth, ["m11_amman_rain", "m12_deira_night"], "stealth: Amman's way in and Deira's yard (rain and night, when sentries see least)")
	# Voices: the old ones and Jaber.
	var who := {}
	for id: String in ALL.slice(8, 12):
		for st in StoryMission.load_mission(id).steps:
			for l: Dictionary in st.get("lines", []):
				who[String(l["who"])] = true
	var known := ["story.who.salem", "story.who.rashid", "story.who.hana", "story.who.yasser", "story.who.munir", "story.who.jaber"]
	var extra := []
	for w: String in who.keys():
		if not w in known:
			extra.append(w)
	check_eq(extra, [], "Chapter 3's radio has only Jaber as a new voice")
	check(who.has("story.who.jaber"), "Jaber speaks")
	check(not StoryMission.load_mission("m12_deira_night").steps.is_empty() and String(StoryMission.load_mission("m12_deira_night").steps.back()["kind"]) == "extract", "the campaign closes on an extract")


## Chapter 4 ("the Mirage"): four harder missions on four maps no mission used, each its own light,
## rising in pay and tier, a mystery told over the radio by one new voice (the Mirage, heard on the
## team's own channel); every mission is timed, stealth or both somewhere, and none is easy to walk.
func test_chapter_four() -> void:
	# Maps from the first three chapters (map -> its light there): Chapter 4 may go back to one only
	# in another light (Olaya: the tower raid was at night in the rain, the Mirage starts there in
	# the morning), and never twice within the chapter.
	var before := {}
	for id: String in ALL.slice(0, 12):
		var old := StoryMission.load_mission(id)
		before[old.map_name] = old.time_name
	var used := {}
	var times := {}
	var last_xp := StoryMission.load_mission("m12_deira_night").xp
	var last_tier := StoryMission.load_mission("m12_deira_night").tier
	var who := {}
	for id: String in ALL.slice(12):
		var m := StoryMission.load_mission(id)
		check(m != null and m.problems().is_empty(), "%s: loads, no problems (%s)" % [id, m.problems() if m else "none"])
		if m == null:
			continue
		check_eq(m.chapter, 4, "%s: Chapter 4" % id)
		check(m.xp > last_xp, "%s: pays more than the one before (%d)" % [id, m.xp])
		check_eq(m.tier, last_tier + 1, "%s: the next tier" % id)
		last_xp = m.xp
		last_tier = m.tier
		check(not used.has(m.map_name) and CityMap.load_data(m.map_name).size() > 0, "%s: a map not used yet in the chapter (%s)" % [id, m.map_name])
		check(String(before.get(m.map_name, "")) != m.time_name, "%s: an earlier map only in another light (%s)" % [id, m.map_name])
		used[m.map_name] = true
		check(m.time_name in TimeOfDay.NAMES and not times.has(m.time_name), "%s: its own light (%s)" % [id, m.time_name])
		times[m.time_name] = true
		check_eq(m.briefing.size(), 3, "%s: three briefing lines" % id)
		var hard := false
		for st: Dictionary in m.steps:
			check(not (st.get("lines", []) as Array).is_empty(), "%s: %s has radio lines" % [id, st["kind"]])
			if st.has("limit") or st.get("unseen", false):
				hard = true
			for l: Dictionary in st.get("lines", []):
				who[String(l["who"])] = true
		check(hard, "%s: a time limit or stealth somewhere" % id)
	var known := ["story.who.salem", "story.who.rashid", "story.who.hana", "story.who.yasser", "story.who.munir", "story.who.jaber", "story.who.sarab"]
	var extra := []
	for w: String in who.keys():
		if not w in known:
			extra.append(w)
	check_eq(extra, [], "Chapter 4's radio has only the Mirage as a new voice")
	check(who.has("story.who.sarab"), "the Mirage speaks")


func _stealth_mission() -> StoryMission:
	return StoryMission.from_dict({"id": "u", "title": "t", "map": "riyadh", "xp": 10, "steps": [
		{"kind": "goto", "at": "landmark", "radius": 6, "unseen": true, "guards": 2, "guard_radius": 50, "lost": "story.m11.lost_spotted", "objective": "o"},
		{"kind": "goto", "at": "extract", "radius": 6, "guards": 0, "objective": "o"},
		{"kind": "extract", "at": "extract", "radius": 6, "objective": "o"}]})


## A stealth step: seen by a sentry loses the mission, with the step's own text (or the plain one);
## being seen in a step that is not stealth loses nothing; reached unseen, it is done.
func test_unseen_step() -> void:
	var m := _stealth_mission()
	check(m.problems().is_empty(), "a stealth step with sentries is sound data (%s)" % [m.problems()])
	m.begin()
	check(m.unseen(), "the first step is a stealth step")
	var r := m.tick(1.0, 30.0, 0, false, false, false)
	check(m.state == StoryMission.State.PLAYING and not r["done"], "not seen: playing on")
	m.tick(1.0, 30.0, 0, false, false, true)
	check_eq(m.state, StoryMission.State.FAILED, "seen: the mission is lost")
	check_eq(m.fail_key, "story.m11.lost_spotted", "with the step's own reason")
	var seen := StoryMission.new()
	seen.set_from_array(m.to_array())
	check(seen.state == StoryMission.State.FAILED and seen.fail_key == "story.m11.lost_spotted", "the client is told why")
	check_eq(StoryMission.end_plan("u", true, m.fail_key)["head"], "story.m11.lost_spotted", "the end screen gives it")
	# Without its own text: the plain one.
	var plain := _stealth_mission()
	plain.steps[0].erase("lost")
	plain.begin()
	plain.tick(0.5, 30.0, 0, false, false, true)
	check_eq(plain.fail_key, "story.lost_spotted", "no own text: the plain 'spotted'")
	# Reached unseen: on to the next step. A step that is not stealth ignores being seen.
	var ok := _stealth_mission()
	ok.begin()
	check(ok.tick(0.5, 2.0, 0, false, false, false)["done"] and ok.index == 1, "reached unseen: on")
	check(not ok.unseen(), "the next step is not a stealth step")
	ok.tick(0.5, 30.0, 0, false, false, true)
	check_eq(ok.state, StoryMission.State.PLAYING, "seen in a step that is not stealth: nothing lost")
	# Reaching it on the very tick it is seen counts as seen (nothing is won by luck).
	var both := _stealth_mission()
	both.begin()
	both.tick(0.5, 2.0, 0, false, false, true)
	check_eq(both.state, StoryMission.State.FAILED, "seen as the place is reached: lost")


## A time limit: done in time, or lost with the step's text; the level shortens it; the clients get the
## seconds; a resumed step restarts the clock.
func test_time_limit() -> void:
	var m := StoryMission.from_dict({"id": "l", "title": "t", "map": "riyadh", "xp": 10, "steps": [
		{"kind": "goto", "at": "landmark", "radius": 6, "objective": "o"},
		{"kind": "plant", "at": "landmark", "radius": 4, "seconds": 5, "limit": 40, "lost": "story.m12.lost_time", "objective": "o"},
		{"kind": "extract", "at": "extract", "radius": 6, "limit": 20, "objective": "o"}]})
	check(m.problems().is_empty(), "limits are sound data (%s)" % [m.problems()])
	m.begin()
	check(m.limit_seconds() == 0.0 and m.limit_left() == 0.0, "a step with no limit has none")
	m.tick(100.0, 50.0, 0)
	check_eq(m.state, StoryMission.State.PLAYING, "no limit: any time is fine")
	m.tick(1.0, 2.0, 0)
	check_eq(m.index, 1, "on to the timed charge")
	check(is_equal_approx(m.limit_seconds(), 40.0) and is_equal_approx(m.limit_left(), 40.0), "40 s to set it")
	m.tick(30.0, 2.0, 0, false)
	check(is_equal_approx(m.limit_left(), 10.0) and m.state == StoryMission.State.PLAYING, "30 s on: 10 s left")
	var client := StoryMission.from_dict({"id": "l", "title": "t", "map": "riyadh", "xp": 10, "steps": m.steps})
	client.set_from_array(m.to_array())
	check(is_equal_approx(client.limit_left(), 10.0), "a client counts the same seconds left (%.1f)" % client.limit_left())
	m.tick(9.0, 2.0, 0, false)
	check(m.state == StoryMission.State.PLAYING, "9 s later: still on")
	m.tick(1.5, 2.0, 0, false)
	check_eq(m.state, StoryMission.State.FAILED, "past the limit: lost")
	check_eq(m.fail_key, "story.m12.lost_time", "with the step's text")
	# Done on the last moment counts.
	var late := StoryMission.from_dict({"id": "l", "title": "t", "map": "riyadh", "xp": 10, "steps": m.steps})
	late.begin(1)
	late.tick(34.0, 2.0, 0, false)
	late.tick(5.9, 2.0, 0, true)
	check(late.index == 2 and late.state == StoryMission.State.PLAYING, "set with the time to spare: on (%d)" % late.index)
	late.tick(5.0, 50.0, 0)
	check(late.index == 2, "the extract's own 20 s: 5 s in, still on")
	late.tick(16.0, 50.0, 0)
	check_eq(late.fail_key, "story.lost_time", "no text of its own: the plain 'time ran out'")
	# A resumed step starts its clock again.
	var res := StoryMission.from_dict({"id": "l", "title": "t", "map": "riyadh", "xp": 10, "steps": m.steps})
	res.begin(1)
	check(is_equal_approx(res.limit_left(), 40.0), "resumed at the timed step: the whole 40 s again")
	# The level: harder is shorter (the limit over the level's time).
	for lv: String in DifficultyLevels.ids():
		var d := StoryMission.from_dict({"id": "l", "title": "t", "map": "riyadh", "xp": 10, "steps": m.steps})
		d.difficulty = lv
		d.begin(1)
		check(absf(d.limit_seconds() - 40.0 / DifficultyLevels.mult(lv, "time")) < 0.001, "%s: the limit is 40 s over the level's time (%.1f)" % [lv, d.limit_seconds()])
	var easy := StoryMission.from_dict({"id": "l", "title": "t", "map": "riyadh", "xp": 10, "steps": m.steps})
	easy.difficulty = "easy"
	easy.begin(1)
	var vet := StoryMission.from_dict({"id": "l", "title": "t", "map": "riyadh", "xp": 10, "steps": m.steps})
	vet.difficulty = "veteran"
	vet.begin(1)
	check(easy.limit_seconds() > 40.0 and vet.limit_seconds() < 40.0, "easy gives more than 40 s, veteran fewer (%.1f, %.1f)" % [easy.limit_seconds(), vet.limit_seconds()])


## The validator reports the new fields when they are wrong.
func test_new_fields_are_validated() -> void:
	var base := func(step: Dictionary) -> StoryMission:
		step["objective"] = "o"
		step["at"] = "landmark"
		return StoryMission.from_dict({"id": "v", "title": "t", "map": "riyadh", "xp": 10, "steps": [step, {"kind": "extract", "at": "extract", "objective": "o"}]})
	check(not (base.call({"kind": "goto", "limit": 5}) as StoryMission).problems().is_empty(), "a limit under 10 s is reported")
	check(not (base.call({"kind": "goto", "limit": 5000}) as StoryMission).problems().is_empty(), "a limit over 15 minutes is reported")
	check(not (base.call({"kind": "goto", "limit": "soon"}) as StoryMission).problems().is_empty(), "a limit that is no number is reported")
	check((base.call({"kind": "goto", "limit": 60}) as StoryMission).problems().is_empty(), "a limit of 60 s is sound")
	check(not (base.call({"kind": "goto", "unseen": true}) as StoryMission).problems().is_empty(), "unseen with no sentries is reported")
	check(not (base.call({"kind": "goto", "unseen": true, "guards": 2}) as StoryMission).problems().is_empty(), "sentries with no ring (guard_radius) are reported")
	check((base.call({"kind": "goto", "unseen": true, "guards": 2, "guard_radius": 50}) as StoryMission).problems().is_empty(), "unseen goto with sentries and a ring is sound")
	check(not (base.call({"kind": "clear", "count": 3, "unseen": true, "guards": 2, "guard_radius": 50}) as StoryMission).problems().is_empty(), "unseen on a clear step is reported")
	check(not (base.call({"kind": "goto", "guards": 2, "guard_radius": 50}) as StoryMission).problems().is_empty(), "guards on a goto that is not stealth are reported (they would be nothing)")
	check(not (base.call({"kind": "goto", "unseen": "yes", "guards": 2, "guard_radius": 50}) as StoryMission).problems().is_empty(), "unseen that is no true or false is reported")
	check((base.call({"kind": "search", "count": 3, "radius": 60, "unseen": true, "guards": 2}) as StoryMission).problems().is_empty(), "a stealth search takes its ring from its radius")
	check(not (base.call({"kind": "goto", "unseen": true, "guards": 2, "guard_radius": 50, "guard_near": 45}) as StoryMission).problems().is_empty(), "guard_near past the ring is reported")
	check(not (base.call({"kind": "goto", "lost": ""}) as StoryMission).problems().is_empty(), "an empty lost text is reported")
	# The server's state also carries the step's seconds, and an older/shorter or junk array is safe.
	var m := _stealth_mission()
	m.begin()
	m.tick(2.5, 30.0, 0)
	var arr := m.to_array()
	check(arr.size() == 8 and is_equal_approx(float(arr[7]), 2.5), "the state carries the seconds since the step began")
	var seen := _stealth_mission()
	seen.set_from_array(arr.slice(0, 7))
	check(is_equal_approx(seen.step_time, 0.0), "a state without it: zero")
	arr[7] = "junk"
	seen.set_from_array(arr)
	check(is_equal_approx(seen.step_time, 0.0), "junk in it: zero")
	arr[7] = INF
	seen.set_from_array(arr)
	check(is_equal_approx(seen.step_time, 0.0), "infinity in it: zero")


## Every mission ends on a run to the car with some behind, and a long enough hold on a last push.
func test_mission_ends() -> void:
	for id in StoryMission.order():
		var m := StoryMission.load_mission(id)
		check(int((m.steps.back() as Dictionary).get("chase", 0)) >= 2, "%s: the way out is a chase" % id)
	var m := StoryMission.from_dict({"id": "x", "title": "t", "map": "riyadh", "steps": [
		{"kind": "hold", "at": "a", "objective": "o", "radius": 10, "seconds": 50},
		{"kind": "extract", "at": "b", "objective": "o", "chase": 3}]})
	m.begin()
	check(m.chase() == 0 and not m.last_push(), "the hold starts with neither")
	m.held = 50.0 - StoryMission.LAST_PUSH + 0.5
	check(m.last_push(), "its last seconds are the last push")
	m.held = 50.0
	m.tick(0.1, 0.0, 0)
	check(m.chase() == 3 and not m.last_push(), "then the chase")
	var short := StoryMission.from_dict({"id": "x", "title": "t", "map": "riyadh", "steps": [
		{"kind": "hold", "at": "a", "objective": "o", "seconds": 20}]})
	short.begin()
	short.held = 15.0
	check(not short.last_push(), "a short hold has no last push")
	var bad := StoryMission.from_dict({"id": "x", "title": "t", "map": "riyadh", "steps": [
		{"kind": "goto", "at": "a", "objective": "o", "chase": 3}]})
	check(" ".join(bad.problems()).contains("chase"), "a chase outside an extract is told")
