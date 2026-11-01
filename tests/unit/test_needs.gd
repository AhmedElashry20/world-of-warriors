extends TestCase


func test_new_character_supplies() -> void:
	var c := cfg()
	var ch := make_character(c)
	check_near(ch.hunger, 100.0, "starts fed")
	check_near(ch.thirst, 100.0, "starts hydrated")
	check_near(ch.flask_ml, c.flask_capacity_ml, "full flask")
	check_eq(int(ch.supplies.get("item.dates", 0)), 3, "starter dates")


func test_needs_decay_follows_spec_rates() -> void:
	var c := cfg()
	var day := make_character(c)
	Needs.tick(day, 2.0, 1.0, 8.0, false, c)
	check_near(day.hunger, 100.0 - 2.0 * 1.6, "food -1.6 per hour")
	check_near(day.thirst, 100.0 - 2.0 * 3.2, "water -3.2 per hour")
	var hot := make_character(c)
	Needs.tick(hot, 2.0, 1.0, 13.0, false, c)
	check_near(hot.thirst, 100.0 - 2.0 * 4.4, "water -4.4 per hour at midday")
	var night := make_character(c)
	Needs.tick(night, 2.0, 1.0, 23.0, false, c)
	check_near(night.thirst, 100.0 - 2.0 * 2.0, "water -2 per hour at night")
	check(Needs.is_night(5.0, c) and not Needs.is_night(6.0, c) and Needs.is_night(19.5, c), "night window")
	var sprint := make_character(c)
	Needs.tick(sprint, 2.0, c.sprint_needs_multiplier, 8.0, false, c)
	check_near(sprint.hunger, 100.0 - 2.0 * 1.6 * 1.8, "sprinting x1.8")
	var asleep := make_character(c)
	Needs.tick(asleep, 2.0, 1.0, 8.0, true, c)
	check(asleep.hunger > day.hunger, "sleeping costs less")


func test_low_and_critical_needs() -> void:
	var c := cfg()
	var ch := make_character(c)
	var full := Vitals.max_stamina(ch, c)
	ch.hunger = 10.0
	check_near(Vitals.max_stamina(ch, c), full * 0.8, "food below 25: max stamina -20%")
	ch.thirst = 10.0
	check_near(Needs.regen_factor(ch, c), 0.6, "water below 25: regen -40%")
	ch.health = 50.0
	Needs.tick_health(ch, 1.0, c)
	check_near(ch.health, 50.0, "low but not critical: no drain, no healing")
	ch.thirst = 4.0
	Needs.tick_health(ch, 10.0, c)
	check_near(ch.health, 44.0, "critical water drains 0.6/s")
	ch.hunger = 4.0
	Needs.tick_health(ch, 10.0, c)
	check_near(ch.health, 44.0 - 9.5, "water and food together drain 0.95/s")
	ch.health = 2.0
	Needs.tick_health(ch, 100.0, c)
	check_near(ch.health, 1.0, "health floor (no death system yet)")


func test_healing_and_injury() -> void:
	var c := cfg()
	var ch := make_character(c)
	var max_hp := Vitals.max_health(ch, c)
	ch.health = max_hp * 0.5
	Needs.tick_health(ch, 5.0, c)
	check_near(ch.health, max_hp * 0.5 + 4.0, "fed characters heal 0.8/s")
	ch.health = max_hp * 0.2
	check(Vitals.is_injured(ch, c), "below 30% is injured")
	var fine := make_character(c)
	check_near(Vitals.speed_factor(ch, c), Vitals.speed_factor(fine, c) * 0.75, "injured: -25% speed")
	Needs.tick_health(ch, 1000.0, c)
	check_near(ch.health, Vitals.injury_threshold(ch, c), "natural healing stops at the injury threshold")
	for i in 100:
		Needs.tick_health(ch, 1.0, c)
	check_near(ch.health, Vitals.injury_threshold(ch, c), "and stays there, tick after tick, until a medkit")
	var grazed := make_character(c)
	grazed.health = Vitals.injury_threshold(grazed, c) + 1.0
	Needs.tick_health(grazed, 1000.0, c)
	check_near(grazed.health, Vitals.max_health(grazed, c), "above the threshold: heals all the way")


