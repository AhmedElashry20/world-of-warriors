class_name RangeFx
extends Node3D
## Bullet presentation for everyone's shots: tracers, impact puffs, bullet holes, muzzle flashes
## and positional sound. Pooled so a long burst never allocates. Presentation only.

enum Surface { NONE, SAND, CONCRETE, FLESH, METAL }

const TRACER_SPEED := 420.0
const TRACER_LENGTH := 2.2
const MAX_TRACERS := 24
## Tracer rounds (the owner's night clip: bright red-orange streaks): one round in TRACER_EVERY of
## each shooter's is a tracer, burning bright along TRACER_ROUND_LENGTH with a soft glow round it,
## much brighter at night (darkness). The other rounds leave only a faint streak by day (it helps
## see where a shot went) and none at night, as real ball rounds. Each streak is kept at least
## about a pixel wide however far off (TRACER_MIN_ANGLE radians across).
const TRACER_EVERY := 4
const TRACER_ROUND_LENGTH := 4.0
const TRACER_MIN_ANGLE := 0.0016
## How long a muzzle's light lies on the ground, and how much bigger it spreads at night.
const POOL_TIME := 0.06
const POOL_NIGHT_SCALE := 1.8
## How dark each time of day is, for the tracers and the muzzle's light.
const DARKNESS := {"morning": 0.1, "noon": 0.0, "sunset": 0.45, "night": 1.0, "rain": 0.2, "night_rain": 1.0}
const MAX_HOLES := 64
const MAX_PUFFS := 16
const MAX_VOICES_3D := 12
const MAX_VOICES_2D := 8
## Footsteps have their own voices, so steps never cut a gunshot short.
const MAX_STEP_VOICES := 6
## Sound folders: weapons (recorded CC0 gunshots and our own effects) and footsteps (Kenney, CC0).
## Where the air is blowing (m/s, XZ), kept current by AirFx: smoke and dust drift with it.
var wind := Vector3.ZERO
## Share of the wind speed that pushes smoke and dust along (m/s² per m/s): their damping holds
## them back, so a calm drifts them little and a gust carries them off.
const WIND_PUSH := 0.8
## Feet in the sand: a pool of dust clouds and their colour (the town's sand, thin).
const DUSTS := 8
const DUST_COLOUR := Color(0.9, 0.82, 0.68, 0.42)
var _dusts: Array[CPUParticles3D] = []
var _dust_i := 0
const SOUND_DIRS: Array[String] = ["res://assets/audio/weapons/", "res://assets/audio/footsteps/", "res://assets/audio/world/"]
## Beyond this distance other players' shots use the far recording (echo, less crack).
const FAR_SHOT := 45.0
## Seconds a blast mark stays on the ground.
const SCORCH_TIME := 30.0
## Grenade blasts that can be on screen at once.
const BLAST_SETS := 3
## The layers of a blast: [height above the point, then _make_burst's arguments]. A fireball;
## a cloud of smoke and dust that rises and thins; dust rolling out along the ground; grit
## thrown up and falling back.
const BLAST_LAYERS := [
	[0.5, 22, 0.4, Color(2.0, 1.1, 0.45, 0.95), Color(0.6, 0.25, 0.05, 0.0), 1.5, 5.0, 2.6, 0.0, true, 0.0],
	[0.6, 36, 4.0, Color(0.42, 0.38, 0.32, 0.5), Color(0.55, 0.51, 0.45, 0.0), 2.0, 6.0, 4.0, 0.5, false, 0.0],
	[0.2, 24, 2.4, Color(0.62, 0.52, 0.38, 0.55), Color(0.66, 0.58, 0.46, 0.0), 6.0, 10.0, 2.6, 0.0, false, 0.92],
	[0.1, 40, 1.1, Color(0.18, 0.15, 0.11, 1.0), Color(0.18, 0.15, 0.11, 0.0), 6.0, 14.0, 0.12, -9.8, false, 0.0],
]

static var _flash_mat: StandardMaterial3D
static var _pool_mat: StandardMaterial3D

var _tracers: Array[MeshInstance3D] = []
var _tracer_state: Array = []
## How dark the scene is (0 day .. 1 night), set by the session from its time of day.
var darkness := 0.0
## Rounds fired by each shooter (a key the caller gives), for the tracer rounds.
var _rounds := {}
var _ball_mat: StandardMaterial3D
var _tracer_mat: StandardMaterial3D
var _glow_mat: StandardMaterial3D
var _holes: Array[MeshInstance3D] = []
var _hole_i := 0
var _puffs: Array[CPUParticles3D] = []
var _puff_i := 0
var _voices3d: Array[AudioStreamPlayer3D] = []
var _voice3d_i := 0
var _voices2d: Array[AudioStreamPlayer] = []
var _steps: Array[AudioStreamPlayer3D] = []
var _step_i := 0
var _voice2d_i := 0
## Hit markers and kill confirms: on the UI bus, out of the room's reverb.
var _ui_voice: AudioStreamPlayer
var _flashes: Array = []
## Light thrown on the ground by muzzle flashes: [quad, time left].
var _pools: Array = []
var _sounds := {}
## Diagnostics: times each kind of sound has played ("step", "crack", ...).
var played := {}
## Blasts ready to go off: each one CPUParticles3D per BLAST_LAYERS entry.
var _blasts: Array = []
var _blast_i := 0
static var _soft: Texture2D


