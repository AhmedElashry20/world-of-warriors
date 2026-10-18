class_name Vitals
extends RefCounted
## Stamina and fatigue simulation for one character. Stamina is short-term (seconds); fatigue
## builds with exertion, lowers maximum stamina and movement speed, and recovers with rest.

var stamina: float = 0.0
var regen_cooldown: float = 0.0


static func max_stamina(ch: CharacterData, cfg: BalanceConfig) -> float:
	var base := cfg.stamina_base + float(ch.attributes["stamina"]) * cfg.stamina_per_attribute
	return base * (1.0 - ch.fatigue / 100.0 * cfg.fatigue_max_stamina_penalty) * Needs.stamina_factor(ch, cfg)


## Higher endurance means less fatigue for the same effort (x1.5 at 0, x0.5 at 100).
static func fatigue_rate(ch: CharacterData, cfg: BalanceConfig) -> float:
	return cfg.fatigue_per_exertion * (1.5 - float(ch.attributes["endurance"]) / 100.0)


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
		ch.fatigue = minf(100.0, ch.fatigue + (effort - 1.0) * cfg.strain_fatigue_per_sec * dt * (1.5 - float(ch.attributes["endurance"]) / 100.0))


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


## Movement multiplier from agility, fatigue and injury.
static func speed_factor(ch: CharacterData, cfg: BalanceConfig) -> float:
	var f := 1.0 + (float(ch.attributes["agility"]) - 50.0) / 50.0 * cfg.agility_speed_bonus
	f *= 1.0 - ch.fatigue / 100.0 * cfg.fatigue_speed_penalty
	if is_injured(ch, cfg):
		f *= 1.0 - cfg.injury_speed_penalty
	return f


static func max_health(_ch: CharacterData, cfg: BalanceConfig) -> float:
	return cfg.health_max


static func injury_threshold(ch: CharacterData, cfg: BalanceConfig) -> float:
	return max_health(ch, cfg) * cfg.injury_health_fraction


static func is_injured(ch: CharacterData, cfg: BalanceConfig) -> bool:
	return ch.health < injury_threshold(ch, cfg)


static func jump_factor(ch: CharacterData, cfg: BalanceConfig) -> float:
	return 1.0 + (float(ch.attributes["agility"]) - 50.0) / 50.0 * cfg.agility_jump_bonus
