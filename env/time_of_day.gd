class_name TimeOfDay
extends RefCounted
## Light presets for the maps: a Poly Haven CC0 sky panorama per time of day, the sun placed on
## the sun drawn in that sky (measured with tools/hdri_sun.gd), and the exposure, ambient and
## haze that go with it. The base environment (tonemap, fog, grade) is res://env/main_env.tres;
## a preset only changes what differs between morning, noon, sunset and night. The server picks
## the preset and tells clients, so everyone fights under the same light.

const MAIN_ENV := "res://env/main_env.tres"
const HAZY_SKY := "res://env/hazy_sky.gdshader"
const NAMES: Array[String] = ["morning", "noon", "sunset", "night", "rain", "night_rain"]

## sun_uv: panorama UV of the sun; sun / sky / ambient: energies; exposure: tonemap exposure;
## fog: haze colour and density; scatter: how much the haze glows towards the sun; sky_saturation
## and sky_haze: how grey the sky panorama is drawn and how much of the haze colour lies low on it.
## (Haze cut to about a third and the skies left nearly their own colour on 2026-10-29: the owner
## asked for far walls that show and a sky that is not the buildings' colour.)
## rain: how hard it rains (RainFx), wet: how wet the ground and walls are (the shaders' global
## `wet`); shadow: the sun's shadows' strength (under cloud they are faint).
const PRESETS := {
	"morning": {
		"hdri": "res://assets/hdri/kloppenheim_06_puresky_2k.hdr", "sun_uv": Vector2(0.606, 0.455),
		"sun_color": Color(1.0, 0.8, 0.56), "sun": 1.6, "sky": 1.05, "ambient": 0.55, "exposure": 0.95,
		"fog": Color(0.78, 0.72, 0.64), "fog_density": 0.002, "scatter": 0.55, "bounce": 0.3,
		"shade": 2.1, "shade_color": Color(0.68, 0.67, 0.74), "ground_sky": Vector3(0.7, 0.66, 0.65),
		"sky_saturation": 0.9, "sky_haze": 0.3,
	},
	"noon": {
		"hdri": "res://assets/hdri/goegap_2k.hdr", "sun_uv": Vector2(0.607, 0.240),
		"sun_color": Color("fff0dc"), "sun": 1.55, "sky": 1.8, "ambient": 0.7, "exposure": 0.95,
		"fog": Color("d9ccb5"), "fog_density": 0.0018, "scatter": 0.35, "bounce": 0.24, "bounce_color": Color(1.0, 0.92, 0.82), "shade": 3.4, "shade_sky": 0.75,
		"shade_color": Color(0.76, 0.72, 0.72),
		"sky_saturation": 0.9, "sky_haze": 0.35, "land_haze": 0.6, "day_blue": 1.0, "ground_sky": Vector3(0.93, 0.88, 0.82),
	},
	# Noon over a city: the same light under a sky with no land in it (Poly Haven's Qwantani noon,
	# pure sky). The noon panorama above is a South African desert with mountains on its horizon,
	# which stood behind Dubai and Riyadh, both flat.
	"noon_city": {
		"hdri": "res://assets/hdri/qwantani_noon_puresky_2k.hdr", "sun_uv": Vector2(0.601, 0.225),
		"sun_color": Color("fff0dc"), "sun": 1.55, "sky": 2.4, "ambient": 0.7, "exposure": 0.95,
		"fog": Color("d9ccb5"), "fog_density": 0.0016, "scatter": 0.35, "bounce": 0.24, "bounce_color": Color(1.0, 0.92, 0.82), "shade": 3.4, "shade_sky": 0.75,
		"shade_color": Color(0.76, 0.72, 0.72),
		"sky_saturation": 0.95, "sky_haze": 0.25, "clouds": 0.42, "day_blue": 1.0, "ground_sky": Vector3(0.93, 0.88, 0.82),
	},
	"sunset": {
		"hdri": "res://assets/hdri/industrial_sunset_puresky_2k.hdr", "sun_uv": Vector2(0.601, 0.475),
		"sun_color": Color(1.0, 0.6, 0.32), "sun": 1.75, "sky": 0.85, "ambient": 0.38, "exposure": 1.05,
		"fog": Color(0.85, 0.52, 0.32), "fog_density": 0.0025, "scatter": 0.9, "bounce": 0.22,
		# (The low sun hardly touches the ground: it is lit by the bright sky over it. Without that it
		# was a dark blood-red sheet under orange walls, Dec 25.)
		"shade": 2.1, "shade_color": Color(0.64, 0.6, 0.74), "ground_sky": Vector3(0.62, 0.6, 0.74),
		"sky_saturation": 0.9, "sky_haze": 0.35,
	},
	# No sun: a dim blue light from the brightest part of the night sky stands in for the moon,
	# and exposure is raised so the night stays playable.
	"night": {
		"hdri": "res://assets/hdri/rogland_clear_night_2k.hdr", "sun_uv": Vector2(0.081, 0.232),
		"sun_color": Color(0.6, 0.7, 1.0), "sun": 0.34, "sky": 0.75, "ambient": 2.9, "exposure": 1.6,
		"ground_sky": Vector3(0.15, 0.19, 0.3),
		"ambient_color": Color(0.26, 0.31, 0.44),
		"fog": Color(0.06, 0.07, 0.1), "fog_density": 0.006, "scatter": 0.1, "bounce": 0.0,
	},
	# Rain (the owner, Nov 23, after GTA 6: its wet streets): a grey sky (Poly Haven's Overcast
	# Soil, pure sky), the sun a soft brightness behind the cloud, faint shadows, a grey haze.
	"rain": {
		"hdri": "res://assets/hdri/overcast_soil_puresky_2k.hdr", "sun_uv": Vector2(0.468, 0.307),
		"sun_color": Color(0.86, 0.88, 0.9), "sun": 0.7, "sky": 1.1, "ambient": 0.95, "exposure": 1.1,
		"fog": Color(0.6, 0.63, 0.66), "fog_density": 0.0042, "scatter": 0.05, "bounce": 0.2,
		"sky_saturation": 0.7, "sky_haze": 0.45, "rain": 1.0, "wet": 1.0, "shadow": 0.3,
	},
	# A rainy night: low cloud lit from under by the city (Poly Haven's Kloppenheim 07, pure sky),
	# the moon's light through it, the lamps' light on the wet streets (CityMap.set_wet).
	"night_rain": {
		"hdri": "res://assets/hdri/kloppenheim_07_puresky_2k.hdr", "sun_uv": Vector2(0.599, 0.287),
		"sun_color": Color(0.6, 0.68, 0.85), "sun": 0.3, "sky": 0.9, "ambient": 1.8, "exposure": 1.6,
		"ambient_color": Color(0.24, 0.27, 0.34),
		"fog": Color(0.07, 0.075, 0.09), "fog_density": 0.0065, "scatter": 0.05, "bounce": 0.0,
		"rain": 1.0, "wet": 1.0, "shadow": 0.2,
	},
}