## Shared additive star texture for muzzle flashes, generated once.
static func flash_material() -> StandardMaterial3D:
	if _flash_mat:
		return _flash_mat
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var p := Vector2(x - 31.5, y - 31.5) / 31.5
			var r := p.length()
			var a := atan2(p.y, p.x)
			var star := pow(absf(cos(a * 3.0)), 8.0) * (1.0 - r) + (1.0 - smoothstep(0.0, 0.45, r))
			var v := clampf(star, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 0.78 + 0.2 * v, 0.45 + 0.5 * v * v, v))
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	m.albedo_color = Color(2.5, 2.0, 1.6)
	m.no_depth_test = false
	_flash_mat = m
	return m


func _ready() -> void:
	_sounds = load_sounds()
	for i in DUSTS:
		var d := _make_burst(18, 1.5, DUST_COLOUR, Color(DUST_COLOUR, 0.0), 0.35, 1.0, 0.4, 0.1, false, 0.7)
		# It rolls out along the ground and settles slowly, not stopping at once.
		d.damping_min = 1.0
		d.damping_max = 1.8
		d.emission_sphere_radius = 0.18
		add_child(d)
		_idle_hidden(d)
		_dusts.append(d)
	_ball_mat = _streak_material(Color(1.6, 1.25, 0.7, 0.5))
	_tracer_mat = _streak_material(Color(6.0, 1.2, 0.25, 1.0))
	_glow_mat = _streak_material(Color(2.4, 0.3, 0.06, 0.5))
	for i in MAX_TRACERS:
		var t := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(0.012, 0.012, 1.0)
		t.mesh = b
		t.material_override = _ball_mat
		t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		t.visible = false
		add_child(t)
		# The glow round a tracer round: a wider, dimmer box about the core.
		var glow := MeshInstance3D.new()
		var gb := BoxMesh.new()
		gb.size = Vector3(0.09, 0.09, 1.0)
		glow.mesh = gb
		glow.material_override = _glow_mat
		glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		glow.name = "Glow"
		t.add_child(glow)
		_tracers.append(t)
		_tracer_state.append(null)
	var hole_mat := _hole_material()
	for i in MAX_HOLES:
		var h := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.06, 0.06)
		h.mesh = q
		h.material_override = hole_mat
		h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		h.visible = false
		add_child(h)
		_holes.append(h)
	for i in MAX_PUFFS:
		var p := CPUParticles3D.new()
		p.emitting = false
		p.one_shot = true
		p.explosiveness = 1.0
		p.local_coords = false
		var pm := QuadMesh.new()
		pm.size = Vector2(PUFF_SIZE, PUFF_SIZE)
		var pmat := StandardMaterial3D.new()
		pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		pmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		pmat.vertex_color_use_as_albedo = true
		# A soft round blot, not a hard square (the hits were little coloured tiles).
		pmat.albedo_texture = _puff_texture()
		pm.material = pmat
		p.mesh = pm
		add_child(p)
		_idle_hidden(p)
		_puffs.append(p)
	for i in BLAST_SETS:
		var blast := []
		for l: Array in BLAST_LAYERS:
			var p := _make_burst(l[1], l[2], l[3], l[4], l[5], l[6], l[7], l[8], l[9], l[10])
			add_child(p)
			_idle_hidden(p)
			blast.append(p)
		_blasts.append(blast)
	for i in MAX_STEP_VOICES:
		var v := AudioStreamPlayer3D.new()
		# Steps carry about 35 m, and an enemy's running 10 m off is plain to hear (as in Call of
		# Duty: footsteps tell you who is coming). They faded at 3 m before: 10 m off, a sprint
		# peaked at -14 dB, under the player's own steps (-3 dB).
		v.unit_size = 7.0
		v.max_distance = 40.0
		v.bus = AudioSetup.SFX
		add_child(v)
		_steps.append(v)
	for i in MAX_VOICES_3D:
		var v := AudioStreamPlayer3D.new()
		v.unit_size = 12.0
		v.max_distance = 400.0
		v.attenuation_filter_cutoff_hz = 6000.0
		v.attenuation_filter_db = -18.0
		v.bus = AudioSetup.SFX
		add_child(v)
		_voices3d.append(v)
	for i in MAX_VOICES_2D:
		var v := AudioStreamPlayer.new()
		v.bus = AudioSetup.SFX
		add_child(v)
		_voices2d.append(v)
	_ui_voice = AudioStreamPlayer.new()
	_ui_voice.bus = AudioSetup.UI
	add_child(_ui_voice)
	# The soldiers' shouts on voices of their own (a burst of fire took the shared ones in turn and
	# cut a shout off).
	for i in SHOUT_VOICES:
		var v := AudioStreamPlayer3D.new()
		v.unit_size = 10.0
		v.max_distance = 90.0
		v.attenuation_filter_cutoff_hz = 5000.0
		v.attenuation_filter_db = -12.0
		v.bus = AudioSetup.SFX
		add_child(v)
		_shouts.append(v)
	_own_shout = AudioStreamPlayer.new()
	_own_shout.bus = AudioSetup.SFX
	add_child(_own_shout)
	# The echo's own voice: a burst's echoes follow one another on it as one rolling tail, and
	# never take the shots' own voices.
	_echo_voice = AudioStreamPlayer.new()
	_echo_voice.bus = AudioSetup.SFX
	add_child(_echo_voice)


