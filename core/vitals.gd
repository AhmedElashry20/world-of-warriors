class_name Vitals
extends RefCounted
## Stamina and fatigue simulation for one character. Stamina is short-term (seconds); fatigue
## builds with exertion, lowers maximum stamina and movement speed, and recovers with rest.

var stamina: float = 0.0
var regen_cooldown: float = 0.0


## (70 + 6 x Stamina) x age factor x (1 - fatigue x 0.004) x (hungry ? 0.8 : 1).
static func max_stamina(ch: CharacterData, cfg: BalanceConfig) -> float:
	var base := cfg.stamina_base + float(ch.attributes["stamina"]) * cfg.stamina_per_attribute
	return base * Progression.physical_factor(ch, cfg) * maxf(0.0, 1.0 - ch.fatigue * cfg.fatigue_stamina_per_point) * Needs.stamina_factor(ch, cfg)


## 80 + 4 x Endurance.
static func max_health(ch: CharacterData, cfg: BalanceConfig) -> float:
	return cfg.health_base + float(ch.attributes.get("endurance", cfg.attribute_base)) * cfg.health_per_endurance


## Higher endurance means less fatigue for the same effort.
static func endurance_factor(ch: CharacterData, cfg: BalanceConfig) -> float:
	return clampf(1.0 - (float(ch.attributes["endurance"]) - cfg.attribute_base) * cfg.endurance_fatigue_reduction, 0.4, 1.5)


static func fatigue_rate(ch: CharacterData, cfg: BalanceConfig) -> float:
	return cfg.fatigue_per_exertion * endurance_factor(ch, cfg)


## Sprinting costs less as Fitness grows (x1.25 at 0, x1.0 at 50, x0.75 at 100).
static func sprint_cost_factor(ch: CharacterData) -> float:
	return 1.25 - float(ch.skills.get("fitness", 50.0)) / 200.0


## 20 + 1.5 x Strength kg.
static func carry_capacity(ch: CharacterData, cfg: BalanceConfig) -> float:
	return cfg.carry_base + float(ch.attributes["strength"]) * cfg.carry_per_strength


static func is_overloaded(ch: CharacterData, cfg: BalanceConfig, catalog: ItemCatalog) -> bool:
	return catalog.load_kg(ch) > carry_capacity(ch, cfg)


func reset(ch: CharacterData, cfg: BalanceConfig) -> void:
	stamina = max_stamina(ch, cfg)
	regen_cooldown = 0.0


## Spends a fixed cost (jump, strike). Fails without spending if there is not enough stamina.
func spend(ch: CharacterData, amount: float, cfg: BalanceConfig) -> bool:
	if stamina < amount:
		return false
	_exert(ch, amount, cfg)
	return true


## Continuous drain (sprinting). Returns false once stamina is exhausted.
func drain(ch: CharacterData, amount: float, cfg: BalanceConfig) -> bool:
	var used := minf(stamina, amount)
	_exert(ch, used, cfg)
	return stamina > 0.0


## Sustained hard going (sand, headwind, climbing) builds fatigue even without sprinting.
func strain(ch: CharacterData, effort: float, dt: float, cfg: BalanceConfig) -> void:
	if effort > 1.0:
		ch.fatigue = minf(100.0, ch.fatigue + (effort - 1.0) * cfg.strain_fatigue_per_sec * dt * endurance_factor(ch, cfg))


## regen_scale < 1 slows stamina recovery while working hard.
func tick(ch: CharacterData, dt: float, resting: bool, cfg: BalanceConfig, regen_scale: float = 1.0) -> void:
	var recovery := cfg.resting_fatigue_recovery_per_sec if resting else cfg.fatigue_recovery_per_sec
	ch.fatigue = maxf(0.0, ch.fatigue - recovery * dt)
	# Time left over after the regen delay expires still counts toward regeneration.
	var waited := minf(regen_cooldown, dt)
	regen_cooldown -= waited
	stamina += cfg.stamina_regen_per_sec * (2.0 if resting else 1.0) * regen_scale * (dt - waited)
	stamina = clampf(stamina, 0.0, max_stamina(ch, cfg))


func _exert(ch: CharacterData, amount: float, cfg: BalanceConfig) -> void:
	stamina -= amount
	ch.fatigue = minf(100.0, ch.fatigue + amount * fatigue_rate(ch, cfg))
	regen_cooldown = cfg.stamina_regen_delay


## Movement multiplier from agility, age, fatigue and injury (load is applied by the caller,
## which knows the item catalog).
static func speed_factor(ch: CharacterData, cfg: BalanceConfig) -> float:
	var f := 1.0 + (float(ch.attributes["agility"]) - cfg.attribute_base) * cfg.agility_speed_per_point
	f *= Progression.physical_factor(ch, cfg)
	f *= 1.0 - ch.fatigue / 100.0 * cfg.fatigue_speed_penalty
	if is_injured(ch, cfg):
		f *= 1.0 - cfg.injury_speed_penalty
	return f


static func injury_threshold(ch: CharacterData, cfg: BalanceConfig) -> float:
	return max_health(ch, cfg) * cfg.injury_health_fraction


static func is_injured(ch: CharacterData, cfg: BalanceConfig) -> bool:
	# At the threshold too: natural healing stops there, so a body healed back to it stays
	# injured until a medkit.
	return ch.health <= injury_threshold(ch, cfg)


static func jump_factor(ch: CharacterData, cfg: BalanceConfig) -> float:
	return 1.0 + (float(ch.attributes["agility"]) - cfg.attribute_base) * cfg.agility_jump_per_point


## Strike speed from Reflexes: higher is faster (shorter duration multiplier).
static func strike_time_factor(ch: CharacterData, cfg: BalanceConfig) -> float:
	return clampf(1.0 - (float(ch.attributes["reflexes"]) - cfg.attribute_base) * cfg.reflexes_strike_per_point, 0.6, 1.2)
