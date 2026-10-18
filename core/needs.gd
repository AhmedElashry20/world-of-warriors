class_name Needs
extends RefCounted
## Hunger, thirst, eating, drinking and sleep. Pure rules on CharacterData.


## Advances needs by `game_hours`. effort is the movement effort (1.0 = easy), hot is midday sun.
static func tick(ch: CharacterData, game_hours: float, effort: float, hot: bool, sleeping: bool, cfg: BalanceConfig) -> void:
	if game_hours <= 0.0:
		return
	var work := 1.0 + maxf(0.0, effort - 1.0) * cfg.exertion_needs_multiplier
	var rate := cfg.sleep_needs_rate if sleeping else 1.0
	ch.hunger = maxf(0.0, ch.hunger - cfg.hunger_per_game_hour * game_hours * work * rate)
	ch.thirst = maxf(0.0, ch.thirst - cfg.thirst_per_game_hour * game_hours * work * rate * (cfg.heat_thirst_multiplier if hot else 1.0))
	if ch.hunger <= 0.0 or ch.thirst <= 0.0:
		# Starving or dehydrated: health falls, but never below 1 (no death system yet).
		ch.health = maxf(1.0, ch.health - cfg.starvation_health_per_hour * game_hours)
	elif ch.hunger > 50.0 and ch.thirst > 50.0:
		ch.health = minf(cfg.health_max, ch.health + cfg.health_regen_per_hour * game_hours)


## Multiplier on maximum stamina (hungry characters have less in the tank).
static func stamina_factor(ch: CharacterData, cfg: BalanceConfig) -> float:
	return 1.0 - cfg.low_hunger_stamina_penalty if ch.hunger < cfg.needs_low_threshold else 1.0


## Multiplier on stamina regeneration (thirst slows recovery).
static func regen_factor(ch: CharacterData, cfg: BalanceConfig) -> float:
	return 1.0 - cfg.low_thirst_regen_penalty if ch.thirst < cfg.needs_low_threshold else 1.0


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


## Eats one item. roll in [0,1) decides raw-food sickness (pass a random number; tests pass fixed ones).
## Returns {"ok": bool, "error": key, "sick": bool}.
static func eat(ch: CharacterData, id: String, catalog: ItemCatalog, roll: float, cfg: BalanceConfig) -> Dictionary:
	if not catalog.is_edible(id):
		return {"ok": false, "error": "needs.err_not_food", "sick": false}
	if not take_item(ch, id):
		return {"ok": false, "error": "needs.err_none_left", "sick": false}
	var def := catalog.get_def(id)
	ch.hunger = minf(100.0, ch.hunger + float(def.get("food", 0.0)))
	ch.thirst = minf(100.0, ch.thirst + float(def.get("water", 0.0)))
	ch.stats["meals"] = float(ch.stats.get("meals", 0.0)) + 1.0
	var sick := bool(def.get("raw", false)) and roll < cfg.raw_food_sickness_chance
	if sick:
		ch.health = maxf(1.0, ch.health - cfg.raw_food_sickness_health)
		ch.fatigue = minf(100.0, ch.fatigue + 10.0)
	return {"ok": true, "error": "", "sick": sick}


## Drinks one draught from the flask. Returns the millilitres drunk (0 if empty).
static func drink_flask(ch: CharacterData, cfg: BalanceConfig) -> float:
	var ml := minf(cfg.drink_ml, ch.flask_ml)
	if ml <= 0.0:
		return 0.0
	ch.flask_ml -= ml
	ch.thirst = minf(100.0, ch.thirst + ml * cfg.thirst_per_ml)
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


## Applies a night's sleep: needs fall at the sleeping rate, fatigue is cleared, health recovers.
static func sleep(ch: CharacterData, hours: float, cfg: BalanceConfig) -> void:
	tick(ch, hours, 1.0, false, true, cfg)
	ch.fatigue = 0.0
	ch.stats["nights_slept"] = float(ch.stats.get("nights_slept", 0.0)) + 1.0