## Draws one of each effect, tiny, in front of the camera so every shader compiles at spawn
## instead of on the first shot.
func warm_up(cam: Camera3D) -> void:
	var at := cam.global_transform * Vector3(0, 0, -2.0)
	var n := cam.global_basis.z
	for kind in [Surface.SAND, Surface.CONCRETE, Surface.FLESH]:
		var p := _puffs[_puff_i]
		impact(at, n, kind)
		p.scale_amount_min = 0.01
		p.scale_amount_max = 0.01
	_tracer(at - n * 0.5, at - n * 3.0)
	muzzle_flash(at, -n)
	light_pool(cam.global_position)
	(_flashes[-1][0] as Node3D).scale = Vector3.ONE * 0.01
	for v in _voices2d + _voices3d:
		v.volume_db = -80.0
	# Every blast's particles too, tiny (their first draw is a black disc), and the dust.
	for d in _dusts:
		d.global_position = at
		d.scale_amount_min = 0.001
		d.scale_amount_max = 0.001
		_emit(d)
	for blast: Array in _blasts:
		for p: CPUParticles3D in blast:
			p.global_position = at
			p.scale_amount_min = 0.001
			p.scale_amount_max = 0.001
			_emit(p)
	# Holes must actually be drawn once; hide them a few frames later.
	for i in _hole_i:
		_holes[i].scale = Vector3.ONE * 0.05
	for i in 3:
		await get_tree().process_frame
	for h in _holes:
		h.visible = false
		h.scale = Vector3.ONE
	_hole_i = 0
	_restore_blasts.call_deferred()


## Back to full size once the warm-up particles have died (by time, not frames: a living particle
## takes the new size at once, and on a slow device three frames are seconds).
func _restore_blasts() -> void:
	var longest := 0.0
	for l: Array in BLAST_LAYERS:
		longest = maxf(longest, l[2])
	await get_tree().create_timer(longest + 0.5).timeout
	for blast: Array in _blasts:
		for p: CPUParticles3D in blast:
			p.emitting = false
			p.scale_amount_min = 0.6
			p.scale_amount_max = 1.4
	for d in _dusts:
		d.emitting = false


## Pooled particles are hidden between uses: a system with nothing alive still costs a draw.
func _idle_hidden(p: CPUParticles3D) -> void:
	p.visible = false
	p.finished.connect(func() -> void: p.visible = false)


func _emit(p: CPUParticles3D) -> void:
	p.visible = true
	p.restart()


## Sand kicked up by a foot: a low cloud spreading along the ground. `strength` ~0.5 for a running
## stride, ~1-1.6 for landing from a jump or a dive. `carried`: the body's ground velocity; the
## sand is thrown on the way it was going.
func dust(at: Vector3, strength: float, carried := Vector3.ZERO, light := 1.0) -> void:
	var p := _dusts[_dust_i]
	_dust_i = (_dust_i + 1) % _dusts.size()
	var flat := Vector3(carried.x, 0.0, carried.z)
	p.global_position = at + Vector3(0, 0.08, 0) + flat * 0.06
	p.direction = (Vector3.UP + flat * 0.22).normalized()
	p.spread = 70.0 if flat.length() > 1.0 else 90.0
	p.gravity = Vector3(wind.x * WIND_PUSH, 0.1, wind.z * WIND_PUSH)
	# Unshaded (a lit flat card goes dark whenever the sun is not behind the viewer), so tinted by
	# hand: `light` 1 in full sun, less in shade and at night.
	var col := Color(DUST_COLOUR.r * light, DUST_COLOUR.g * light, DUST_COLOUR.b * light, DUST_COLOUR.a)
	p.color_ramp.set_color(1, col)
	p.color_ramp.set_color(2, Color(col, 0.0))
	p.initial_velocity_min = 0.3 * strength
	p.initial_velocity_max = 1.0 * strength
	p.scale_amount_min = 0.5 * strength
	p.scale_amount_max = 1.1 * strength
	_emit(p)
	played["dust"] = played.get("dust", 0) + 1


