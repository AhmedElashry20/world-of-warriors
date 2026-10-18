class_name AttributeRules
extends RefCounted
## Point-buy rules for character creation. Every attribute starts at the base value and the
## player spends a fixed number of creation points on top, with a per-attribute maximum.

const STEP := 1.0


static func total_budget(cfg: BalanceConfig) -> float:
	return cfg.attribute_base * CharacterData.ATTRIBUTE_KEYS.size() + cfg.creation_points


static func spent(attrs: Dictionary) -> float:
	var total := 0.0
	for key in CharacterData.ATTRIBUTE_KEYS:
		total += float(attrs.get(key, 0.0))
	return total


static func free_points(attrs: Dictionary, cfg: BalanceConfig) -> float:
	return total_budget(cfg) - spent(attrs)


static func can_adjust(attrs: Dictionary, key: String, delta: float, cfg: BalanceConfig) -> bool:
	if not attrs.has(key):
		return false
	var next := float(attrs[key]) + delta
	if next < cfg.attribute_base or next > cfg.attribute_max_at_creation:
		return false
	return delta <= 0.0 or free_points(attrs, cfg) >= delta


## Returns "" when the spread is valid for a new character, otherwise a localization key.
static func validate(attrs: Dictionary, cfg: BalanceConfig) -> String:
	if attrs.size() != CharacterData.ATTRIBUTE_KEYS.size():
		return "create.err_attributes"
	for key in CharacterData.ATTRIBUTE_KEYS:
		if not attrs.has(key) or not (attrs[key] is float or attrs[key] is int):
			return "create.err_attributes"
		var v := float(attrs[key])
		if v != roundf(v) or v < cfg.attribute_base or v > cfg.attribute_max_at_creation:
			return "create.err_attributes"
	if not is_zero_approx(free_points(attrs, cfg)):
		return "create.err_points_left"
	return ""
