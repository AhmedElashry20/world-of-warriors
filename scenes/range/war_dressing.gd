class_name WarDressing
extends Node3D
## A war on the horizon (the owner's clips: Call of Duty's and Battlefield's maps always have
## black smoke standing over them and fires burning in the distance; ours had a clean blue sky):
## a few columns of smoke out past the fighting area, each from a fire with its glow, leaning with
## the wind. Presentation only, client side: nothing here blocks a bullet or a step, so the server
## builds none of it. Their places are fixed per map (a seed), the same for every player.

## Plumes round the area, beyond `radius`: [angle (turns), distance past the radius (m),
## strength 0.6..1.3].
const PLUMES := [[0.08, 20.0, 1.3], [0.36, 45.0, 0.9], [0.61, 15.0, 1.1], [0.83, 55.0, 0.8]]
## A column: seconds a puff lives, puffs a column of strength 1, a puff's width (m) at its end
## (0.7 to 1.3 of it, by the column's strength) and at its birth as a share of that: narrow at
## the fire, widening as it climbs and thins.
## (Until 2026-11-27 a puff's size did not reach the picture, docs/DECISIONS.md: every puff was
## the sheet's 13 m from the fire to the top, 70 of them a column, a band of one width that broke
## into beads at its top. The growth written for it, to 3.2 times, was held to 1 by its curve's
## limit as well.)
const PUFF_LIFE := 18.0
const PUFFS := 50
const PUFF_SIZE := 18.0
const PUFF_BORN := 0.25
## How fast a puff starts up (m/s, by the column's strength) and how far from straight up (degrees).
## (2.2 to 3.6 m/s within 10 degrees: by the top the puffs had spread wider than they were, each
## one a ball on its own.)
const RISE := Vector2(2.5, 3.4)
const RISE_SPREAD := 6.0
## A flame's width at its birth (m; 0.8 to 1.6 of it): it shrinks to a fifth as it licks up.
const FLAME_SIZE := 4.0

var plumes: Array[Node3D] = []
var _lights: Array[OmniLight3D] = []
var _t := 0.0


## Builds the plumes round `center` past `radius`, leaning down-wind (`wind` the ground wind's
## vector, m/s); `night` makes the fires show (their glow on the ground about them and on the foot
## of their smoke); `darkness` (0 day .. 1 full night; by `night` if not given) is what light the
## smoke has (RangeFx.lit).
func build(center: Vector3, radius: float, wind: Vector2, night: bool, darkness := -1.0) -> void:
	if darkness < 0.0:
		darkness = 1.0 if night else 0.0
	for p: Array in PLUMES:
		var a := float(p[0]) * TAU
		var d := radius + float(p[1])
		var at := center + Vector3(cos(a) * d, 0.0, sin(a) * d)
		var root := Node3D.new()
		root.name = "Plume%d" % plumes.size()
		root.position = at
		add_child(root)
		root.add_child(_column(float(p[2]), wind, darkness, night))
		root.add_child(_fire(float(p[2])))
		# Their glow on the walls about them by night only: by day it hardly showed, yet each wall,
		# tree and roof in its reach was drawn a second time for it and built that lit look on
		# first sight, a freeze of half a second to a second each on the phone's renderer
		# (gl_compatibility; Jeddah walk, 2026-12-14).
		if night:
			var glow := OmniLight3D.new()
			glow.position = Vector3(0, 2.5, 0)
			glow.light_color = Color(1.0, 0.55, 0.25)
			glow.omni_range = 30.0 * float(p[2])
			glow.light_energy = 3.0
			glow.shadow_enabled = false
			root.add_child(glow)
			_lights.append(glow)
		plumes.append(root)


func _process(dt: float) -> void:
	var frame_t0 := Time.get_ticks_usec()
	_process_timed(dt)
	FrameCost.add("war dressing", frame_t0)


func _process_timed(dt: float) -> void:
	# The fires flicker.
	_t += dt
	for i in _lights.size():
		var l := _lights[i]
		var base := l.get_meta("base", l.light_energy) as float
		l.set_meta("base", base)
		l.light_energy = base * (0.75 + 0.25 * sin(_t * 9.0 + i * 2.1) * sin(_t * 3.3 + i))


## The column: dark puffs born at the fire, rising and spreading, drifting with the wind, fading
## out high up (already standing when the map opens: preprocessed).
func _column(strength: float, wind: Vector2, darkness: float, night: bool) -> CPUParticles3D:
	var c := CPUParticles3D.new()
	c.name = "Smoke"
	c.amount = int(PUFFS * strength)
	c.lifetime = PUFF_LIFE
	c.preprocess = PUFF_LIFE
	c.local_coords = false
	c.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	c.emission_sphere_radius = 1.2 * strength
	c.direction = Vector3.UP
	c.spread = RISE_SPREAD
	c.initial_velocity_min = RISE.x * strength
	c.initial_velocity_max = RISE.y * strength
	# The wind carries it off as it climbs (a column bends over, it does not stand straight).
	var w := wind.limit_length(12.0) * 0.12
	c.gravity = Vector3(w.x, 0.25, w.y)
	c.damping_min = 0.05
	c.damping_max = 0.15
	# (Billows lit from above, as a blast's: turned a little only.)
	RangeFx._turn(c, RangeFx.Burst.SMOKE)
	c.angular_velocity_min = -2.0
	c.angular_velocity_max = 2.0
	c.scale_amount_min = 0.7 * PUFF_SIZE * strength
	c.scale_amount_max = 1.3 * PUFF_SIZE * strength
	c.scale_amount_curve = puff_growth()
	c.color_ramp = smoke_ramp(darkness, night)
	var sheet := QuadMesh.new()
	sheet.size = Vector2.ONE
	sheet.material = RangeFx.burst_material(RangeFx.Burst.SMOKE, false)
	c.mesh = sheet
	c.visibility_aabb = AABB(Vector3(-120, -10, -120), Vector3(240, 220, 240))
	c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return c