## Whether a preset is a night (the lamps and windows lit, the night's grade).
static func is_night(preset: String) -> bool:
	return (PRESETS.get(preset, {}) as Dictionary).has("ambient_color")


## How hard it rains (0..1) and how wet the ground is (0..1) under a preset.
static func rain_of(preset: String) -> float:
	return float((PRESETS.get(preset, {}) as Dictionary).get("rain", 0.0))


static func wet_of(preset: String) -> float:
	return float((PRESETS.get(preset, {}) as Dictionary).get("wet", 0.0))


## The open sky's light on flat ground, on top of the shade's plain fill (ground.gdshader): the
## preset's "ground_sky", nothing where the sky's picture lights the shade itself.
static func ground_sky_of(preset: String) -> Vector3:
	return (PRESETS.get(preset, {}) as Dictionary).get("ground_sky", Vector3.ZERO) if plain_shade() else Vector3.ZERO


## The shaders' globals for a preset (`wet`, `rain`, `ground_sky`, `sun_toward`): set by the range as it builds its world, back
## to dry when it goes (the menus' scenes are dry).
static func apply_weather(preset: String) -> void:
	RenderingServer.global_shader_parameter_set(&"wet", wet_of(preset))
	RenderingServer.global_shader_parameter_set(&"rain", rain_of(preset))
	RenderingServer.global_shader_parameter_set(&"ground_sky", ground_sky_of(preset))
	RenderingServer.global_shader_parameter_set(&"sun_toward", panorama_direction((PRESETS.get(preset, PRESETS["noon"]) as Dictionary)["sun_uv"]))


## The shade's fill on phones: how strong (against the sun's 1.5: the shade about a third as
## bright as the sunlit wall beside it, as a street at noon is), and its colour for a preset: half
## the haze's (the lit ground's light thrown back), half the open sky's blue.
## (0.8 until Nov 17: on the phone a brick lane or a mud wall out of the sun was still near black,
## the bays and doors in it lost; white walls in shade were right.)
const SHADE_ENERGY := 1.0
const SHADE_SKY := Color(0.56, 0.63, 0.76)


