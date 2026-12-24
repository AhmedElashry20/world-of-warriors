class_name Grade
extends RefCounted
## The film's colour grade (the owner, against Call of Duty clips: their pictures are graded, ours
## came straight out): a little more contrast, a little less saturation, and per-channel curves
## that cool the shadows towards teal and warm the highlights (a 1D colour correction: each
## channel looked up on its own curve). Cheap: one texture lookup in the tonemap pass.

const MOODS := {
	# What a quarter grey comes out as (darker than 0.25, cooler), what three quarters comes out as
	# (brighter than 0.75, warmer): an S of contrast with the tint in it; contrast, saturation. (The
	# first try had the points the other way round, 0.25 lifted and 0.75 lowered: a flat, grey
	# picture. Then warm highlights took the blue out of the desert sky, grey: the blue at the top
	# is kept, the warmth is in the red.)
	# (Day deeper since Dec 13: the owner rated the look 4/10 on his phone, the pictures flat and
	# washed, the sand near white. Shade a little darker and cooler, the lit side warmer, more
	# contrast and colour.)
	# (Shade a little lighter and the colour a little calmer, Dec 24: a palm's shadow on the road was
	# black on a phone in daylight, and brown walls in the shade glowed orange.)
	"day": [Color(0.186, 0.201, 0.216), Color(0.815, 0.798, 0.772), 1.1, 1.03],
	"dusk": [Color(0.19, 0.2, 0.225), Color(0.83, 0.78, 0.75), 1.04, 0.98],
	"night": [Color(0.17, 0.21, 0.235), Color(0.76, 0.8, 0.82), 1.02, 0.82],
	# Rain: cool and grey, a little more contrast so the wet ground's shine stands out.
	"rain": [Color(0.18, 0.2, 0.22), Color(0.77, 0.785, 0.8), 1.07, 0.82],
}

static var _luts := {}

# Quarter and three-quarter tones, AgX contrast, saturation and the colour of the
# fill on walls out of the sun. Preserve the sky's whites and the lamps' highlights.
const RIYADH := {
	"morning": [Color("323843"), Color("d6c8b9"), 1.27, 0.98, Color("9da8bd")],
	"noon_city": [Color("303740"), Color("c9c1b7"), 1.25, 1.01, Color("b4b6be")],
	"sunset": [Color("373849"), Color("d8bfa9"), 1.29, 0.96, Color("a3a0b8")],
	"night": [Color("384450"), Color("c7cbd0"), 1.20, 0.92, Color("495878")],
	"rain": [Color("323a41"), Color("c1c8cb"), 1.26, 0.84, Color("9da9b8")],
	"night_rain": [Color("34404b"), Color("bfcbd4"), 1.22, 0.88, Color("44516a")],
}


## Medium and High, and a phone's "فائقة" (Dec 19: without it, it came out 15 to 25% darker at
## night); the computer's Ultra keeps its own look.
## Run after Quality.apply. Leave its exposure (also animated during the drop),
## contrast multiplier and the mobile High profile's ambient energy alone.
static func apply_riyadh(env: Environment, district: String, preset: String, tier: int) -> void:
	var active := district in ["riyadh", "riyadh_olaya"] and (tier in [Quality.MEDIUM, Quality.HIGH] or (tier == Quality.ULTRA and Quality.is_phone())) and RIYADH.has(preset)
	_city_sky(env, active and tier >= Quality.HIGH and preset == "night")
	if not active:
		if env.has_meta("riyadh_grade"):
			var original: Array = env.get_meta("riyadh_grade")
			env.adjustment_color_correction = original[0]
			env.tonemap_agx_contrast = original[1]
			env.adjustment_saturation = original[2]
			env.ambient_light_color = original[3]
			env.remove_meta("riyadh_grade")
		return
	if not env.has_meta("riyadh_grade"):
		env.set_meta("riyadh_grade", [env.adjustment_color_correction, env.tonemap_agx_contrast,
				env.adjustment_saturation, env.ambient_light_color])
	var p: Array = RIYADH[preset]
	env.adjustment_color_correction = _curve("riyadh_" + preset, p[0], p[1])
	env.tonemap_agx_contrast = p[2]
	env.adjustment_saturation = p[3]
	env.ambient_light_color = p[4]


## The clear night only. Leave rain, quality settings and the separate Ultra
## fog/glow pass alone. Keep the original material for downgrade in the same match.
static func _city_sky(env: Environment, on: bool) -> void:
	if not env.sky:
		return
	if not on:
		if env.sky.has_meta("riyadh_original"):
			env.sky.sky_material = env.sky.get_meta("riyadh_original")
			env.sky.remove_meta("riyadh_original")
		return
	if env.sky.has_meta("riyadh_original"):
		return
	var source := env.sky.sky_material as ShaderMaterial
	if not source or source.shader != preload("res://env/hazy_sky.gdshader"):
		return
	var sky := ShaderMaterial.new()
	sky.shader = preload("res://env/riyadh_night_sky.gdshader")
	sky.set_shader_parameter("panorama", source.get_shader_parameter("panorama"))
	sky.set_shader_parameter("clouds", TimeOfDay.cloud_noise())
	sky.set_shader_parameter("moon_direction", TimeOfDay.panorama_direction(TimeOfDay.PRESETS.night.sun_uv))
	env.sky.set_meta("riyadh_original", source)
	env.sky.sky_material = sky


static func apply(env: Environment, mood: String) -> void:
	var m: Array = MOODS.get(mood, MOODS["day"])
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = m[2]
	env.adjustment_saturation = m[3]
	env.adjustment_color_correction = lut(mood)


## The curves as a gradient: black stays black and white white; the quarter and three-quarter
## points carry the mood's tints.
static func lut(mood: String) -> GradientTexture1D:
	var m: Array = MOODS.get(mood, MOODS["day"])
	return _curve(mood, m[0], m[1])


static func _curve(key: String, shade: Color, light: Color) -> GradientTexture1D:
	if _luts.has(key):
		return _luts[key]
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.25, 0.75, 1.0])
	g.colors = PackedColorArray([Color.BLACK, shade, light, Color.WHITE])
	var t := GradientTexture1D.new()
	t.gradient = g
	t.width = 256
	_luts[key] = t
	return t
