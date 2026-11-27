class_name HaboobView
extends Node3D
## The haboob as a player meets it (HaboobSim says where it is): its front, a wall of dust
## hundreds of metres high, coming across the desert; its roar, heard a minute ahead and growing;
## inside, the air brown, sight down to some fifteen metres (the fog), the sun dimmed, the world's
## sounds muffled under the wind. Everything goes back as it was once it clears.

## The fog's density in the thick of it: through 15 m of it 95% of the view is dust
## (1 - exp(-0.2 x 15)).
const FOG_IN := 0.2
const DUST := Color(0.62, 0.45, 0.29)
## Its roar: quietest (dB) when it first shows, loudest inside.
const ROAR_FAR := -42.0
const ROAR_IN := -6.0

var session: Node
var _wall: MeshInstance3D
var _mat: ShaderMaterial
var _roar: AudioStreamPlayer
## The air before it came (put back when it is gone): fog, its colour, the sky's share, the sun.
var _base := {}
## The dust here now (the camera's), 0..1, for the HUD and the tests.
var here := 0.0
var _time := 0.0


func _ready() -> void:
	_wall = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(4000.0, HaboobSim.HEIGHT)
	_wall.mesh = q
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://scenes/range/haboob_wall.gdshader")
	_mat.set_shader_parameter("width", 4000.0)
	_mat.set_shader_parameter("height", HaboobSim.HEIGHT)
	_wall.material_override = _mat
	_wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wall.visible = false
	add_child(_wall)
	_roar = AudioStreamPlayer.new()
	_roar.stream = roar_stream()
	_roar.bus = AudioSetup.AMBIENCE
	add_child(_roar)


func _process(dt: float) -> void:
	var h: HaboobSim = session.get("haboob") if session else null
	var env: Environment = session.get("_env") if session else null
	var cam := get_viewport().get_camera_3d()
	if h == null or cam == null or env == null:
		if not _base.is_empty():
			_restore(env)
		_wall.visible = false
		here = 0.0
		return
	if _base.is_empty():
		var sun: DirectionalLight3D = session.get("_sun")
		_base = {"fog": env.fog_density, "fog_color": env.fog_light_color, "sky": env.fog_sky_affect,
			"aerial": env.fog_aerial_perspective, "scatter": env.fog_sun_scatter, "sun": sun.light_energy if sun else 1.0}
	_time += dt
	var at := cam.global_position
	here = h.density_at(at, h.t)
	var ahead := h.ahead_of_front(at, h.t)
	# Coming: the light goes orange and dim as it nears (it stands between us and the sky), the air
	# itself only a little thicker until it is here. (At 12% of the thick of it a minute ahead,
	# the near houses were washed pale: the light changes before the air does.)
	var near := clampf(1.0 - ahead / (HaboobSim.WARN * HaboobSim.SPEED), 0.0, 1.0) if ahead > 0.0 else 1.0
	var clearing := clampf((h.t - h.span / HaboobSim.SPEED - HaboobSim.STAY) / HaboobSim.CLEAR, 0.0, 1.0)
	var pre := near * near * (1.0 - clearing)
	var air := maxf(here, pre * 0.03)
	var tint := maxf(minf(here * 3.0, 1.0), pre * 0.8)
	env.fog_density = lerpf(_base["fog"], FOG_IN, air)
	env.fog_light_color = (_base["fog_color"] as Color).lerp(DUST, tint)
	env.fog_sky_affect = lerpf(_base["sky"], 1.0, minf(here * 2.0, 1.0))
	env.fog_aerial_perspective = lerpf(_base["aerial"], 0.0, minf(here * 2.0, 1.0))
	env.fog_sun_scatter = lerpf(_base["scatter"], 0.1, maxf(here, pre))
	var sun: DirectionalLight3D = session.get("_sun")
	if sun:
		sun.light_energy = float(_base["sun"]) * (1.0 - 0.7 * maxf(here, pre * 0.6))
	# The front: across the map, standing on the line it has reached, facing the way it travels.
	var f2 := h.origin + h.dir * h.front(h.t)
	var side := Vector2(-h.dir.y, h.dir.x)
	var mid := f2 + side * side.dot(Vector2(at.x, at.z) - f2)
	_wall.visible = ahead > -HaboobSim.SOFT and clearing < 1.0
	_wall.global_position = Vector3(mid.x, HaboobSim.HEIGHT * 0.5 - 10.0, mid.y)
	_wall.global_basis = Basis.looking_at(Vector3(h.dir.x, 0.0, h.dir.y), Vector3.UP)
	_mat.set_shader_parameter("time_s", _time)
	_mat.set_shader_parameter("fade", 1.0 - clearing)
	# Its roar, from the first sight of it, loudest inside; under it the world's own sounds.
	var loud := maxf(near * near, here) * (1.0 - clearing)
	if loud > 0.01 and not _roar.playing:
		_roar.play()
	elif loud <= 0.01 and _roar.playing:
		_roar.stop()
	_roar.volume_db = lerpf(ROAR_FAR, ROAR_IN, loud)
	AudioSetup.set_dust(here)


func _restore(env: Environment) -> void:
	if env:
		env.fog_density = _base["fog"]
		env.fog_light_color = _base["fog_color"]
		env.fog_sky_affect = _base["sky"]
		env.fog_aerial_perspective = _base["aerial"]
		env.fog_sun_scatter = _base["scatter"]
	var sun: DirectionalLight3D = session.get("_sun") if session else null
	if sun:
		sun.light_energy = _base["sun"]
	_base = {}
	_roar.stop()
	AudioSetup.set_dust(0.0)


## Its roar: a long loop of low, rumbling noise (brown noise) with gusts swelling in it, made here
## (nothing recorded: nothing to license). 16-bit mono at 22050 Hz, 6 s.
static func roar_stream() -> AudioStreamWAV:
	var rate := 22050
	var n := rate * 6
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 88
	var brown := 0.0
	var hiss := 0.0
	for i in n:
		var t := float(i) / rate
		brown = clampf(brown + rng.randf_range(-1.0, 1.0) * 0.06, -1.0, 1.0) * 0.998
		hiss = hiss * 0.7 + rng.randf_range(-1.0, 1.0) * 0.3
		# Gusts: swells a few seconds apart, whole numbers of cycles in the loop so it joins.
		var gust := 0.65 + 0.25 * sin(t * TAU / 3.0) + 0.1 * sin(t * TAU / 1.2 + 1.0)
		var v := (brown * 0.85 + hiss * 0.12 * gust) * gust
		# The loop's ends faded into each other over its last 0.2 s.
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 24000.0))
	var join := int(rate * 0.2)
	for i in join:
		var k := float(i) / join
		var a := data.decode_s16((n - join + i) * 2)
		var b := data.decode_s16(i * 2)
		data.encode_s16((n - join + i) * 2, int(a * (1.0 - k) + b * k))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = rate
	s.stereo = false
	s.data = data
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_end = n
	return s
