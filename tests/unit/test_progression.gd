extends TestCase


func test_training_raises_skill_and_xp() -> void:
	var c := cfg()
	var ch := make_character(c)
	var r := Progression.train(ch, "strike", 1.0, 0, c)
	check(float(ch.skills["melee"]) > 50.0, "melee improved")
	check_near(float(r["gains"]["melee"]), 1.5 * pow(0.5, 1.3), "gain = base x (1 - skill/100)^1.3")
	check(ch.xp > 0.0, "xp gained")
	check_near(ch.combat_proficiency(), 50.0 + float(r["gains"]["melee"]) * 0.35, "proficiency follows melee at 35%")
	check_near(float(ch.attributes["strength"]), float(CharacterData.default_attributes(c)["strength"]), "training never raises attributes")


func test_unknown_activity_does_nothing() -> void:
	var c := cfg()
	var ch := make_character(c)
	var r := Progression.train(ch, "teleport", 1.0, 0, c)
	check(r["gains"].is_empty(), "no gains")
	check_eq(ch.xp, 0.0, "no xp")


func test_daily_soft_limit() -> void:
	var c := cfg()
	var ch := make_character(c)
	var first := float(Progression.train(ch, "jump", 1.0, 0, c)["gains"]["fitness"])
	for i in 30:
		Progression.train(ch, "jump", 1.0, 0, c)
	var tired := float(Progression.train(ch, "jump", 1.0, 0, c)["gains"]["fitness"])
	check(tired < first * 0.3, "repeating the same activity on one day yields far less (%.4f vs %.4f)" % [tired, first])
	var next_day := float(Progression.train(ch, "jump", 1.0, 1, c)["gains"]["fitness"])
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
	check_near(Progression.xp_for_level(1, c), 100.0, "level 1 needs 100")
	check_near(Progression.xp_for_level(4, c), 800.0, "level 4 needs round(100 x 4^1.5) = 800")
	check_near(Progression.xp_for_level(2, c), 283.0, "level 2 needs 283")
	var need := Progression.xp_for_level(1, c)
	check_eq(Progression.add_xp(ch, need - 1.0, c), 0, "just short of level 2")
	check_eq(Progression.add_xp(ch, 1.0, c), 1, "reaches level 2")
	check_eq(ch.level, 2, "level is 2")
	check_eq(ch.free_points, 1, "a level gives one attribute point")
	check(Progression.spend_point(ch, "strength", c), "spend the point")
	check_eq(ch.free_points, 0, "point used")
	check(not Progression.spend_point(ch, "strength", c), "no point left")
	ch.free_points = 1
	ch.attributes["agility"] = c.attribute_cap
	check(not Progression.spend_point(ch, "agility", c), "attribute cap of 20")
	check_near(ch.xp, 0.0, "xp carried correctly")
	check_eq(Progression.add_xp(ch, 1e12, c), c.max_level - 2, "stops at max level")
	check_eq(ch.level, c.max_level, "max level")


func test_aging_is_a_shift_not_a_punishment() -> void:
	var c := cfg()
	var ch := make_character(c)
	var attrs := ch.attributes.duplicate()
	check_near(Progression.physical_factor(ch, c), 1.0, "full body at 18")
	check_near(Progression.wisdom_bonus(ch, c), 0.0, "no wisdom bonus yet")
	var d := Progression.apply_birthday(ch, 28, c)
	check_near(float(d["physical"]), 1.0, "still 1.0 at 28")
	check_near(Progression.wisdom_bonus(ch, c), 0.08, "wisdom (28 - 18) x 0.8%")
	Progression.apply_birthday(ch, 33, c)
	check_near(Progression.physical_factor(ch, c), 0.95, "-1% a year after 28")
	Progression.apply_birthday(ch, 70, c)
	check_near(Progression.physical_factor(ch, c), 0.8, "floor 0.8")
	check_near(Progression.wisdom_bonus(ch, c), 0.15, "wisdom capped at 15%")
	check_eq(ch.attributes, attrs, "aging never changes stored attributes")
	var young := make_character(c)
	check(Vitals.max_stamina(ch, c) < Vitals.max_stamina(young, c), "age lowers max stamina")
	var t_old := float(Progression.train(ch, "strike", 1.0, 0, c)["gains"]["melee"])
	var t_young := float(Progression.train(young, "strike", 1.0, 0, c)["gains"]["melee"])
	check_near(t_old, t_young, "age does not slow melee learning")
	c.activities["drill"] = {"tactics": 1.0}
	var w_old := float(Progression.train(ch, "drill", 1.0, 0, c)["gains"]["tactics"])
	var w_young := float(Progression.train(young, "drill", 1.0, 0, c)["gains"]["tactics"])
	check_near(w_old, w_young * 1.15, "wisdom boosts tactics gains")
