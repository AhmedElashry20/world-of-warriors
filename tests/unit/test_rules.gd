extends TestCase


func test_name_rules() -> void:
	check_eq(NameRules.validate("Saif"), "", "latin name")
	check_eq(NameRules.validate("سيف الدين"), "", "arabic name with space")
	check_eq(NameRules.validate("  Omar_7  "), "", "trimmed, digits and underscore")
	check_eq(NameRules.validate("ab"), "create.err_name_short", "too short")
	check_eq(NameRules.validate("a".repeat(17)), "create.err_name_long", "too long")
	check_eq(NameRules.validate("Sa  if"), "create.err_name_chars", "double space")
	check_eq(NameRules.validate("<script>"), "create.err_name_chars", "markup")
	check_eq(NameRules.validate("1234"), "create.err_name_chars", "digits only")
	check_eq(NameRules.validate("سـيف"), "create.err_name_chars", "tatweel not allowed")


func test_attribute_point_buy() -> void:
	var c := cfg()
	var a := CharacterData.default_attributes(c)
	check_eq(AttributeRules.validate(a, c), "", "default spread valid")
	check(not AttributeRules.can_adjust(a, "strength", 1.0, c), "cannot raise without free points")
	check(AttributeRules.can_adjust(a, "tactical", -1.0, c), "can lower")
	a["tactical"] = 45.0
	check_eq(AttributeRules.validate(a, c), "create.err_points_left", "unspent points")
	check(AttributeRules.can_adjust(a, "strength", 5.0, c), "can spend freed points")
	a["strength"] = 55.0
	check_eq(AttributeRules.validate(a, c), "", "rebalanced spread valid")
	a["strength"] = c.attribute_max_at_creation
	a["tactical"] = 50.0 - (c.attribute_max_at_creation - 50.0)
	check_eq(AttributeRules.validate(a, c), "", "extreme but legal spread")
	check(not AttributeRules.can_adjust(a, "strength", 1.0, c), "creation max enforced")


func test_vitals() -> void:
	var c := cfg()
	var ch := make_character(c)
	var v := Vitals.new()
	v.reset(ch, c)
	var full := Vitals.max_stamina(ch, c)
	check_near(full, c.stamina_base + 50.0 * c.stamina_per_attribute, "max stamina at stamina 50")
	check(v.spend(ch, c.jump_stamina_cost, c), "can jump")
	check(ch.fatigue > 0.0, "exertion causes fatigue")
	check(not v.spend(ch, full * 2.0, c), "cannot overspend")
	v.tick(ch, 0.5, false, c)
	check_near(v.stamina, full - c.jump_stamina_cost, "no regen during delay")
	v.tick(ch, c.stamina_regen_delay + 10.0, false, c)
	check(v.stamina > full - c.jump_stamina_cost, "regenerates after delay")
	ch.fatigue = 100.0
	check(Vitals.max_stamina(ch, c) < full, "fatigue lowers max stamina")
	check(Vitals.speed_factor(ch, c) < 1.0, "fatigue slows movement")
	var f := ch.fatigue
	v.tick(ch, 1.0, true, c)
	check_near(f - ch.fatigue, c.resting_fatigue_recovery_per_sec, "resting recovers fatigue faster")


func test_calendar() -> void:
	var c := cfg()
	var cal := GameCalendar.starting(c)
	var d := cal.date(c)
	check_eq([d["year"], d["month"], d["day"], d["hour"]], [1, 1, 1, 8], "starts year 1, Jan 1, 08:00")
	cal.advance_real(60.0, c)
	check_eq(cal.date(c)["hour"], 9, "one real minute is one game hour")
	cal.total_seconds = GameCalendar.SECONDS_PER_DAY * (31 + 28) + 3600.0 * 13.5
	d = cal.date(c)
	check_eq([d["month"], d["day"], d["hour"], d["minute"]], [3, 1, 13, 30], "March 1st 13:30")
	cal.total_seconds = GameCalendar.SECONDS_PER_DAY * 365
	check_eq(cal.date(c)["year"], 2, "year rolls over")
	cal.advance_real(-50.0, c)
	check_eq(cal.date(c)["year"], 2, "negative time ignored")
