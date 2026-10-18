extends TestCase


func test_new_character_supplies() -> void:
	var c := cfg()
	var ch := make_character(c)
	check_near(ch.hunger, 100.0, "starts fed")
	check_near(ch.thirst, 100.0, "starts hydrated")
	check_near(ch.flask_ml, c.flask_capacity_ml, "full flask")
	check_eq(int(ch.supplies.get("item.dates", 0)), 3, "starter dates")


func test_needs_decay_with_time_heat_and_effort() -> void:
	var c := cfg()
	var cool := make_character(c)
	Needs.tick(cool, 2.0, 1.0, false, false, c)
	check_near(cool.hunger, 100.0 - 2.0 * c.hunger_per_game_hour, "hunger per hour")
	check_near(cool.thirst, 100.0 - 2.0 * c.thirst_per_game_hour, "thirst per hour")
	var hot := make_character(c)
	Needs.tick(hot, 2.0, 1.0, true, false, c)
	check(hot.thirst < cool.thirst, "midday heat makes you thirstier")
	var worked := make_character(c)
	Needs.tick(worked, 2.0, 1.6, false, false, c)
	check(worked.hunger < cool.hunger and worked.thirst < cool.thirst, "hard work costs more")
	var asleep := make_character(c)
	Needs.tick(asleep, 2.0, 1.0, false, true, c)
	check(asleep.hunger > cool.hunger, "sleeping costs less")


func test_low_needs_effects_and_starvation() -> void:
	var c := cfg()
	var ch := make_character(c)
	var full := Vitals.max_stamina(ch, c)
	ch.hunger = 10.0
	check(Vitals.max_stamina(ch, c) < full, "hunger lowers max stamina")
	ch.thirst = 10.0
	check(Needs.regen_factor(ch, c) < 1.0, "thirst slows regen")
	ch.hunger = 0.0
	ch.health = 50.0
	Needs.tick(ch, 1.0, 1.0, false, false, c)
	check(ch.health < 50.0, "starving hurts")
	ch.health = 2.0
	Needs.tick(ch, 100.0, 1.0, false, false, c)
	check_near(ch.health, 1.0, "health floor while starving")
	var fed := make_character(c)
	fed.health = 50.0
	Needs.tick(fed, 2.0, 1.0, false, false, c)
	check(fed.health > 50.0, "well fed characters heal")


func test_eating_and_raw_food() -> void:
	var c := cfg()
	var items := ItemCatalog.new()
	var ch := make_character(c)
	ch.hunger = 50.0
	check(Needs.eat(ch, "item.dates", items, 0.9, c)["ok"], "eat dates")
	check_near(ch.hunger, 60.0, "dates restore 10")
	check_eq(int(ch.supplies["item.dates"]), 2, "one date used")
	check_eq(Needs.eat(ch, "item.meat_raw", items, 0.9, c)["error"], "needs.err_none_left", "cannot eat what you do not have")
	Needs.add_item(ch, "item.meat_raw", 2)
	var safe := Needs.eat(ch, "item.meat_raw", items, 0.99, c)
	check(safe["ok"] and not safe["sick"], "lucky roll: no sickness")
	var h := ch.health
	var bad := Needs.eat(ch, "item.meat_raw", items, 0.0, c)
	check(bad["sick"], "unlucky roll: sick")
	check(ch.health < h, "sickness hurts")
	check(not ch.supplies.has("item.meat_raw"), "empty stacks are removed")
	check_eq(Needs.eat(ch, "item.water_flask", items, 0.5, c)["error"], "needs.err_not_food", "non-food rejected")


func test_flask_and_sources() -> void:
	var c := cfg()
	var ch := make_character(c)
	ch.thirst = 30.0
	check_near(Needs.drink_flask(ch, c), c.drink_ml, "one draught")
	check_near(ch.thirst, 30.0 + c.drink_ml * c.thirst_per_ml, "thirst restored")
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
	check(ch.hunger < 100.0 and ch.hunger > 100.0 - 8.0 * c.hunger_per_game_hour, "slept at the reduced rate")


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
