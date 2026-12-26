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
	# (Every city's, on every tier: the night's panorama is a desert's, with a ridge of mountains on its
	# horizon, and stood behind Dubai and Riyadh, both flat, Dec 25.)
	# Restore the daytime shader before entering the separate night panorama.
	var noon := active and preset == "noon_city"
	if not noon:
		_noon_sky(env, false)
	_city_sky(env, preset == "night")
	if noon:
		_noon_sky(env, true)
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


## Keep the existing material, panorama, cloud noise and current High haze setting.
## Range lights the world only. The sky needs the preset sun when no light feeds it.
static func _noon_sky(env: Environment, enabled: bool) -> void:
	if not env.sky:
		return
	var mat := env.sky.sky_material as ShaderMaterial
	if not mat:
		return
	const DAY := preload("res://env/hazy_sky.gdshader")
	const CITY := preload("res://env/riyadh/noon_sky.gdshader")
	if not enabled:
		if mat.shader == CITY:
			mat.shader = DAY
		return
	if mat.shader != DAY:
		return
	var preset: Dictionary = TimeOfDay.PRESETS.noon_city
	mat.shader = CITY
	mat.set_shader_parameter("noon_direction", TimeOfDay.panorama_direction(preset.sun_uv))
	mat.set_shader_parameter("noon_tint", preset.sun_color)


## A city's clear night only. Leave rain, quality settings and the separate Ultra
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


## Between two moods, `k` of the way from `a` to `b` (Nightfall), in the city's own grade where it has one
## (apply_riyadh). Made for this once and not kept.
static func between(env: Environment, a: String, b: String, k: float) -> void:
	var own := env.has_meta("riyadh_grade")
	var from: Array = RIYADH[a] if own else MOODS["dusk"]
	var to: Array = RIYADH[b] if own else MOODS["night"]
	# (High's and Ultra's own contrast over the grade's, Quality.apply, kept.)
	if not env.has_meta("dusk_contrast"):
		env.set_meta("dusk_contrast", env.adjustment_contrast / float(from[2]) if not own else 1.0)
	env.adjustment_color_correction = _made((from[0] as Color).lerp(to[0], k), (from[1] as Color).lerp(to[1], k))
	env.adjustment_saturation = lerpf(from[3], to[3], k)
	if own:
		env.tonemap_agx_contrast = lerpf(from[2], to[2], k)
	else:
		env.adjustment_contrast = lerpf(from[2], to[2], k) * float(env.get_meta("dusk_contrast"))


## The curves as a gradient: black stays black and white white; the quarter and three-quarter
## points carry the mood's tints.
static func lut(mood: String) -> GradientTexture1D:
	var m: Array = MOODS.get(mood, MOODS["day"])
	return _curve(mood, m[0], m[1])


static func _curve(key: String, shade: Color, light: Color) -> GradientTexture1D:
	if not _luts.has(key):
		_luts[key] = _made(shade, light)
	return _luts[key]


static func _made(shade: Color, light: Color) -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.25, 0.75, 1.0])
	g.colors = PackedColorArray([Color.BLACK, shade, light, Color.WHITE])
	var t := GradientTexture1D.new()
	t.gradient = g
	t.width = 256
	return t


## Room for the bright things on the tiers with no glow. The compatibility renderer keeps such a picture
## in a buffer that ends at 1.0 before the film curve: a white wall, a lamp, a neon sign, the sky by the
## sun all came out as one same dull 0.80 grey (measured, Dec 25; High's buffer has no such end). Here the
## picture is kept ROOM as bright (a share of its light) in the buffer, and the grade's own curve (a texture, looked up as
## before) brings it back: the film curve taken off at the low light and put on at the full one. Greys
## come out exactly as they were, up to where they were cut; past it they go on to white. Costs nothing.
const ROOM := 0.45
## By night less of it: there is no bright sky to keep, and what is nearly black took a tint of its own.
const ROOM_NIGHT := 0.7
const ROOM_WIDTH := 512


## Call after the grade is set, and with `on` false before anything sets it again.
static func give_room(env: Environment, on: bool) -> void:
	if env.has_meta("room"):
		var was: Array = env.get_meta("room")
		env.tonemap_exposure = was[0]
		env.adjustment_contrast = was[1]
		env.adjustment_color_correction = was[2]
		env.remove_meta("room")
	var grad := (env.adjustment_color_correction as GradientTexture1D) if env.adjustment_enabled else null
	if not on or grad == null or env.tonemap_mode != Environment.TONE_MAPPER_AGX:
		return
	env.set_meta("room", [env.tonemap_exposure, env.adjustment_contrast, grad])
	var room := ROOM if env.tonemap_exposure < 1.3 else ROOM_NIGHT
	env.adjustment_color_correction = _room_curve(grad, env.tonemap_agx_contrast, env.tonemap_agx_white, env.adjustment_contrast, room)
	env.adjustment_contrast = 1.0
	env.tonemap_exposure *= room


static func _room_curve(grad: GradientTexture1D, film: float, white: float, contrast: float, room := ROOM) -> Texture2D:
	var key := "room %d %.3f %.3f %.3f %.2f" % [grad.get_instance_id(), film, white, contrast, room]
	if _luts.has(key):
		return _luts[key]
	var im := Image.create_empty(ROOM_WIDTH, 1, false, Image.FORMAT_RGBAH)
	# The scene's light from black up, a little more each step: what it comes to when it is kept in the room is
	# the place on the curve, what it comes to in full (through the grade) is what stands there.
	var i := 0
	var u0 := 0.0
	var c0 := grad.gradient.sample(clampf(lerpf(0.5, 0.0, contrast), 0.0, 1.0))
	var x := 0.0002
	while i < ROOM_WIDTH and x < 64.0:
		var u1 := Color(film_curve(x * room, film, white), 0, 0).linear_to_srgb().r
		var v := Color(minf(film_curve(x, film, white), 1.0), 0, 0).linear_to_srgb().r
		var c1 := grad.gradient.sample(clampf(lerpf(0.5, v, contrast), 0.0, 1.0))
		while i < ROOM_WIDTH and float(i) / (ROOM_WIDTH - 1) <= u1:
			im.set_pixel(i, 0, c0.lerp(c1, inverse_lerp(u0, u1, float(i) / (ROOM_WIDTH - 1))))
			i += 1
		u0 = u1
		c0 = c1
		x *= 1.02
	while i < ROOM_WIDTH:
		im.set_pixel(i, 0, c0)
		i += 1
	var t := ImageTexture.create_from_image(im)
	_luts[key] = t
	return t


## The engine's AgX curve for a grey (servers/rendering, allenwp_curve): what linear light `x` comes to.
static func film_curve(x: float, contrast: float, white: float) -> float:
	const KNEE := 0.18
	const REST := 1.0 - KNEE
	var toe := (1.0 / KNEE - 1.0) * pow(KNEE, contrast)
	if x < KNEE:
		var t := pow(maxf(x, 0.0), contrast)
		return t / (t + toe)
	var d := pow(KNEE, contrast) + toe
	var slope := contrast * pow(KNEE, contrast - 1.0) * toe / (d * d)
	var w := (white - KNEE) * (white - KNEE) / REST * slope
	var s := slope * (x - KNEE)
	return s * (1.0 + s / w) / (1.0 + s / REST) + KNEE
