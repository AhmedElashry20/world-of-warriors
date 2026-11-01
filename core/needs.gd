class_name Needs
extends RefCounted
## Hunger, thirst, eating, drinking and sleep. Pure rules on CharacterData.


## Advances food and water by `game_hours`. activity multiplies both (1, sprint, swim);
## hour picks the water rate (midday heat, night).
static func tick(ch: CharacterData, game_hours: float, activity: float, hour: float, sleeping: bool, cfg: BalanceConfig) -> void:
	if game_hours <= 0.0:
		return
	var k := game_hours * activity * (cfg.sleep_needs_rate if sleeping else 1.0)
	ch.hunger = maxf(0.0, ch.hunger - cfg.food_per_game_hour * k)
	ch.thirst = maxf(0.0, ch.thirst - water_rate(hour, cfg) * k)


static func water_rate(hour: float, cfg: BalanceConfig) -> float:
	if hour >= cfg.hot_start_hour and hour < cfg.hot_end_hour:
		return cfg.water_per_game_hour_hot
	if is_night(hour, cfg):
		return cfg.water_per_game_hour_night
	return cfg.water_per_game_hour


static func is_night(hour: float, cfg: BalanceConfig) -> bool:
	return hour < cfg.night_end_hour or hour >= cfg.night_start_hour


## Real-time body upkeep: critical hunger or thirst drains health; otherwise the body heals,
## but an injured body stops healing at the injury threshold. Health never drops below 1 here
## (there is no death system yet).
static func tick_health(ch: CharacterData, dt: float, cfg: BalanceConfig) -> void:
	if dt <= 0.0:
		return
	var drain := 0.0
	if ch.thirst < cfg.needs_critical_threshold:
		drain += cfg.critical_water_health_per_sec
	if ch.hunger < cfg.needs_critical_threshold:
		drain += cfg.critical_food_health_per_sec
	if drain > 0.0:
		ch.health = maxf(1.0, ch.health - drain * dt)
	elif ch.hunger > cfg.needs_low_threshold and ch.thirst > cfg.needs_low_threshold:
		# Injured (at or below the threshold): natural healing stops there until a medkit. At it,
		# not only below it, or the next tick would heal on past it.
		var cap := Vitals.max_health(ch, cfg)
		if ch.health <= Vitals.injury_threshold(ch, cfg):
			cap = Vitals.injury_threshold(ch, cfg)
		if ch.health < cap:
			ch.health = minf(cap, ch.health + cfg.health_regen_per_sec * dt)


## Multiplier on maximum stamina (hungry characters have less in the tank).
static func stamina_factor(ch: CharacterData, cfg: BalanceConfig) -> float:
	return 1.0 - cfg.low_food_stamina_penalty if ch.hunger < cfg.needs_low_threshold else 1.0


## Multiplier on stamina regeneration (thirst slows recovery).
static func regen_factor(ch: CharacterData, cfg: BalanceConfig) -> float:
	return 1.0 - cfg.low_water_regen_penalty if ch.thirst < cfg.needs_low_threshold else 1.0


static func add_item(ch: CharacterData, id: String, count: int = 1) -> void:
	if count > 0:
		ch.supplies[id] = mini(int(ch.supplies.get(id, 0)) + count, 999)


static func take_item(ch: CharacterData, id: String, count: int = 1) -> bool:
	var have := int(ch.supplies.get(id, 0))
	if count <= 0 or have < count:
		return false
	if have == count:
		ch.supplies.erase(id)
	else:
		ch.supplies[id] = have - count
	return true


## Eats one item. Raw food always tires you. Returns {"ok": bool, "error": key, "sick": bool}.
static func eat(ch: CharacterData, id: String, catalog: ItemCatalog, cfg: BalanceConfig) -> Dictionary:
	if not catalog.is_edible(id):
		return {"ok": false, "error": "needs.err_not_food", "sick": false}
	if not take_item(ch, id):
		return {"ok": false, "error": "needs.err_none_left", "sick": false}
	var def := catalog.get_def(id)
	ch.hunger = minf(100.0, ch.hunger + float(def.get("food", 0.0)))
	ch.thirst = minf(100.0, ch.thirst + float(def.get("water", 0.0)))
	ch.stats["meals"] = float(ch.stats.get("meals", 0.0)) + 1.0
	var sick := bool(def.get("raw", false))
	if sick:
		ch.fatigue = minf(100.0, ch.fatigue + cfg.raw_food_fatigue)
	return {"ok": true, "error": "", "sick": sick}


## Drinks one draught from the flask. Returns the millilitres drunk (0 if empty).
static func drink_flask(ch: CharacterData, cfg: BalanceConfig) -> float:
	var ml := minf(cfg.drink_ml, ch.flask_ml)
	if ml <= 0.0:
		return 0.0
	ch.flask_ml -= ml
	ch.thirst = minf(100.0, ch.thirst + ml * cfg.water_per_ml)
	return ml


static func drink_from_source(ch: CharacterData) -> void:
	ch.thirst = 100.0


static func refill_flask(ch: CharacterData, cfg: BalanceConfig) -> float:
	var added := cfg.flask_capacity_ml - ch.flask_ml
	ch.flask_ml = cfg.flask_capacity_ml
	return added


static func can_sleep(ch: CharacterData, hour: float, cfg: BalanceConfig) -> bool:
	return hour >= 20.0 or hour < cfg.wake_hour - 1.0 or ch.fatigue >= cfg.sleep_min_fatigue


## In-game hours from `hour` until the next wake-up time (at least one hour).
static func hours_until_wake(hour: float, cfg: BalanceConfig) -> float:
	var h := fposmod(cfg.wake_hour - hour, 24.0)
	return h if h >= 1.0 else h + 24.0


## Applies a night's sleep: needs fall at the sleeping rate, fatigue is cleared, and health
## recovers as far as the injury threshold allows.
static func sleep(ch: CharacterData, hours: float, cfg: BalanceConfig) -> void:
	tick(ch, hours, 1.0, 0.0, true, cfg)
	tick_health(ch, hours * 3600.0 / maxf(1.0, cfg.game_seconds_per_real_second), cfg)
	ch.fatigue = 0.0
	ch.stats["nights_slept"] = float(ch.stats.get("nights_slept", 0.0)) + 1.0
