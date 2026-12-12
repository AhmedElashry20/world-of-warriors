class_name AirFx
extends Node3D
## Air you can see: fine dust motes floating round the camera and thin streams of sand blowing
## along the ground, both carried by the wind (stronger in gusts). The wind is the deterministic
## Wind field, so every client sees it blow the same way. Presentation only; particles are
## emitted round the current camera and live in world space.

const MOTES := 220
const STREAMS := 60

var _wind := Wind.new()
## The server's wind as drawn (eased).
var _shown := Vector2.ZERO
var _cfg: BalanceConfig
var _motes: CPUParticles3D
var _streams: CPUParticles3D
## Their colours by day, and the darkness they were last given the light of (RangeFx.lit: they
## take no light, and the motes stood as pale specks in the dark).
const MOTE_COLOUR := Color(1.0, 0.95, 0.85, 0.55)
const STREAM_COLOUR := Color(0.78, 0.66, 0.48, 0.07)
var _lit_for := -1.0
static var _dot: ImageTexture


func _ready() -> void:
	_cfg = GameState.config if GameState.config else BalanceConfig.new()
	_motes = _emitter(MOTES, 7.0, Vector3(9, 3.5, 9), Vector2(0.025, 0.025), MOTE_COLOUR)
	_motes.damping_min = 0.2
	_motes.damping_max = 0.6
	_streams = _emitter(STREAMS, 2.8, Vector3(18, 0.25, 18), Vector2(2.2, 0.35), STREAM_COLOUR)


func _process(dt: float) -> void:
	var frame_t0 := Time.get_ticks_usec()
	_process_timed(dt)
	FrameCost.add("air fx", frame_t0)


func _process_timed(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	_wind.advance(dt)
	# In a match the dust blows the way the server's wind does (the one that slows the runner), eased
	# from step to step; with none heard, its own.
	var heard: Vector2 = get_parent().call("sim_wind") if get_parent().has_method("sim_wind") else Vector2.ZERO
	if heard != Vector2.ZERO:
		_shown = heard if _shown == Vector2.ZERO else _shown.move_toward(heard, 3.0 * dt)
		_wind.set_fixed(_shown)
	var w := _wind.vector(_cfg)
	var dir := Vector3(w.x, 0.0, w.y)
	var speed := dir.length()
	var gust := Wind.strength(w, _cfg)
	var fx := get_parent().get("_fx") as RangeFx
	if fx:
		fx.wind = dir
		if fx.darkness != _lit_for:
			_lit_for = fx.darkness
			(_motes.material_override as StandardMaterial3D).albedo_color = RangeFx.lit(MOTE_COLOUR, _lit_for)
	# Motes drift slowly; sand runs close to the wind speed.
	_motes.global_position = cam.global_position
	_motes.direction = (dir.normalized() + Vector3(0, 0.15, 0)).normalized() if speed > 0.01 else Vector3.UP
	_motes.initial_velocity_min = speed * 0.08
	_motes.initial_velocity_max = speed * 0.2 + 0.05
	# Sand starts upwind of the camera so it blows past.
	_streams.global_position = Vector3(cam.global_position.x, cam.global_position.y - 1.45, cam.global_position.z) - dir.normalized() * 6.0
	_streams.direction = dir.normalized() if speed > 0.01 else Vector3.RIGHT
	_streams.initial_velocity_min = speed * 0.8
	_streams.initial_velocity_max = speed * 1.2
	# Gusts thicken the sand.
	(_streams.material_override as StandardMaterial3D).albedo_color = Color(RangeFx.lit(STREAM_COLOUR, maxf(_lit_for, 0.0)), lerpf(0.015, 0.09, gust))


## `size`: width and height of each particle in metres.
func _emitter(amount: int, life: float, box: Vector3, size: Vector2, color: Color) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.preprocess = life
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = box
	p.gravity = Vector3.ZERO
	p.spread = 25.0
	# `size` is a particle's at its largest; each is 0.6 to 1 of it (the material keeps a
	# particle's size, docs/DECISIONS.md: until 2026-11-27 it did not, and every one was `size`).
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.0
	var quad := QuadMesh.new()
	quad.size = size
	p.mesh = quad
	var m := StandardMaterial3D.new()
	m.albedo_texture = _dot_texture()
	m.albedo_color = color
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	p.material_override = m
	# (The engine goes by the sheets' flat boxes as they lie unturned: SmokeCloud.)
	p.extra_cull_margin = maxf(size.x, size.y)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


static func _dot_texture() -> ImageTexture:
	if _dot:
		return _dot
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var r := (Vector2(x, y) - Vector2(15.5, 15.5)).length() / 15.5
			img.set_pixel(x, y, Color(1, 1, 1, pow(clampf(1.0 - r, 0.0, 1.0), 1.5)))
	img.generate_mipmaps()
	_dot = ImageTexture.create_from_image(img)
	return _dot
