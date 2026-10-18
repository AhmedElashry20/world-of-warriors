class_name Progression
extends RefCounted
## Experience, levels, skill training and aging. All functions are static and deterministic so
## they can be unit-tested and later executed by an authoritative server.


static func xp_for_level(level: int, cfg: BalanceConfig) -> float:
	return roundf(cfg.xp_level_base * pow(float(level), cfg.xp_level_exponent))


## Adds experience and returns the number of levels gained. Each level grants attribute points.
static func add_xp(ch: CharacterData, amount: float, cfg: BalanceConfig) -> int:
	if amount <= 0.0 or ch.level >= cfg.max_level:
		return 0
	ch.xp += amount
	var gained := 0
	while ch.level < cfg.max_level and ch.xp >= xp_for_level(ch.level, cfg):
		ch.xp -= xp_for_level(ch.level, cfg)
		ch.level += 1
		gained += 1
	if ch.level >= cfg.max_level:
		ch.xp = 0.0
	ch.free_points += gained * cfg.attribute_points_per_level
	return gained


## Spends one level-up point on an attribute. Returns false if no point is free or it is capped.
static func spend_point(ch: CharacterData, key: String, cfg: BalanceConfig) -> bool:
	if ch.free_points <= 0 or not ch.attributes.has(key) or float(ch.attributes[key]) + 1.0 > cfg.attribute_cap:
		return false
	ch.attributes[key] = float(ch.attributes[key]) + 1.0
	ch.free_points -= 1
	return true


## 1.0 for the first practice of the day, falling as the same activity is repeated that day.
static func practice_multiplier(ch: CharacterData, activity: String, day: int, cfg: BalanceConfig) -> float:
	var rec: Variant = ch.practice.get(activity, {})
	var amount := 0.0
	if rec is Dictionary and int(rec.get("day", -1)) == day:
		amount = float(rec.get("amount", 0.0))
	return 1.0 / (1.0 + amount / cfg.daily_soft_limit)


## Diminishing returns: base * (1 - value / cap) ^ power, scaled by intensity and multiplier.
static func gain_for(value: float, base: float, intensity: float, multiplier: float, cap: float, cfg: BalanceConfig) -> float:
	var remaining := clampf((cap - value) / cap, 0.0, 1.0)
	return base * intensity * pow(remaining, cfg.diminishing_power) * multiplier


## Applies one bout of an activity. Returns {"gains": {skill: amount}, "levels": int}.
static func train(ch: CharacterData, activity: String, intensity: float, day: int, cfg: BalanceConfig) -> Dictionary:
	var result := {"gains": {}, "levels": 0}
	var spec: Variant = cfg.activities.get(activity, {})
	if not (spec is Dictionary) or spec.is_empty() or intensity <= 0.0:
		return result
	var mult := practice_multiplier(ch, activity, day, cfg)
	for target in spec:
		var key := String(target)
		if not ch.skills.has(key):
			continue
		var v := float(ch.skills[key])
		var m := mult * (1.0 + wisdom_bonus(ch, cfg)) if key == "tactics" else mult
		var g := minf(gain_for(v, float(spec[target]), intensity, m, cfg.skill_cap, cfg), cfg.skill_cap - v)
		ch.skills[key] = v + g
		result["gains"][key] = g
	var rec: Variant = ch.practice.get(activity, {})
	var today := 0.0
	if rec is Dictionary and int(rec.get("day", -1)) == day:
		today = float(rec.get("amount", 0.0))
	ch.practice[activity] = {"day": day, "amount": today + intensity}
	result["levels"] = add_xp(ch, cfg.xp_per_training_unit * intensity * mult, cfg)
	return result


## Body condition from age: 1.0 until the decline age, then -1% a year down to the floor.
## Aging shifts play style; it never touches stored attributes.
static func physical_factor(ch: CharacterData, cfg: BalanceConfig) -> float:
	var over := ch.last_birthday_age - cfg.physical_decline_age
	if over <= 0:
		return 1.0
	return maxf(cfg.physical_factor_floor, 1.0 - over * cfg.physical_decline_per_year)


## Tactical wisdom grows with every year lived since the journey began.
static func wisdom_bonus(ch: CharacterData, cfg: BalanceConfig) -> float:
	return minf(cfg.wisdom_max, maxf(0.0, ch.last_birthday_age - cfg.start_age) * cfg.wisdom_per_year)


## Records reaching `new_age`. Returns {"physical": factor, "wisdom": bonus} for the HUD.
static func apply_birthday(ch: CharacterData, new_age: int, cfg: BalanceConfig) -> Dictionary:
	ch.last_birthday_age = new_age
	return {"physical": physical_factor(ch, cfg), "wisdom": wisdom_bonus(ch, cfg)}
