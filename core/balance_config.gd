class_name BalanceConfig
extends Resource
## Every tunable gameplay number lives here. Designers edit res://data/balance.tres in the
## editor; gameplay code reads these values instead of hardcoding them. Starting values follow
## PROJECT_NOTES.md section 4 and the browser prototype.

@export_group("Character start")
@export var start_age: int = 18
## Every attribute starts here; creation adds creation_points on top, at most
## attribute_max_at_creation per attribute.
@export var attribute_base: float = 5.0
@export var creation_points: int = 6
@export var attribute_max_at_creation: float = 9.0
@export var skill_start: float = 50.0

@export_group("Server")
## A dedicated server's idle frames (the engine's own loop, which reads the sockets and runs the
## scripts' _process) are held to this many times the physics rate, 1.0 = one a tick; 0 = not
## held (about 145 a second headless against the 60 ticks). Never a host's or a client's.
## `--wow-server-fps=N` overrides it with a frame rate (0 = not held).
@export var server_frame_cap_ratio: float = 1.0

@export_group("Caps")
@export var attribute_cap: float = 20.0
@export var attribute_floor: float = 1.0
@export var skill_cap: float = 100.0

@export_group("Progression")
## XP to the next level = round(xp_level_base * level ^ xp_level_exponent).
@export var xp_level_base: float = 100.0
@export var xp_level_exponent: float = 1.5
@export var max_level: int = 60
@export var attribute_points_per_level: int = 1
## Skill gain = base * (1 - skill / cap) ^ power.
@export var diminishing_power: float = 1.3
## Practice units per in-game day before an activity's gains are halved.
@export var daily_soft_limit: float = 8.0
@export var xp_per_training_unit: float = 4.0
## Activity -> {skill: base gain}. Skills only grow from their own activity.
@export var activities: Dictionary = {
	"sprint": {"fitness": 0.3},
	"jump": {"fitness": 0.05},
	"strike": {"melee": 1.5},
	"march": {"fitness": 0.15},
}

@export_group("Time")
## 60 means one real minute is one in-game hour (a day lasts 24 real minutes).
@export var game_seconds_per_real_second: float = 60.0
@export var days_per_year: int = 365
@export var start_hour: float = 8.0
@export var autosave_interval_sec: float = 300.0

@export_group("Aging")
## Physical factor is 1 until this age, then falls per year down to the floor.
@export var physical_decline_age: int = 28
@export var physical_decline_per_year: float = 0.01
@export var physical_factor_floor: float = 0.8
## Tactical wisdom bonus = min(max, (age - start_age) * per_year); it boosts Tactics gains.
@export var wisdom_per_year: float = 0.008
@export var wisdom_max: float = 0.15

@export_group("Lineage")
## The heirloom (docs/IDEAS.md 4): a warrior may retire from this age; his heir starts with a
## share of what his teacher gained in the skills he teaches (Lineage.HEIR_SKILLS), at most
## heir_skill_max points each.
@export var retire_age: int = 45
@export var heir_skill_share: float = 0.1
@export var heir_skill_max: float = 5.0

