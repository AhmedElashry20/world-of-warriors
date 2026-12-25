class_name RangeFx
extends Node3D
## Bullet presentation for everyone's shots: tracers, impact puffs, bullet holes, muzzle flashes
## and positional sound. Pooled so a long burst never allocates. Presentation only.

enum Surface { NONE, SAND, CONCRETE, FLESH, METAL, WATER, WOOD }
## Rounds glancing off: below this |cos| between the round and the face it is a graze, and a graze
## off metal or stone often flies on (a whine and a streak), a square hit rarely.
const RICOCHET_GRAZE := 0.45
const RICOCHET_ODDS := {Surface.METAL: Vector2(0.7, 0.12), Surface.CONCRETE: Vector2(0.45, 0.04)}
## Heard this far off at most (the whine is a small sound; a voice for each far ricochet is wasted).
const RICOCHET_HEARD := 70.0
const RICOCHET_SPEED := 110.0
## Muzzle flashes kept for others' shots (made once, not one node per shot).
const MUZZLE_FLASHES := 8
## The water's height at (x, z) where the map has raised water (-INF elsewhere): rounds stop on it.
var water_height: Callable

const TRACER_SPEED := 420.0
## A shot drawn behind the eye is not drawn: its streak when both its ends lie more than
## UNSEEN_BEHIND m behind the eye's plane (it is gone in a tenth of a second), its puffs when the hit
## lies more than UNSEEN_PUFF_BEHIND m behind (a puff hangs under a second: one turning round finds
## it gone). The hole it leaves and its sounds stay. (Dec 18: a bot's shot cost the phone about
## 2 ms of streak and puffs, most of them behind the player.)
const UNSEEN_BEHIND := 2.0
const UNSEEN_PUFF_BEHIND := 8.0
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
## What the night leaves of the day's light on smoke and dust: their day's colour by this in full
## darkness, a little lighter than the moonlit sand (at a fifth of its day's tone a smoke cloud
## was black, darker than the sky). They are drawn unshaded (a lit sheet goes dark whenever the
## sun is not behind the viewer, and lighting several screens of blended smoke is not for a
## phone), so they take no light and stood pale in the dark.
const NIGHT_LIGHT := Color(0.42, 0.45, 0.54)
const MAX_HOLES := 64
const MAX_PUFFS := 24
const MAX_VOICES_3D := 14
## The world's voices fall silent past this (m).
const VOICE_REACH := 400.0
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
## Blast marks on the ground at once (the oldest gives its place to a new one), and the blasts' and
## flashbangs' flashes: built once, one material each, drawn at spawn by warm_up (Dec 14: each blast
## built a new mark with a material of its own, and the first one's shader was compiled in the
## frame it went off, 28 ms on the test machine, several times that on a phone).
const SCORCHES := 6
const BLAST_FLASHES := 3
## The layers of a blast: [height above the point, then _make_burst's arguments]. A ball of
## fire, gone in a third of a second; smoke and dust that burst out small, swell and rise and
## thin; dust rolling out along the ground; grit thrown up and falling back; sparks.
## (Until 2026-11-27 no particle's size reached the picture, docs/DECISIONS.md: the fire was 22
## sheets of 2.6 m and the smoke 36 of 4 m, each at its full size from its first moment to its
## last, and a blast 4 m off filled the screen some twenty times over for a second. With the
## sizes kept there are fewer, each born small.)
## (Dec 25: the fire is a drawn ball of flame that tears open and goes to soot, FIRE_BURNS of its life
## alight; the smoke and dust are drawn billows with a lit top; the grit tumbling stones; the sparks
## streaks. Six fires for eight, fourteen smokes for sixteen: a picture with edges covers with less.)
const BLAST_LAYERS := [
	[0.7, 6, 0.9, Color(1.35, 1.25, 1.15, 1.0), Color(0.9, 0.85, 0.8, 0.0), 1.5, 5.0, 3.0, 0.4, Burst.FIRE, 0.0, 0.3],
	[1.0, 14, 3.6, Color(0.27, 0.25, 0.225, 1.0), Color(0.56, 0.52, 0.47, 0.0), 5.0, 12.0, 3.4, 0.8, Burst.SMOKE, 0.0, 0.25],
	[0.35, 14, 2.0, Color(0.74, 0.65, 0.5, 0.95), Color(0.78, 0.7, 0.56, 0.0), 7.0, 11.0, 2.4, 0.3, Burst.SMOKE, 0.92, 0.2],
	[0.1, 40, 1.2, Color(0.34, 0.29, 0.22, 1.0), Color(0.34, 0.29, 0.22, 0.6), 6.0, 15.0, 0.13, -9.8, Burst.GRIT, 0.0, 1.0],
	[0.3, 22, 0.6, Color(1.5, 0.76, 0.22, 1.0), Color(1.1, 0.3, 0.05, 0.3), 8.0, 21.0, 0.55, -9.8, Burst.SPARK, 0.0, 1.0],
]
## A layer's sheets on graphics tier `tier`: on the low one the smoke, the dust and the fire are fewer
## (they are what fills the screen), so that a blast costs a weak phone no more than it did.
const LOW_SHEETS := 0.7
static func blast_amount(layer: Array, tier: int) -> int:
	var sheet: bool = layer[9] in [Burst.SMOKE, Burst.FIRE]
	return ceili(int(layer[1]) * LOW_SHEETS) if sheet and tier == Quality.LOW else int(layer[1])


## What a burst's sheets are: a billow of thick smoke or dust, a wisp of thin dust, a ball of fire, tumbling bits, streaks of
## light along the way they fly.
enum Burst { SMOKE, DUST, FIRE, GRIT, SPARK }
const BURST_SHADER := preload("res://scenes/range/burst.gdshader")
## The drawn pictures (tools/textures/make_burst_sheets.py, our own work).
const FX_SMOKE := preload("res://assets/textures/fx/smoke_puffs.png")
const FX_DUST := preload("res://assets/textures/fx/dust_puffs.png")
const FX_FIRE := preload("res://assets/textures/fx/fireball.png")
const FX_FLASH := preload("res://assets/textures/fx/muzzle_flash.png")
const FX_CHIPS := preload("res://assets/textures/fx/chips.png")
const FX_SCORCH := preload("res://assets/textures/fx/scorch.png")
## The share of its life a fireball is alight (the rest is soot thinning away).
const FIRE_BURNS := 0.5
## A billow is lit from above in its own picture, so it is turned only this far either way (degrees):
## turned about, its light would come from the ground.
const BILLOW_TURN := 28.0
## The billows' picture is darker than white by its shade: made up here, so that a puff's colour is
## the colour it is given.
const BILLOW_GAIN := 1.4
const DUST_GAIN := 1.2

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
## The hole's look by what it is in: stone, and the same crater tinted for metal (bright, bare
## steel round a dark pit) and sand (a dull pock, no pale ring), sharing the one texture.
var _hole_mats := {}
var _hole_i := 0
var _puffs: Array[CPUParticles3D] = []
var _puff_i := 0
## The three things a hit throws: a blot of dust, a broken bit, a streak (Throw).
enum Throw { DUST, BITS, STREAKS }
var _bits: Array[Mesh] = []
## While true the puffs are not set up nor thrown (a hit behind the eye), see `shot`.
var _unseen_puffs := false
var _voices3d: Array[AudioStreamPlayer3D] = []
var _voice3d_i := 0
var _voices2d: Array[AudioStreamPlayer] = []
var _steps: Array[AudioStreamPlayer3D] = []
var _step_i := 0
var _voice2d_i := 0
## Hit markers and kill confirms: on the UI bus, out of the room's reverb.
var _ui_voice: AudioStreamPlayer
var _flashes: Array = []
var _muzzles: Array[MeshInstance3D] = []
var _muzzle_i := 0
## Light thrown on the ground by muzzle flashes: [quad, time left].
var _pools: Array = []
var _sounds := {}
## Diagnostics: times each kind of sound has played ("step", "crack", ...).
var played := {}
## Blasts ready to go off: each one CPUParticles3D per BLAST_LAYERS entry.
var _blasts: Array = []
var _blast_i := 0
var _scorches: Array[MeshInstance3D] = []
var _scorch_left: PackedFloat32Array = []
var _scorch_i := 0
var _blast_flashes: Array[MeshInstance3D] = []
var _blast_flash_i := 0
static var _soft: Texture2D


## Smoke's or dust's colour `col` in a scene of `dark` (0 day .. 1 full night): see NIGHT_LIGHT.
static func lit(col: Color, dark: float) -> Color:
	var light := Color.WHITE.lerp(NIGHT_LIGHT, clampf(dark, 0.0, 1.0))
	return Color(col.r * light.r, col.g * light.g, col.b * light.b, col.a)


## Shared additive muzzle flash, generated once: FLASH_KINDS ragged bursts, one picked per shot
## (flash_material(-1) a random one). Each is a small hot core, yellow-white, inside torn, curling
## orange tongues of different lengths, as a filmed flash is from behind the gun. (Until Dec 17 it was
## one even six-point star tinted near white; until Dec 25 a blurred one of 64 px.)
const FLASH_KINDS := 4
static var _flash_mats: Array[StandardMaterial3D] = []


static func flash_material(kind := 0) -> StandardMaterial3D:
	if _flash_mats.is_empty():
		for k in FLASH_KINDS:
			var m := StandardMaterial3D.new()
			m.albedo_texture = FX_FLASH
			m.uv1_scale = Vector3(0.5, 0.5, 1.0)
			m.uv1_offset = Vector3(0.5 * (k % 2), 0.5 * floorf(k * 0.5), 0.0)
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			# Laid over, not added: added onto a sunlit wall or sand a flash came out white, the
			# orange lost; laid over, its colour holds by day, and at night it is still the brightest.
			m.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.albedo_color = Color(1.25, 1.12, 1.0)
			_flash_mats.append(m)
		_flash_mat = _flash_mats[0]
	return _flash_mats[randi() % FLASH_KINDS if kind < 0 else kind % FLASH_KINDS]


## A blast's flash: a round glare added to what is behind it, no shape of its own.
static var _glare_mat: StandardMaterial3D
static func glare_material() -> StandardMaterial3D:
	if _glare_mat == null:
		_glare_mat = StandardMaterial3D.new()
		_glare_mat.albedo_texture = _soft_texture()
		_glare_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_glare_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glare_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_glare_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_glare_mat.albedo_color = Color(1.0, 0.68, 0.32)
	return _glare_mat


