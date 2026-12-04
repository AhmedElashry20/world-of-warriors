extends TestCase

## The story's difficulty levels (data/difficulty.json, DifficultyLevels): Normal is the identity,
## the levels rise Easy < Normal < Hard < Veteran on every multiplier, an unknown id is Normal, the
## level reaches the mission's seconds, the bots' aim and the reward, and the reward never pays twice.

const KEYS := ["enemies", "wave", "skill", "damage", "time", "xp"]


func test_table_is_sound_and_in_order() -> void:
	var t := DifficultyLevels.table()
	check_eq(DifficultyLevels.problems(t), PackedStringArray(), "the shipped table has no problems")
	check_eq(DifficultyLevels.ids(), ["easy", "normal", "hard", "veteran"], "Easy, Normal, Hard, Veteran")
	for k: String in KEYS:
		var prev := 0.0
		for id: String in DifficultyLevels.ids():
			var v := DifficultyLevels.mult(id, k)
			check(v > prev, "%s rises from the level before it at %s (%.2f > %.2f)" % [id, k, v, prev])
			prev = v
	for id: String in DifficultyLevels.ids():
		check(DifficultyLevels.name_key(id) == "difficulty." + id, "%s has its name key (%s)" % [id, DifficultyLevels.name_key(id)])


func test_normal_is_the_identity() -> void:
	for k: String in KEYS:
		check_eq(DifficultyLevels.mult("normal", k), 1.0, "normal %s is 1" % k)
	for n in 21:
		check_eq(DifficultyLevels.scaled(n, 1.0), n, "%d enemies at Normal are %d" % [n, n])
	for level in [1, 7, 40]:
		check_eq(StoryMission.skill_for(level, 0, "normal"), StoryMission.enemy_skill(level), "tier 0 at Normal: today's aim (level %d)" % level)
	check_eq(StoryMission.reward_xp(280, "normal"), 280, "Normal pays the mission's xp")
	check_eq(StoryMission.reward_txn("m1_dirah_sunset"), "story:m1_dirah_sunset", "Normal's reward id is the one every build used")


func test_unknown_level_is_normal() -> void:
	for bad: Variant in ["", "nightmare", "HARD", "hard ", null, 3, 1.5, [], {}, "x".repeat(200)]:
		check_eq(DifficultyLevels.normalize(bad), "normal", "%s is Normal" % str(bad).left(12))
	for id: String in DifficultyLevels.ids():
		check_eq(DifficultyLevels.normalize(id), id, "%s is known" % id)
	check_eq(DifficultyLevels.mult("nightmare", "enemies"), 1.0, "an unknown level scales nothing")
	check_eq(DifficultyLevels.mult("hard", "no_such_key"), 1.0, "an unknown key is 1")
	check_eq(DifficultyLevels.next_id("easy"), "normal", "the lobby button goes Easy, Normal")
	check_eq(DifficultyLevels.next_id("veteran"), "easy", "and round from the last to the first")
	check_eq(DifficultyLevels.next_id("junk"), "hard", "an unknown one counts as Normal")


func test_counts_scale_but_never_to_none() -> void:
	check_eq(DifficultyLevels.scaled(0, 1.6), 0, "none sent stays none")
	check_eq(DifficultyLevels.scaled(1, 0.7), 1, "one enemy is never none")
	for n in [4, 6, 8]:
		var e := DifficultyLevels.scaled(n, DifficultyLevels.mult("easy", "enemies"))
		var h := DifficultyLevels.scaled(n, DifficultyLevels.mult("hard", "enemies"))
		var v := DifficultyLevels.scaled(n, DifficultyLevels.mult("veteran", "enemies"))
		check(e < n and n < h and h < v, "%d enemies: easy %d < %d < hard %d < veteran %d" % [n, e, n, h, v])
	# A hold's wave: Normal 2 (as before), Easy one, Hard three.
	check_eq(DifficultyLevels.hold_wave("normal"), 2, "Normal's wave is two, at most four alive (as before)")
	check_eq(DifficultyLevels.hold_max("normal"), 4, "Normal's most alive is four")
	check_eq(DifficultyLevels.hold_wave("easy"), 1, "Easy's wave is one")
	check_eq(DifficultyLevels.hold_wave("hard"), 3, "Hard's is three")
	check(DifficultyLevels.hold_max("easy") < 4 and DifficultyLevels.hold_max("hard") > 4, "the most alive follows the level")