static func _streak_material(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.no_depth_test = false
	return m


## Whether round `n` (1 the first) of a shooter's is a tracer: the first and every TRACER_EVERY-th
## after it (a belt or magazine loaded one in four).
static func is_tracer_round(n: int) -> bool:
	return n >= 1 and (n - 1) % TRACER_EVERY == 0


## How bright a ball round's faint streak is (0: not drawn) and a tracer's, in the dark `dark`.
static func streak_alpha(tracer: bool, dark: float) -> float:
	if tracer:
		return lerpf(0.75, 1.0, dark)
	return lerpf(0.45, 0.0, clampf(dark * 1.5, 0.0, 1.0))


## A bullet from `from` to `to`. `hit` says what it struck. `shooter`: whose round it is (any key,
## the same for the same gun), for the tracer rounds.
func shot(from: Vector3, to: Vector3, hit: Surface, normal: Vector3, shooter := 0) -> void:
	var n: int = int(_rounds.get(shooter, 0)) + 1
	_rounds[shooter] = n
	_tracer(from, to, is_tracer_round(n))
	if hit != Surface.NONE:
		impact(to, normal, hit)


func impact(at: Vector3, normal: Vector3, hit: Surface) -> void:
	var p := _puffs[_puff_i]
	_puff_i = (_puff_i + 1) % _puffs.size()
	p.global_position = at + normal * 0.02
	p.direction = normal
	p.spread = 35.0
	p.gravity = Vector3(0, -6.0, 0)
	match hit:
		Surface.SAND:
			_setup_puff(p, 14, 0.7, Color(0.62, 0.5, 0.36, 0.85), 1.5, 3.5, 1.6)
			play_3d("impact_sand_%d" % (randi() % 2 + 1), at, -6.0)
		Surface.CONCRETE:
			_setup_puff(p, 12, 0.5, Color(0.7, 0.68, 0.64, 0.8), 2.0, 5.0, 1.2)
			play_3d("impact_concrete_%d" % (randi() % 2 + 1), at, -4.0)
		Surface.FLESH:
			# Back out of the wound toward the shooter: a small quick spray.
			_setup_puff(p, 12, 0.4, BLOOD_FRONT, 0.6, 1.8, 1.1)
			p.spread = 50.0
			p.gravity = Vector3(0, -3.0, 0)
			# And through: the bigger mist out of the far side, along the round, hanging a moment
			# (the hit read as a few red specks on the near side only).
			var exit := _puffs[_puff_i]
			_puff_i = (_puff_i + 1) % _puffs.size()
			exit.global_position = at - normal * 0.12
			exit.direction = -normal
			exit.spread = 22.0
			_setup_puff(exit, 28, 0.6, BLOOD_EXIT, 1.4, 3.6, 2.0)
			exit.gravity = Vector3(0, -2.5, 0)
			exit.damping_min = 3.0
			exit.damping_max = 5.0
			(exit.mesh as QuadMesh).size = Vector2.ONE * BLOOD_EXIT_SIZE
			_emit(exit)
			# A faint cloud left hanging behind the body where the round came out.
			var cloud := _puffs[_puff_i]
			_puff_i = (_puff_i + 1) % _puffs.size()
			cloud.global_position = at - normal * 0.2
			cloud.direction = -normal
			cloud.spread = 30.0
			_setup_puff(cloud, 6, 0.55, BLOOD_CLOUD, 0.3, 1.0, 5.0)
			cloud.gravity = Vector3(0, -0.6, 0)
			cloud.damping_min = 2.0
			cloud.damping_max = 3.0
			(cloud.mesh as QuadMesh).size = Vector2.ONE * BLOOD_CLOUD_SIZE
			_emit(cloud)
			play_3d("impact_flesh_%d" % (randi() % 2 + 1), at, -2.0)
		Surface.METAL:
			# Sparks: few, small, bright, quick, falling (a car's body, a barrel). The clinks and
			# thuds are recordings (BMacZero's "metal impact sounds", CC0, the owner's download).
			_setup_puff(p, 8, 0.12, Color(1.0, 0.82, 0.45, 1.0), 3.0, 7.0, 0.55)
			play_3d("impact_metal_%d" % (randi() % 5 + 1), at, -4.0, 0.06)
	_emit(p)
	if hit != Surface.FLESH:
		var h := _holes[_hole_i]
		_hole_i = (_hole_i + 1) % _holes.size()
		h.visible = true
		var up := Vector3.UP if absf(normal.y) < 0.95 else Vector3.FORWARD
		h.global_transform = Transform3D(Basis.looking_at(-normal, up), at + normal * 0.004)
		h.rotate_object_local(Vector3.FORWARD, randf() * TAU)


## The flash lights the ground under a muzzle for a moment: a soft additive disc on the ground
## below it (a real light stalls this GPU).
func light_pool(muzzle: Vector3) -> void:
	var q := PhysicsRayQueryParameters3D.create(muzzle, muzzle + Vector3(0, -3.0, 0), 1)
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	if r.is_empty():
		return
	var pool: MeshInstance3D = null
	for p: Array in _pools:
		if p[1] <= 0.0:
			pool = p[0]
			p[1] = POOL_TIME
			break
	if pool == null:
		if _pools.size() >= 8:
			return
		pool = MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(4.0, 4.0)
		quad.orientation = PlaneMesh.FACE_Y
		pool.mesh = quad
		pool.material_override = _pool_material()
		pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(pool)
		_pools.append([pool, POOL_TIME])
	var near := 1.0 - clampf((muzzle.y - (r["position"] as Vector3).y) / 3.0, 0.0, 1.0)
	pool.global_position = (r["position"] as Vector3) + Vector3(0, 0.04, 0)
	# (At night the flash lights much more round about: the eye is open to the dark.)
	pool.scale = Vector3.ONE * lerpf(0.6, 1.0, near) * lerpf(1.0, POOL_NIGHT_SCALE, darkness)
	pool.transparency = lerpf(0.35, 0.0, darkness)
	pool.visible = true
	played["muzzle_light"] = played.get("muzzle_light", 0) + 1


static func _pool_material() -> StandardMaterial3D:
	if _pool_mat:
		return _pool_mat
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var r := (Vector2(x, y) - Vector2(31.5, 31.5)).length() / 31.5
			var v := pow(clampf(1.0 - r, 0.0, 1.0), 2.0)
			img.set_pixel(x, y, Color(1.0, 0.7, 0.4, v))
	_pool_mat = StandardMaterial3D.new()
	_pool_mat.albedo_texture = ImageTexture.create_from_image(img)
	_pool_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_pool_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_pool_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_pool_mat.albedo_color = Color(1.0, 0.75, 0.45, 0.45)
	return _pool_mat


## A grenade going off at `at`: a flash, a short fireball, a cloud of dust and smoke that rises
## and drifts, grit thrown out, the ground lit for a moment, and the sound (far take beyond
## FAR_SHOT).
## A stun grenade going off: a sharp bang (the close blast played high and short), a white flash
## bigger than a frag's, light thrown round; no fire, smoke or scorch.
func flashbang(at: Vector3) -> void:
	play_3d("explosion_close", at, 4.0, 0.02, 1.7)
	var flash := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(9.0, 9.0)
	flash.mesh = q
	flash.material_override = flash_material()
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flash)
	var cam := get_viewport().get_camera_3d()
	var look := (cam.global_position - at).normalized() if cam else Vector3.BACK
	flash.global_transform = Transform3D(Basis.looking_at(-look, Vector3.UP if absf(look.y) < 0.95 else Vector3.RIGHT), at + Vector3(0, 0.5, 0))
	_flashes.append([flash, 0.12])
	for i in 4:
		light_pool(at + Vector3(randf_range(-0.6, 0.6), 0.9, randf_range(-0.6, 0.6)))
	played["flashbang"] = played.get("flashbang", 0) + 1


