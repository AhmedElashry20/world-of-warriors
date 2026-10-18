class_name Progression
extends RefCounted
## Experience, training gains and aging. All functions are static and deterministic so they
## can be unit-tested and later executed by an authoritative server.


static func xp_for_level(level: int, cfg: BalanceConfig) -> float:
	return cfg.xp_level_base * pow(float(level), cfg.xp_level_exponent)


## Adds experience and returns the number of levels gained.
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
	return gained


## 1.0 for the first practice of the day, falling as the same activity is repeated that day.
static func practice_multiplier(ch: CharacterData, activity: String, day: int, cfg: BalanceConfig) -> float:
	var rec: Variant = ch.practice.get(activity, {})
	var amount := 0.0
	if rec is Dictionary and int(rec.get("day", -1)) == day:
		amount = float(rec.get("amount", 0.0))
	return 1.0 / (1.0 + amount / cfg.daily_soft_limit)


static func gain_for(value: float, base: float, intensity: float, multiplier: float, cap: float, cfg: BalanceConfig) -> float:
	var remaining := clampf((cap - value) / cap, 0.0, 1.0)
	return base * intensity * pow(remaining, cfg.diminishing_power) * multiplier


## Applies one bout of an activity. Returns {"gains": {target: amount}, "levels": int}.
static func train(ch: CharacterData, activity: String, intensity: float, day: int, cfg: BalanceConfig) -> Dictionary:
	var result := {"gains": {}, "levels": 0}
	var spec: Variant = cfg.activities.get(activity, {})
	if not (spec is Dictionary) or spec.is_empty() or intensity <= 0.0:
		return result
	var mult := practice_multiplier(ch, activity, day, cfg)
	var physical := false
	for target in spec:
		var base := float(spec[target])
		var t := String(target)
		var g := 0.0
		if t.begins_with("skill:"):
			var key := t.substr(6)
			if not ch.skills.has(key):
				continue
			var v := float(ch.skills[key])
			g = minf(gain_for(v, base, intensity, mult, cfg.skill_cap, cfg), cfg.skill_cap - v)
			ch.skills[key] = v + g
		else:
			if not ch.attributes.has(t):
				continue
			var v := float(ch.attributes[t])
			g = minf(gain_for(v, base, intensity, mult, cfg.attribute_cap, cfg), cfg.attribute_cap - v)
			ch.attributes[t] = v + g
			if t in CharacterData.PHYSICAL_KEYS:
				physical = true
		result["gains"][t] = g
	var rec: Variant = ch.practice.get(activity, {})
	var today := 0.0
	if rec is Dictionary and int(rec.get("day", -1)) == day:
		today = float(rec.get("amount", 0.0))
	ch.practice[activity] = {"day": day, "amount": today + intensity}
	if physical:
		ch.stats["training_this_year"] = float(ch.stats.get("training_this_year", 0.0)) + intensity
	result["levels"] = add_xp(ch, cfg.xp_per_training_unit * intensity * mult, cfg)
	return result


## Applies the yearly aging step on reaching `new_age`. Young characters mature, older ones lose
## physical edge slowly (less if they trained during the year), and tactical sense keeps growing.
## Returns {attribute: delta}.
static func apply_birthday(ch: CharacterData, new_age: int, cfg: BalanceConfig) -> Dictionary:
	var deltas := {}
	var trained := clampf(float(ch.stats.get("training_this_year", 0.0)) / cfg.yearly_training_target, 0.0, 1.0)
	var physical_change := 0.0
	if new_age <= cfg.physical_peak_age:
		physical_change = cfg.maturation_per_year
	elif new_age >= cfg.decline_start_age:
		physical_change = -cfg.decline_per_year * (1.0 - cfg.training_maintenance * trained)
	if physical_change != 0.0:
		for key in CharacterData.PHYSICAL_KEYS:
			var before := float(ch.attributes[key])
			var after := clampf(before + physical_change, cfg.attribute_floor, cfg.attribute_cap)
			ch.attributes[key] = after
			if after != before:
				deltas[key] = after - before
	var tb := float(ch.attributes["tactical"])
	var ta := minf(cfg.attribute_cap, tb + cfg.tactical_gain_per_year)
	ch.attributes["tactical"] = ta
	if ta != tb:
		deltas["tactical"] = ta - tb
	ch.stats["training_this_year"] = 0.0
	ch.last_birthday_age = new_age
	return deltas
