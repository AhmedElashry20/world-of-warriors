extends TestCase
## Daily and weekly challenges (Challenges): the data file is sound and translated; periods turn at
## 04:00 Riyadh and on Thursdays; a set is the same for the same player and period on any server
## and differs between players; events count only where their filters say; a finished challenge
## pays once; a daily one can be changed once a day; a save cannot mint stars.

## 2026-12-10 (a Thursday) at 01:00 UTC (04:00 Riyadh): a day and a week start.
const THU_RESET := 1796864400


func _cat() -> Dictionary:
	return Challenges.parse({"reset_hour_utc": 1, "daily_count": 2, "weekly_count": 1,
		"daily": [
			{"id": "a", "event": "kill", "count": 2, "reward": 50, "text": "t", "filter": {"weapon": "pistol"}},
			{"id": "b", "event": "headshot", "count": 1, "reward": 40, "text": "t"},
			{"id": "c", "event": "kill", "count": 1, "reward": 30, "text": "t", "filter": {"min_distance": 100}},
			{"id": "d", "event": "match_won", "count": 1, "reward": 70, "text": "t", "filter": {"squad": true}}],
		"weekly": [
			{"id": "w", "event": "match_played", "count": 3, "reward": 150, "text": "t", "distinct": "map"},
			{"id": "x", "event": "kill", "count": 2, "reward": 200, "text": "t", "filter": {"haboob": true}}]})


func test_data_file_is_sound() -> void:
	var f := FileAccess.open(Challenges.DATA, FileAccess.READ)
	check(f != null, "data/challenges.json opens")
	if f == null:
		return
	var raw: Variant = JSON.parse_string(f.get_as_text())
	check_eq(Challenges.problems(raw), PackedStringArray(), "no problems in the data")
	var c := Challenges.catalog()
	check_eq(int(c["reset_hour_utc"]), 1, "days turn at 01:00 UTC (04:00 in Riyadh)")
	check(int(c["daily_count"]) == 3 and int(c["weekly_count"]) == 5, "three daily, five weekly")
	var cats := {}
	var wf := FileAccess.open("res://data/weapons/catalog.json", FileAccess.READ)
	for w: Dictionary in (JSON.parse_string(wf.get_as_text()) as Dictionary)["weapons"]:
		cats[String(w["category"])] = true
	var table := {}
	var sf := FileAccess.open("res://localization/strings.csv", FileAccess.READ)
	while not sf.eof_reached():
		var row := sf.get_csv_line()
		if row.size() >= 3:
			table[row[0]] = [row[1], row[2]]
	var missing := []
	var bad_weapons := []
	for kind: String in Challenges.KINDS:
		for def: Dictionary in c[kind]:
			var k: String = def["text"]
			if not table.has(k) or String(table[k][0]).is_empty() or String(table[k][1]).is_empty():
				missing.append(k)
			if (def["filter"] as Dictionary).has("weapon") and not cats.has(String(def["filter"]["weapon"])):
				bad_weapons.append(def["id"])
	check_eq(missing, [], "every challenge's text has English and Arabic")
	check_eq(bad_weapons, [], "every weapon filter is a weapon category in the catalog")
	for k: String in ["challenges.title", "challenges.daily", "challenges.weekly", "challenges.stars", "challenges.reroll", "challenges.resets_in", "challenges.done"]:
		check(table.has(k), "%s is translated" % k)


func test_bad_entries_are_dropped() -> void:
	var c := Challenges.parse({"daily": [
		{"id": "ok", "event": "kill", "count": 1, "reward": 10, "text": "t"},
		{"id": "ok", "event": "kill", "count": 1, "reward": 10, "text": "t"},
		{"id": "no_event", "event": "dance", "count": 1, "reward": 10, "text": "t"},
		{"id": "greedy", "event": "kill", "count": 1, "reward": 999999, "text": "t"},
		{"id": "zero", "event": "kill", "count": 0, "reward": 10, "text": "t"},
		{"id": "odd_filter", "event": "kill", "count": 1, "reward": 10, "text": "t", "filter": {"admin": true}},
		"junk"]})
	check_eq((c["daily"] as Array).size(), 1, "only the sound entry is kept, once")
	check(not Challenges.problems({"daily": [{"id": "ok", "event": "kill", "count": 1, "reward": 10, "text": "t"}, "junk"]}).is_empty(), "problems() names a dropped entry")
	check_eq((Challenges.parse(null)["daily"] as Array).size(), 0, "a broken file: no challenges, no error")