func _ready() -> void:
	_sounds = load_sounds()
	for i in DUSTS:
		var d := _make_burst(10, 1.2, DUST_COLOUR, Color(DUST_COLOUR, 0.0), 0.35, 1.0, 0.8, 0.1, Burst.DUST, 0.7, 0.3)
		# It rolls out along the ground and settles slowly, not stopping at once.
		d.damping_min = 1.0
		d.damping_max = 1.8
		d.emission_sphere_radius = 0.18
		add_child(d)
		_idle_hidden(d)
		_dusts.append(d)
	for i in MUZZLE_FLASHES:
		var m := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.35, 0.35)
		m.mesh = q
		m.material_override = flash_material()
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.visible = false
		add_child(m)
		_muzzles.append(m)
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
	_hole_mats = hole_materials(hole_mat)
	for i in MAX_HOLES:
		var h := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.13, 0.13)
		h.mesh = q
		h.material_override = hole_mat
		h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		h.visible = false
		add_child(h)
		_holes.append(h)
	# A hit's blots: one sheet of 1 m for all of them, sized by the particle (_setup_puff).
	var blot := QuadMesh.new()
	blot.size = Vector2.ONE
	blot.material = puff_material()
	var bit := QuadMesh.new()
	bit.size = Vector2.ONE
	bit.material = chip_material()
	_bits = [blot, bit, streak_mesh()]
	for i in MAX_PUFFS:
		var p := CPUParticles3D.new()
		p.emitting = false
		p.one_shot = true
		p.explosiveness = 1.0
		p.local_coords = false
		p.mesh = blot
		p.extra_cull_margin = 0.5
		add_child(p)
		_idle_hidden(p)
		_puffs.append(p)
	# (Looked up, not named: a test's own script compiles this before the autoloads exist.)
	var settings: Node = get_tree().root.get_node_or_null("Settings") if is_inside_tree() else null
	var tier := int(settings.graphics) if settings else Quality.MEDIUM
	for i in BLAST_SETS:
		var blast := []
		for l: Array in BLAST_LAYERS:
			var p := _make_burst(blast_amount(l, tier), l[2], l[3], l[4], l[5], l[6], l[7], l[8], l[9], l[10], l[11])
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
		v.max_distance = VOICE_REACH
		v.attenuation_filter_cutoff_hz = 6000.0
		v.attenuation_filter_db = -18.0
		v.bus = AudioSetup.SFX
		add_child(v)
		_voices3d.append(v)
		_voice_prio.append(Prio.OTHER)
		_voice_db.append(0.0)
		_voice_born.append(0.0)
	for i in MAX_VOICES_2D:
		var v := AudioStreamPlayer.new()
		v.bus = AudioSetup.SFX
		add_child(v)
		_voices2d.append(v)
	# Fights far off (part 13): their own few voices, carrying past the world voices' 400 m.
	for i in DISTANT_VOICES:
		var v := AudioStreamPlayer3D.new()
		v.unit_size = 12.0
		v.max_distance = DISTANT_MAX
		v.attenuation_filter_cutoff_hz = 2200.0
		v.attenuation_filter_db = -24.0
		v.bus = AudioSetup.SFX
		add_child(v)
		_distant.append(v)
		_distant_born.append(-INF)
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
	_echo_voice.bus = AudioSetup.WEAPONS
	add_child(_echo_voice)
	# The player's own shots on voices of their own, through the weapons' compressor (on the shared
	# 2D voices, uncompressed, a burst took all eight in turn and the shots came thin).
	_own_shot = _own_voice(OWN_SHOT_VOICES)
	_own_body = _own_voice(OWN_BODY_VOICES)
	var scorch_mat := StandardMaterial3D.new()
	scorch_mat.albedo_texture = FX_SCORCH
	scorch_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.9)
	scorch_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	scorch_mat.roughness = 1.0
	var scorch_quad := QuadMesh.new()
	scorch_quad.size = Vector2(4.4, 4.4)
	for i in SCORCHES:
		var m := MeshInstance3D.new()
		m.mesh = scorch_quad
		m.material_override = scorch_mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.visible = false
		add_child(m)
		_scorches.append(m)
		_scorch_left.append(0.0)
	var flash_quad := QuadMesh.new()
	flash_quad.size = Vector2.ONE
	for i in BLAST_FLASHES:
		var m := MeshInstance3D.new()
		m.mesh = flash_quad
		m.material_override = glare_material()
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.visible = false
		add_child(m)
		_blast_flashes.append(m)


## Draws one of each effect, tiny, in front of the camera so every shader compiles at spawn
## instead of on the first shot.
func warm_up(cam: Camera3D) -> void:
	var at := cam.global_transform * Vector3(0, 0, -2.0)
	var n := cam.global_basis.z
	for kind in [Surface.SAND, Surface.CONCRETE, Surface.FLESH, Surface.METAL]:
		impact(at, n, kind)
	# Tiny, every one of them (a body's hit lets out three; the next hit gives each its size).
	for p in _puffs:
		p.scale_amount_min = 0.001
		p.scale_amount_max = 0.001
	_tracer(at - n * 0.5, at - n * 3.0)
	muzzle_flash(at, -n)
	light_pool(cam.global_position)
	(_flashes[-1][0] as Node3D).scale = Vector3.ONE * 0.01
	for v in _voices2d + _voices3d:
		v.volume_db = -80.0
	# Every blast's particles too, tiny, and the dust.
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
	# A blast mark and a blast flash, tiny, drawn once too.
	var mark := _scorches[0]
	mark.global_position = at
	mark.scale = Vector3.ONE * 0.01
	mark.visible = true
	_blast_flash(at, 0.01, 0.1)
	# Holes must actually be drawn once; hide them a few frames later.
	for i in _hole_i:
		_holes[i].scale = Vector3.ONE * 0.05
	# A falcon too, tiny: its own materials (two-sided wings) were first drawn at the first bot's
	# release mid-fight, a phone's shader compile then.
	var bird := FalconModel.new()
	add_child(bird)
	bird.global_position = at
	bird.scale = Vector3.ONE * 0.05
	# The three grenades' bodies and a smoke puff, tiny: first drawn at the first throw otherwise.
	var shown: Array[Node3D] = [bird]
	for kind in ["frag", "smoke", "flash"]:
		var g := GrenadeModel.build_kind(self, kind)
		g.global_position = at
		g.scale = Vector3.ONE * 0.05
		shown.append(g)
	var puff := MeshInstance3D.new()
	puff.mesh = SmokeCloud.puff_mesh()
	puff.material_override = SmokeCloud.puff_material()
	puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(puff)
	puff.global_position = at
	puff.scale = Vector3.ONE * 0.05
	shown.append(puff)
	for i in 3:
		await get_tree().process_frame
	for s in shown:
		s.queue_free()
	mark.visible = false
	mark.scale = Vector3.ONE
	for h in _holes:
		h.visible = false
		h.scale = Vector3.ONE
	_hole_i = 0
	_restore_blasts.call_deferred()


## Back to full size once the warm-up particles have died (by time, not frames: a living particle
## takes the new size at once, and on a slow device three frames are seconds).
## A blast particle's size, as a share of its layer's (0.6 to 1.4 of it).
const BLAST_SCALE := Vector2(0.6, 1.4)


## A blast particle system still at the warm-up's tiny size back to full size; true if it was tiny.
static func full_size(p: CPUParticles3D) -> bool:
	if p.scale_amount_max >= BLAST_SCALE.x:
		return false
	p.scale_amount_min = BLAST_SCALE.x
	p.scale_amount_max = BLAST_SCALE.y
	return true


func _restore_blasts() -> void:
	var longest := 0.0
	for l: Array in BLAST_LAYERS:
		longest = maxf(longest, l[2])
	await get_tree().create_timer(longest + 0.5).timeout
	for blast: Array in _blasts:
		for p: CPUParticles3D in blast:
			# (A grenade that went off meanwhile already sized its own and is still burning: left be.)
			if full_size(p):
				p.emitting = false
	for d in _dusts:
		d.emitting = false


## Pooled particles are hidden between uses: a system with nothing alive still costs a draw.
func _idle_hidden(p: CPUParticles3D) -> void:
	p.visible = false
	p.finished.connect(func() -> void: p.visible = false)


func _emit(p: CPUParticles3D) -> void:
	if _unseen_puffs:
		return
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
	if flat.length() > 1.0:
		p.direction = (Vector3.UP + flat * 0.22).normalized()
		p.spread = 70.0
	else:
		# Standing (a landing): out along the ground all round. (Thrown straight up, the engine's
		# flattened spread is a fan in one upright plane.)
		p.direction = Vector3.BACK
		p.spread = 180.0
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
## A shotgun's pellets after its first (`pellet` 1 and on) draw no streak, glance off nothing and
## leave smaller holes and puffs, and only one of them (PELLET_HEARD) is heard besides the first:
## eight streaks, eight hits' dust and eight thuds a shot took eight of the twelve voices that
## carry everyone's gunshots, and the streaks hid the pattern in a cone of lines.
const PELLET_HEARD := 4
const PELLET_HOLE := 0.55
const PELLET_PUFF := 0.5


## Whether a punch thrown from `eye` along `look` lands on a body whose middle is at `body` (the
## sounds' guess, each client its own, from what it draws: the server's Range._server_punch decides
## the damage with the same reach and cone, a little leeway here for the bodies' easing).
static func punch_lands(eye: Vector3, look: Vector3, body: Vector3) -> bool:
	var to := body - eye
	var d := to.length()
	return d > 0.01 and d <= Loadout.PUNCH_REACH + 0.3 and look.dot(to / d) >= Loadout.PUNCH_CONE - 0.05


## A punch thrown (the swish of the arm) and, when it lands on `on` (a body's middle; Vector3.INF:
## none), the thump a moment later as the fist arrives. `own`: ours, heard in the head.
func punch(at: Vector3, own: bool, on := Vector3.INF) -> void:
	var swish := "punch_swish_%d" % (randi() % 3 + 1)
	if own:
		play_2d(swish, -9.0, 0.08)
	else:
		play_3d(swish, at, -8.0, 0.08)
	if on.is_finite():
		var hit := "punch_hit_%d" % (randi() % 4 + 1)
		get_tree().create_timer(PUNCH_HIT_AFTER).timeout.connect(func() -> void:
			if own:
				play_2d(hit, -3.0, 0.06)
			else:
				play_3d(hit, on, -2.0, 0.06))


## When a punch's fist arrives (s after it is thrown: the reach of NetPlayer.punch_reach).
const PUNCH_HIT_AFTER := 0.12


## Whether pellet `pellet` of a shot (0: the first) is heard hitting.
static func pellet_heard(pellet: int) -> bool:
	return pellet == 0 or pellet == PELLET_HEARD


## One round's flight from `from` to `to` and its hit (`hit` NONE: it hit nothing); `pellet` its
## place among a shotgun shot's pellets (0: the first, or any other round).
func shot(from: Vector3, to: Vector3, hit: Surface, normal: Vector3, shooter := 0, pellet := 0) -> void:
	var n: int = int(_rounds.get(shooter, 0)) + (1 if pellet == 0 else 0)
	_rounds[shooter] = n
	# A round into the river or the sea stops on its face (the ray found the bed under it).
	if hit != Surface.FLESH and water_height.is_valid():
		var cut := water_cut(from, to, water_height)
		if cut.is_finite():
			to = cut
			hit = Surface.WATER
			normal = Vector3.UP
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var eye := cam.global_transform if cam else Transform3D()
	if pellet == 0 and not (cam and streak_unseen(eye, from, to)):
		_tracer(from, to, is_tracer_round(n))
	if hit != Surface.NONE:
		_unseen_puffs = cam != null and behind_eye(eye, to) > UNSEEN_PUFF_BEHIND
		impact(to, normal, hit, pellet)
		if pellet == 0 and hit in RICOCHET_ODDS and randf() < ricochet_odds(to - from, normal, hit):
			ricochet(to, to - from, normal)
		_unseen_puffs = false