## The shade's fill colour: the lit air's (fog) colour mixed towards the sky's blue by the preset's
## "shade_sky" (0.5 when it has none): out of the sun a wall is lit by the sky above it.
static func shade_color(preset: String) -> Color:
	var p: Dictionary = PRESETS.get(preset, PRESETS["noon"])
	if p.has("ambient_color"):
		return p["ambient_color"]
	# Noon: set outright (a blue sky plus pale ground, 2026-12-04), not worked out from the haze.
	if p.has("shade_color"):
		return p["shade_color"]
	return (p["fog"] as Color).lerp(SHADE_SKY, float(p.get("shade_sky", 0.5)))


## The shade's fill strength: the preset's "shade", SHADE_ENERGY when it has none. Noon in the
## desert (2026-11-27, the Riyadh door view): a wall in shade read at sRGB 54,35,17 against a sunlit
## street at 145, about 1:14 in light where a real noon wall in shade is nearer 1:4 (the bright
## ground and the whole sky light it), so noon's was 2.5, then 3.0 with the plaster desaturated (2026-12-04).
static func shade_energy(preset: String) -> float:
	var p: Dictionary = PRESETS.get(preset, PRESETS["noon"])
	return float(p.get("shade", SHADE_ENERGY))


## Whether the shade is filled with a plain colour and not lit by the sky's picture: on phones,
## and on the compatibility renderer everywhere (the only one this game runs on). Measured
## 2026-11-27 on the Riyadh door view at noon: the sky's light did not reach a wall out of the
## sun on the desktop either (three times the ambient energy changed nothing, the wall stayed at
## sRGB 31,20,9 against a sunlit street at 136,132,129).
static func plain_shade() -> bool:
	return plain_shade_on(RenderingServer.get_current_rendering_method(), OS.has_feature("mobile"))


static func plain_shade_on(rendering_method: String, mobile: bool) -> bool:
	# (Forward+ too, since it came on for the desktop on 2026-12-12: with the sky's light there the
	# town's walls out of the sun were near black, side by side with the fill. Its ambient occlusion
	# and screen-space bounce work over the fill, Quality.apply_rich.)
	return mobile or rendering_method in ["gl_compatibility", "forward_plus"]


## Direction towards a point of a sky panorama (UV), matching Godot's panorama lookup (checked
## by aiming the camera at the sun, tools/range_probe.gd).
static func panorama_direction(uv: Vector2) -> Vector3:
	var az := uv.x * TAU - PI
	var el := (0.5 - uv.y) * PI
	return Vector3(-sin(az) * cos(el), sin(el), cos(az) * cos(el))


## Sunlight thrown back up off the sand and the pale walls: the renderer here has no bounced
## light, so walls in shade got only the sky's light from above and looked nearly black. A weak
## warm light with no shadows, from low on the side away from the sun, stands in for it.
static func set_bounce(preset: String, sun: DirectionalLight3D, bounce: DirectionalLight3D) -> void:
	var p: Dictionary = PRESETS.get(preset, PRESETS["noon"])
	var to_sun := panorama_direction(p["sun_uv"])
	var away := Vector3(-to_sun.x, 0.0, -to_sun.z).normalized()
	# The way the bounced light travels: towards the sun's side, and upwards out of the ground.
	var travel := (-away + Vector3(0, 0.55, 0)).normalized()
	bounce.basis = Basis.looking_at(travel, Vector3.FORWARD if absf(travel.y) > 0.99 else Vector3.UP)
	bounce.light_color = p.get("bounce_color", Color(1.0, 0.84, 0.64))
	bounce.light_energy = float(p.get("bounce", 0.3))
	bounce.visible = bounce.light_energy > 0.0
	bounce.shadow_enabled = false
	bounce.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	bounce.light_specular = 0.0


## The clouds' tiling noise (hazy_sky.gdshader): made once, kept. Made here and now, not in a thread
## (NoiseTexture2D): a sky drawn before its noise was ready kept yellow clouds for the whole match.
static var _cloud_noise: ImageTexture


static func cloud_noise() -> ImageTexture:
	if _cloud_noise == null:
		var n := FastNoiseLite.new()
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.frequency = 0.012
		n.fractal_type = FastNoiseLite.FRACTAL_FBM
		n.fractal_octaves = 5
		n.seed = 11
		var im := n.get_seamless_image(256, 256)
		im.generate_mipmaps()
		_cloud_noise = ImageTexture.create_from_image(im)
	return _cloud_noise