func test_periods_turn_at_four_in_riyadh_and_on_thursday() -> void:
	var d := Challenges.day_of(THU_RESET, 1)
	check_eq(Challenges.day_of(THU_RESET - 1, 1), d - 1, "03:59:59 Riyadh is still yesterday")
	check_eq(Challenges.day_of(THU_RESET + 86399, 1), d, "a day later less a second: the same day")
	var w := Challenges.week_of(THU_RESET, 1)
	check_eq(Challenges.week_of(THU_RESET - 1, 1), w - 1, "Wednesday night: last week")
	check_eq(Challenges.week_of(THU_RESET + 6 * 86400 + 86399, 1), w, "the next Wednesday night: this week")
	check_eq(Challenges.week_of(THU_RESET + 7 * 86400, 1), w + 1, "the next Thursday 04:00: a new week")
	check_eq(Challenges.seconds_left("daily", THU_RESET + 3600, 1), 86400 - 3600, "the daily countdown")
	check_eq(Challenges.seconds_left("weekly", THU_RESET + 86400, 1), 6 * 86400, "the weekly countdown")


func test_sets_are_the_same_on_any_server_and_differ_between_players() -> void:
	var c := _cat()
	var a1 := Challenges.pick(c["daily"], 2, "p1", "daily", 100)
	check_eq(a1, Challenges.pick(c["daily"], 2, "p1", "daily", 100), "same player and day: the same set")
	check_eq(a1.size(), 2, "two picked")
	var differ := false
	for i in 30:
		if Challenges.pick(c["daily"], 2, "p%d" % i, "daily", 100) != a1:
			differ = true
	check(differ, "other players get other sets")
	var days_differ := false
	for d in range(101, 131):
		if Challenges.pick(c["daily"], 2, "p1", "daily", d) != a1:
			days_differ = true
	check(days_differ, "other days give other sets")
	check(not "a" in Challenges.pick(c["daily"], 4, "p1", "daily", 100, ["a"]), "an excluded one is never picked")


func test_refresh_rolls_on_a_new_period_and_keeps_progress_within_it() -> void:
	var c := _cat()
	var s := Challenges.new_state()
	check(Challenges.refresh(s, "p1", THU_RESET, c), "the first refresh rolls")
	check(((s["daily"] as Array).size() == 2 and (s["weekly"] as Array).size() == 1), "two daily, one weekly")
	(s["daily"][0] as Dictionary)["progress"] = 1
	check(not Challenges.refresh(s, "p1", THU_RESET + 3600, c), "an hour later: nothing new")
	check_eq(int(s["daily"][0]["progress"]), 1, "progress kept")
	check(Challenges.refresh(s, "p1", THU_RESET + 86400, c), "the next day rolls")
	check_eq(int(s["week"]), Challenges.week_of(THU_RESET, 1), "the week is the same")


func test_filters() -> void:
	var c := _cat()
	var a: Dictionary = c["daily"][0]
	check(Challenges.matches(a, {"kind": "kill", "weapon": "pistol"}), "a pistol kill counts")
	check(not Challenges.matches(a, {"kind": "kill", "weapon": "sniper"}), "a sniper kill does not")
	check(not Challenges.matches(a, {"kind": "headshot", "weapon": "pistol"}), "another event does not")
	var far: Dictionary = c["daily"][2]
	check(not Challenges.matches(far, {"kind": "kill", "distance": 99.0}), "99 m is not far enough")
	check(Challenges.matches(far, {"kind": "kill", "distance": 140.0}), "140 m is")
	var sq: Dictionary = c["daily"][3]
	check(not Challenges.matches(sq, {"kind": "match_won"}), "a win with no friend on the team does not count")
	check(Challenges.matches(sq, {"kind": "match_won", "squad": true}), "a win with the squad does")
	var hard := Challenges.parse({"daily": [{"id": "h", "event": "story_won", "count": 1, "reward": 10, "text": "t", "filter": {"difficulty": ["hard", "veteran"]}}]})["daily"][0] as Dictionary
	check(Challenges.matches(hard, {"kind": "story_won", "difficulty": "veteran"}), "a list of allowed values")
	check(not Challenges.matches(hard, {"kind": "story_won", "difficulty": "easy"}), "a value outside the list")