## How far `at` lies behind the plane of an eye at `eye` (m; under 0 in front of it).
static func behind_eye(eye: Transform3D, at: Vector3) -> float:
	return (at - eye.origin).dot(eye.basis.z)


## Whether a streak from `from` to `to` is all behind the eye (both ends behind its plane: so is
## every point between).
static func streak_unseen(eye: Transform3D, from: Vector3, to: Vector3) -> bool:
	return behind_eye(eye, from) > UNSEEN_BEHIND and behind_eye(eye, to) > UNSEEN_BEHIND


## Whether a sound at `at` is past the voices' reach of an ear at `ear`.
static func out_of_reach(ear: Vector3, at: Vector3) -> bool:
	return ear.distance_squared_to(at) > VOICE_REACH * VOICE_REACH


## Where the round from `from` to `to` meets the water's face, or Vector3.INF when it stays above
## it (`height` gives the face at (x, z), -INF off the water). The end must be under the face and
## the muzzle above it; the crossing is found by halving (ten steps: under a centimetre in 10 m).
static func water_cut(from: Vector3, to: Vector3, height: Callable) -> Vector3:
	var end: float = height.call(to.x, to.z)
	if not (to.y < end) or not (from.y > float(height.call(from.x, from.z))):
		return Vector3.INF
	var lo := 0.0
	var hi := 1.0
	for i in 10:
		var mid := (lo + hi) * 0.5
		var p := from.lerp(to, mid)
		if p.y > float(height.call(p.x, p.z)):
			lo = mid
		else:
			hi = mid
	var at := from.lerp(to, hi)
	var face: float = height.call(at.x, at.z)
	return Vector3(at.x, face if is_finite(face) else at.y, at.z)


## The chance that a round coming along `dir` flies on off a face with `normal` of `hit`.
static func ricochet_odds(dir: Vector3, normal: Vector3, hit: Surface) -> float:
	if not hit in RICOCHET_ODDS or dir.length_squared() < 1e-6:
		return 0.0
	var odds: Vector2 = RICOCHET_ODDS[hit]
	return odds.x if absf(dir.normalized().dot(normal)) < RICOCHET_GRAZE else odds.y


## Which way a glancing round goes: off the face like a ball, but flatter (it skims), a little
## off line (it tumbles).
static func ricochet_dir(dir: Vector3, normal: Vector3, wobble := Vector3.ZERO) -> Vector3:
	var d := dir.normalized()
	if d.dot(normal) > 0.0:
		normal = -normal
	var out := d.bounce(normal)
	out -= normal * out.dot(normal) * 0.6
	return (out.normalized() + wobble * 0.25).normalized()


## A round glancing off at `at`: a short streak flying on, a few sparks, and its whine.
func ricochet(at: Vector3, dir: Vector3, normal: Vector3) -> void:
	var wobble := Vector3(randf_range(-1, 1), randf_range(0, 1), randf_range(-1, 1))
	var away := ricochet_dir(dir, normal, wobble)
	# (Slower than a round in flight, and short: a glancing round has lost most of its speed, and
	# at the tracer's own pace it was gone before the next frame.)
	_tracer(at, at + away * randf_range(5.0, 11.0), true, 0.0, RICOCHET_SPEED, 1.2)
	var p := _puffs[_puff_i]
	_puff_i = (_puff_i + 1) % _puffs.size()
	p.global_position = at + normal * 0.03
	p.direction = away
	p.spread = 18.0
	p.gravity = Vector3(0, -6.0, 0)
	_setup_puff(p, 8, 0.18, Color(1.0, 0.85, 0.5, 1.0), 5.0, 10.0, SPARK_SIZE * 1.3, 2.5)
	_emit(p)
	if ear(at).distance_to(at) < RICOCHET_HEARD:
		play_3d("ricochet_%d" % (randi() % 4 + 1), at, -5.0, 0.1)


## A street lamp or a lantern shot out: its glass in bits, a spit of sparks, and the tinkle on the
## ground.
func glass_out(at: Vector3) -> void:
	_throw_bits(at, Vector3.DOWN, 14, 0.9, Color(0.85, 0.88, 0.8), 0.6, 2.6, 0.03)
	var p := _puffs[_puff_i]
	_puff_i = (_puff_i + 1) % _puffs.size()
	p.global_position = at
	p.direction = Vector3.DOWN
	p.spread = 80.0
	p.gravity = Vector3(0, -7.0, 0)
	_setup_puff(p, 14, 0.5, Color(1.0, 0.8, 0.4), 1.0, 4.5, 0.1, 0.05)
	p.restart()
	play_3d("glass_out", at, 2.0)


func impact(at: Vector3, normal: Vector3, hit: Surface, pellet := 0) -> void:
	var heard := pellet_heard(pellet)
	# (A flying round the server put on the bed of the river: on its face.)
	if hit == Surface.SAND and water_height.is_valid():
		var face: float = water_height.call(at.x, at.z)
		if at.y < face:
			at.y = face
			hit = Surface.WATER
			normal = Vector3.UP
	var p := _puffs[_puff_i]
	_puff_i = (_puff_i + 1) % _puffs.size()
	p.global_position = at + normal * 0.02
	p.direction = normal
	p.spread = 35.0
	p.gravity = Vector3(0, -6.0, 0)
	match hit:
		Surface.SAND:
			# A little fountain of sand that stops within a step and hangs as dust.
			_setup_puff(p, 12, 0.8, lit(Color(0.62, 0.5, 0.36, 1.0), darkness), 0.5, 4.0, 0.55, 0.3)
			p.spread = 16.0
			p.gravity = Vector3(0, -2.0, 0)
			p.damping_min = 7.0
			p.damping_max = 12.0
			if pellet == 0:
				_throw_bits(at, normal, 9, 0.5, Color(0.6, 0.49, 0.35), 2.0, 4.6, 0.035)
			if heard: play_3d("impact_sand_%d" % (randi() % 2 + 1), at, -6.0)
		Surface.CONCRETE:
			# Dust blown out of the wall along the way the round came.
			_setup_puff(p, 14, 0.75, lit(Color(0.72, 0.7, 0.65, 1.0), darkness), 0.4, 5.0, WALL_DUST_SIZE, 0.25)
			p.spread = 20.0
			p.gravity = Vector3(0, -1.0, 0)
			p.damping_min = 12.0
			p.damping_max = 18.0
			# And bits of the wall knocked out, falling (a round's hit read as a soft puff alone; the
			# owner, Dec 13: the fire felt weak). Not for a shotgun's other pellets.
			if pellet == 0:
				_throw_bits(at, normal, WALL_CHIPS, 0.65, Color(0.6, 0.57, 0.52), 2.5, 7.0, CHIP_SIZE)
			if heard: play_3d("impact_concrete_%d" % (randi() % 2 + 1), at, -4.0)
		Surface.FLESH:
			# Back out of the wound toward the shooter: a small quick spray.
			_setup_puff(p, 10, 0.35, lit(BLOOD_FRONT, darkness), 0.6, 1.8, BLOOD_FRONT_SIZE, 0.6)
			p.spread = 50.0
			p.gravity = Vector3(0, -3.0, 0)
			# And through: the bigger mist out of the far side, along the round, hanging a moment
			# (the hit read as a few red specks on the near side only).
			var exit := _puffs[_puff_i]
			_puff_i = (_puff_i + 1) % _puffs.size()
			exit.global_position = at - normal * 0.12
			exit.direction = -normal
			exit.spread = 22.0
			_setup_puff(exit, 18, 0.6, lit(BLOOD_EXIT, darkness), 1.4, 3.6, BLOOD_EXIT_SIZE, 0.35)
			exit.gravity = Vector3(0, -2.5, 0)
			exit.damping_min = 3.0
			exit.damping_max = 5.0
			_emit(exit)
			# A faint cloud left hanging behind the body where the round came out (a shotgun's
			# first pellet only: eight pellets' three puffs each took the whole pool, the shot's
			# own first puffs among them).
			if pellet == 0:
				var cloud := _puffs[_puff_i]
				_puff_i = (_puff_i + 1) % _puffs.size()
				cloud.global_position = at - normal * 0.2
				cloud.direction = -normal
				cloud.spread = 30.0
				_setup_puff(cloud, 4, 0.6, lit(BLOOD_CLOUD, darkness), 0.3, 1.0, BLOOD_CLOUD_SIZE, 0.5)
				cloud.gravity = Vector3(0, -0.6, 0)
				cloud.damping_min = 2.0
				cloud.damping_max = 3.0
				_emit(cloud)
			if heard: play_3d("impact_flesh_%d" % (randi() % 2 + 1), at, -2.0)
		Surface.METAL:
			# Sparks: few, small, bright, quick, falling, burning out as they go (a car's body,
			# a barrel). The clinks and thuds are recordings (BMacZero's "metal impact sounds",
			# CC0, the owner's download).
			_setup_puff(p, 12, 0.28, Color(1.5, 0.72, 0.2, 1.0), 3.0, 11.0, SPARK_SIZE, 1.5, Throw.STREAKS)
			p.spread = 48.0
			p.gravity = Vector3(0, -12.0, 0)
			if heard: play_3d("impact_metal_%d" % (randi() % 5 + 1), at, -4.0, 0.06)
		Surface.WOOD:
			# A door or a bench: splinters thrown out and falling (bigger and fewer than a wall's
			# chips, the pale wood inside), and a thin haze of fibre, not a wall's cloud of plaster.
			# Before part 13 a door was tagged stone and took a round like a plastered wall.
			_setup_puff(p, 8, 0.5, lit(WOOD_DUST, darkness), 1.4, 3.4, WALL_DUST_SIZE * 0.6, 0.4)
			p.gravity = Vector3(0, -1.5, 0)
			p.damping_min = 8.0
			p.damping_max = 12.0
			if pellet == 0:
				_throw_bits(at, normal, WOOD_SPLINTERS, 0.6, WOOD_SPLINTER, 2.5, 5.5, SPLINTER_SIZE)
			if heard: play_3d("impact_wood_%d" % (randi() % 3 + 1), at, -3.0, 0.06)
		Surface.WATER:
			# A thin white column thrown up and falling back, and a ring of mist low on the face.
			p.direction = Vector3.UP
			p.spread = 9.0
			_setup_puff(p, 24, 0.8, lit(Color(0.9, 0.94, 0.98, 0.95), darkness), 3.5, 7.0, 0.42, 0.45)
			p.gravity = Vector3(0, -9.8, 0)
			p.damping_min = 0.5
			p.damping_max = 1.5
			var ring := _puffs[_puff_i]
			_puff_i = (_puff_i + 1) % _puffs.size()
			ring.global_position = at + Vector3(0, 0.03, 0)
			ring.direction = Vector3.UP
			ring.spread = 85.0
			_setup_puff(ring, 10, 1.0, lit(Color(0.82, 0.88, 0.92, 0.6), darkness), 0.8, 2.0, 0.6, 0.35)
			ring.gravity = Vector3(0, -1.0, 0)
			ring.damping_min = 3.0
			ring.damping_max = 5.0
			_emit(ring)
			if heard: play_3d("impact_water_%d" % (randi() % 3 + 1), at, -5.0, 0.08)
	if pellet > 0 and not _unseen_puffs:
		p.amount = maxi(int(p.amount * PELLET_PUFF), 3)
	_emit(p)
	if hit != Surface.FLESH and hit != Surface.WATER:
		var h := _holes[_hole_i]
		_hole_i = (_hole_i + 1) % _holes.size()
		h.visible = true
		var up := Vector3.UP if absf(normal.y) < 0.95 else Vector3.FORWARD
		h.global_transform = Transform3D(Basis.looking_at(-normal, up), at + normal * 0.004)
		h.rotate_object_local(Vector3.FORWARD, randf() * TAU)
		h.material_override = _hole_mats.get(hit, _hole_mats.get(Surface.CONCRETE))
		# Each its own size (a ricochet's graze, a full hit); smaller in sand, which closes over.
		h.scale = Vector3.ONE * randf_range(0.75, 1.3) * (HOLE_SAND if hit == Surface.SAND else 1.0) * (PELLET_HOLE if pellet > 0 else 1.0)


