extends RefCounted
## The night on "فائقة" (the owner, Dec 19: the strong phones' tier, after his reference video): a
## thin haze of violet and deep blue in place of the plain dark one, the lamps, the signs and the
## lit windows blooming (the glow's threshold lower, its strength higher), the streets damp so they
## take the lamps' light (CityMap.set_high_sheen, deeper than High's). Every other tier, and the
## day, keep the scene as Quality and TimeOfDay set it: what this changes is kept on the
## environment (meta "ultra_night") and put back.

## The haze's colour at night (linear, as TimeOfDay's) and its density. (A thicker layer by the
## ground dimmed the whole street by a fifth on the first try: the ground layer stays the night's.)
const FOG := Color(0.11, 0.075, 0.19)
const FOG_DENSITY_K := 1.1
## The glow: how bright a light must be to bloom, how strong and how wide.
const GLOW_THRESHOLD := 0.85
const GLOW_INTENSITY := 0.62
const GLOW_BLOOM := 0.04
## Screen, not the default soft light: soft light darkens the dark parts, and at night most of the
## picture is dark (the first try came out 15 to 25% darker than High).
const GLOW_BLEND := Environment.GLOW_BLEND_MODE_SCREEN
## How wet the streets look at night on "فائقة" (High's: CityHighProfile.road_wet, 0.36).
const ROAD_WET := 0.5


static func active(level: int, preset: String) -> bool:
	return level >= Quality.ULTRA and TimeOfDay.is_night(preset)


static func apply(env: Environment, level: int, preset: String) -> void:
	if env == null:
		return
	if not active(level, preset):
		if env.has_meta("ultra_night"):
			var b: Array = env.get_meta("ultra_night")
			env.fog_light_color = b[0]
			env.fog_density = b[1]
			env.glow_hdr_threshold = b[2]
			env.glow_intensity = b[3]
			env.glow_bloom = b[4]
			env.glow_blend_mode = b[5]
			env.remove_meta("ultra_night")
		return
	if not env.has_meta("ultra_night"):
		env.set_meta("ultra_night", [env.fog_light_color, env.fog_density,
			env.glow_hdr_threshold, env.glow_intensity, env.glow_bloom, env.glow_blend_mode])
	var b: Array = env.get_meta("ultra_night")
	env.fog_light_color = FOG
	env.fog_density = float(b[1]) * FOG_DENSITY_K
	env.glow_hdr_threshold = GLOW_THRESHOLD
	env.glow_intensity = GLOW_INTENSITY
	env.glow_bloom = GLOW_BLOOM
	env.glow_blend_mode = GLOW_BLEND


## The streets' wetness on tier `level` at night (`original`: the weather's own).
static func road_wet(level: int, preset: String, original: float) -> float:
	return maxf(ROAD_WET, original) if active(level, preset) else original