func _extras() -> Dictionary:
	return Challenges.parse({"reset_hour_utc": 1, "daily_count": 3, "weekly_count": 1,
		"daily_bonus": {"need": 2, "reward": 80}, "stamps": [20, 30, 100],
		"daily": [
			{"id": "easy1", "event": "match_played", "count": 1, "reward": 10, "text": "t", "easy": true},
			{"id": "easy2", "event": "match_played", "count": 1, "reward": 10, "text": "t", "easy": true},
			{"id": "b", "event": "headshot", "count": 1, "reward": 40, "text": "t"},
			{"id": "c", "event": "revive", "count": 1, "reward": 30, "text": "t"},
			{"id": "e", "event": "bounty_claimed", "count": 1, "reward": 30, "text": "t"}],
		"city": [
			{"id": "c_riyadh", "event": "match_played", "count": 1, "reward": 60, "text": "t", "filter": {"map": ["riyadh"]}},
			{"id": "c_cairo", "event": "match_played", "count": 1, "reward": 60, "text": "t", "filter": {"map": ["cairo"]}}]})


func test_daily_set_has_an_easy_one_and_the_city_of_the_day() -> void:
	var c := _extras()
	for p in 20:
		var d := Challenges.daily_set(c, "p%d" % p, 300 + p)
		check_eq(d.size(), 4, "three and the city's")
		check(String(d[0]).begins_with("easy") and not String(d[1]).begins_with("easy") and not String(d[2]).begins_with("easy"), "one easy, first")
		check_eq(d[3], Challenges.city_of_day(c, 300 + p)["id"], "the city of the day")
	check(Challenges.city_of_day(c, 5) != Challenges.city_of_day(c, 6), "another city the next day")
	# In the real data every city has its day, and its maps are the game's.
	var real := Challenges.catalog()
	var seen := {}
	for d in 12:
		seen[Challenges.city_of_day(real, d)["id"]] = true
	check_eq(seen.size(), CityLooks.CITIES.size(), "every city once in twelve days")
	for def: Dictionary in real["city"]:
		check_eq(def["filter"]["map"], Array(CityLooks.maps_of(String(def["id"]).substr(2))), "%s: the city's own maps" % def["id"])
		for m: String in def["filter"]["map"]:
			check(FileAccess.file_exists("res://data/maps/%s.json" % m), "%s is a map" % m)
	var s := Challenges.new_state()
	Challenges.refresh(s, "p1", THU_RESET, c)
	check(not Challenges.reroll(s, 3, "p1", c), "the city's is not changed for another")


func test_bonus_pays_once_and_not_for_all() -> void:
	var c := _extras()
	var s := Challenges.new_state()
	s["day"] = 5
	s["week"] = 0
	s["daily"] = Challenges._items(["easy1", "b", "c", "c_riyadh"])
	check_eq(Challenges.record(s, "p1", {"kind": "headshot"}, c), ["b"], "one done")
	check(not Challenges.bonus_paid(s, "p1", "daily"), "not yet")
	var done := Challenges.record(s, "p1", {"kind": "revive"}, c)
	check_eq(done, ["c", "bonus_daily"], "two done: the extra")
	check_eq(int(s["stars"]), 40 + 30 + 80, "paid")
	check_eq(Challenges.record(s, "p1", {"kind": "match_played", "map": "riyadh"}, c), ["easy1", "c_riyadh", "stamp_1"], "the rest pay, the extra not again")
	check_eq(int(Challenges.def_of("bonus_daily", c)["reward"]), 80, "the extra has a name and a price for the screens")
	var back := Challenges.from_dict(Challenges.to_dict(s))
	check(Challenges.bonus_paid(back, "p1", "daily"), "still paid after a save and load")


func test_stamps_wait_for_the_player() -> void:
	var c := _extras()
	var s := Challenges.new_state()
	Challenges.refresh(s, "p1", THU_RESET, c)
	Challenges.record(s, "p1", {"kind": "kill"}, c)
	check_eq(int(s["stamps"]), 0, "a kill is no stamp: a match played to its end is")
	check("stamp_1" in Challenges.record(s, "p1", {"kind": "match_played"}, c), "the first day's")
	check(not "stamp_2" in Challenges.record(s, "p1", {"kind": "match_played"}, c), "one a day")
	# Ten days away: the card is where it was, the next stamp pays the next place.
	Challenges.refresh(s, "p1", THU_RESET + 10 * 86400, c)
	check_eq(int(Challenges.to_client(s, THU_RESET + 10 * 86400, c)["stamps"]["got"]), 1, "nothing lost by staying away")
	var had := int(s["stars"])
	s["daily"] = []
	s["weekly"] = []
	check_eq(Challenges.record(s, "p1", {"kind": "match_played"}, c), ["stamp_2"], "the second")
	check_eq(int(s["stars"]), had + 30, "the second place's stars")
	Challenges.refresh(s, "p1", THU_RESET + 11 * 86400, c)
	s["daily"] = []
	Challenges.record(s, "p1", {"kind": "match_played"}, c)
	check_eq(int(Challenges.to_client(s, THU_RESET + 11 * 86400, c)["stamps"]["got"]), 3, "a full card, shown full")
	Challenges.refresh(s, "p1", THU_RESET + 12 * 86400, c)
	check_eq(int(Challenges.to_client(s, THU_RESET + 12 * 86400, c)["stamps"]["got"]), 0, "then a new one")
	check_eq(Challenges.stamp_reward(4, c), 20, "from its first place")