## Broken bits of colour `col` knocked out of what a round hit, tumbling as they fall: `size` metres
## each, thrown at vmin..vmax m/s about `normal`.
func _throw_bits(at: Vector3, normal: Vector3, amount: int, life: float, col: Color, vmin: float, vmax: float, size: float) -> void:
	var bits := _puffs[_puff_i]
	_puff_i = (_puff_i + 1) % _puffs.size()
	bits.global_position = at + normal * 0.03
	bits.direction = normal
	bits.spread = 38.0
	_setup_puff(bits, amount, life, lit(col, darkness), vmin, vmax, size, 1.0, Throw.BITS)
	# (Stone does not thin into the air: it is whole until it is gone.)
	if not _unseen_puffs and bits.color_ramp != null:
		bits.color_ramp.add_point(0.8, bits.color_ramp.get_color(0))
	bits.gravity = Vector3(0, -13.0, 0)
	_emit(bits)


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
	_blast_flash(at + Vector3(0, 0.5, 0), 9.0, 0.12)
	for i in 4:
		light_pool(at + Vector3(randf_range(-0.6, 0.6), 0.9, randf_range(-0.6, 0.6)))
	played["flashbang"] = played.get("flashbang", 0) + 1


## Where the fight is heard from: the eye, or the door of the house the player sits in (HavenPlay; INF: the
## eye). `at` when there is no eye.
var ear_at := Vector3.INF
func ear(at: Vector3) -> Vector3:
	if ear_at != Vector3.INF:
		return ear_at
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	return cam.global_position if cam else at


func explosion(at: Vector3) -> void:
	var d := ear(at).distance_to(at)
	_bang(d * 0.5)
	if d > DISTANT_FROM:
		_distant_shot("explosion_far", at, d, DISTANT_BLAST_REACH, 6.0, 1.0)
	else:
		play_3d("explosion_far" if d > FAR_SHOT else "explosion_close", at, 6.0, 0.05)
	_blast_flash(at + Vector3(0, 0.6, 0), 6.0, 0.1)
	var ground := _scorch(at)
	var blast: Array = _blasts[_blast_i]
	_blast_i = (_blast_i + 1) % _blasts.size()
	for k in blast.size():
		var p: CPUParticles3D = blast[k]
		p.global_position = at + Vector3(0, BLAST_LAYERS[k][0], 0)
		# A grenade in the first seconds after spawn, while the warm-up's tiny particles still
		# live: full size now (the restart below clears the warm-up's). It drew its smoke tiny.
		full_size(p)
		# Smoke and dust (not the fireball or the falling grit) are carried off by the wind.
		var rise: float = BLAST_LAYERS[k][8]
		if BLAST_LAYERS[k][9] == Burst.SMOKE and rise >= 0.0:
			p.gravity = Vector3(wind.x * WIND_PUSH, rise, wind.z * WIND_PUSH)
		# And all that is not fire has only the scene's light.
		if BLAST_LAYERS[k][9] in [Burst.SMOKE, Burst.GRIT]:
			var from := lit(BLAST_LAYERS[k][3], darkness)
			p.color_ramp.set_color(0, Color(from, 0.0))
			p.color_ramp.set_color(1, from)
			p.color_ramp.set_color(2, lit(BLAST_LAYERS[k][4], darkness))
		_stand_on(p, ground)
		_emit(p)
	for i in 3:
		light_pool(at + Vector3(randf_range(-0.5, 0.5), 0.8, randf_range(-0.5, 0.5)))


## One layer of a blast (see BLAST_LAYERS): `amount` sheets turned to the eye living `life` s,
## coloured from `from` to `to`, thrown out at vmin..vmax m/s, each `size` metres across at its
## end (0.6 to 1.4 of it) and `born` of that at its birth, `gravity` up (+) or down (-); `flat`
## > 0 keeps it near the ground (a ring rolling outwards). Built once and reused.
## (Its material keeps a particle's size, docs/DECISIONS.md. Until 2026-11-27 it did not: every
## particle was drawn at the sheet's full size all its life, and those not born yet, of no size
## and opaque black, stood as a black disc where the burst was let out, the first time each was
## drawn.)
func _make_burst(amount: int, life: float, from: Color, to: Color, vmin: float, vmax: float, size: float, gravity: float, kind: int, flat: float, born := 0.4) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 0.92
	p.local_coords = false
	p.amount = amount
	p.lifetime = life
	# Up and out; or, kept flat, out along the ground all round. (The engine flattens the spread
	# about the way it is thrown: thrown up, a "flat" burst was a fan standing in one upright
	# plane, a column seen edge on, not a ring on the ground.)
	p.direction = Vector3.BACK if flat > 0.0 else Vector3.UP
	p.spread = 180.0 if flat > 0.0 else 80.0
	p.flatness = flat
	p.initial_velocity_min = vmin
	p.initial_velocity_max = vmax
	p.gravity = Vector3(0, gravity, 0)
	p.damping_min = 1.5 if gravity >= 0.0 else 0.2
	p.damping_max = 3.0 if gravity >= 0.0 else 0.6
	if flat > 0.0:
		p.damping_min = 9.0
		p.damping_max = 12.0
	if gravity >= 0.0 and flat == 0.0 and kind == Burst.SMOKE:
		# Thrown out hard and stopped by the air within a third of a second, then free to rise and
		# to drift with the wind (a steady drag strong enough to stop it would hold it down for
		# good; a weak one let the puffs fly apart, each on its own).
		p.damping_min = 26.0
		p.damping_max = 40.0
		var drag := Curve.new()
		drag.add_point(Vector2(0.0, 1.0))
		drag.add_point(Vector2(0.1, 1.0))
		drag.add_point(Vector2(0.18, 0.0))
		drag.add_point(Vector2(1.0, 0.0))
		p.damping_curve = drag
	_turn(p, kind)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	p.scale_amount_curve = swell_curve(born, gravity >= 0.0)
	var g := Gradient.new()
	g.set_color(0, from)
	g.set_color(1, to)
	if kind in [Burst.SMOKE, Burst.DUST, Burst.GRIT]:
		# Smoke and dust thicken just after the fire instead of covering it from the first frame:
		# within THICK_BY seconds (a share of their life was a second for long-lived smoke, and
		# a blast showed no smoke until then).
		g.set_color(0, Color(from, 0.0))
		g.add_point(minf(0.22, THICK_BY / life) if gravity >= 0.0 else 0.03, from)
		# Born spread over a ball, not all on one point.
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = 0.2 if gravity < 0.0 else size * 0.08
	if kind == Burst.FIRE:
		g.add_point(FIRE_BURNS, from)
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = size * 0.12
	p.color_ramp = g
	if kind == Burst.SPARK:
		p.mesh = streak_mesh(size)
	else:
		var m := QuadMesh.new()
		m.size = Vector2(size, size)
		m.material = burst_material(kind, size >= NEAR_FADE_FROM)
		p.mesh = m
	# The engine goes by a flat box about the sheets as they lie unturned: looking along them it
	# would leave out of the picture a burst whose sheets still reach into it (SmokeCloud).
	p.extra_cull_margin = size
	return p


## Turns a burst's sheets as their kind asks: billows a little either way (their light is from above)
## and slowly, one of their four pictures each; fire any way, its picture running once through its
## life; bits any way and tumbling; streaks along the way they fly.
static func _turn(p: CPUParticles3D, kind: int) -> void:
	var turn: float = {Burst.SMOKE: BILLOW_TURN, Burst.DUST: BILLOW_TURN * 2.0, Burst.SPARK: 0.0}.get(kind, 180.0)
	var spin: float = {Burst.SMOKE: 10.0, Burst.DUST: 25.0, Burst.FIRE: 20.0, Burst.GRIT: 540.0}.get(kind, 0.0)
	p.angle_min = -turn
	p.angle_max = turn
	p.angular_velocity_min = -spin
	p.angular_velocity_max = spin
	p.anim_speed_min = 1.0 if kind == Burst.FIRE else 0.0
	p.anim_speed_max = p.anim_speed_min
	p.anim_offset_min = 0.0
	p.anim_offset_max = 0.05 if kind == Burst.FIRE else 1.0
	p.particle_flag_align_y = kind == Burst.SPARK


