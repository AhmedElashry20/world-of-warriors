extends TestCase
## The time of day a match from the lobby is played at (MatchTime).


func test_a_time_chosen_is_the_time_played() -> void:
	for t: String in MatchTime.CHOICES:
		if t != "any":
			check_eq(MatchTime.pick(t, t), t, t)
			check(t in TimeOfDay.NAMES, t + " is a time the game has")


func test_any_draws_every_time_but_the_last() -> void:
	for last: String in TimeOfDay.NAMES:
		var seen := {}
		for i in 100:
			seen[MatchTime.pick("any", last, i / 100.0)] = true
		check(not seen.has(last), "never %s twice running" % last)
		check_eq(seen.size(), TimeOfDay.NAMES.size() - 1, "all the others come")


func test_the_choice_goes_round_and_has_names() -> void:
	var t := "any"
	for i in MatchTime.CHOICES.size():
		check(TranslationServer.translate(MatchTime.name_key(t)) != StringName(MatchTime.name_key(t)), t + " has a name")
		t = MatchTime.next(t)
	check_eq(t, "any", "round to the first")
	check_eq(MatchTime.clean("nonsense"), "any", "no such choice")
