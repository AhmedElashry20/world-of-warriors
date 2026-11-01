extends TestCase


func test_name_rules() -> void:
	check_eq(NameRules.validate("Saif"), "", "latin name")
	check_eq(NameRules.validate("سيف الدين"), "", "arabic name with space")
	check_eq(NameRules.validate("  Omar_7  "), "", "trimmed, digits and underscore")
	check_eq(NameRules.validate("Al"), "", "two letters are enough")
	check_eq(NameRules.validate("a"), "create.err_name_short", "too short")
	check_eq(NameRules.validate("a".repeat(17)), "create.err_name_long", "too long")
	check_eq(NameRules.validate("Sa  if"), "create.err_name_chars", "double space")
	check_eq(NameRules.validate("<script>"), "create.err_name_chars", "markup")
	check_eq(NameRules.validate("1234"), "create.err_name_chars", "digits only")
	check_eq(NameRules.validate("سـيف"), "create.err_name_chars", "tatweel not allowed")


func test_attribute_point_buy() -> void:
	var c := cfg()
	var a := CharacterData.default_attributes(c)
	check_near(AttributeRules.total_budget(c), 6 * 5.0 + 6.0, "5 each plus 6 points")
	check_eq(AttributeRules.validate(a, c), "", "default spread valid")
	check(not AttributeRules.can_adjust(a, "strength", 1.0, c), "cannot raise without free points")
	check(AttributeRules.can_adjust(a, "tactical", -1.0, c), "can lower")
	a["tactical"] = 5.0
	check(not AttributeRules.can_adjust(a, "tactical", -1.0, c), "never below the base of 5")
	check_eq(AttributeRules.validate(a, c), "create.err_points_left", "unspent points")
	a["strength"] = 7.0
	check_eq(AttributeRules.validate(a, c), "", "rebalanced spread valid")
	for k in CharacterData.ATTRIBUTE_KEYS:
		a[k] = 5.0
	a["strength"] = 9.0
	a["agility"] = 7.0
	check_eq(AttributeRules.validate(a, c), "", "extreme but legal spread")
	check(not AttributeRules.can_adjust(a, "strength", 1.0, c), "max 9 at creation")
	a["strength"] = 10.0
	a["agility"] = 6.0
	check_eq(AttributeRules.validate(a, c), "create.err_attributes", "10 at creation rejected")


func test_vitals() -> void:
	var c := cfg()
	var ch := make_character(c)
	var v := Vitals.new()
	v.reset(ch, c)
	var full := Vitals.max_stamina(ch, c)
	check_near(full, 70.0 + 6.0 * float(ch.attributes["stamina"]), "max stamina = 70 + 6 x Stamina")
	check_near(Vitals.max_health(ch, c), 80.0 + 4.0 * float(ch.attributes["endurance"]), "max health = 80 + 4 x Endurance")
	check_near(Vitals.carry_capacity(ch, c), 20.0 + 1.5 * float(ch.attributes["strength"]), "carry = 20 + 1.5 x Strength")
	check(v.spend(ch, c.jump_stamina_cost, c), "can jump")
	check(ch.fatigue > 0.0, "exertion causes fatigue")
	check(not v.spend(ch, full * 2.0, c), "cannot overspend")
	v.tick(ch, 0.5, false, c)
	check_near(v.stamina, full - c.jump_stamina_cost, "no regen during delay")
	v.tick(ch, c.stamina_regen_delay + 10.0, false, c)
	check(v.stamina > full - c.jump_stamina_cost, "regenerates after delay")
	ch.fatigue = 100.0
	check_near(Vitals.max_stamina(ch, c), full * 0.6, "fatigue 100: max stamina -40%")
	check(Vitals.speed_factor(ch, c) < 1.0, "fatigue slows movement")
	var f := ch.fatigue
	v.tick(ch, 1.0, true, c)
	check_near(f - ch.fatigue, c.resting_fatigue_recovery_per_sec, "resting recovers fatigue faster")


