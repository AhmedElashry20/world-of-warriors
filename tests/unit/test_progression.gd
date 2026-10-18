extends TestCase


func test_training_raises_skill_and_xp() -> void:
	var c := cfg()
	var ch := make_character(c)
	var r := Progression.train(ch, "strike", 1.0, 0, c)
	check(float(ch.skills["melee"]) > 50.0, "melee improved")
	check(float(r["gains"]["skill:melee"]) > 0.0, "gain reported")
	check(ch.xp > 0.0, "xp gained")
	check_near(ch.combat_proficiency(), 50.0 + float(r["gains"]["skill:melee"]) * 0.4, "proficiency follows melee")


func test_unknown_activity_does_nothing() -> void:
	var c := cfg()
	var ch := make_character(c)
	var r := Progression.train(ch, "teleport", 1.0, 0, c)
	check(r["gains"].is_empty(), "no gains")
	check_eq(ch.xp, 0.0, "no xp")


func test_daily_soft_limit() -> void:
	var c := cfg()
	var ch := make_character(c)
	var first := float(Progression.train(ch, "jump", 1.0, 0, c)["gains"]["agility"])
	for i in 30:
		Progression.train(ch, "jump", 1.0, 0, c)
	var tired := float(Progression.train(ch, "jump", 1.0, 0, c)["gains"]["agility"])
	check(tired < first * 0.3, "repeating the same activity on one day yields far less (%.4f vs %.4f)" % [tired, first])
	var next_day := float(Progression.train(ch, "jump", 1.0, 1, c)["gains"]["agility"])
	check(next_day > tired * 2.0, "fresh day restores gains")


func test_diminishing_returns_and_cap() -> void:
	var c := cfg()
	check(Progression.gain_for(30.0, 1.0, 1.0, 1.0, 100.0, c) > Progression.gain_for(80.0, 1.0, 1.0, 1.0, 100.0, c), "higher skill gains less")
	var ch := make_character(c)
	ch.skills["melee"] = c.skill_cap - 0.0001
	for day in 200:
		Progression.train(ch, "strike", 5.0, day, c)
	check(float(ch.skills["melee"]) <= c.skill_cap, "never exceeds cap")


func test_levels() -> void:
	var c := cfg()
	var ch := make_character(c)
	var need := Progression.xp_for_level(1, c)
	check_eq(Progression.add_xp(ch, need - 1.0, c), 0, "just short of level 2")
	check_eq(Progression.add_xp(ch, 1.0, c), 1, "reaches level 2")
	check_eq(ch.level, 2, "level is 2")
	check_near(ch.xp, 0.0, "xp carried correctly")
	check_eq(Progression.add_xp(ch, 1e12, c), c.max_level - 2, "stops at max level")
	check_eq(ch.level, c.max_level, "max level")


func test_aging_matures_then_declines_fairly() -> void:
	var c := cfg()
	var ch := make_character(c)
	var d := Progression.apply_birthday(ch, 19, c)
	check_near(float(ch.attributes["strength"]), 50.0 + c.maturation_per_year, "young characters mature")
	check_near(float(d["tactical"]), c.tactical_gain_per_year, "tactical sense grows")
	Progression.apply_birthday(ch, 30, c)
	check_near(float(ch.attributes["strength"]), 50.0 + c.maturation_per_year, "plateau between peak and decline")

	var lazy := make_character(c)
	var trained := make_character(c)
	trained.stats["training_this_year"] = c.yearly_training_target
	Progression.apply_birthday(lazy, 40, c)
	Progression.apply_birthday(trained, 40, c)
	check_near(float(lazy.attributes["agility"]), 50.0 - c.decline_per_year, "untrained decline")
	check(float(trained.attributes["agility"]) > float(lazy.attributes["agility"]), "training slows decline")
	check_near(float(trained.stats["training_this_year"]), 0.0, "yearly training counter resets")
	for age in range(41, 140):
		Progression.apply_birthday(lazy, age, c)
	check(float(lazy.attributes["agility"]) >= c.attribute_floor, "never below floor")
	check(float(lazy.attributes["tactical"]) <= c.attribute_cap, "tactical capped")