## A copy of the main environment with this preset's sky and light applied to it and to `sun`.
static func environment(preset: String, sun: DirectionalLight3D) -> Environment:
	var p: Dictionary = PRESETS.get(preset, PRESETS["noon"])
	# A fresh copy of the file, not a duplicate of the cached one: a sky that stayed in the
	# resource cache was freed after the renderer at exit and its radiance maps leaked.
	var env := ResourceLoader.load(MAIN_ENV, "", ResourceLoader.CACHE_MODE_IGNORE_DEEP) as Environment
	# The panorama through the hazy sky shader (paler, dustier low down), not shown as it is.
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = load(HAZY_SKY)
	sky_mat.set_shader_parameter("panorama", load(MobileRes.pick(p["hdri"])))
	sky_mat.set_shader_parameter("energy", p["sky"])
	sky_mat.set_shader_parameter("saturation", p.get("sky_saturation", 1.0))
	sky_mat.set_shader_parameter("haze_amount", p.get("sky_haze", 0.0))
	sky_mat.set_shader_parameter("day_blue", p.get("day_blue", 0.0))
	sky_mat.set_shader_parameter("haze_color", p["fog"])
	sky_mat.set_shader_parameter("land_haze", float(p.get("land_haze", 0.0)))
	if float(p.get("clouds", 0.0)) > 0.0:
		sky_mat.set_shader_parameter("cloud_noise", cloud_noise())
		sky_mat.set_shader_parameter("cloud_amount", p["clouds"])
	env.sky.sky_material = sky_mat
	env.ambient_light_energy = p["ambient"]
	# Night: the sky panorama is near black, so ambient light from it left shaded walls black (the
	# second mission's lanes could not be read); a faint moonlit blue instead.
	if p.has("ambient_color"):
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = p["ambient_color"]
	elif plain_shade():
		# Phones: the sky's own light did not reach the shade there at all (the owner's phone, Nov 16:
		# every wall out of the sun was black, a lane a black slab). A plain fill of the sky's and
		# the lit ground's colour instead, the same on every phone.
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = shade_color(preset)
		env.ambient_light_sky_contribution = 0.0
		env.ambient_light_energy = shade_energy(preset)
	env.tonemap_exposure = p["exposure"]
	env.fog_light_color = p["fog"]
	env.fog_density = p["fog_density"]
	env.fog_sun_scatter = p["scatter"]
	# Under the horizon the sky is the far ground in the fog (hazy_sky.gdshader ground_haze).
	sky_mat.set_shader_parameter("ground_haze", 1.0)
	sky_mat.set_shader_parameter("ground_energy", env.fog_light_energy * 1.2)
	sky_mat.set_shader_parameter("ground_grey", -0.2)
	sky_mat.set_shader_parameter("ground_scatter", env.fog_sun_scatter)
	sun.basis = Basis.looking_at(-panorama_direction(p["sun_uv"]))
	sun.light_color = p["sun_color"]
	sun.light_energy = p["sun"]
	sun.shadow_opacity = float(p.get("shadow", 1.0))
	Grade.apply(env, "night" if p.has("ambient_color") else ("rain" if p.has("rain") else ("dusk" if preset in ["sunset", "morning", "dawn"] else "day")))
	return env


## The base environment as code: run tools/make_env.gd to write it to res://env/main_env.tres,
## which is then the one to tune in the Inspector.
static func base_environment() -> Environment:
	var sky := Sky.new()
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.sky_material = PanoramaSkyMaterial.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.7
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	# AgX rolls off highlights like film and keeps the desert from turning orange.
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 0.95
	env.tonemap_agx_contrast = 1.3
	# Distance haze takes the sky colour (aerial perspective) and glows towards the sun; a thin
	# dusty layer hugs the ground.
	env.fog_enabled = true
	env.fog_density = 0.0042
	env.fog_light_color = Color("d9ccb5")
	env.fog_sun_scatter = 0.35
	# (Thicker by the ground and more of the sky's colour at a distance since the owner's console
	# clips: dusty air gives the depth they have.)
	env.fog_aerial_perspective = 0.5
	# The sky low down hazy and pale, as Riyadh's is (it was a deep blue to the horizon).
	env.fog_sky_affect = 0.2
	env.fog_height = 1.5
	env.fog_height_density = 0.015
	# Grade, as a film's: less saturation, more contrast, the middle tones a little lower so the
	# shadows have depth; cool shadows and warm highlights.
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.15
	env.adjustment_saturation = 0.9
	var g := Gradient.new()
	g.set_offset(0, 0.0)
	g.set_color(0, Color(0.0, 0.012, 0.03))
	g.set_offset(1, 1.0)
	g.set_color(1, Color(1.0, 0.985, 0.94))
	g.add_point(0.5, Color(0.48, 0.465, 0.44))
	var curve := GradientTexture1D.new()
	curve.gradient = g
	curve.width = 256
	env.adjustment_color_correction = curve
	# Only bright things bloom (muzzle flashes, the sun); the tiers decide whether glow is on.
	env.glow_intensity = 0.3
	env.glow_hdr_threshold = 1.2
	return env