## A streak of light `length` m long (made once for each length), two crossed slivers, bright at the head and
## clear at the tail. No texture: two triangles a spark.
static var _streaks := {}
static func streak_mesh(length := 1.0) -> ArrayMesh:
	if not _streaks.has(length):
		var at := PackedVector3Array()
		var col := PackedColorArray()
		for side: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
			at.append_array([side * length * STREAK_WIDE * 0.5, side * length * STREAK_WIDE * -0.5, Vector3(0, -length, 0)])
			col.append_array([Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = at
		arrays[Mesh.ARRAY_COLOR] = col
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		m.surface_set_material(0, burst_material(Burst.SPARK, false))
		_streaks[length] = m
	return _streaks[length]
## A streak's width at its head, as a share of its length.
const STREAK_WIDE := 0.05


## A particle's size over its life, as a share of its size at its end: `born` at its birth. Smoke
## and dust (`bursting`) swell fast as they burst out, then slowly; what is thrown and falls
## grows evenly, or not at all (`born` 1), or shrinks (`born` over 1: a spark burning out).
static func swell_curve(born: float, bursting: bool) -> Curve:
	var c := Curve.new()
	# (A curve holds its points to its limit, 1 unless raised.)
	c.max_value = maxf(1.0, born)
	c.add_point(Vector2(0.0, born))
	if bursting and born < 1.0:
		c.add_point(Vector2(0.08, lerpf(born, 1.0, 0.6)))
	c.add_point(Vector2(1.0, 1.0))
	return c


## Seconds for a burst's smoke or dust to come to its full thickness.
const THICK_BY := 0.3
## A sheet this wide or wider thins as the eye comes up to it (a player may stand in a blast's
## smoke; a sheet is gone at once when the eye passes it: SmokeCloud.NEAR_CLEAR).
const NEAR_FADE_FROM := 1.0


## A burst's material by its kind: unshaded, turned to the eye and keeping the particle's size,
## coloured by the particle (burst.gdshader). A streak lies along its flight, not to the eye, and
## has no picture: laid over, not added (on sunlit sand an added orange is white).
static func burst_material(kind: int, near_fade: bool) -> Material:
	if kind == Burst.SPARK:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		return m
	var mat := ShaderMaterial.new()
	mat.shader = BURST_SHADER
	mat.set_shader_parameter("sheet", [FX_SMOKE, FX_DUST, FX_FIRE, FX_CHIPS][kind])
	mat.set_shader_parameter("frames", 4 if kind == Burst.FIRE else 2)
	mat.set_shader_parameter("gain", {Burst.FIRE: 1.0, Burst.DUST: DUST_GAIN}.get(kind, BILLOW_GAIN))
	mat.set_shader_parameter("eaten", 1.0 if kind == Burst.SMOKE else 0.0)
	mat.set_shader_parameter("near", Vector2(SmokeCloud.NEAR_CLEAR, SmokeCloud.NEAR_THICK) if near_fade else Vector2(-1.0, 0.0))
	# The fire burns through the smoke it makes: drawn over it.
	mat.render_priority = 1 if kind == Burst.FIRE else 0
	return mat


## A marker's smoke of colour `col` (an airdrop's landing place): puffs that rise from the ground,
## swell and lean with the `wind` (the ground wind, m/s), standing from the moment it is made so
## that it is found at once. A marker has to be found by night too: it keeps half the light that
## other smoke loses in a scene of `dark`.
## (Until 2026-11-27 it was 40 bare squares of 1.2 m, a third clear: no texture, and no size from
## the particle, docs/DECISIONS.md.)
static func signal_smoke(col: Color, wind: Vector2, dark: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = SIGNAL_PUFFS
	p.lifetime = 6.0
	p.preprocess = 6.0
	# (It stands still, and what was made before it was put in its place comes with it.)
	p.local_coords = true
	# Up in one body (at 1.5 to 3 m/s within 12 degrees its puffs strung out, each on its own),
	# leaning a little: it marks a place.
	p.direction = Vector3.UP
	p.spread = 6.0
	p.initial_velocity_min = 1.8
	p.initial_velocity_max = 2.6
	var w := wind.limit_length(12.0) * 0.06
	p.gravity = Vector3(w.x, 0.3, w.y)
	_turn(p, Burst.SMOKE)
	p.scale_amount_min = 0.7 * SIGNAL_SIZE
	p.scale_amount_max = 1.3 * SIGNAL_SIZE
	p.scale_amount_curve = swell_curve(SIGNAL_BORN, false)
	var seen := lit(col, dark * 0.5)
	var g := Gradient.new()
	g.set_color(0, Color(seen, 0.0))
	g.add_point(0.06, seen)
	g.add_point(0.6, Color(seen, seen.a * 0.7))
	g.set_color(g.get_point_count() - 1, Color(seen, 0.0))
	p.color_ramp = g
	var m := QuadMesh.new()
	m.size = Vector2.ONE
	# (A player stands in it to take what came down: its sheets thin near the eye.)
	m.material = burst_material(Burst.SMOKE, true)
	p.mesh = m
	p.extra_cull_margin = SIGNAL_SIZE * 1.3
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


## A marker's smoke: its puffs, a puff's width at its end (m; 0.7 to 1.3 of it), and at its birth
## as a share of that (a column from the ground up: born a third of its size it was a thin string
## under a cloud).
const SIGNAL_PUFFS := 44
const SIGNAL_SIZE := 2.6
const SIGNAL_BORN := 0.5


## A dark burn on the ground under a blast, fading out over SCORCH_TIME.
## A blast's flash, `size` m across, turned to the eye at `at` for `life` s (from its pool).
func _blast_flash(at: Vector3, size: float, life: float) -> void:
	var flash := _blast_flashes[_blast_flash_i]
	_blast_flash_i = (_blast_flash_i + 1) % _blast_flashes.size()
	for f: Array in _flashes:
		if f[0] == flash:
			_flashes.erase(f)
			break
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var look := (cam.global_position - at).normalized() if cam else Vector3.BACK
	var t := Transform3D(Basis.looking_at(-look, Vector3.UP if absf(look.y) < 0.95 else Vector3.RIGHT), at)
	if is_inside_tree():
		flash.global_transform = t
	else:
		flash.transform = t
	flash.scale = Vector3(size, size, 1.0)
	flash.visible = true
	_flashes.append([flash, life])


## The mark a blast leaves on the ground under `at` (the oldest of the pool when all are down): dark
## for SCORCH_TIME/2, then fading out over as long.
## Returns the ground's height there, or far below where there is none near.
func _scorch(at: Vector3) -> float:
	var r := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.5, at + Vector3.DOWN * 1.5, 1))
	if r.is_empty():
		return NO_GROUND
	var n: Vector3 = r["normal"]
	var m := _scorches[_scorch_i]
	_scorch_left[_scorch_i] = SCORCH_TIME
	_scorch_i = (_scorch_i + 1) % _scorches.size()
	var up := Vector3.FORWARD if absf(n.y) > 0.95 else Vector3.UP
	m.global_transform = Transform3D(Basis.looking_at(-n, up), (r["position"] as Vector3) + n * 0.01)
	m.rotate_object_local(Vector3.FORWARD, randf() * TAU)
	m.transparency = 0.0
	m.visible = true
	return (r["position"] as Vector3).y


## Tells a burst's sheets where the ground is: they thin into it over a hand's breadth or two (a
## sheet standing in the ground showed a straight cut along it). Each blast has materials of its own.
const NO_GROUND := -10000.0
static func _stand_on(p: CPUParticles3D, ground: float) -> void:
	var mat := p.mesh.surface_get_material(0) as ShaderMaterial
	if mat and p.mesh.get_aabb().size.x >= NEAR_FADE_FROM:
		mat.set_shader_parameter("ground", ground)


## How see-through a blast mark is with `left` of its SCORCH_TIME seconds left.
static func scorch_fade(left: float) -> float:
	return clampf(1.0 - left / (SCORCH_TIME * 0.5), 0.0, 1.0)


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
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	# (Behind the eye it is over before one turns round: neither the flash nor its pool of light.)
	if cam and behind_eye(cam.global_transform, at) > UNSEEN_PUFF_BEHIND:
		played["flash_unseen"] = played.get("flash_unseen", 0) + 1
		return
	# (From the pool: until Dec 13 each shot of everyone else made and freed a node.)
	var m := _muzzles[_muzzle_i]
	_muzzle_i = (_muzzle_i + 1) % _muzzles.size()
	for f: Array in _flashes:
		if f[0] == m:
			_flashes.erase(f)
			break
	m.visible = true
	var look := (cam.global_position - at).normalized() if cam else -facing
	m.global_transform = Transform3D(Basis.looking_at(-look, Vector3.UP), at)
	m.rotate_object_local(Vector3.FORWARD, randf() * TAU)
	m.material_override = flash_material(-1)
	# (Bigger at night: the flash stands out of the dark.)
	m.scale = Vector3.ONE * lerpf(1.0, 1.6, darkness)
	_flashes.append([m, 0.05])
	played["muzzle_flash"] = played.get("muzzle_flash", 0) + 1
	light_pool(at)


func play_2d(sound: String, volume_db: float = 0.0, pitch_jitter: float = 0.0, pitch: float = 1.0) -> void:
	var s: AudioStream = _sounds.get(sound)
	if s == null:
		return
	played[sound] = played.get(sound, 0) + 1
	var v := _voices2d[_voice2d_i]
	_voice2d_i = (_voice2d_i + 1) % _voices2d.size()
	v.stream = s
	v.volume_db = volume_db + AudioMix.trim(sound)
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


## One footstep at `at` on `ground` (a surface name from RangeFx.STEP_GROUNDS: "stone", "road",
## "sand", "gravel", "grass", "rock", "water"; or a bool, true for stone and false for sand), at
## the given loudness.
func step(at: Vector3, ground: Variant, volume_db: float, indoor := false) -> void:
	var name := step_ground(ground)
	var pick := step_sound_for(name, indoor)
	var s: AudioStream = _sounds.get(pick[0])
	if s == null:
		return
	var v := _steps[_step_i]
	_step_i = (_step_i + 1) % _steps.size()
	v.stream = s
	v.global_position = at
	_through_walls(v, at)
	v.volume_db = volume_db + float(pick[2]) + AudioMix.trim(String(pick[0]))
	v.pitch_scale = randf_range(0.92, 1.08) * float(pick[1])
	v.play()
	var heard := "step_tile" if indoor and name != "rug" else "step_" + name
	played[heard] = played.get(heard, 0) + 1


## Landing after a fall at `fall` m/s (AudioMix.landing_kind): the body's thud on the ground,
## heavier from a drop or a dive, with the step for the ground's own sound (Range._footsteps).
func land(at: Vector3, fall: float, volume_db: float) -> void:
	_body_sound(landing_sound(fall), at, volume_db, "land_" + AudioMix.landing_kind(fall))


## Leaving the ground in a jump: the kit's rustle (vest, sling, mags) as the legs push off.
func jump(at: Vector3, volume_db: float) -> void:
	_body_sound("jump_kit_%d" % (1 + randi() % 2), at, volume_db, "jump")


static func landing_sound(fall: float) -> String:
	if AudioMix.landing_kind(fall) == "hard":
		return "land_hard_%d" % (1 + randi() % 3)
	return "land_%d" % (1 + randi() % 4)


## A sound of the body (landing, jumping) on the steps' voices, so it never adds a voice.
func _body_sound(name: String, at: Vector3, volume_db: float, heard: String) -> void:
	var s: AudioStream = _sounds.get(name)
	if s == null:
		return
	var v := _steps[_step_i]
	_step_i = (_step_i + 1) % _steps.size()
	v.stream = s
	v.global_position = at
	_through_walls(v, at)
	v.volume_db = volume_db + AudioMix.trim(name)
	v.pitch_scale = randf_range(0.94, 1.06)
	v.play()
	played[heard] = played.get(heard, 0) + 1


## Every sound in SOUND_DIRS by name (file name without extension); the short Ogg ones (the
## footsteps) decoded once into WAVs in memory (decoded_ogg).
static func load_sounds() -> Dictionary:
	var out := {}
	for dir in SOUND_DIRS:
		# An exported game lists "x.wav.import" (or ".remap") instead of the source file.
		for f in DirAccess.get_files_at(dir):
			var file := f.trim_suffix(".import").trim_suffix(".remap")
			if file.get_extension() in ["wav", "ogg"] and not out.has(file.get_basename()):
				var s: AudioStream = load(dir + file)
				out[file.get_basename()] = decoded_ogg(s) if s is AudioStreamOggVorbis else s
	return out


## A short Ogg Vorbis recording as a WAV of the same samples (16 bits, at the mix rate it is
## played at), decoded once and kept: every play() of an Ogg stream sets its decoder up again
## (0.44 ms a footstep on this machine, against 3 us for a WAV), and a match plays the 61
## footsteps (12.5 s of sound in all, about 1.2 MB as WAVs) dozens of times a second. Played back,
## the WAV gives the Ogg's own samples to a 16-bit step, two frames (45 us) later. Looped or longer
## ones (OGG_AS_WAV_MOST seconds) are left as they are.
const OGG_AS_WAV_MOST := 3.0
static var _ogg_wavs := {}


static func decoded_ogg(ogg: AudioStreamOggVorbis) -> AudioStream:
	var length := ogg.get_length()
	if ogg.loop or length <= 0.0 or length > OGG_AS_WAV_MOST:
		return ogg
	var key := ogg.resource_path if ogg.resource_path != "" else str(ogg.get_instance_id())
	if _ogg_wavs.has(key):
		return _ogg_wavs[key]
	var rate := int(AudioServer.get_mix_rate())
	var want := int(round(length * rate))
	var pb := ogg.instantiate_playback()
	pb.start(0.0)
	var frames := PackedVector2Array()
	while pb.is_playing() and frames.size() < want:
		frames.append_array(pb.mix_audio(1.0, mini(4096, want - frames.size())))
	pb.stop()
	frames.resize(want)
	# A WAV file of 32-bit float stereo frames (a Vector2 each, as they came), read back by the
	# engine into 16-bit samples.
	var data := frames.to_byte_array()
	var head := PackedByteArray()
	head.resize(44)
	head.encode_u32(0, 0x46464952)
	head.encode_u32(4, 36 + data.size())
	head.encode_u32(8, 0x45564157)
	head.encode_u32(12, 0x20746d66)
	head.encode_u32(16, 16)
	head.encode_u16(20, 3)
	head.encode_u16(22, 2)
	head.encode_u32(24, rate)
	head.encode_u32(28, rate * 8)
	head.encode_u16(32, 8)
	head.encode_u16(34, 32)
	head.encode_u32(36, 0x61746164)
	head.encode_u32(40, data.size())
	var wav := AudioStreamWAV.load_from_buffer(head + data, {"compress/mode": 0, "edit/trim": false, "edit/normalize": false,
		"edit/loop_mode": 0, "force/mono": false, "force/8_bit": false, "force/max_rate": false})
	var out: AudioStream = wav if wav and absf(wav.get_length() - length) < 0.01 else ogg
	_ogg_wavs[key] = out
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
	_echo_voice.volume_db = volume_db + AudioMix.trim(sound)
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


## What a step sounds like on each ground (PROJECT_NOTES.md "Surfaces"): [recording prefix, how many, pitch,
## dB]. Stone is boots, sand and earth gravel, gravel the gravel played higher and louder (small
## stones), rock the concrete's clack a little lower. Grass, a shallow's wading and a metal floor
## (a roof, a tank, a container) have their own CC0 recordings (tools/audio/import_cc0_foley.py).
## (Levels by ear loudness, Dec 24, tools/audio/level_sounds.py: a metal roof rang 6 dB quieter than
## stone and wading 10 dB quieter, so the two loudest grounds were the best to creep on.)
const STEP_GROUNDS := {
	"stone": ["footstep_boots_%03d", 9, 1.0, 0.0],
	"road": ["footstep_boots_%03d", 9, 1.0, 0.0],
	"sand": ["footstep_gravel_%03d", 10, 1.0, 0.0],
	"gravel": ["footstep_gravel_%03d", 10, 1.14, 1.5],
	"grass": ["footstep_grass_%03d", 6, 1.0, 0.0],
	"rock": ["footstep_concrete_%03d", 5, 0.9, 2.0],
	"water": ["footstep_water_%03d", 4, 1.0, 3.0],
	"metal": ["footstep_metal_%03d", 8, 1.0, 7.0],
	# Planks (Kenney's Impact Sounds, CC0, already in the footsteps folder).
	"wood": ["footstep_wood_%03d", 5, 1.0, -2.0],
	# A rug in a house: the grass's soft brush played lower and much quieter (a cue to creep).
	"rug": ["footstep_grass_%03d", 6, 0.8, -9.0],
}


## A ground's name for the steps: a bool is stone (true) or sand (false); a name the table does
## not know is sand.
static func step_ground(ground: Variant) -> String:
	if ground is bool:
		return "stone" if ground else "sand"
	return String(ground) if STEP_GROUNDS.has(String(ground)) else "sand"


## The recording, pitch and dB offset of a step on `ground` (indoors: boots on tile).
static func step_sound_for(ground: String, indoor := false) -> Array:
	if indoor and ground != "rug":
		return [step_sound(true, true), 1.0, 0.0]
	var g: Array = STEP_GROUNDS[step_ground(ground)]
	var n := int(g[1])
	return [(String(g[0]) % (randi() % n)) if n > 0 else String(g[0]), g[2], g[3]]


## Whether a step on `ground` kicks up dust, and how much of a sand step's (0..1).
static func step_dust(ground: String) -> float:
	return {"sand": 1.0, "gravel": 0.7, "grass": 0.25, "rock": 0.3, "stone": 0.0, "road": 0.0, "water": 0.0, "metal": 0.0, "wood": 0.0, "rug": 0.0}.get(ground, 0.0) as float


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
## after the crack of its bullet going by). Through a suppressor (`suppressed`): the kind's
## suppressed take, quieter, with no echo, and not heard at all beyond suppressed_reach_m.
## The player's own shot: the recording, and under it its weight (shot_body*, the thump felt in
## the chest; the owner, Dec 13: the fire button felt weak), each on a voice of its own through the
## weapons' compressor (AudioSetup.WEAPONS), which brings the shot's body up to its crack.
const OWN_SHOT_DB := 2.0
const OWN_BODY_DB := -1.0
## A burst's shots overlap (a rifle's tail is 1.6 s): the newest this many, the oldest cut.
const OWN_SHOT_VOICES := 4
const OWN_BODY_VOICES := 3
var _own_shot: AudioStreamPlayer
var _own_body: AudioStreamPlayer


## The weight under the own shot of a weapon of sound `kind`.
static func body_sound(kind: String) -> String:
	if kind in ["pistol", "smg", "revolver"]:
		return "shot_body_light"
	if kind in ["shotgun", "sniper", "battle"]:
		return "shot_body_heavy"
	return "shot_body"


func _own_voice(voices: int) -> AudioStreamPlayer:
	var v := AudioStreamPlayer.new()
	v.bus = AudioSetup.WEAPONS
	v.max_polyphony = voices
	add_child(v)
	return v


func _play_own(v: AudioStreamPlayer, sound: String, db: float, jitter: float, pitch: float) -> void:
	var s: AudioStream = _sounds.get(sound)
	if s == null or v == null:
		return
	played[sound] = played.get(sound, 0) + 1
	# (A new stream stops what still plays; the same weapon's shots overlap.)
	if v.stream != s:
		v.stream = s
	v.volume_db = db + AudioMix.trim(sound)
	v.pitch_scale = pitch + randf_range(-jitter, jitter)
	v.play()


## When a shot or a blast last went off close by (s, the process's clock): the birds are quiet
## after it (Ambience).
var last_bang := -1000.0


func _bang(distance: float) -> void:
	if distance < AudioMix.num("life", "hush_within_m", 160.0):
		last_bang = Time.get_ticks_msec() / 1000.0


func gunshot(kind: String, at: Vector3, own: bool, pitch := 1.0, suppressed := false) -> void:
	if suppressed:
		_suppressed_shot(kind, at, own, pitch)
		return
	if own:
		_bang(0.0)
		_play_own(_own_shot, gunshot_sound(kind, 0.0), OWN_SHOT_DB, 0.04, pitch)
		_play_own(_own_body, body_sound(kind), OWN_BODY_DB, 0.03, pitch)
		_echo(kind, 0.0, pitch)
		return
	var d := ear(at).distance_to(at)
	_bang(d)
	if d > DISTANT_FROM:
		_distant_shot(gunshot_sound(kind, d), at, d, distant_reach(kind), 4.0, pitch)
		return
	_echo(kind, d, pitch)
	var late := sound_delay(d)
	if late > 0.0 and is_inside_tree():
		get_tree().create_timer(late).timeout.connect(play_3d.bind(gunshot_sound(kind, d), at, 4.0 if d > FAR_SHOT else 2.0, 0.04, pitch))
		return
	play_3d(gunshot_sound(kind, d), at, 4.0 if d > FAR_SHOT else 2.0, 0.04, pitch)


## A grenade knocking on what it bounced off (part 13; before, one synthesised knock on every
## surface): on stone the can's knock as before, on steel a sharper clink (a metal hit, higher), on
## wood a hollow knock, on sand a dull thud and a puff of dust. Louder for a harder hit: speed
## `speed` m/s against BOUNCE_SPEED, at most BOUNCE_MAX_DB over. [sound prefix, how many, pitch, dB].
const BOUNCE_SOUNDS := {
	Surface.CONCRETE: ["grenade_bounce_%d", 2, 1.0, -4.0],
	Surface.METAL: ["impact_metal_%d", 5, 1.35, -9.0],
	Surface.WOOD: ["impact_wood_%d", 3, 1.15, -7.0],
	Surface.SAND: ["grenade_bounce_%d", 2, 0.62, -11.0],
}
const BOUNCE_SPEED := 8.0
const BOUNCE_MAX_DB := 3.0


static func bounce_sound(surface: int) -> Array:
	return BOUNCE_SOUNDS.get(surface, BOUNCE_SOUNDS[Surface.CONCRETE])


static func bounce_db(base_db: float, speed: float) -> float:
	return base_db + minf(20.0 * log(maxf(speed, 0.5) / BOUNCE_SPEED) / log(10.0), BOUNCE_MAX_DB)


func grenade_bounce(at: Vector3, surface: int, speed: float) -> void:
	var b := bounce_sound(surface)
	play_3d(String(b[0]) % (randi() % int(b[1]) + 1), at, bounce_db(float(b[3]), speed), 0.08, float(b[2]))
	if surface == Surface.SAND:
		dust(at, clampf(speed / 20.0, 0.15, 0.5))


## A fight far off (the owner, Dec 14: PUBG's and Warzone's sound, where a fight a kilometre away
## tells you where the action is). Before part 13 every shot was on the world voices, whose
## max_distance (400 m) cut it dead: a rifle 390 m off was heard at -26 dB, one 410 m off not at all,
## and a whole match's fights past that were silent. Now a shot or a blast past DISTANT_FROM goes on
## DISTANT_VOICES voices of its own (the near voices keep the near fight), on the same 1/r fall
## (unit 12 m, so the step at the hand-over is under a dB), with more of its top cut (air takes the
## crack first), heard late by the sound's time to come, and not at all past the weapon's
## reach (distant_reach). One fight takes one voice: a shot within DISTANT_AREA of one playing takes
## its voice (a burst rolls on), else a free one, else the oldest.
const DISTANT_FROM := 380.0
const DISTANT_MAX := 1250.0
const DISTANT_VOICES := 3
const DISTANT_AREA := 40.0
const DISTANT_BLAST_REACH := 1200.0
## How far off a shot is still heard (m), by its sound kind; the rest DISTANT_REACH.
const DISTANT_REACH := 850.0
const DISTANT_REACHES := {"sniper": 1150.0, "battle": 1000.0, "lmg": 1000.0, "dmr": 1000.0,
	"shotgun": 650.0, "smg": 600.0, "mp": 600.0, "pistol": 550.0, "pistol45": 550.0, "revolver": 650.0}
var _distant: Array[AudioStreamPlayer3D] = []
var _distant_born: PackedFloat32Array = []


static func distant_reach(kind: String) -> float:
	return float(DISTANT_REACHES.get(kind, DISTANT_REACH))


## Where a shot of `kind` heard from `distance` m goes: "near" (the world voices), "distant" (its
## own voices) or "none" (past its reach).
static func shot_route(kind: String, distance: float) -> String:
	if distance <= DISTANT_FROM:
		return "near"
	return "distant" if distance <= distant_reach(kind) else "none"


## The voice a distant sound at `at` takes, from each voice's [playing, place, born]: the one already
## playing that fight, else a free one, else the oldest.
static func pick_distant(voices: Array, at: Vector3) -> int:
	var oldest := -1
	var oldest_t := INF
	var free := -1
	for i in voices.size():
		var v: Array = voices[i]
		if v[0] and (v[1] as Vector3).distance_to(at) < DISTANT_AREA:
			return i
		if not v[0] and free < 0:
			free = i
		if float(v[2]) < oldest_t:
			oldest_t = float(v[2])
			oldest = i
	return free if free >= 0 else oldest


func _distant_shot(sound: String, at: Vector3, distance: float, reach: float, volume_db: float, pitch: float) -> void:
	if distance > reach:
		played["distant_out_of_reach"] = played.get("distant_out_of_reach", 0) + 1
		return
	var late := sound_delay(distance)
	if late > 0.0 and is_inside_tree():
		get_tree().create_timer(late).timeout.connect(_play_distant.bind(sound, at, volume_db, pitch))
	else:
		_play_distant(sound, at, volume_db, pitch)


func _play_distant(sound: String, at: Vector3, volume_db: float, pitch: float) -> void:
	var s: AudioStream = _sounds.get(sound)
	if s == null or _distant.is_empty():
		return
	var states := []
	for i in _distant.size():
		states.append([_distant[i].playing, _distant[i].global_position, _distant_born[i]])
	var pick := pick_distant(states, at)
	var v := _distant[pick]
	_distant_born[pick] = Time.get_ticks_msec() / 1000.0
	played["distant"] = played.get("distant", 0) + 1
	v.stream = s
	v.global_position = at
	_through_walls(v, at, sound)
	v.volume_db = volume_db + AudioMix.trim(sound)
	v.pitch_scale = pitch * randf_range(0.97, 1.0)
	v.play()


## The suppressed take of a shot of `kind` ("<kind>_sup"), the kind's close take if it has none.
func suppressed_sound(kind: String) -> String:
	var sup := kind + "_sup"
	return sup if _sounds.has(sup) else gunshot_sound(kind, 0.0)


## How loud a suppressed shot is heard (dB) from `distance` metres (0: our own); -INF beyond its
## reach (AudioMix weapons.suppressed_*: the can keeps it a near sound).
static func suppressed_db(distance: float) -> float:
	var reach := AudioMix.num("weapons", "suppressed_reach_m", 60.0)
	if distance > reach:
		return -INF
	var near := AudioMix.num("weapons", "suppressed_db", -6.0)
	var far := AudioMix.num("weapons", "suppressed_far_db", -14.0)
	return lerpf(near, far, clampf(distance / maxf(reach, 1.0), 0.0, 1.0))


func _suppressed_shot(kind: String, at: Vector3, own: bool, pitch: float) -> void:
	var sound := suppressed_sound(kind)
	played["suppressed"] = played.get("suppressed", 0) + 1
	if own:
		play_2d(sound, suppressed_db(0.0), 0.04, pitch)
		return
	var d := ear(at).distance_to(at)
	var db := suppressed_db(d)
	if db == -INF:
		return
	play_3d(sound, at, db, 0.04, pitch)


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


## The world's sounds share MAX_VOICES_3D voices, and a sound that finds them all busy takes the one
## that matters least (Dec 14, the measured firefight: four rifles at ten rounds a second with their
## impacts gave each voice about 0.15 s, so 142 of 166 enemy shots were cut after 6% of their sound
## and every grenade after half of its; their tails, what tells one how far off the fight is, were
## gone). Kinds, most important first: a blast (and what warns of one); a shot or a voice; anything
## else (doors, cars, bounces); an impact, a ricochet or a spent case, which may never hold more than
## IMPACT_VOICES voices at once. Within a kind the quietest goes first: how loud it was, how far off,
## and how long it has been fading (VOICE_FADE_DB a second). And one place (a shooter, a car) holds at
## most SOURCE_VOICES voices: its next sound takes its own oldest, so four rifles on full auto keep
## four burst tails going instead of cutting each other's.
enum Prio { IMPACT, OTHER, SHOT, BLAST }
const IMPACT_VOICES := 4
const SOURCE_VOICES := 2
## Within this many metres two sounds come from the same place (a shooter moving while firing).
const SAME_SOURCE := 1.5
const VOICE_FADE_DB := 12.0
var _voice_prio: PackedInt32Array = []
var _voice_db: PackedFloat32Array = []
var _voice_born: PackedFloat64Array = []


static func voice_prio(sound: String) -> Prio:
	if sound.begins_with("explosion") or sound.begins_with("mortar") or sound.begins_with("car_crash"):
		return Prio.BLAST
	if sound.begins_with("impact") or sound.begins_with("ricochet") or sound.begins_with("case_hit") or sound.begins_with("shell_hit") or sound.begins_with("grenade_bounce"):
		return Prio.IMPACT
	if sound.ends_with("_close") or sound.ends_with("_far") or sound.ends_with("_sup") or sound.begins_with("crack"):
		return Prio.SHOT
	return Prio.OTHER


## How loud a sound of `volume_db` reaches an ear `distance` m off after `age` s (for choosing which
## to let go; not the engine's own attenuation, only its order).
static func heard_db(volume_db: float, distance: float, age: float) -> float:
	return volume_db - 20.0 * log(maxf(distance, 1.0)) / log(10.0) - VOICE_FADE_DB * maxf(age, 0.0)


## The voice a new sound of kind `prio`, heard at `db`, takes, or -1 (it is dropped: every voice it may
## take holds something more important or louder). `voices`: per voice [playing, prio, heard db now,
## whether it comes from the new sound's place].
static func pick_voice(voices: Array, prio: int, db: float) -> int:
	var impacts := 0
	var own := 0
	for v: Array in voices:
		if v[0] and v[1] == Prio.IMPACT:
			impacts += 1
		if v[0] and v.size() > 3 and v[3]:
			own += 1
	var only_impacts: bool = prio == Prio.IMPACT and impacts >= IMPACT_VOICES
	var only_own: bool = prio != Prio.IMPACT and own >= SOURCE_VOICES
	if not only_impacts and not only_own:
		for i in voices.size():
			if not voices[i][0]:
				return i
	var best := -1
	for i in voices.size():
		var v: Array = voices[i]
		if only_impacts and v[1] != Prio.IMPACT:
			continue
		if only_own and not (v.size() > 3 and v[3]):
			continue
		if v[1] > prio:
			continue
		if best < 0 or v[1] < voices[best][1] or (v[1] == voices[best][1] and v[2] < voices[best][2]):
			best = i
	if best >= 0 and voices[best][1] == prio and voices[best][2] > db:
		return -1
	return best


func play_3d(sound: String, at: Vector3, volume_db: float = 0.0, pitch_jitter: float = 0.03, pitch: float = 1.0) -> void:
	var s: AudioStream = _sounds.get(sound)
	if s == null:
		return
	var here := ear(at)
	var kind := sound.rstrip("0123456789").trim_suffix("_")
	played[kind] = played.get(kind, 0) + 1
	# (Past the voices' reach it would be silent and only take a voice from one heard: a far hit's
	# thud cut a near step. Dec 18: half of a match's sounds are a far fight's.)
	if out_of_reach(here, at):
		played["out_of_reach"] = played.get("out_of_reach", 0) + 1
		return
	var now := Time.get_ticks_msec() / 1000.0
	var prio := voice_prio(sound)
	var db := heard_db(volume_db, here.distance_to(at), 0.0)
	var states := []
	for i in _voices3d.size():
		var p := _voices3d[i]
		states.append([p.playing, _voice_prio[i], heard_db(_voice_db[i], here.distance_to(p.global_position), now - _voice_born[i]),
			p.global_position.distance_to(at) < SAME_SOURCE])
	var pick := pick_voice(states, prio, db)
	# (A place that holds its share but whose own voices are all more important, a car crashing while
	# its door shuts: the door may still take a free voice.)
	if pick < 0 and prio != Prio.IMPACT:
		for i in states.size():
			if not states[i][0]:
				pick = i
				break
	if pick < 0:
		played["dropped"] = played.get("dropped", 0) + 1
		return
	var v := _voices3d[pick]
	# (A sound from elsewhere cutting one still playing, by the cut one's kind: a shooter's next shot
	# over the last one's tail is how a burst sounds, and not counted.)
	if states[pick][0] and v.global_position.distance_to(at) >= SAME_SOURCE:
		var cut := "cut_" + (Prio.keys()[_voice_prio[pick]] as String).to_lower()
		played[cut] = played.get(cut, 0) + 1
	_voice3d_i = (pick + 1) % _voices3d.size()
	_voice_prio[pick] = prio
	_voice_db[pick] = volume_db
	_voice_born[pick] = now
	v.stream = s
	v.global_position = at
	_through_walls(v, at, sound)
	v.volume_db = volume_db + AudioMix.trim(sound)
	v.pitch_scale = pitch + randf_range(-pitch_jitter, pitch_jitter)
	v.play()


## Heard through a wall (the owner wants PUBG's and Call of Duty's sound: a shot or a step behind a
## wall comes muffled, so one knows it is behind the wall and not in the open): `v` goes through
## the Muffled bus when something solid stands between the listener and `at`, else straight to SFX.
func _through_walls(v: AudioStreamPlayer3D, at: Vector3, sound := "") -> void:
	v.bus = AudioSetup.bus_for(sound, is_inside_tree() and occluded(get_world_3d().direct_space_state, ear(at), at))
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
	for i in _scorches.size():
		if _scorch_left[i] > 0.0:
			_scorch_left[i] -= dt
			_scorches[i].transparency = scorch_fade(_scorch_left[i])
			if _scorch_left[i] <= 0.0:
				_scorches[i].visible = false
	# (Drawn the frame after its shot whatever the frame's length, as the flash, Viewmodel.flash_step:
	# counted down first, a slow phone's frame hid it before it was ever drawn.)
	for p: Array in _pools:
		if p[1] > 0.0:
			p[1] -= dt
		elif (p[0] as Node3D).visible:
			(p[0] as Node3D).visible = false
	for i in _tracers.size():
		var st: Variant = _tracer_state[i]
		if st == null:
			continue
		var t := _tracers[i]
		st[2] += float(st[5]) * dt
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
			var f: Node3D = _flashes[i][0]
			if f in _muzzles or f in _blast_flashes:
				f.visible = false
				f.scale = Vector3.ONE
			else:
				f.queue_free()
			_flashes.remove_at(i)


func _tracer(from: Vector3, to: Vector3, tracer := false, ahead := 1.5, speed := TRACER_SPEED, length := -1.0) -> void:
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
			_tracer_state[i] = [from, dir, ahead, total, length if length > 0.0 else (TRACER_ROUND_LENGTH if tracer else TRACER_LENGTH), speed]
			played["tracer" if tracer else "ball"] = played.get("tracer" if tracer else "ball", 0) + 1
			return


## A hit's puff from the pool: `amount` blots of `col` living `life` s, thrown at vmin..vmax m/s,
## each `size` metres across at its end (0.6 to 1.4 of it) and `born` of that at its birth: under
## 1 it swells as it thins (dust, mist), over 1 it shrinks (a spark burning out).
## (Until 2026-11-27 a blot's size did not reach the picture: every blot of a hit was one size
## all its life, a spray of equal discs.)
func _setup_puff(p: CPUParticles3D, amount: int, life: float, col: Color, vmin: float, vmax: float, size: float, born := 0.3, what := Throw.DUST) -> void:
	if _unseen_puffs:
		return
	if not _bits.is_empty() and p.mesh != _bits[what]:
		p.mesh = _bits[what]
	_turn(p, [Burst.DUST, Burst.GRIT, Burst.SPARK][what])
	if p.amount != amount:
		p.amount = amount
	p.lifetime = life
	p.initial_velocity_min = vmin
	p.initial_velocity_max = vmax
	p.scale_amount_min = size * 0.6
	p.scale_amount_max = size * 1.4
	if not _swells.has(born):
		_swells[born] = swell_curve(born, false)
	p.scale_amount_curve = _swells[born]
	p.damping_min = 0.0
	p.damping_max = 0.0
	var g := Gradient.new()
	g.set_color(0, col)
	g.set_color(1, Color(col.r, col.g, col.b, 0.0))
	p.color_ramp = g


## The hits' materials: a drawn billow, and a broken bit, unshaded, turned to the eye, sized and
## coloured by the particle.
static func puff_material() -> Material:
	return burst_material(Burst.DUST, false)


static func chip_material() -> Material:
	return burst_material(Burst.GRIT, false)


## A hit on a body: the near spray and the mist out of the far side (a darker, thinner red: the mist
## of it, not paint).
const BLOOD_FRONT := Color(0.5, 0.03, 0.03, 0.9)
const BLOOD_EXIT := Color(0.42, 0.04, 0.04, 0.5)
const BLOOD_CLOUD := Color(0.42, 0.06, 0.05, 0.28)
## Their blots' widths at their ends (m): the near spray's drops, the mist's, the hanging cloud's;
## and a spark's length.
const BLOOD_FRONT_SIZE := 0.1
const BLOOD_EXIT_SIZE := 0.14
const BLOOD_CLOUD_SIZE := 0.4
## A round in a wall: its dust (size) and the bits it knocks out (how many, size).
const WALL_DUST_SIZE := 0.6
const WALL_CHIPS := 9
const CHIP_SIZE := 0.05
const SPARK_SIZE := 0.17
## Wood's hit (Surface.WOOD): a few pale splinters and a little fibre dust.
const WOOD_SPLINTERS := 8
const SPLINTER_SIZE := 0.055
const WOOD_SPLINTER := Color(0.86, 0.72, 0.5, 1.0)
const WOOD_DUST := Color(0.78, 0.66, 0.5, 0.75)
## The hits' growth curves, by their size at birth (made once each).
static var _swells := {}
## A bullet's mark in a wall: a dark pit, a ragged ring of fresh plaster knocked off round it
## (lighter than the wall), chips flung out of it, and a normal map so the sun catches the
## crater's lip. Drawn once (64 px, a fixed seed). The owner, Nov 27 ("the game is weak"): a burst
## into a mud wall left a few 6 cm grey smudges that could hardly be seen at eight metres.
const HOLE_SAND := 0.6


## The stone hole's material and its tinted copies, by surface (Surface -> material).
static func hole_materials(stone: StandardMaterial3D) -> Dictionary:
	var metal := stone.duplicate() as StandardMaterial3D
	metal.albedo_color = Color(1.8, 1.85, 1.95)
	metal.metallic = 0.3
	metal.roughness = 0.35
	var sand := stone.duplicate() as StandardMaterial3D
	sand.albedo_color = Color(0.78, 0.62, 0.45, 0.85)
	sand.normal_scale = 0.5
	# Wood: the stone hole's pale ring read as torn wood (warm, a little lighter), its pit darker.
	var wood := stone.duplicate() as StandardMaterial3D
	wood.albedo_color = Color(1.12, 0.92, 0.72)
	wood.normal_scale = 0.8
	return {Surface.CONCRETE: stone, Surface.METAL: metal, Surface.SAND: sand, Surface.WOOD: wood}


func _hole_material() -> StandardMaterial3D:
	const N := 64
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	# The ring's ragged edge: a radius per direction, smoothed.
	var edge := PackedFloat32Array()
	edge.resize(32)
	for i in 32:
		edge[i] = rng.randf_range(0.55, 0.92)
	var chips: Array[Vector3] = []
	for i in 7:
		var a := rng.randf() * TAU
		var d := rng.randf_range(0.7, 0.95)
		chips.append(Vector3(cos(a) * d, sin(a) * d, rng.randf_range(0.05, 0.09)))
	var height := PackedFloat32Array()
	height.resize(N * N)
	var img := Image.create(N, N, false, Image.FORMAT_RGBA8)
	for y in N:
		for x in N:
			var v := Vector2(x - (N - 1) * 0.5, y - (N - 1) * 0.5) / ((N - 1) * 0.5)
			var r := v.length()
			var ang := fposmod(atan2(v.y, v.x) / TAU * 32.0, 32.0)
			var i0 := int(ang) % 32
			var ring := lerpf(edge[i0], edge[(i0 + 1) % 32], ang - floorf(ang))
			var pit := 0.26
			# Height: the pit sunk, the crater's walls in shade going down to it, the knocked-off
			# ring a little below the wall, a faint lip.
			var h := 0.0
			var col := Color(0, 0, 0, 0)
			if r < pit:
				h = -1.0 + r / pit * 0.3
				col = Color(0.035, 0.03, 0.025, 0.97)
			elif r < pit + 0.17:
				var k := (r - pit) / 0.17
				h = lerpf(-0.7, -0.35, k)
				var c := lerpf(0.12, 0.3, k)
				col = Color(c, c * 0.82, c * 0.64, 0.9)
			elif r < ring:
				var k := (r - pit - 0.17) / maxf(ring - pit - 0.17, 0.01)
				h = lerpf(-0.35, -0.1, k)
				var c := lerpf(0.58, 0.66, k) + rng.randf_range(-0.06, 0.06)
				col = Color(c, c * 0.86, c * 0.68, lerpf(0.6, 0.2, k))
			elif r < ring + 0.06:
				h = 0.06
			for chip in chips:
				if v.distance_to(Vector2(chip.x, chip.y)) < chip.z:
					h = -0.3
					col = Color(0.6, 0.5, 0.38, 0.55)
			height[y * N + x] = h
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	var nrm := Image.create(N, N, false, Image.FORMAT_RGB8)
	for y in N:
		for x in N:
			var dx := height[y * N + mini(x + 1, N - 1)] - height[y * N + maxi(x - 1, 0)]
			var dy := height[mini(y + 1, N - 1) * N + x] - height[maxi(y - 1, 0) * N + x]
			var n := Vector3(-dx * 2.5, dy * 2.5, 1.0).normalized()
			nrm.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5))
	nrm.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.normal_enabled = true
	m.normal_texture = ImageTexture.create_from_image(nrm)
	m.normal_scale = 1.0
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 1.0
	return m