func test_carry_load() -> void:
	var c := cfg()
	var ch := make_character(c)
	var items := ItemCatalog.new()
	check(not Vitals.is_overloaded(ch, c, items), "starter kit is light (%.1f kg)" % items.load_kg(ch))
	Needs.add_item(ch, "item.canned", 100)
	check(Vitals.is_overloaded(ch, c, items), "100 cans is too heavy")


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


## Falls (the Unreal rules' Wow::Wounds::Fall, the same numbers): safe up to 8 m/s, then 12 health
## a m/s past it.
func test_fall_damage() -> void:
	var cfg := BalanceConfig.new()
	check_eq(cfg.fall_damage(7.9), 0.0, "a drop of about 3 m: nothing")
	check_eq(cfg.fall_damage(8.0), 0.0, "at the safe speed: nothing")
	var six := sqrt(2.0 * 9.8 * 6.0)
	check(absf(cfg.fall_damage(six) - (six - 8.0) * 12.0) < 1e-6 and cfg.fall_damage(six) > 25.0 and cfg.fall_damage(six) < 45.0, "off a first floor's roof (6 m): hurt, not killed (%.0f)" % cfg.fall_damage(six))
	check(cfg.fall_damage(sqrt(2.0 * 9.8 * 15.0)) >= 100.0 and cfg.fall_damage(sqrt(2.0 * 9.8 * 12.0)) < 100.0, "from 15 m: deadly; 12 m: nearly")
	check_eq(cfg.fall_damage(NAN), 0.0, "no number: nothing")


## Bleeding (Wow::Wounds, the same numbers): a hit of 10 or more opens a wound (the torso 0.25 a
## second, a limb 0.18), adding up to 1.5; the head and lighter hits none; a small one clots.
func test_bleeding() -> void:
	var cfg := BalanceConfig.new()
	check_eq(cfg.bleed_after_hit(0.0, 9.0, false, false), 0.0, "a light hit: no wound")
	check_eq(cfg.bleed_after_hit(0.0, 30.0, true, false), 0.0, "the head: none (it is the damage that counts there)")
	check(is_equal_approx(cfg.bleed_after_hit(0.0, 20.0, false, false), 0.25), "the torso: 0.25 a second")
	check(is_equal_approx(cfg.bleed_after_hit(0.0, 20.0, false, true), 0.18), "a limb: 0.18")
	var r := 0.0
	for i in 10:
		r = cfg.bleed_after_hit(r, 20.0, false, false)
	check(is_equal_approx(r, 1.5), "adding up to 1.5")
	var step: Array = cfg.bleed_step(0.25, 10.0)
	check(is_equal_approx(step[0], 2.5) and is_equal_approx(step[1], 0.25), "0.25 for 10 s: 2.5 lost, still bleeding (above the clotting mark)")
	var small: Array = cfg.bleed_step(0.18, 10.0)
	check(is_equal_approx(small[1], 0.16), "a small wound clots: 0.18 -> 0.16 in 10 s")
	check_eq(cfg.bleed_step(0.0, 1.0)[0], 0.0, "none: nothing")


func test_out_of_breath_in_the_life_world() -> void:
	# Player.winded: short of breath under 20% of the stamina, until it is back over 45%.
	check(not Player.winded_after(false, 0.5), "rested: breathing easy")
	check(Player.winded_after(false, 0.15), "under 20%: out of breath")
	check(Player.winded_after(true, 0.3), "and still at 30%, catching the breath")
	check(not Player.winded_after(true, 0.5), "back over 45%: breathing easy")
	check(not Player.winded_after(false, 0.3), "at 30% without having run out: fine")
	check(ResourceLoader.exists("res://assets/audio/world/breath_heavy_1.wav") and ResourceLoader.exists("res://assets/audio/world/breath_heavy_2.wav"),
		"the breathing it plays is there")
