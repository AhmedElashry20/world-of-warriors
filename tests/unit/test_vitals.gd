extends TestCase
## Health, stamina, carry and injury (core/vitals.gd), the owner's body rules (PROJECT_NOTES.md s4):
## max HP = 80 + 4 x Endurance; max stamina = (70 + 6 x Stamina) x age x (1 - fatigue x 0.004) x
## (hungry ? 0.8 : 1); carry = 20 + 1.5 x Strength; injured at or below 30% HP, then -25% speed.
## Engine-neutral, so the server and every client reckon a body the same way.


func test_max_health_is_from_endurance() -> void:
	var c := cfg()
	var ch := make_character(c)
	check_near(Vitals.max_health(ch, c), c.health_base + c.health_per_endurance * float(ch.attributes["endurance"]),
		"max HP = 80 + 4 x Endurance")


func test_max_stamina_scales_with_age_fatigue_and_food() -> void:
	var c := cfg()
	var ch := make_character(c)
	var base := c.stamina_base + c.stamina_per_attribute * float(ch.attributes["stamina"])
	check_near(Vitals.max_stamina(ch, c), base, "a fresh, fed 18-year-old has the full tank (70 + 6 x Stamina)")
	# Hungry (below the low threshold, 25): the tank shrinks by the low-food penalty.
	ch.hunger = 10.0
	check_near(Vitals.max_stamina(ch, c), base * (1.0 - c.low_food_stamina_penalty), "below 25 food the tank is 0.8x")
	ch.hunger = 80.0
	# Fatigue takes 0.4% off the top per point.
	ch.fatigue = 50.0
	check_near(Vitals.max_stamina(ch, c), base * (1.0 - 50.0 * c.fatigue_stamina_per_point), "fatigue drains the maximum")


func test_carry_capacity_is_from_strength() -> void:
	var c := cfg()
	var ch := make_character(c)
	check_near(Vitals.carry_capacity(ch, c), c.carry_base + c.carry_per_strength * float(ch.attributes["strength"]),
		"carry = 20 + 1.5 x Strength")


func test_injured_below_thirty_percent_is_slower() -> void:
	var c := cfg()
	var ch := make_character(c)
	var full := Vitals.max_health(ch, c)
	ch.health = full
	check(not Vitals.is_injured(ch, c), "a full body is not injured")
	var healthy_speed := Vitals.speed_factor(ch, c)
	check_near(Vitals.injury_threshold(ch, c), full * c.injury_health_fraction, "the injury line is 30% of full HP")
	ch.health = full * c.injury_health_fraction - 0.1
	check(Vitals.is_injured(ch, c), "at or below 30% HP the body is injured")
	check_near(Vitals.speed_factor(ch, c), healthy_speed * (1.0 - c.injury_speed_penalty), "injured moves 25% slower")