## A puff's width over its life, as a share of its width at its end: PUFF_BORN at the fire, over
## half by a third of the way up.
static func puff_growth() -> Curve:
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, PUFF_BORN))
	grow.add_point(Vector2(0.3, 0.6))
	grow.add_point(Vector2(1.0, 1.0))
	return grow


## A puff's colour over its life: clear at its birth, black over the fire, greying and thinning as
## it climbs, clear at its end; with only the light the scene's `darkness` leaves it (it takes no
## light: by night its grey top stood pale against the sky). By `night` its foot is lit by its
## fire (the fire's light reaches the ground and the walls about it, not sheets that take none).
static func smoke_ramp(darkness: float, night: bool) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(0.06, 0.055, 0.05, 0.0))
	g.add_point(0.04, RangeFx.lit(Color(0.095, 0.088, 0.08, 1.0), darkness) if not night else Color(0.34, 0.14, 0.05, 1.0))
	if night:
		g.add_point(0.13, RangeFx.lit(Color(0.095, 0.088, 0.08, 1.0), darkness))
	g.add_point(0.5, RangeFx.lit(Color(0.2, 0.185, 0.17, 0.95), darkness))
	g.set_color(g.get_point_count() - 1, RangeFx.lit(Color(0.36, 0.34, 0.32, 0.0), darkness))
	return g


## The fire at its foot: balls of flame rolling up out of it, tearing as they go (RangeFx's fireball,
## from when it has opened to when it goes to soot).
func _fire(strength: float) -> CPUParticles3D:
	var f := CPUParticles3D.new()
	f.name = "Fire"
	f.amount = 18
	f.lifetime = 0.9
	f.preprocess = 1.0
	f.local_coords = false
	f.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	f.emission_sphere_radius = 1.6 * strength
	f.direction = Vector3.UP
	f.spread = 15.0
	f.initial_velocity_min = 2.0
	f.initial_velocity_max = 4.5
	f.gravity = Vector3(0, 1.5, 0)
	# (A flame's size reaches the picture now: each was the sheet's 3 m all its life.)
	f.scale_amount_min = 0.8 * strength
	f.scale_amount_max = 1.6 * strength
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(1.0, 0.25))
	f.scale_amount_curve = shrink
	var g := Gradient.new()
	g.set_color(0, Color(1.3, 1.15, 1.0, 0.0))
	g.add_point(0.1, Color(1.3, 1.15, 1.0, 1.0))
	g.add_point(0.6, Color(1.2, 1.0, 0.9, 1.0))
	g.set_color(g.get_point_count() - 1, Color(1.0, 0.8, 0.7, 0.0))
	f.color_ramp = g
	RangeFx._turn(f, RangeFx.Burst.FIRE)
	f.anim_offset_min = 0.12
	f.anim_offset_max = 0.2
	f.anim_speed_min = 0.35
	f.anim_speed_max = 0.35
	var sheet := QuadMesh.new()
	sheet.size = Vector2.ONE * FLAME_SIZE
	sheet.material = RangeFx.burst_material(RangeFx.Burst.FIRE, false)
	f.mesh = sheet
	# (The engine goes by the flames' flat boxes as they lie unturned: SmokeCloud.)
	f.extra_cull_margin = FLAME_SIZE * 1.6 * strength
	f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return f


static func _quad(size: float, tex: Texture2D, additive: bool) -> QuadMesh:
	var m := QuadMesh.new()
	m.size = Vector2(size, size)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	# The particle's size kept: without it every particle is the sheet's size all its life, and
	# one not born yet is drawn as a black disc (docs/DECISIONS.md).
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.albedo_texture = tex
	# Seen through the haze like everything else far off.
	mat.disable_fog = false
	if additive:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.material = mat
	return m


## A soft round puff (a radial fade), lumpy so the column does not look like stacked discs.
static func _soft_texture() -> Texture2D:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	var n := FastNoiseLite.new()
	n.seed = 3
	n.frequency = 0.09
	for y in 64:
		for x in 64:
			var d := Vector2(x - 31.5, y - 31.5).length() / 31.5
			var lump := 0.75 + 0.25 * n.get_noise_2d(x, y)
			var a := clampf((1.0 - d) * 1.6, 0.0, 1.0) * lump
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)
