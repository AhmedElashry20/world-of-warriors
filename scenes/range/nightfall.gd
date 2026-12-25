class_name Nightfall
extends RefCounted
## The sun goes down on the match (docs/IDEAS.md 12, Dec 25): a match that begins at sunset in a city ends by
## night. A couple of minutes in, the light reddens and sinks behind the houses; then the city's lamps come on,
## one quarter after another, with the neon and the windows, the pigeons go to roost and the bots see less far.
## Everyone sees the same dusk at the same moment: the server says when it begins.
##
## Two halves. First the sunset's own sky and light sink (`_sink`); at TURN the night's take their place, as dark
## as the first half ended, with the sunset's glow still on its horizon, and come up (`_rise`). Moved on twice a
## second: small steps no one sees, where every frame would have the sky's light worked out again each time.

## Seconds of play before it begins (or this share of a shorter match), until the lamps come on, until full night.
const AFTER := 120.0
const AFTER_SHARE := 0.35
const TURN := 50.0
const NIGHT := 85.0
const STEP := 0.5
## Seconds between one quarter's lamps and the next one's.
const QUARTERS := 1.6

var session: Node
## Seconds since it began (-1: not yet).
var t := -1.0
var turned := false
var _step_left := 0.0
var _haze_left := 0.0
var _from := {}
## The two skies, loaded with the city.
var _kept: Array = []


func _init(of: Node) -> void:
	session = of


## Whether this match may see night fall: a city at sunset, no story, the rules and the command line let it.
func may() -> bool:
	return session.map is CityMap and (session.time_of_day == "sunset" or turned) and session.match_mode != "story" and not session.story \
		and not GameState.cli.has("no-nightfall") and not (session.tdm and not session.tdm.rules.nightfall)


## As the city is built: its night made ready now and put away, so that no phone stops to build it mid-fight.
func make_ready() -> void:
	if not may():
		return
	(session.map as CityMap).set_night(true)
	(session.map as CityMap).set_night(false)
	if not session.is_server_only():
		for preset: String in ["sunset", "night"]:
			_kept.append(load(MobileRes.pick(TimeOfDay.PRESETS[preset]["hdri"])))


## Server, each tick.
func step(dt: float) -> void:
	if t < 0.0:
		var m: TdmMatch = session.tdm
		if m == null or m.phase != TdmMatch.Phase.PLAYING or not may():
			return
		if m.rules.time_limit - m.clock < minf(AFTER, m.rules.time_limit * AFTER_SHARE):
			return
		session.tell_nightfall(0.0)
	if session.is_server_only():
		_go(dt)


## Client (and one who hosts), each frame.
func show(dt: float) -> void:
	_go(dt)


func _go(dt: float) -> void:
	if t < 0.0 or t >= NIGHT:
		return
	t += dt
	if t >= TURN and not turned:
		turn()
	if session.is_server_only() or session._env == null:
		return
	_step_left -= dt
	if _step_left > 0.0 and t < NIGHT:
		return
	_step_left = STEP
	if turned:
		_rise(clampf((t - TURN) / (NIGHT - TURN), 0.0, 1.0))
	else:
		_sink(clampf(t / TURN, 0.0, 1.0))
	_haze_left -= STEP
	if _haze_left <= 0.0:
		_haze_left = 2.0
		(session.map as CityMap).set_haze(session._env, session._sun)


## The word from the server: it began `at` seconds ago, or (under 0) a new match begins at sunset again.
func told(at: float) -> void:
	if at < 0.0:
		# (One who joined after dark too: he has seen no sunset, but the new match has one.)
		if t >= 0.0 or session.time_of_day != "sunset":
			back()
		return
	t = at
	_from.clear()
	_step_left = 0.0


## The sun is down: from here on it is night, for the rules and the bots as well as to the eye.
func turn() -> void:
	turned = true
	session.time_of_day = "night"
	var city := session.map as CityMap
	# The lamps are dark until each quarter's come on (the server's word: CityLights' own clock).
	if city.lights:
		for q in 4:
			city.lights.power[q] = false
			city.lights.left[q] = 1.0 + QUARTERS * q
	city.set_night(true)
	city.show_lights()
	if session.is_server_only():
		return
	_new_sky()
	if session._hud:
		session._hud.message(session.tr("range.nightfall"))


func _new_sky() -> void:
	var s := session
	s.set_sky()
	_from.clear()
	# What the night comes up to, and the sunset's sky still standing on its horizon.
	var env: Environment = s._env
	_from = {"sun": s._sun.light_energy, "amb_e": env.ambient_light_energy}
	var mat := env.sky.sky_material as ShaderMaterial if env.sky else null
	if mat and turned:
		mat.set_shader_parameter("dusk_panorama", load(MobileRes.pick(TimeOfDay.PRESETS["sunset"]["hdri"])))
		mat.set_shader_parameter("dusk_energy", float(TimeOfDay.PRESETS["sunset"]["sky"]) * AFTERGLOW)
		mat.set_shader_parameter("dusk", 1.0)
	if turned:
		_rise(0.0)