## A building coming down (CityMap.collapse): a deep rumble and crack, the dust it throws out
## rolling along the street all round, a column rising over it and drifting with the wind, grit
## raining. `radius`: its footprint's (m), `height` its own. Two sets made once and reused.
var _collapses: Array = []
var _collapse_i := 0
func collapse_dust(at: Vector3, radius: float, height: float) -> void:
	if _collapses.is_empty():
		for n in 2:
			var set := [
				# The cloud rolling out along the ground, past the heap into the street.
				_make_burst(22, 9.0, Color(0.72, 0.64, 0.54, 0.85), Color(0.7, 0.64, 0.56, 0.0), 5.0, 11.0, 9.0, 0.0, Burst.SMOKE, 1.0, 0.3),
				# The column over it, rising slowly and drifting.
				_make_burst(18, 11.0, Color(0.66, 0.6, 0.52, 0.8), Color(0.62, 0.58, 0.52, 0.0), 1.0, 3.5, 12.0, 0.7, Burst.SMOKE, 0.0, 0.35),
				# Grit and small pieces falling back.
				_make_burst(40, 2.2, Color(0.4, 0.36, 0.32, 1.0), Color(0.36, 0.32, 0.28, 0.6), 4.0, 9.0, 0.35, -9.0, Burst.GRIT, 0.0, 1.0),
			]
			for p: CPUParticles3D in set:
				add_child(p)
			_collapses.append(set)
	var set: Array = _collapses[_collapse_i]
	_collapse_i = (_collapse_i + 1) % _collapses.size()
	var r := clampf(radius, 3.0, 25.0)
	for k in set.size():
		var p: CPUParticles3D = set[k]
		p.global_position = at + Vector3(0.0, [0.8, height * 0.4, height * 0.5][k], 0.0)
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = r * [0.8, 0.6, 0.7][k]
		full_size(p)
		_stand_on(p, at.y)
		if k < 2:
			p.gravity = Vector3(wind.x * WIND_PUSH, [0.0, 0.7][k], wind.z * WIND_PUSH)
			var from := lit(Color(0.72, 0.64, 0.54), darkness)
			p.color_ramp.set_color(0, Color(from, 0.0))
			p.color_ramp.set_color(1, Color(from, 0.85))
			p.color_ramp.set_color(2, Color(lit(Color(0.66, 0.6, 0.52), darkness), 0.0))
		_emit(p)
	play_3d("explosion_far", at + Vector3(0.0, height * 0.5, 0.0), 8.0, 0.04, 0.5)
	played["collapse"] = played.get("collapse", 0) + 1
