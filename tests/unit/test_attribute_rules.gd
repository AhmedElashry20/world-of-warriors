extends TestCase
## Point-buy character creation (core/attribute_rules.gd), PROJECT_NOTES.md s4: every attribute starts at 5,
## the player spends 6 creation points on top, at most 9 in any one, and every point must be spent.
## Server-checked (CharacterData.create validates), so a tampered spread cannot make a stronger start.


func test_the_default_spread_is_a_legal_creation() -> void:
	var c := cfg()
	check_eq(AttributeRules.validate(CharacterData.default_attributes(c), c), "",
		"the dealt-out default spread passes creation")


func test_the_budget_is_the_base_plus_the_creation_points() -> void:
	var c := cfg()
	check_near(AttributeRules.total_budget(c), c.attribute_base * CharacterData.ATTRIBUTE_KEYS.size() + float(c.creation_points),
		"total budget = base x 6 attributes + 6 creation points")
	var all_base := {}
	for key in CharacterData.ATTRIBUTE_KEYS:
		all_base[key] = c.attribute_base
	check_near(AttributeRules.free_points(all_base, c), float(c.creation_points), "all at base leaves the 6 points free")


func test_every_point_must_be_spent() -> void:
	var c := cfg()
	var short := CharacterData.default_attributes(c)
	short[CharacterData.ATTRIBUTE_KEYS[0]] = float(short[CharacterData.ATTRIBUTE_KEYS[0]]) - 1.0
	check_eq(AttributeRules.validate(short, c), "create.err_points_left", "leaving a point unspent is rejected")


func test_no_attribute_over_the_creation_max_or_under_the_base() -> void:
	var c := cfg()
	# All the points piled on one attribute would take it over the creation max of 9.
	var piled := {}
	for key in CharacterData.ATTRIBUTE_KEYS:
		piled[key] = c.attribute_base
	piled[CharacterData.ATTRIBUTE_KEYS[0]] = c.attribute_base + float(c.creation_points)
	check_eq(AttributeRules.validate(piled, c), "create.err_attributes", "no attribute may pass the creation max")
	var at_max := {}
	for key in CharacterData.ATTRIBUTE_KEYS:
		at_max[key] = c.attribute_base
	at_max[CharacterData.ATTRIBUTE_KEYS[0]] = c.attribute_max_at_creation
	check(not AttributeRules.can_adjust(at_max, CharacterData.ATTRIBUTE_KEYS[0], 1.0, c), "cannot raise past the creation max")
	check(not AttributeRules.can_adjust(at_max, CharacterData.ATTRIBUTE_KEYS[1], -1.0, c), "cannot drop below the base")


func test_a_non_integer_attribute_is_rejected() -> void:
	var c := cfg()
	var fractional := CharacterData.default_attributes(c)
	fractional[CharacterData.ATTRIBUTE_KEYS[0]] = float(fractional[CharacterData.ATTRIBUTE_KEYS[0]]) + 0.5
	fractional[CharacterData.ATTRIBUTE_KEYS[1]] = float(fractional[CharacterData.ATTRIBUTE_KEYS[1]]) - 0.5
	check_eq(AttributeRules.validate(fractional, c), "create.err_attributes", "attributes are whole numbers")