func test_a_broken_table_still_has_normal() -> void:
	var t := DifficultyLevels.parse(null)
	check_eq(t["order"], ["normal"], "no data: just Normal")
	check_eq(DifficultyLevels.problems(t), PackedStringArray(), "and it is sound")
	var odd := DifficultyLevels.parse({"levels": [{"id": "hard", "enemies": "many", "xp": -5, "skill": 1e9}, {"id": ""}, 3]})
	check_eq(float(odd["levels"]["hard"]["enemies"]), 1.0, "a text multiplier is 1")
	check(float(odd["levels"]["hard"]["xp"]) > 0.0, "a negative one is held above zero")
	check(float(odd["levels"]["hard"]["skill"]) <= 10.0, "a huge one is capped")
	check(odd["levels"].has("normal"), "Normal is added")
	var bad := DifficultyLevels.parse({"levels": [{"id": "easy", "enemies": 2.0}, {"id": "normal"}]})
	check(not DifficultyLevels.problems(bad).is_empty(), "an Easy above Normal is reported")
	var off := DifficultyLevels.parse({"levels": [{"id": "normal", "xp": 1.5}]})
	check(not DifficultyLevels.problems(off).is_empty(), "a Normal that is not 1 is reported")


func test_aim_by_level_and_tier() -> void:
	var prev := 0.0
	for id: String in DifficultyLevels.ids():
		var s := StoryMission.skill_for(1, 0, id)
		check(s > prev, "%s aims better than the level before (%.3f)" % [id, s])
		prev = s
	check(StoryMission.skill_for(1, 7, "normal") > StoryMission.skill_for(1, 0, "normal"), "a later tier aims better")
	check(StoryMission.skill_for(1, 7, "normal") < StoryMission.skill_for(1, 0, "normal") * 1.25, "but gently (under a quarter)")
	# The campaign rises: tier strictly up, m1 the first.
	var last := -1
	for id: String in StoryMission.order():
		var m := StoryMission.load_mission(id)
		check(m.tier > last, "%s: tier %d is above the mission before" % [id, m.tier])
		last = m.tier
	check_eq(StoryMission.load_mission("m1_dirah_sunset").tier, 0, "the first mission is tier 0")


func test_seconds_follow_the_level() -> void:
	var hold := {"id": "s", "title": "t", "map": "riyadh", "xp": 10, "steps": [
		{"kind": "hold", "at": "a", "objective": "o", "radius": 10, "seconds": 50},
		{"kind": "extract", "at": "b", "objective": "o"}]}
	var counts := {}
	for id: String in DifficultyLevels.ids():
		var m := StoryMission.from_dict(hold)
		m.difficulty = id
		m.begin()
		var want := 50.0 * DifficultyLevels.mult(id, "time")
		check_near(m.seconds(), want, "%s: the hold lasts %.1f s" % [id, want])
		var steps := 0
		while m.index == 0 and steps < 200:
			m.tick(1.0, 0.0, 0)
			steps += 1
		counts[id] = steps
		check_eq(steps, ceili(want), "%s: held at %d s" % [id, ceili(want)])
	check(counts["easy"] < counts["normal"] and counts["normal"] < counts["hard"], "the easier, the shorter")
	var plant := StoryMission.from_dict({"id": "s", "title": "t", "map": "riyadh", "xp": 10, "steps": [
		{"kind": "plant", "at": "a", "objective": "o", "radius": 10, "seconds": 20},
		{"kind": "extract", "at": "b", "objective": "o"}]})
	plant.difficulty = "veteran"
	plant.begin()
	check_near(plant.hold_left(), 24.0, "a plant is longer at Veteran, and its countdown says so")


func test_level_goes_to_clients_and_back() -> void:
	var m := StoryMission.load_mission("m3_jeddah_noon")
	m.difficulty = "hard"
	m.begin()
	var seen := StoryMission.load_mission("m3_jeddah_noon")
	seen.set_from_array(m.to_array())
	check_eq(seen.difficulty, "hard", "the client sees the level")
	var bad := m.to_array()
	bad[6] = "godmode"
	seen.set_from_array(bad)
	check_eq(seen.difficulty, "normal", "an unknown one is Normal on the client too")
	var old := m.to_array().slice(0, 6)
	seen.set_from_array(old)
	check_eq(seen.difficulty, "normal", "an old message without one is Normal")
	var junk := m.to_array()
	junk[6] = {"x": 1}
	seen.set_from_array(junk)
	check_eq(seen.difficulty, "normal", "a wrong type is Normal")


