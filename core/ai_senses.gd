class_name AiSenses
extends RefCounted
## The enemy AI's senses: how far and how wide a bot sees a player, by the light, the player's
## stance and the air, and how far it hears their footsteps. Engine-neutral, and the same numbers
## and steps as the Unreal rules' Wow::Ai::Senses, Ai::SightRangeFor, Ai::CanSee and
## Ai::StepsHeardWithin (unreal/Source/WorldOfWarriors/Rules/WowAi), ported back on 2026-11-27 so
## a bot here sees and hears as one there does: less at night, less against a crouched or prone
## player, less in rain.

## Metres a standing player is seen at by day, in clear air.
const SIGHT_RANGE := 75.0
## Half-angle of the view cone (radians, 65 degrees).
const SIGHT_CONE := 1.13
## Anyone this close is noticed, facing them or not, in any light.
const NOTICE_RANGE := 7.0
## Share of the range, and of the cone, left at night.
const NIGHT_SIGHT := 0.45
const NIGHT_CONE := 0.8
## Share of the range left against a crouched and a prone player.
const CROUCH_SIGHT := 0.7
const PRONE_SIGHT := 0.45
## Each point of the player's Tactical awareness above 5 takes this share off, down to the floor.
const TACTICAL_PER_POINT := 0.03
const TACTICAL_FLOOR := 0.6
## Someone already being fought stays in view out of the cone within this share of the range.
const FIGHTING_SHARE := 0.5
## Metres a player's footsteps are heard from, behind a wall too: sprinting, running or walking,
## crouched or prone (Ai::Senses::StepsSprint / StepsRun / StepsQuiet).
const STEPS_SPRINT := 15.0
const STEPS_RUN := 6.0
const STEPS_QUIET := 2.0
## Slower than this (m/s) a player makes no steps to hear.
const STEPS_MIN_SPEED := 0.3


static func tactical_factor(tactical: float) -> float:
	return clampf(1.0 - (tactical - 5.0) * TACTICAL_PER_POINT, TACTICAL_FLOOR, 1.0)


## How far a player is seen (0: not at all). `stance`: FpsMovement.STAND / CROUCH / PRONE;
## `sight_scale`: the share of sight the air leaves (rain_sight): never above clear air, and a
## value that is no number changes nothing (never all-seeing, never blind by a bad number).
static func sight_range_for(alive: bool, spawn_protected: bool, stance: int, night: bool,
		tactical: float = 5.0, sight_scale: float = 1.0) -> float:
	if not alive or spawn_protected:
		return 0.0
	var r := SIGHT_RANGE * (NIGHT_SIGHT if night else 1.0)
	if stance == FpsMovement.CROUCH:
		r *= CROUCH_SIGHT
	elif stance == FpsMovement.PRONE:
		r *= PRONE_SIGHT
	var air := clampf(sight_scale, 0.0, 1.0) if is_finite(sight_scale) else 1.0
	return r * tactical_factor(tactical) * air


## The share of the night's sight range for someone standing in this much light (`lit` 0 the dark, 1 under
## a lamp: CityLights.light_at): from two thirds in the dark to half as far again under a lamp. (Only
## here, not in the Unreal rules yet.)
const DARK_SHARE := 0.62
const LIT_SHARE := 1.55
static func light_sight(lit: float) -> float:
	return lerpf(DARK_SHARE, LIT_SHARE, smoothstep(0.02, 0.6, lit)) if is_finite(lit) else 1.0


## Half-angle of the view cone in this light.
static func sight_cone(night: bool) -> float:
	return SIGHT_CONE * (NIGHT_CONE if night else 1.0)


## The share of sight left in rain (the rain part of the Unreal rules' Weather::SightIn): 1 when
## dry, `cfg.weather_rain_sight` in the hardest rain. `rain`: how hard it rains, 0..1
## (TimeOfDay.rain_of).
static func rain_sight(rain: float, cfg: BalanceConfig) -> float:
	var r := clampf(rain, 0.0, 1.0) if is_finite(rain) else 0.0
	return lerpf(1.0, clampf(cfg.weather_rain_sight, 0.0, 1.0), r)


## How far a player's footsteps are heard (0: not at all), the Unreal rules' Ai::StepsHeardWithin.
## `speed`: metres a second over the ground; `stance`: FpsMovement.STAND / CROUCH / PRONE.
static func steps_heard_within(alive: bool, speed: float, sprinting: bool, stance: int,
		tactical: float = 5.0) -> float:
	if not alive or not is_finite(speed) or speed < STEPS_MIN_SPEED:
		return 0.0
	var r := STEPS_SPRINT if sprinting else (STEPS_QUIET if stance != FpsMovement.STAND else STEPS_RUN)
	return r * tactical_factor(tactical)


## The share of the footsteps' range heard in rain, which covers them (the Unreal rules'
## Weather::HearingIn): 1 when dry, `cfg.weather_rain_hearing` in the hardest rain. `rain`: 0..1.
static func rain_hearing(rain: float, cfg: BalanceConfig) -> float:
	var r := clampf(rain, 0.0, 1.0) if is_finite(rain) else 0.0
	return lerpf(1.0, clampf(cfg.weather_rain_hearing, 0.0, 1.0), r)


## Whether footsteps `d` metres off are heard: within their range (steps_heard_within) times the
## share the air leaves (`hear_scale`: rain_hearing; never above 1, and no number: as when dry).
static func hears_steps(d: float, within: float, hear_scale: float = 1.0) -> bool:
	var share := clampf(hear_scale, 0.0, 1.0) if is_finite(hear_scale) else 1.0
	return d < within * share


## Whether an observer at `eye`, looking along `forward` (flat, unit length), sees a player whose
## chest is at `chest` and who is seen as far as `reach` (sight_range_for). `clear`: a
## Callable(from: Vector3, to: Vector3) -> bool, true when nothing solid is between the two.
static func can_see(eye: Vector3, forward: Vector3, chest: Vector3, reach: float, night: bool,
		already_fighting: bool, clear: Callable) -> bool:
	if reach <= 0.0:
		return false
	var to := chest - eye
	var d := to.length()
	var noticed := d < NOTICE_RANGE
	if d > reach and not noticed:
		return false
	var flat := Vector3(to.x, 0.0, to.z).normalized()
	var in_cone := forward.angle_to(flat) < sight_cone(night)
	if not (in_cone or noticed or (already_fighting and d < reach * FIGHTING_SHARE)):
		return false
	return clear.call(eye, chest)
