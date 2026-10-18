extends TestCase


func test_new_character_starts_at_18_and_50_percent() -> void:
	var c := cfg()
	var ch := make_character(c)
	check(ch != null, "character created")
	check_eq(ch.age_on_day(0, c), 18, "age on day 0")
	check_near(ch.combat_proficiency(), 50.0, "combat proficiency")
	check_eq(ch.level, 1, "level")
	check_eq(ch.inventory.size(), CharacterData.STARTER_ITEMS.size(), "starter items")
	check_eq(ch.history.size(), 1, "creation logged")


func test_age_advances_with_days() -> void:
	var c := cfg()
	var ch := make_character(c)
	check_eq(ch.age_on_day(c.days_per_year - 1, c), 18, "still 18 the day before")
	check_eq(ch.age_on_day(c.days_per_year, c), 19, "19 after one year")
	check_eq(ch.age_on_day(c.days_per_year * 10, c), 28, "28 after ten years")


func test_create_rejects_invalid_input() -> void:
	var c := cfg()
	var attrs := CharacterData.default_attributes(c)
	check(CharacterData.create("ab", CharacterData.default_appearance(), attrs, c, 0) == null, "short name rejected")
	var bad_look := CharacterData.default_appearance()
	bad_look["skin_tone"] = 99
	check(CharacterData.create("Saif", bad_look, attrs, c, 0) == null, "out-of-range appearance rejected")
	attrs["strength"] = 65.0
	check(CharacterData.create("Saif", CharacterData.default_appearance(), attrs, c, 0) == null, "unbalanced attributes rejected")


func test_dict_roundtrip() -> void:
	var c := cfg()
	var ch := make_character(c)
	ch.skills["melee"] = 61.25
	ch.fatigue = 12.5
	var back := CharacterData.from_dict(JSON.parse_string(JSON.stringify(ch.to_dict())), c)
	check(back != null, "parsed back")
	check_eq(back.display_name, "Saif", "name")
	check_near(float(back.skills["melee"]), 61.25, "melee")
	check_near(back.fatigue, 12.5, "fatigue")
	check_eq(back.appearance, ch.appearance, "appearance")
	check_eq(typeof(back.appearance["skin_tone"]), TYPE_INT, "appearance values become ints")


func test_from_dict_clamps_and_rejects() -> void:
	var c := cfg()
	var d := make_character(c).to_dict()
	d["skills"]["melee"] = 5000.0
	d["level"] = -3
	var ch := CharacterData.from_dict(d, c)
	check_near(float(ch.skills["melee"]), c.skill_cap, "skill clamped to cap")
	check_eq(ch.level, 1, "level clamped")
	var broken := make_character(c).to_dict()
	broken.erase("attributes")
	check(CharacterData.from_dict(broken, c) == null, "missing attributes rejected")
	var wrong := make_character(c).to_dict()
	wrong["attributes"]["agility"] = "fast"
	check(CharacterData.from_dict(wrong, c) == null, "non-numeric attribute rejected")