func explosion(at: Vector3) -> void:
	var cam := get_viewport().get_camera_3d()
	var d := cam.global_position.distance_to(at) if cam else 0.0
	play_3d("explosion_far" if d > FAR_SHOT else "explosion_close", at, 6.0, 0.05)
	var flash := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(6.0, 6.0)
	flash.mesh = q
	flash.material_override = flash_material()
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flash)
	var look := (cam.global_position - at).normalized() if cam else Vector3.BACK
	flash.global_transform = Transform3D(Basis.looking_at(-look, Vector3.UP if absf(look.y) < 0.95 else Vector3.RIGHT), at + Vector3(0, 0.6, 0))
	_flashes.append([flash, 0.1])
	var blast: Array = _blasts[_blast_i]
	_blast_i = (_blast_i + 1) % _blasts.size()
	for k in blast.size():
		var p: CPUParticles3D = blast[k]
		p.global_position = at + Vector3(0, BLAST_LAYERS[k][0], 0)
		# Smoke and dust (not the fireball or the falling grit) are carried off by the wind.
		var rise: float = BLAST_LAYERS[k][8]
		if not BLAST_LAYERS[k][9] and rise >= 0.0:
			p.gravity = Vector3(wind.x * WIND_PUSH, rise, wind.z * WIND_PUSH)
		_emit(p)
	_scorch(at)
	for i in 3:
		light_pool(at + Vector3(randf_range(-0.5, 0.5), 0.8, randf_range(-0.5, 0.5)))


## One layer of a blast (see BLAST_LAYERS): `amount` billboards living `life` s, coloured from
## `from` to `to`, thrown out at vmin..vmax m/s, `size` metres, `gravity` up (+) or down (-);
## `flat` > 0 keeps it near the ground (a ring rolling outwards). Built once and reused: a
## particle system drawn for the first time shows as a black disc for a frame on this renderer.
## (Why, found Nov 27: its material does not keep a particle's size, so the particles not born
## yet, of no size and opaque black, are drawn at the quad's size: docs/DECISIONS.md. The sizes
## set below do not reach the picture either, for the same reason. Not changed here yet: with the
## size kept, every layer's look changes and wants looking at.)
func _make_burst(amount: int, life: float, from: Color, to: Color, vmin: float, vmax: float, size: float, gravity: float, additive: bool, flat: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 0.92
	p.local_coords = false
	p.amount = amount
	p.lifetime = life
	p.direction = Vector3.UP
	p.spread = 90.0 if flat > 0.0 else 80.0
	p.flatness = flat
	p.initial_velocity_min = vmin
	p.initial_velocity_max = vmax
	p.gravity = Vector3(0, gravity, 0)
	p.damping_min = 1.5 if gravity >= 0.0 else 0.2
	p.damping_max = 3.0 if gravity >= 0.0 else 0.6
	if flat > 0.0:
		p.damping_min = 4.0
		p.damping_max = 6.0
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.4))
	grow.add_point(Vector2(1, 1.0 if gravity < 0.0 else 2.2))
	p.scale_amount_curve = grow
	var g := Gradient.new()
	g.set_color(0, from)
	g.set_color(1, to)
	if not additive:
		# Smoke and dust thicken just after the fire instead of covering it from the first frame.
		g.set_color(0, Color(from, 0.0))
		g.add_point(0.22 if gravity >= 0.0 else 0.03, from)
		# Born spread over a ball, not all on one point.
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = 0.2 if gravity < 0.0 else size * 0.2
	p.color_ramp = g
	var m := QuadMesh.new()
	m.size = Vector2(size, size)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _soft_texture()
	if additive:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.material = mat
	p.mesh = m
	return p


## A dark burn on the ground under a blast, fading out over SCORCH_TIME.
func _scorch(at: Vector3) -> void:
	var r := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.5, at + Vector3.DOWN * 1.5, 1))
	if r.is_empty():
		return
	var n: Vector3 = r["normal"]
	var m := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(3.2, 3.2)
	m.mesh = q
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _soft_texture()
	mat.albedo_color = Color(0.06, 0.05, 0.04, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 1.0
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	var up := Vector3.FORWARD if absf(n.y) > 0.95 else Vector3.UP
	m.global_transform = Transform3D(Basis.looking_at(-n, up), (r["position"] as Vector3) + n * 0.01)
	m.rotate_object_local(Vector3.FORWARD, randf() * TAU)
	var tw := m.create_tween()
	tw.tween_interval(SCORCH_TIME * 0.5)
	tw.tween_property(mat, "albedo_color:a", 0.0, SCORCH_TIME * 0.5)
	tw.tween_callback(m.queue_free)


## A round soft-edged puff, shared by smoke and fire.
static func _soft_texture() -> Texture2D:
	if _soft:
		return _soft
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var r := Vector2(x - 15.5, y - 15.5).length() / 15.5
			img.set_pixel(x, y, Color(1, 1, 1, pow(clampf(1.0 - r, 0.0, 1.0), 1.5)))
	_soft = ImageTexture.create_from_image(img)
	return _soft


## Muzzle flash at a world point (other players' rifles).
func muzzle_flash(at: Vector3, facing: Vector3) -> void:
	var m := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.35, 0.35)
	m.mesh = q
	m.material_override = flash_material()
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	var cam := get_viewport().get_camera_3d()
	var look := (cam.global_position - at).normalized() if cam else -facing
	m.global_transform = Transform3D(Basis.looking_at(-look, Vector3.UP), at)
	m.rotate_object_local(Vector3.FORWARD, randf() * TAU)
	# (Bigger at night: the flash stands out of the dark.)
	m.scale = Vector3.ONE * lerpf(1.0, 1.6, darkness)
	_flashes.append([m, 0.05])
	light_pool(at)