func test_reward_ids_and_amounts() -> void:
	var ids := {}
	for l: String in DifficultyLevels.ids():
		var t := StoryMission.reward_txn("m2_cairo_dawn", l)
		check(t.length() <= 80 and not ids.has(t), "%s: its own short id (%s)" % [l, t])
		ids[t] = true
	check_eq(StoryMission.reward_txn("m2_cairo_dawn", "nope"), "story:m2_cairo_dawn", "an unknown level's id is Normal's")
	check_eq(StoryMission.reward_xp(300, "easy"), 240, "Easy pays 80 %")
	check_eq(StoryMission.reward_xp(300, "hard"), 375, "Hard pays 125 %")
	check_eq(StoryMission.reward_xp(300, "veteran"), 480, "Veteran 160 %")


## One mission, one character: whatever order the levels are won in, it never earns more than the
## best of them once, and a level won again pays nothing.
func test_xp_is_never_paid_twice() -> void:
	var c := BalanceConfig.new()
	var m := StoryMission.load_mission("m3_jeddah_noon")
	var orders := [["easy", "hard"], ["hard", "easy"], ["normal", "hard", "easy", "normal"], ["easy", "normal", "hard", "veteran"], ["veteran", "hard", "normal", "easy"], ["hard", "hard", "hard"]]
	for order: Array in orders:
		var ch := CharacterData.create("Hamad", CharacterData.default_appearance(), CharacterData.default_attributes(c), c, 0)
		var got := 0
		var best := 0
		for l: String in order:
			var txn := StoryMission.reward_txn(m.id, l)
			var xp := StoryMission.reward_xp(m.xp, l)
			var due := StoryMission.reward_due(txn, xp, ch.txns)
			var was_new := not ch.txns.has(txn)
			var r := ch.take_match_xp(txn, float(due), c)
			check((r >= 0) == was_new, "%s: a level's id is taken once (%s)" % [str(order), l])
			if r >= 0:
				got += due
			best = maxi(best, xp)
			check_eq(got, best, "%s: after %s the total is the best level's so far" % [str(order), l])
		check_eq(got, best, "%s: in all %d xp, the best level's" % [str(order), best])
		# The same messages again, and after a save and a load: nothing.
		var back := CharacterData.from_dict(JSON.parse_string(JSON.stringify(ch.to_dict())), c)
		for l: String in order:
			check_eq(back.take_match_xp(StoryMission.reward_txn(m.id, l), float(StoryMission.reward_xp(m.xp, l)), c), -1, "%s: %s again after a save and a load pays nothing" % [str(order), l])
	# Easy, then Hard: the rest of Hard's pay (125 - 80 of the mission's 400).
	var ch2 := CharacterData.create("Hamad", CharacterData.default_appearance(), CharacterData.default_attributes(c), c, 0)
	ch2.take_match_xp(StoryMission.reward_txn(m.id, "easy"), float(StoryMission.reward_xp(m.xp, "easy")), c)
	check_eq(StoryMission.reward_due(StoryMission.reward_txn(m.id, "hard"), StoryMission.reward_xp(m.xp, "hard"), ch2.txns), StoryMission.reward_xp(m.xp, "hard") - StoryMission.reward_xp(m.xp, "easy"), "Hard after Easy pays the difference")
	check_eq(StoryMission.reward_due(StoryMission.reward_txn(m.id, "easy"), 5, []), 5, "a first win pays what the server said")
	# Things that are not a story's id are paid as told (the old way).
	check_eq(StoryMission.reward_due("story:nope", 40, []), 40, "an unknown mission: as told")
	check_eq(StoryMission.reward_due("story:a:b:c", 40, []), 40, "a malformed id: as told")
	check_eq(StoryMission.reward_due("match:1", 40, []), 40, "another kind of id: as told")


func test_texts_are_translated() -> void:
	var want := ["lobby.difficulty", "story.difficulty_line", "story.difficulty_hint", "story.difficulty_change", "story.xp_paid_before"]
	for id: String in DifficultyLevels.ids():
		want.append(DifficultyLevels.name_key(id))
	var f := FileAccess.open("res://localization/strings.csv", FileAccess.READ)
	var found := {}
	while f and not f.eof_reached():
		var row := f.get_csv_line()
		if row.size() >= 3 and row[0] in want:
			found[row[0]] = not row[1].is_empty() and not row[2].is_empty()
	for k: String in want:
		check(found.get(k, false), "%s has English and Arabic" % k)
