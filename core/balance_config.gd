class_name BalanceConfig
extends Resource
## Every tunable gameplay number lives here. Designers edit res://data/balance.tres in the
## editor; gameplay code reads these values instead of hardcoding them.

@export_group("Character start")
@export var start_age: int = 18
@export var attribute_base: float = 50.0
@export var attribute_min_at_creation: float = 35.0
@export var attribute_max_at_creation: float = 65.0
@export var skill_start: float = 50.0

@export_group("Caps")
@export var attribute_cap: float = 100.0
@export var attribute_floor: float = 10.0
@export var skill_cap: float = 100.0

@export_group("Progression")
@export var xp_level_base: float = 120.0
@export var xp_level_exponent: float = 1.55
@export var max_level: int = 60
## Gains scale by ((cap - value) / cap) ^ power, so each point is harder than the last.
@export var diminishing_power: float = 1.6
## Practice units per in-game day before an activity's gains are halved.
@export var daily_soft_limit: float = 8.0
@export var xp_per_training_unit: float = 4.0
## Activity -> {target: base gain}. Targets prefixed "skill:" raise skills, others raise attributes.
@export var activities: Dictionary = {
	"sprint": {"stamina": 0.35, "endurance": 0.25},
	"jump": {"agility": 0.12},
	"strike": {"skill:melee": 0.30, "strength": 0.06, "reflexes": 0.08},
	"march": {"endurance": 0.15, "stamina": 0.05},
}

@export_group("Time")
## 60 means one real minute is one in-game hour (a day lasts 24 real minutes).
@export var game_seconds_per_real_second: float = 60.0
@export var days_per_year: int = 365
@export var start_hour: float = 8.0
@export var autosave_interval_sec: float = 300.0

@export_group("Aging")
@export var physical_peak_age: int = 27
@export var decline_start_age: int = 33
@export var maturation_per_year: float = 1.0
@export var decline_per_year: float = 0.6
## Share of yearly physical decline cancelled by a full year of regular training.
@export var training_maintenance: float = 0.75
## Physical practice units per year that count as "regular training".
@export var yearly_training_target: float = 120.0
@export var tactical_gain_per_year: float = 0.5

@export_group("Vitals")
@export var health_max: float = 100.0
@export var stamina_base: float = 70.0
@export var stamina_per_attribute: float = 0.8
@export var sprint_stamina_per_sec: float = 16.0
@export var jump_stamina_cost: float = 10.0
@export var strike_stamina_cost: float = 7.0
@export var stamina_regen_per_sec: float = 15.0
@export var stamina_regen_delay: float = 1.0
## Fatigue gained per stamina point spent, before the endurance modifier.
@export var fatigue_per_exertion: float = 0.08
@export var fatigue_recovery_per_sec: float = 0.25
@export var resting_fatigue_recovery_per_sec: float = 3.0
## At 100 fatigue, maximum stamina is reduced by this share.
@export var fatigue_max_stamina_penalty: float = 0.45
@export var fatigue_speed_penalty: float = 0.25
@export var injury_health_threshold: float = 40.0
@export var injury_speed_penalty: float = 0.2

@export_group("Movement")
@export var walk_speed: float = 2.0
@export var run_speed: float = 4.2
@export var sprint_speed: float = 6.6
@export var crouch_speed: float = 1.7
@export var jump_velocity: float = 4.6
## Speed bonus at agility 100 (and penalty at 0), relative to agility 50.
@export var agility_speed_bonus: float = 0.12
@export var agility_jump_bonus: float = 0.08
@export var sprint_training_meters: float = 25.0
@export var strike_duration: float = 0.45
@export var strike_reach: float = 1.5
## Effort-weighted metres of hard going (sand, wind, uphill) that count as one "march" bout.
@export var march_training_units: float = 20.0

@export_group("Needs")
## Hunger and thirst run from 100 (satisfied) to 0, measured in in-game hours.
@export var hunger_per_game_hour: float = 2.8
@export var thirst_per_game_hour: float = 4.5
## Thirst multiplier in the midday heat (10:00-17:00).
@export var heat_thirst_multiplier: float = 1.5
## Extra hunger/thirst per unit of effort above 1.0 (sand, wind, climbing, sprinting).
@export var exertion_needs_multiplier: float = 0.8
@export var needs_low_threshold: float = 25.0
@export var low_hunger_stamina_penalty: float = 0.2
@export var low_thirst_regen_penalty: float = 0.4
@export var starvation_health_per_hour: float = 6.0
@export var health_regen_per_hour: float = 2.5
@export var sleep_needs_rate: float = 0.5
@export var wake_hour: float = 6.0
@export var sleep_min_fatigue: float = 35.0
@export var flask_capacity_ml: float = 1000.0
@export var drink_ml: float = 250.0
@export var thirst_per_ml: float = 0.1
@export var raw_food_sickness_chance: float = 0.35
@export var raw_food_sickness_health: float = 15.0
@export var cook_seconds: float = 8.0
## Seconds a finished dish can stay on the fire before it burns.
@export var burn_seconds: float = 15.0
@export var dates_per_palm: int = 3
@export var daily_rations: Dictionary = {"item.meat_raw": 2, "item.bread": 1}

@export_group("Terrain")
## Per surface: speed multiplier and stamina/effort multiplier.
@export var surfaces: Dictionary = {
	"road": {"speed": 1.0, "stamina": 1.0},
	"packed": {"speed": 0.96, "stamina": 1.08},
	"rock": {"speed": 0.9, "stamina": 1.2},
	"sand": {"speed": 0.8, "stamina": 1.35},
}
## Speed lost per unit of uphill grade (rise/run), capped by max_uphill_penalty.
@export var uphill_speed_penalty: float = 1.3
@export var max_uphill_penalty: float = 0.6
@export var uphill_stamina: float = 2.4
@export var downhill_speed_bonus: float = 0.12
## Fatigue per second per unit of effort above 1.0 while moving (before endurance).
@export var strain_fatigue_per_sec: float = 0.5

@export_group("Wind")
## Wind speeds in metres per second.
@export var wind_base_speed: float = 4.0
@export var wind_gust_speed: float = 7.0
@export var wind_gust_period: float = 9.0
## How fast the prevailing direction wanders (radians per real second).
@export var wind_direction_drift: float = 0.015
## Speed lost per m/s of headwind, capped at 45%.
@export var wind_headwind_penalty: float = 0.025
@export var wind_tailwind_bonus: float = 0.006
## Extra effort per m/s of headwind.
@export var wind_effort_per_ms: float = 0.035