func play_2d(sound: String, volume_db: float = 0.0, pitch_jitter: float = 0.0, pitch: float = 1.0) -> void:
	var s: AudioStream = _sounds.get(sound)
	if s == null:
		return
	played[sound] = played.get(sound, 0) + 1
	var v := _voices2d[_voice2d_i]
	_voice2d_i = (_voice2d_i + 1) % _voices2d.size()
	v.stream = s
	v.volume_db = volume_db
	v.pitch_scale = pitch + randf_range(-pitch_jitter, pitch_jitter)
	v.play()


## A sound for the player's own interface (hit marker, kill): not part of the world's room.
func play_ui(sound: String, volume_db: float = 0.0) -> void:
	var s: AudioStream = _sounds.get(sound)
	if s == null or _ui_voice == null:
		return
	_ui_voice.stream = s
	_ui_voice.volume_db = volume_db
	_ui_voice.play()


## One footstep at `at`: sand or stone, at the given loudness.
func step(at: Vector3, hard: bool, volume_db: float, indoor := false) -> void:
	var s: AudioStream = _sounds.get(step_sound(hard, indoor))
	if s == null:
		return
	var v := _steps[_step_i]
	_step_i = (_step_i + 1) % _steps.size()
	v.stream = s
	v.global_position = at
	_through_walls(v, at)
	v.volume_db = volume_db
	v.pitch_scale = randf_range(0.92, 1.08)
	v.play()
	var heard := "step_tile" if indoor else ("step_stone" if hard else "step_sand")
	played[heard] = played.get(heard, 0) + 1


## Every sound in SOUND_DIRS by name (file name without extension).
static func load_sounds() -> Dictionary:
	var out := {}
	for dir in SOUND_DIRS:
		# An exported game lists "x.wav.import" (or ".remap") instead of the source file.
		for f in DirAccess.get_files_at(dir):
			var file := f.trim_suffix(".import").trim_suffix(".remap")
			if file.get_extension() in ["wav", "ogg"] and not out.has(file.get_basename()):
				out[file.get_basename()] = load(dir + file)
	return out


## Which recording a shot of weapon `kind` uses, heard from `distance` metres (0: our own).
static func gunshot_sound(kind: String, distance: float) -> String:
	return kind + ("_far" if distance > FAR_SHOT else "_close")


## Which sound a spent case (`what`: "case", a rifle's or pistol's brass; "shell", a shotgun's
## hull) makes striking the ground, one per bounce (the case's own flight makes the bounces): a
## bright ring on stone, tile or metal (`hard`), a dull tick in sand and earth. (The owner: the
## cases falling on the ground should sound natural. Before, every bounce played a recording of a
## whole run of bounces, and on sand as on stone.)
static func case_sound(what: String, hard: bool) -> String:
	if what == "shell":
		return "shell_hit_%s_%d" % ["hard" if hard else "soft", randi() % 2 + 1]
	return "case_hit_hard_%d" % (randi() % 4 + 1) if hard else "case_hit_soft_%d" % (randi() % 3 + 1)


## A shot in the open comes back off the hills and the walls round about (the owner: the shots
## should sound natural): the far recording again, ECHO_DB quieter, ECHO_DELAY seconds later (a
## face 50 to 95 m off), for a listener outdoors (the room's reverb does it indoors) and a shot not
## already far (whose recording carries its own rolling tail).
const ECHO_DB := -15.0
const ECHO_DELAY := Vector2(0.3, 0.55)
## How shut in the listener's spot may sound (Ambience.enclosure) for the echo.
const ECHO_OPEN := 0.3


## Whether a shot heard from `distance` metres by a listener whose spot is `enclosure` shut in
## comes back as an echo.
static func echoes(enclosure: float, distance: float) -> bool:
	return enclosure < ECHO_OPEN and distance <= FAR_SHOT


## The ambience (for how shut in the listener is), set by the session.
var ambience: Node
var _echo_voice: AudioStreamPlayer


func _echo(kind: String, distance: float, pitch: float) -> void:
	var shut: float = float(ambience.get("enclosure")) if ambience else 0.0
	if not echoes(shut, distance) or not is_inside_tree():
		return
	var later := randf_range(ECHO_DELAY.x, ECHO_DELAY.y) + sound_delay(distance)
	get_tree().create_timer(later).timeout.connect(_play_echo.bind(gunshot_sound(kind, FAR_SHOT + 1.0), ECHO_DB - distance * 0.03, pitch * randf_range(0.95, 0.98)))


