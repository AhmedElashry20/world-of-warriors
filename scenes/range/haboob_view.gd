class_name HaboobView
extends Node3D
## The haboob as a player meets it (HaboobSim says where it is): its front, a wall of dust
## hundreds of metres high, coming across the desert; its roar, heard a minute ahead and growing;
## inside, the air brown, sight down to some fifteen metres (the fog), opening and closing with its
## gusts, sand streaming past along the ground and clouds of dust driven through, the sun and the
## sky dimmed, the world's sounds muffled under the wind. Everything goes back as it was once it
## clears.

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
## Sand streaming past (thin streaks along the wind, low down) and clouds of dust driven through.
var _streaks: CPUParticles3D
var _puffs: CPUParticles3D
var _streak_mat: StandardMaterial3D
var _puff_mat: StandardMaterial3D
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
	# (CPU particles: the same on the phones and in the compatibility renderer.)
	_streak_mat = _particle_mat(Color(0.82, 0.64, 0.45, 0.55), null)
	_streaks = _particles(STREAKS, _streak_mesh(), _streak_mat, Vector3(14.0, 1.6, 14.0), Vector2(11.0, 18.0), 1.4, 5.0)
	_streaks.particle_flag_align_y = true
	_streaks.gravity = Vector3(0.0, -0.6, 0.0)
	var soft := GradientTexture2D.new()
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(1.0, 0.5)
	soft.gradient = Gradient.new()
	soft.gradient.set_color(0, Color(1, 1, 1, 1))
	soft.gradient.set_color(1, Color(1, 1, 1, 0))
	_puff_mat = _particle_mat(Color(0.6, 0.42, 0.26, 0.3), soft)
	_puff_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	var q2 := QuadMesh.new()
	q2.size = Vector2(7.0, 4.0)
	_puffs = _particles(PUFFS, q2, _puff_mat, Vector3(22.0, 2.0, 22.0), Vector2(9.0, 15.0), 4.0, 14.0)
	_puffs.scale_amount_min = 0.6
	_puffs.scale_amount_max = 1.6


## How many streaks and clouds there are at once.
const STREAKS := 420
const PUFFS := 36


func _particle_mat(c: Color, tex: Texture2D) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = c
	m.albedo_texture = tex
	m.vertex_color_use_as_albedo = false
	return m


func _particles(n: int, mesh: Mesh, mat: Material, box: Vector3, speed: Vector2, life: float, spread: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = n
	p.lifetime = life
	p.local_coords = false
	p.mesh = mesh
	p.material_override = mat
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = box
	p.spread = spread
	p.initial_velocity_min = speed.x
	p.initial_velocity_max = speed.y
	p.gravity = Vector3.ZERO
	p.emitting = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


## A streak of sand: two thin crossed quads along its length (y), seen from the side and from above.
func _streak_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_w := 0.012
	var half_l := 0.35
	for across: Vector3 in [Vector3(half_w, 0, 0), Vector3(0, 0, half_w)]:
		var a := -across + Vector3(0, -half_l, 0)
		var b := across + Vector3(0, -half_l, 0)
		var c := across + Vector3(0, half_l, 0)
		var d := -across + Vector3(0, half_l, 0)
		for v: Vector3 in [a, b, c, a, c, d]:
			st.add_vertex(v)
	return st.commit()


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
			"aerial": env.fog_aerial_perspective, "scatter": env.fog_sun_scatter, "sun": sun.light_energy if sun else 1.0,
			"bg": env.background_energy_multiplier}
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
	# The sky darkens as it comes over (the dust between us and it).
	env.background_energy_multiplier = float(_base["bg"]) * (1.0 - 0.55 * maxf(here, pre * 0.8))
	# Sand streaming past and clouds driven through, from upwind of us, as thick as the air.
	var wind := Vector3(h.dir.x, 0.0, h.dir.y)
	var flowing := here > 0.15
	for pair: Array in [[_streaks, 12.0, 1.0, 0.55], [_puffs, 20.0, 2.5, 0.3]]:
		var ps: CPUParticles3D = pair[0]
		ps.emitting = flowing
		ps.global_position = at - wind * float(pair[1]) + Vector3(0.0, float(pair[2]) - 1.2, 0.0)
		ps.direction = Vector3(wind.x, -0.03, wind.z)
	_streak_mat.albedo_color.a = 0.55 * here
	_puff_mat.albedo_color.a = 0.32 * here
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
		env.background_energy_multiplier = _base["bg"]
	var sun: DirectionalLight3D = session.get("_sun") if session else null
	if sun:
		sun.light_energy = _base["sun"]
	_base = {}
	_streaks.emitting = false
	_puffs.emitting = false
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