@export_group("Vitals")
## Max health = health_base + health_per_endurance * Endurance.
@export var health_base: float = 80.0
@export var health_per_endurance: float = 4.0
## Max stamina = (stamina_base + stamina_per_attribute * Stamina) * age * fatigue * food.
@export var stamina_base: float = 70.0
@export var stamina_per_attribute: float = 6.0
@export var sprint_stamina_per_sec: float = 16.0
@export var jump_stamina_cost: float = 8.0
@export var strike_stamina_cost: float = 7.0
@export var stamina_regen_per_sec: float = 12.0
@export var stamina_regen_delay: float = 1.0
## Fatigue gained per stamina point spent, before the endurance modifier.
@export var fatigue_per_exertion: float = 0.08
## Each Endurance point above the base cuts fatigue gain by this share.
@export var endurance_fatigue_reduction: float = 0.03
@export var fatigue_recovery_per_sec: float = 0.25
@export var resting_fatigue_recovery_per_sec: float = 3.0
## Max stamina falls by this share per fatigue point (0.004 = -40% at 100 fatigue).
@export var fatigue_stamina_per_point: float = 0.004
@export var fatigue_speed_penalty: float = 0.25
## Below this share of maximum health the character is injured: slower, and natural healing
## stops at the threshold.
@export var injury_health_fraction: float = 0.3
@export var injury_speed_penalty: float = 0.25
## Falls (the Unreal rules' Wow::Wounds::Fall, the same numbers): landing faster than
## fall_safe_speed m/s down (a drop of about 3.3 m) costs fall_damage_per_mps health for each m/s
## past it: a drop from a first floor's roof (about 6 m) some 34, from a second's (9 m) some 64.
@export var fall_safe_speed: float = 8.0
@export var fall_damage_per_mps: float = 12.0
## A broken or hurt leg (Wow::Wounds, the same numbers): a landing faster than this breaks it; a
## bullet in the leg this hard hurts it; with it the body goes at wound_leg_speed of its pace (a
## limp) until a first-aid kit mends it.
@export var fall_fracture_speed: float = 10.0
@export var limb_from: float = 15.0
@export var wound_leg_speed: float = 0.72
## Swimming (PROJECT_NOTES.md section 4: water deeper than 1.2 m): the share of the run's speed (0.42), the
## stamina it costs a second moving and (the share of that) treading water, and what a body with
## none left loses a second (drowning). No weapons, no jump, no sprint in the water.
@export var swim_speed_factor: float = 0.42
@export var swim_stamina_per_sec: float = 5.0
@export var swim_tread_share: float = 0.4
@export var drown_damage_per_sec: float = 10.0
## A hurt arm (a weapon's hit on it of limb_from or more): every weapon's cone this much wider (the
## aim shakes) and its kick this much stronger (the arm holds it less well), until a first-aid kit
## mends it (Wow::Wounds's WoundArmAim). The owner: "a shot in the arm, the aim is weak".
@export var wound_arm_aim: float = 1.6
@export var wound_arm_kick: float = 1.3
## Breath in a fight (the online game): the most a soldier has (the Life mode's base with the
## attributes' start, 70 + 6 x 5), spent sprinting and jumping at the Life mode's rates
## (fight_sprint_per_sec, fight_jump_cost, by the ground's effort: sand costs more) and coming
## back after fight_regen_delay at fight_regen_per_sec (half as fast again with the pills'
## energy). Run dry, no sprint until it is back to fight_stamina_back; below fight_stamina_shaky the
## aim shakes (fight_stamina_aim on the cone).
@export var fight_stamina: float = 100.0
## The fight's own rates (since 2026-12-12; the Life mode keeps sprint_stamina_per_sec and the
## rest): the owner tried the phone build and the breath ran out in some 6 s of sprint ("the
## player tires very fast"). As in PUBG, Warzone and Call of Duty Mobile, a sprint now runs long:
## about 40 s on a road (fight_sprint_per_sec), 32 s on sand, and comes back whole in some 6 s.
@export var fight_sprint_per_sec: float = 2.5
@export var fight_jump_cost: float = 4.0
@export var fight_regen_per_sec: float = 18.0
@export var fight_regen_delay: float = 0.8
@export var fight_stamina_back: float = 25.0
@export var fight_stamina_shaky: float = 20.0
@export var fight_stamina_aim: float = 1.15
## Bleeding (Wow::Wounds, the same numbers): a weapon's hit of bleed_from or more (not the head)
## opens a wound that bleeds health a second, the torso's or a limb's, adding up to bleed_max; one
## bleeding bleed_clots_below or less clots by itself, bleed_clot_per_sec a second; a bandage, a
## first-aid kit or a syringe stops it.
@export var bleed_from: float = 10.0
@export var bleed_torso: float = 0.25
@export var bleed_limb: float = 0.18
@export var bleed_max: float = 1.5
@export var bleed_clots_below: float = 0.2
@export var bleed_clot_per_sec: float = 0.002


## The bleeding after a weapon's hit of `damage` (`head`, `limb`: where) on a body bleeding `rate`.
func bleed_after_hit(rate: float, damage: float, head: bool, limb: bool) -> float:
	if not is_finite(damage) or damage < bleed_from or head:
		return rate
	return minf(maxf(0.0, bleed_max), maxf(0.0, rate) + (bleed_limb if limb else bleed_torso))


## Bleeding `rate` for `dt` seconds: [the health lost, the rate after (a small wound clots)].
func bleed_step(rate: float, dt: float) -> Array:
	if not is_finite(rate) or rate <= 0.0 or not is_finite(dt) or dt <= 0.0:
		return [0.0, maxf(0.0, rate) if is_finite(rate) else 0.0]
	var after := rate
	if rate <= bleed_clots_below:
		after = maxf(0.0, rate - bleed_clot_per_sec * dt)
	return [rate * dt, after]


## The health a landing at `impact_speed` m/s down costs.
func fall_damage(impact_speed: float) -> float:
	if not is_finite(impact_speed) or impact_speed <= fall_safe_speed:
		return 0.0
	return (impact_speed - fall_safe_speed) * maxf(0.0, fall_damage_per_mps)
## Carry capacity = carry_base + carry_per_strength * Strength kg; over it, speed falls.
@export var carry_base: float = 20.0
@export var carry_per_strength: float = 1.5
@export var overload_speed_penalty: float = 0.35

@export_group("Movement")
## A soldier with a rifle and kit (the owner: "the player is too fast and the jump unreal"): a walk,
## a jog with the stick right forward, a sprint; a jump of about half a metre (v^2 / 2g: 3.2 m/s
## up is 0.52 m; it was 4.6, 1.08 m). Climbing onto things is its own move (vault / climb).
@export var walk_speed: float = 1.6
@export var run_speed: float = 3.8
@export var sprint_speed: float = 5.6
@export var crouch_speed: float = 1.6
@export var jump_velocity: float = 3.2
## Per attribute point above the base.
@export var agility_speed_per_point: float = 0.03
@export var agility_jump_per_point: float = 0.02
@export var reflexes_strike_per_point: float = 0.02
@export var sprint_training_meters: float = 25.0
@export var strike_duration: float = 0.45
@export var strike_reach: float = 1.5
## Effort-weighted metres of hard going (sand, wind, uphill) that count as one "march" bout.
@export var march_training_units: float = 20.0