func _play_echo(sound: String, volume_db: float, pitch: float) -> void:
	var st: AudioStream = _sounds.get(sound)
	if st == null or _echo_voice == null:
		return
	played["echo"] = played.get("echo", 0) + 1
	_echo_voice.stream = st
	_echo_voice.volume_db = volume_db
	_echo_voice.pitch_scale = pitch
	_echo_voice.play()


## Which recording a footstep uses: concrete on stone; on sand, the crunch of snow played lower.
## (The owner's download, "Footsteps on different surfaces": boots on stone, CC-BY 3.0, nine; gravel
## on sand and earth, CC0, ten. Kenney's concrete and snow before.)
## Indoors (a house's floor, under its ceiling): boots on tile, CC-BY 3.0, nine.
static func step_sound(hard: bool, indoor := false) -> String:
	if indoor:
		return "footstep_tile_%03d" % (randi() % 9)
	return "footstep_boots_%03d" % (randi() % 9) if hard else "footstep_gravel_%03d" % (randi() % 10)


## Sound's speed in air (m/s), and the distance from which its delay is played (nearer, it is under
## a frame or two and not worth a timer).
const SPEED_OF_SOUND := 343.0
const SOUND_DELAY_FROM := 25.0


## Seconds a shot's sound takes to cover `distance` metres (0 near: see SOUND_DELAY_FROM).
static func sound_delay(distance: float) -> float:
	return distance / SPEED_OF_SOUND if distance > SOUND_DELAY_FROM else 0.0


## A gunshot of recording `kind` ("rifle", "pistol") played at `pitch`: our own in 2D, others'
## at the muzzle, with the far recording when the listener is beyond FAR_SHOT, and heard late by
## the time the sound takes to get here (PUBG's: a shot 200 m off is seen 0.6 s before it is heard,
## after the crack of its bullet going by).
func gunshot(kind: String, at: Vector3, own: bool, pitch := 1.0) -> void:
	if own:
		play_2d(gunshot_sound(kind, 0.0), -1.0, 0.04, pitch)
		_echo(kind, 0.0, pitch)
		return
	var cam := get_viewport().get_camera_3d()
	var d := cam.global_position.distance_to(at) if cam else 0.0
	_echo(kind, d, pitch)
	var late := sound_delay(d)
	if late > 0.0 and is_inside_tree():
		get_tree().create_timer(late).timeout.connect(play_3d.bind(gunshot_sound(kind, d), at, 4.0 if d > FAR_SHOT else 2.0, 0.04, pitch))
		return
	play_3d(gunshot_sound(kind, d), at, 4.0 if d > FAR_SHOT else 2.0, 0.04, pitch)


## A soldier's shout in the fight (VoiceLines, in Arabic: `key` in `speaker`'s voice): heard from
## `at`, through the walls as any other sound, or as one's own voice (`own`: not placed, quieter).
## False when the line has no recording (nothing is heard).
const SHOUT_VOICES := 4
const SHOUT_DB := 3.0
const OWN_SHOUT_DB := -7.0
var _shouts: Array[AudioStreamPlayer3D] = []
var _shout_i := 0
var _own_shout: AudioStreamPlayer
func play_voice(speaker: String, key: String, at: Vector3, own := false) -> bool:
	var s := VoiceLines.stream(speaker, key)
	if s == null:
		return false
	played["voice"] = played.get("voice", 0) + 1
	# (Heard only in the tree: the tests call it before theirs runs.)
	var live := is_inside_tree()
	if own:
		_own_shout.stream = s
		_own_shout.volume_db = OWN_SHOUT_DB
		if live:
			_own_shout.play()
		return true
	var v := _shouts[_shout_i]
	_shout_i = (_shout_i + 1) % _shouts.size()
	v.stream = s
	v.volume_db = SHOUT_DB
	if live:
		v.global_position = at
		_through_walls(v, at)
		v.play()
	return true


func play_3d(sound: String, at: Vector3, volume_db: float = 0.0, pitch_jitter: float = 0.03, pitch: float = 1.0) -> void:
	var s: AudioStream = _sounds.get(sound)
	if s == null:
		return
	var v := _voices3d[_voice3d_i]
	_voice3d_i = (_voice3d_i + 1) % _voices3d.size()
	var kind := sound.rstrip("0123456789").trim_suffix("_")
	played[kind] = played.get(kind, 0) + 1
	v.stream = s
	v.global_position = at
	_through_walls(v, at)
	v.volume_db = volume_db
	v.pitch_scale = pitch + randf_range(-pitch_jitter, pitch_jitter)
	v.play()


## Heard through a wall (the owner wants PUBG's and Call of Duty's sound: a shot or a step behind a
## wall comes muffled, so one knows it is behind the wall and not in the open): `v` goes through
## the Muffled bus when something solid stands between the listener and `at`, else straight to SFX.
func _through_walls(v: AudioStreamPlayer3D, at: Vector3) -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	v.bus = AudioSetup.MUFFLED if cam and occluded(get_world_3d().direct_space_state, cam.global_position, at) else AudioSetup.SFX
	if v.bus == AudioSetup.MUFFLED:
		played["muffled"] = played.get("muffled", 0) + 1