## A new match on the same map: the sunset again.
func back() -> void:
	t = -1.0
	turned = false
	_from.clear()
	session.time_of_day = "sunset"
	(session.map as CityMap).set_night(false)
	if not session.is_server_only():
		_new_sky()


# --- To the eye ----------------------------------------------------------------

## How bright the sunset's sky is by the time the lamps come on, of what it was.
const AFTERGLOW := 0.3
## The dusk's own light in the shade while neither the sun nor the moon gives any, of the night's.
const BLUE_HOUR := 1.5


func _sink(k: float) -> void:
	var env: Environment = session._env
	var sun: DirectionalLight3D = session._sun
	var night: Dictionary = TimeOfDay.PRESETS["night"]
	if _from.is_empty():
		var bounce := session.get_node_or_null("Bounce") as DirectionalLight3D
		_from = {"sun": sun.light_energy, "colour": sun.light_color, "basis": sun.basis, "back": env.background_energy_multiplier,
			"amb": env.ambient_light_color, "amb_e": env.ambient_light_energy, "exp": (env.get_meta("room") as Array)[0] if env.has_meta("room") else env.tonemap_exposure, "fog": env.fog_light_color,
			"dense": env.fog_density, "scatter": env.fog_sun_scatter, "bounce": bounce.light_energy if bounce else 0.0}
	var soft := smoothstep(0.0, 1.0, k)
	# The sun goes on down, redder, and is gone behind the roofs before the sky is dark.
	var to_sun: Vector3 = (_from["basis"] as Basis).z.normalized()
	var flat := Vector3(to_sun.x, 0.0, to_sun.z).normalized()
	var high := lerpf(asin(clampf(to_sun.y, -1.0, 1.0)), deg_to_rad(1.2), soft)
	sun.basis = Basis.looking_at(-(flat * cos(high) + Vector3.UP * sin(high)))
	sun.light_color = (_from["colour"] as Color).lerp(Color(1.0, 0.36, 0.2), soft)
	sun.light_energy = float(_from["sun"]) * (1.0 - smoothstep(0.35, 0.92, k))
	var bounce := session.get_node_or_null("Bounce") as DirectionalLight3D
	if bounce:
		bounce.light_energy = float(_from["bounce"]) * (1.0 - smoothstep(0.2, 0.9, k))
	env.background_energy_multiplier = float(_from["back"]) * lerpf(1.0, AFTERGLOW, smoothstep(0.1, 1.0, k))
	env.ambient_light_color = (_from["amb"] as Color).lerp(Grade.RIYADH["night"][4] if env.has_meta("riyadh_grade") else night["ambient_color"], soft)
	env.ambient_light_energy = lerpf(float(_from["amb_e"]), float(night["ambient"]) * BLUE_HOUR, soft)
	_grade(env, soft, lerpf(float(_from["exp"]), float(night["exposure"]), soft))
	env.fog_light_color = (_from["fog"] as Color).lerp(night["fog"], soft)
	env.fog_density = lerpf(float(_from["dense"]), float(night["fog_density"]), soft)
	env.fog_sun_scatter = lerpf(float(_from["scatter"]), float(night["scatter"]), soft)
	RenderingServer.global_shader_parameter_set(&"ground_sky", TimeOfDay.ground_sky_of("sunset").lerp(TimeOfDay.ground_sky_of("night"), soft))
	if session._fx:
		session._fx.darkness = lerpf(RangeFx.DARKNESS["sunset"], 0.9, soft)


## The film's grade between the dusk's and the night's, and how bright the picture is. On the tiers that keep
## the picture darker in its buffer (Grade.give_room) the curve that brings it back is made anew only
## GRADES times: it takes a phone some milliseconds.
const GRADES := 8
func _grade(env: Environment, k: float, exposure: float) -> void:
	if not env.has_meta("room"):
		Grade.between(env, "sunset", "night", k)
		env.tonemap_exposure = exposure
		return
	var n := roundi(k * GRADES)
	if n != int(_from.get("grade", 0)):
		_from["grade"] = n
		Grade.give_room(env, false)
		Grade.between(env, "sunset", "night", float(n) / GRADES)
		env.tonemap_exposure = exposure
		Grade.give_room(env, true)
	else:
		var was: Array = env.get_meta("room")
		env.tonemap_exposure *= exposure / float(was[0])
		was[0] = exposure
		env.set_meta("room", was)


func _rise(k: float) -> void:
	var env: Environment = session._env
	var soft := smoothstep(0.0, 1.0, k)
	(session._sun as DirectionalLight3D).light_energy = float(_from["sun"]) * soft
	env.ambient_light_energy = float(_from["amb_e"]) * lerpf(BLUE_HOUR, 1.0, soft)
	var mat := env.sky.sky_material as ShaderMaterial if env.sky else null
	if mat:
		mat.set_shader_parameter("dusk", 1.0 - soft)
