class_name NightVision
extends RefCounted
## Night-vision goggles (docs/DECISIONS.md, 2026-10-31), the Unreal rules' Wow::NightVision in the
## test bed: worn only while carried (item.nvg); they change only the wearer's picture, never a
## rule or what the bots see.

const ITEM := "item.nvg"


static func owns(ch: CharacterData) -> bool:
	return ch != null and int(ch.supplies.get(ITEM, 0)) > 0


## The picture for the scene's `light` (0 dark .. 1 daylight): {"stops": exposure lift in stops
## (gain = 2^stops), "grain": 0..nvg_grain_max, "wash": 0..1 (washed out in daylight)}.
static func look(light: float, cfg: BalanceConfig) -> Dictionary:
	var lit := clampf(light, 0.0, 1.0) if is_finite(light) else 1.0
	var most := maxf(1.0, cfg.nvg_gain_max)
	var gain := clampf(maxf(0.0, cfg.nvg_target_light) / maxf(lit, 1e-3), 1.0, most)
	var above := clampf(cfg.nvg_wash_above, 0.0, 0.99)
	return {
		"stops": log(gain) / log(2.0),
		"grain": clampf(cfg.nvg_grain_max, 0.0, 1.0) * log(gain) / log(most) if most > 1.0 else 0.0,
		"wash": clampf((lit - above) / (1.0 - above), 0.0, 1.0),
	}