## Whether the world (layer 1: buildings, walls, cars; not people) stands between `ear` and a sound
## at `at` (its source taken a little up from the ground, as a step's or a muzzle's is). A hit
## within 0.6 m of the source is the ground it stands on, not a wall, except from below: steps on
## the floor overhead are heard through it (a house's floor is one face, 0.4 m under the source).
static func occluded(space: PhysicsDirectSpaceState3D, ear: Vector3, at: Vector3) -> bool:
	var from := at + Vector3.UP * 0.4
	if ear.distance_to(from) < 1.0:
		return false
	var q := PhysicsRayQueryParameters3D.create(ear, from, 1)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return false
	var hp: Vector3 = hit["position"]
	if hp.distance_to(from) > 0.6:
		return true
	return ear.y < at.y - 0.5 and hp.y <= at.y + 0.05


func _process(dt: float) -> void:
	var frame_t0 := Time.get_ticks_usec()
	_process_timed(dt)
	FrameCost.add("fx", frame_t0)


func _process_timed(dt: float) -> void:
	for p: Array in _pools:
		if p[1] > 0.0:
			p[1] -= dt
			(p[0] as Node3D).visible = p[1] > 0.0
	for i in _tracers.size():
		var st: Variant = _tracer_state[i]
		if st == null:
			continue
		var t := _tracers[i]
		st[2] += TRACER_SPEED * dt
		var total: float = st[3]
		if st[2] - TRACER_LENGTH > total:
			t.visible = false
			_tracer_state[i] = null
			continue
		var from: Vector3 = st[0]
		var dir: Vector3 = st[1]
		var length: float = st[4]
		var head := minf(st[2], total)
		var tail := maxf(st[2] - length, 0.0)
		var mid := from + dir * (head + tail) * 0.5
		t.global_position = mid
		# At least about a pixel across, however far off (a thin box vanishes at 200 m).
		var cam := get_viewport().get_camera_3d()
		var far := cam.global_position.distance_to(mid) if cam else 10.0
		var wide := maxf(1.0, far * TRACER_MIN_ANGLE / 0.012)
		t.scale = Vector3(wide, wide, maxf(head - tail, 0.01))
	for i in range(_flashes.size() - 1, -1, -1):
		_flashes[i][1] -= dt
		if _flashes[i][1] <= 0.0:
			(_flashes[i][0] as Node).queue_free()
			_flashes.remove_at(i)


func _tracer(from: Vector3, to: Vector3, tracer := false) -> void:
	var total := from.distance_to(to)
	var alpha := streak_alpha(tracer, darkness)
	if total < 1.0 or alpha <= 0.01:
		return
	var dir := (to - from) / total
	for i in _tracers.size():
		if _tracer_state[i] == null:
			var t := _tracers[i]
			t.visible = true
			t.material_override = _tracer_mat if tracer else _ball_mat
			t.transparency = 1.0 - alpha
			(t.get_node("Glow") as Node3D).visible = tracer
			var up := Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT
			t.global_transform = Transform3D(Basis.looking_at(dir, up), from)
			# Start a little ahead of the muzzle so it does not cover the sight.
			_tracer_state[i] = [from, dir, 1.5, total, TRACER_ROUND_LENGTH if tracer else TRACER_LENGTH]
			played["tracer" if tracer else "ball"] = played.get("tracer" if tracer else "ball", 0) + 1
			return


func _setup_puff(p: CPUParticles3D, amount: int, life: float, col: Color, vmin: float, vmax: float, size: float) -> void:
	p.amount = amount
	p.lifetime = life
	p.initial_velocity_min = vmin
	p.initial_velocity_max = vmax
	p.scale_amount_min = size * 0.6
	p.scale_amount_max = size * 1.4
	# The size is the quad's own (a particle's scale does not reach a billboarded quad here: every
	# puff drew at PUFF_SIZE, sparks as big as sand).
	(p.mesh as QuadMesh).size = Vector2.ONE * PUFF_SIZE * size
	p.damping_min = 0.0
	p.damping_max = 0.0
	var g := Gradient.new()
	g.set_color(0, col)
	g.set_color(1, Color(col.r, col.g, col.b, 0.0))
	p.color_ramp = g


## A hit on a body: the near spray and the mist out of the far side (a darker, thinner red: the mist
## of it, not paint).
const BLOOD_FRONT := Color(0.5, 0.03, 0.03, 0.9)
const BLOOD_EXIT := Color(0.42, 0.04, 0.04, 0.6)
const BLOOD_CLOUD := Color(0.42, 0.06, 0.05, 0.5)
## Their blots' sizes (m; a puff's quad, PUFF_SIZE times each hit's own size for the others). The scale of a
## particle does not reach a billboarded quad here, so the size is the quad's own.
const PUFF_SIZE := 0.08
const BLOOD_EXIT_SIZE := 0.11
const BLOOD_CLOUD_SIZE := 0.35
static var _puff_tex: ImageTexture


## A puff's blot: solid in the middle, soft at the edge.
static func _puff_texture() -> ImageTexture:
	if _puff_tex:
		return _puff_tex
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var r := Vector2(x - 15.5, y - 15.5).length() / 15.5
			img.set_pixel(x, y, Color(1, 1, 1, clampf(1.0 - smoothstep(0.35, 1.0, r), 0.0, 1.0)))
	_puff_tex = ImageTexture.create_from_image(img)
	return _puff_tex


func _hole_material() -> StandardMaterial3D:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var r := Vector2(x - 15.5, y - 15.5).length() / 15.5
			var a := clampf(1.0 - smoothstep(0.25, 1.0, r), 0.0, 1.0)
			var c := lerpf(0.05, 0.25, smoothstep(0.0, 0.5, r))
			img.set_pixel(x, y, Color(c, c * 0.95, c * 0.9, a * 0.9))
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 1.0
	return m