func test_eating_and_raw_food() -> void:
	var c := cfg()
	var items := ItemCatalog.new()
	var ch := make_character(c)
	ch.hunger = 50.0
	check(Needs.eat(ch, "item.dates", items, c)["ok"], "eat dates")
	check_near(ch.hunger, 62.0, "dates restore 12")
	check_eq(int(ch.supplies["item.dates"]), 2, "one date used")
	check_eq(Needs.eat(ch, "item.meat_raw", items, c)["error"], "needs.err_none_left", "cannot eat what you do not have")
	Needs.add_item(ch, "item.meat_raw", 1)
	var h := ch.health
	var raw := Needs.eat(ch, "item.meat_raw", items, c)
	check(raw["ok"] and raw["sick"], "raw meat is eaten and flagged")
	check_near(ch.fatigue, c.raw_food_fatigue, "raw meat adds fatigue")
	check_near(ch.health, h, "raw meat does not cost health")
	check(not ch.supplies.has("item.meat_raw"), "empty stacks are removed")
	check_eq(Needs.eat(ch, "item.water_flask", items, c)["error"], "needs.err_not_food", "non-food rejected")


func test_flask_and_sources() -> void:
	var c := cfg()
	var ch := make_character(c)
	ch.thirst = 30.0
	check_near(Needs.drink_flask(ch, c), c.drink_ml, "one draught")
	check_near(ch.thirst, 30.0 + c.drink_ml * c.water_per_ml, "thirst restored")
	ch.flask_ml = 100.0
	check_near(Needs.drink_flask(ch, c), 100.0, "last drops")
	check_near(Needs.drink_flask(ch, c), 0.0, "empty flask")
	check_near(Needs.refill_flask(ch, c), c.flask_capacity_ml, "refill amount")
	Needs.drink_from_source(ch)
	check_near(ch.thirst, 100.0, "drink fully from a well")


func test_sleep() -> void:
	var c := cfg()
	var ch := make_character(c)
	check(not Needs.can_sleep(ch, 12.0, c), "not at noon when rested")
	check(Needs.can_sleep(ch, 22.0, c), "at night")
	ch.fatigue = 60.0
	check(Needs.can_sleep(ch, 12.0, c), "when exhausted")
	check_near(Needs.hours_until_wake(22.0, c), 8.0, "22:00 to 06:00")
	check_near(Needs.hours_until_wake(5.5, c), 24.5, "too close to wake time sleeps a full day")
	Needs.sleep(ch, 8.0, c)
	check_near(ch.fatigue, 0.0, "fatigue cleared")
	check(ch.hunger < 100.0 and ch.hunger > 100.0 - 8.0 * c.food_per_game_hour, "slept at the reduced rate")


func test_v1_save_migrates() -> void:
	var c := cfg()
	var d := make_character(c).to_dict()
	for k in ["hunger", "thirst", "supplies", "flask_ml"]:
		d.erase(k)
	var migrated: Variant = SaveMigrations.migrate({"character": d}, 1)
	check(migrated is Dictionary, "v1 payload migrates")
	var ch := CharacterData.from_dict(migrated["character"], c)
	check(ch != null and is_equal_approx(ch.thirst, 100.0) and ch.supplies.has("item.dates"), "migrated fields")
	check(SaveMigrations.migrate({"character": d}, 0) == null, "unknown old version rejected")


func test_v2_save_migrates_to_new_attribute_scale() -> void:
	var c := cfg()
	var d := make_character(c).to_dict()
	d["attributes"] = {"strength": 65.0, "endurance": 50.0, "agility": 35.0, "reflexes": 50.0, "stamina": 50.0, "tactical": 50.0}
	d["skills"] = {"melee": 62.0, "ranged": 55.0, "defense": 51.0}
	d["level"] = 3
	d.erase("free_points")
	var migrated: Variant = SaveMigrations.migrate({"character": d}, 2)
	check(migrated is Dictionary, "v2 payload migrates")
	var ch := CharacterData.from_dict(migrated["character"], c)
	check(ch != null, "migrated character loads")
	check_near(float(ch.attributes["strength"]), 8.0, "65 -> 8")
	check_near(float(ch.attributes["endurance"]), 6.0, "50 -> 6")
	check_near(float(ch.attributes["agility"]), 4.0, "35 -> 4")
	check_near(float(ch.skills["melee"]), 62.0, "melee kept")
	check_near(float(ch.skills["marksmanship"]), 55.0, "ranged becomes marksmanship")
	check_near(float(ch.skills["tactics"]), 51.0, "defense becomes tactics")
	check_near(float(ch.skills["fitness"]), 50.0, "fitness starts at 50")
	check_eq(ch.free_points, 2, "earned levels become points")