@export_group("Needs")
## Food and water run from 100 (satisfied) to 0. Rates are per in-game hour.
@export var food_per_game_hour: float = 1.6
@export var water_per_game_hour: float = 3.2
## Water rate in the midday heat (hot_start_hour..hot_end_hour) and at night.
@export var water_per_game_hour_hot: float = 4.4
@export var water_per_game_hour_night: float = 2.0
@export var hot_start_hour: float = 10.0
@export var hot_end_hour: float = 17.0
## Night is before night_end_hour or from night_start_hour.
@export var night_start_hour: float = 19.0
@export var night_end_hour: float = 5.5
@export var sprint_needs_multiplier: float = 1.8
@export var swim_needs_multiplier: float = 1.5
@export var needs_low_threshold: float = 25.0
@export var low_food_stamina_penalty: float = 0.2
@export var low_water_regen_penalty: float = 0.4
## Below this, health drains every real second.
@export var needs_critical_threshold: float = 5.0
@export var critical_water_health_per_sec: float = 0.6
@export var critical_food_health_per_sec: float = 0.35
## Natural healing per real second while food and water are above the low threshold.
@export var health_regen_per_sec: float = 0.8
@export var sleep_needs_rate: float = 0.5
@export var wake_hour: float = 6.0
@export var sleep_min_fatigue: float = 35.0
@export var flask_capacity_ml: float = 1000.0
@export var drink_ml: float = 250.0
@export var water_per_ml: float = 0.1
## Eating raw meat always tires you.
@export var raw_food_fatigue: float = 25.0
@export var cook_seconds: float = 8.0
## Seconds a finished dish can stay on the fire before it burns.
@export var burn_seconds: float = 15.0
@export var dates_per_palm: int = 3
@export var daily_rations: Dictionary = {"item.meat_raw": 2, "item.bread": 1}

@export_group("Terrain")
## Per surface: speed multiplier and stamina/effort multiplier.
@export var surfaces: Dictionary = {
	"road": {"speed": 1.0, "stamina": 1.0},
	"gravel": {"speed": 0.95, "stamina": 1.05},
	"grass": {"speed": 0.95, "stamina": 1.0},
	"rock": {"speed": 0.9, "stamina": 1.15},
	"sand": {"speed": 0.86, "stamina": 1.25},
	"water": {"speed": 0.7, "stamina": 1.3},
}
## Speed lost per unit of uphill grade (rise/run), capped by max_uphill_penalty.
@export var uphill_speed_penalty: float = 1.8
@export var max_uphill_penalty: float = 0.65
## Speed gained per unit of downhill grade, capped by downhill_speed_bonus.
@export var downhill_speed_per_grade: float = 0.5
@export var downhill_speed_bonus: float = 0.12
## Extra effort per unit of uphill grade, capped by max_uphill_effort.
@export var uphill_stamina: float = 2.0
@export var max_uphill_effort: float = 1.2
## Fatigue per second per unit of effort above 1.0 while moving (before endurance).
@export var strain_fatigue_per_sec: float = 0.5

@export_group("Wind")
## Wind speeds in metres per second; strength 0..1 maps onto min..max.
@export var wind_min_speed: float = 3.0
@export var wind_max_speed: float = 17.0
## Strength = calm + gust_strength * gust (0..1).
@export var wind_calm_strength: float = 0.12
@export var wind_gust_strength: float = 0.6
@export var wind_gust_period: float = 9.0
## How fast the prevailing direction wanders (radians per real second).
@export var wind_direction_drift: float = 0.015
## Speed change at full strength straight into / with the wind.
@export var wind_headwind_max_penalty: float = 0.32
@export var wind_tailwind_max_bonus: float = 0.06
## Extra effort at full strength straight into the wind.
@export var wind_max_effort: float = 0.6

@export_group("Weather")
## The share of the enemy's sight left in the hardest rain (AiSenses.rain_sight; the Unreal rules'
## WeatherRainSight, the same number).
@export var weather_rain_sight: float = 0.65
## The share of footsteps' range the enemy hears in the hardest rain (AiSenses.rain_hearing; the
## Unreal rules' WeatherRainHearing, the same number).
@export var weather_rain_hearing: float = 0.6

@export_group("Night vision")
## The scene's light under the moon (0..1 of daylight): what the goggles lift from (as Unreal's
## SunNightLight).
@export var sun_night_light: float = 0.04
## The goggles (Wow::NightVision in the Unreal rules, the same numbers): the most gain, the light
## they lift the scene to, the most grain (at the most gain), and the light above which they wash out.
@export var nvg_gain_max: float = 12.0
@export var nvg_target_light: float = 0.4
@export var nvg_grain_max: float = 0.6
@export var nvg_wash_above: float = 0.35