func test_a_save_from_before_the_extras() -> void:
	var s := Challenges.from_dict({"day": 5, "week": 0, "stars": 340, "rerolls": 1,
		"daily": [{"id": "d_revives", "progress": 2, "seen": [], "paid": false}], "weekly": [], "txns": ["ch:p1:daily:4:d_headshots"]})
	check_eq(int(s["stars"]), 340, "its stars kept")
	check_eq(int(s["daily"][0]["progress"]), 2, "and its progress")
	check_eq(int(s["stamps"]), 0, "the card starts empty")


func test_finished_challenges_pay_once() -> void:
	var c := _cat()
	var s := Challenges.new_state()
	s["day"] = 5
	s["week"] = 0
	s["daily"] = [{"id": "a", "progress": 0, "seen": [], "paid": false}]
	s["weekly"] = [{"id": "w", "progress": 0, "seen": [], "paid": false}]
	check_eq(Challenges.record(s, "p1", {"kind": "kill", "weapon": "pistol"}, c), [], "one of two: not yet")
	check_eq(Challenges.record(s, "p1", {"kind": "kill", "weapon": "pistol"}, c), ["a"], "two of two: done")
	check_eq(int(s["stars"]), 50, "paid 50 stars")
	check_eq(Challenges.record(s, "p1", {"kind": "kill", "weapon": "pistol"}, c), [], "a third counts for nothing")
	check_eq(int(s["stars"]), 50, "and pays nothing")
	# The same challenge rolled again in the same period (a reroll, a restored save): the txn holds.
	(s["daily"][0] as Dictionary)["paid"] = false
	(s["daily"][0] as Dictionary)["progress"] = 1
	Challenges.record(s, "p1", {"kind": "kill", "weapon": "pistol"}, c)
	check_eq(int(s["stars"]), 50, "the same day's challenge never pays twice")
	# Distinct: three cities, not three matches in one.
	Challenges.record(s, "p1", {"kind": "match_played", "map": "riyadh"}, c)
	Challenges.record(s, "p1", {"kind": "match_played", "map": "riyadh"}, c)
	Challenges.record(s, "p1", {"kind": "match_played", "map": "cairo"}, c)
	check_eq(int(s["weekly"][0]["progress"]), 2, "two cities so far, however many matches")
	check_eq(Challenges.record(s, "p1", {"kind": "match_played", "map": "deira"}, c), ["w"], "the third city finishes it")
	check_eq(int(s["stars"]), 200, "and pays 150 more")


func test_one_free_change_a_day() -> void:
	var c := _cat()
	var s := Challenges.new_state()
	Challenges.refresh(s, "p1", THU_RESET, c)
	var before: String = s["daily"][1]["id"]
	check(Challenges.reroll(s, 1, "p1", c), "the first change goes through")
	check(String(s["daily"][1]["id"]) != before, "and gives another challenge")
	var ids := [String(s["daily"][0]["id"]), String(s["daily"][1]["id"])]
	check(ids[0] != ids[1], "never one already in the set")
	check(not Challenges.reroll(s, 0, "p1", c), "a second change the same day is refused")
	Challenges.refresh(s, "p1", THU_RESET + 86400, c)
	(s["daily"][0] as Dictionary)["progress"] = 1
	check(not Challenges.reroll(s, 0, "p1", c), "one with progress on it is not changed")
	check(Challenges.reroll(s, 1, "p1", c), "the next day the change is back")
	check(not Challenges.reroll(s, 9, "p1", c), "an index out of range is refused")


func test_saves_cannot_mint_stars_and_clients_see_only_the_view() -> void:
	var c := _cat()
	var s := Challenges.new_state()
	Challenges.refresh(s, "p1", THU_RESET, c)
	var back := Challenges.from_dict(Challenges.to_dict(s))
	check_eq(back, s, "saved and read back unchanged")
	var bad := Challenges.from_dict({"stars": -500, "rerolls": -3, "daily": [{"id": "a", "progress": -9}, "junk", {"progress": 3}], "txns": [7, "ok"]})
	check_eq(int(bad["stars"]), 0, "negative stars are none")
	check_eq(int(bad["rerolls"]), 0, "negative rerolls are none")
	check_eq((bad["daily"] as Array).size(), 1, "only the challenge with an id is kept")
	check_eq(int(bad["daily"][0]["progress"]), 0, "negative progress is none")
	check_eq(bad["txns"], ["ok"], "only text transaction ids are kept")
	check_eq(Challenges.from_dict("nonsense"), Challenges.new_state(), "a broken save is an empty state")
	var view := Challenges.to_client(s, THU_RESET + 60, c)
	check(not view.has("txns"), "the client is not sent the transactions")
	check_eq((view["daily"] as Array).size(), 2, "the client sees two daily")
	check(view["daily"][0].has("text") and view["daily"][0].has("count") and view["daily"][0].has("reward"), "each with its text, target and reward")
	check_eq(int(view["rerolls_left"]), 1, "and one free change left")


func test_events_from_the_server_are_cleaned() -> void:
	check_eq(Challenges.clean_event("kill"), {}, "not a dictionary: nothing")
	check_eq(Challenges.clean_event({"kind": "mint_stars"}), {}, "an unknown kind: nothing")
	var ev := Challenges.clean_event({"kind": "kill", "weapon": "pistol", "distance": 1e9, "squad": "yes", "haboob": true, "stars": 999, "map": "x".repeat(200)})
	check_eq(ev["kind"], "kill", "the kind kept")
	check_eq(ev["weapon"], "pistol", "a known field kept")
	check_eq(ev["distance"], 5000.0, "a distance held in reach")
	check(not ev["squad"] and ev["haboob"], "a flag only when it is a real true")
	check(not ev.has("stars") and not ev.has("map"), "unknown fields and overlong text dropped")


func test_a_players_challenges_count_and_keep() -> void:
	var dir := "user://test_challenges_%d" % Time.get_ticks_usec()
	var saved_cli: Dictionary = GameState.cli.duplicate()
	GameState.cli["save-dir"] = dir
	GameState._challenge_file = {}
	var view := GameState.challenges_view()
	check_eq((view["daily"] as Array).size(), int(Challenges.catalog()["daily_count"]) + 1, "today's set is rolled, the city of the day's with it")
	# Finish today's first challenge with events made to fit it.
	var first: Dictionary = (view["daily"] as Array)[0]
	var def := Challenges.def_of(first["id"])
	var ev := {"kind": def["event"], "mode": "tdm", "map": "riyadh", "time": "noon", "haboob": false, "squad": false, "distance": 0.0}
	for k: String in def["filter"]:
		var want: Variant = def["filter"][k]
		match k:
			"min_distance":
				ev["distance"] = float(want) + 1.0
			"haboob", "squad":
				ev[k] = bool(want)
			_:
				ev[k] = (want as Array)[0] if want is Array else want
	var done: Array = []
	for i in int(def["count"]):
		ev["map"] = "map%d" % i
		ev["mode"] = String(ev["mode"]) if not def.get("distinct", "") == "mode" else "mode%d" % i
		done += GameState.challenge_event(ev)
	# (A match played to its end also stamps the day.)
	var stamp := String(def["event"]) == "match_played"
	done.sort()
	check_eq(done, [first["id"], "stamp_1"] if stamp else [first["id"]], "the challenge is finished by its count of events")
	var stars := int(def["reward"]) + (Challenges.stamp_reward(1) if stamp else 0)
	check_eq(int(GameState.challenges_view()["stars"]), stars, "and pays its stars")
	# Read back from the file: the same player, the same stars.
	var player: String = GameState._challenge_file["player"]
	GameState._challenge_file = {}
	check_eq(GameState._challenge_data()["player"], player, "the player's id is kept")
	check_eq(int(GameState.challenges_view()["stars"]), stars, "the stars are kept")
	GameState.cli = saved_cli
	GameState._challenge_file = {}
	DirAccess.remove_absolute(dir.path_join("challenges.json"))
	DirAccess.remove_absolute(dir)


func test_every_challenges_words_take_its_count() -> void:
	var saved := TranslationServer.get_locale()
	for lang: String in ["en", "ar"]:
		TranslationServer.set_locale(lang)
		for kind: String in Challenges.KINDS:
			for def: Dictionary in Challenges.catalog()[kind]:
				var w := Challenges.words(def["text"], int(def["count"]))
				check(not w.contains("%") and w != def["text"] and w.contains(str(def["count"])), "%s (%s): %s" % [def["id"], lang, w])
	TranslationServer.set_locale(saved)
