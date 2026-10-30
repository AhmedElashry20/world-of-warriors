class_name FX
extends RefCounted
## Shared particle helpers: soft round sprites and colour ramps, built in code (no textures).

static var _soft: Texture2D


static func soft_texture() -> Texture2D:
	if _soft == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 64
		t.height = 64
		_soft = t
	return _soft


static func sprite_mesh(size: Vector2, additive: bool, lit: bool = false) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = size
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX if lit else BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = soft_texture()
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	q.material = m
	return q


static func ramp(colors: Array) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(range(colors.size()).map(func(i: int) -> float: return float(i) / (colors.size() - 1)))
	g.colors = PackedColorArray(colors)
	return g


static func curve(points: Array) -> Curve:
	var c := Curve.new()
	for p in points:
		c.add_point(p)
	return c


static var _flame: Texture2D
static var _smoke: Texture2D
## Columns and rows of the flame and smoke flipbooks.
const FLAME_FRAMES := Vector2i(4, 2)
const SMOKE_FRAMES := Vector2i(2, 2)


## A flame flipbook made at load (no image files): FLAME_FRAMES frames of a tongue of fire, a
## teardrop narrowing upwards eaten into by rising noise, white-hot in the core. Particles drawn
## with it read as licking flames; the round soft puff read as glowing balls (the owner
## 2026-10-30: the fire "not real").
static func flame_texture() -> Texture2D:
	if _flame:
		return _flame
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.045
	n.fractal_octaves = 4
	n.seed = 11
	var fw := 64
	var fh := 96
	var img := Image.create(fw * FLAME_FRAMES.x, fh * FLAME_FRAMES.y, false, Image.FORMAT_RGBA8)
	var frames := FLAME_FRAMES.x * FLAME_FRAMES.y
	for f in frames:
		var ox := (f % FLAME_FRAMES.x) * fw
		var oy := (f / FLAME_FRAMES.x) * fh
		for y in fh:
			# v: 0 at the flame's foot, 1 at its tip.
			var v := 1.0 - float(y) / (fh - 1)
			for x in fw:
				var u := (float(x) / (fw - 1)) * 2.0 - 1.0
				# The noise rises through the frames (z is the frame), bending the edges sideways.
				var bend := n.get_noise_3d(float(x) * 0.6, float(y) + f * 9.0, f * 7.0) * 0.35 * v
				var width := 0.85 * pow(1.0 - v, 0.7) * (1.0 - 0.15 * v)
				var edge := 1.0 - absf(u + bend) / maxf(width, 0.001)
				var eat := n.get_noise_3d(float(x) * 1.4, float(y) * 1.4 + f * 14.0, 40.0 + f * 3.0) * 0.5 + 0.5
				var a := clampf(edge * 2.2 - eat * 0.9 * v, 0.0, 1.0)
				a *= smoothstep(0.0, 0.08, v) * (1.0 - smoothstep(0.85, 1.0, v))
				# Hot core: whiter low down and in the middle.
				var core := clampf(edge * 1.6 - v * 0.8, 0.0, 1.0)
				img.set_pixel(ox + x, oy + y, Color(1.0, lerpf(0.42, 0.92, core), lerpf(0.1, 0.55, core * core), a))
	_flame = ImageTexture.create_from_image(img)
	return _flame


## A smoke flipbook: SMOKE_FRAMES frames of a billowing puff (a soft round mask broken up by
## noise), each different, so a column of smoke does not show the same disc again and again.
static func smoke_texture() -> Texture2D:
	if _smoke:
		return _smoke
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.06
	n.fractal_octaves = 5
	n.seed = 23
	var fs := 64
	var img := Image.create(fs * SMOKE_FRAMES.x, fs * SMOKE_FRAMES.y, false, Image.FORMAT_RGBA8)
	for f in SMOKE_FRAMES.x * SMOKE_FRAMES.y:
		var ox := (f % SMOKE_FRAMES.x) * fs
		var oy := (f / SMOKE_FRAMES.x) * fs
		for y in fs:
			for x in fs:
				var r := Vector2(x - fs * 0.5 + 0.5, y - fs * 0.5 + 0.5).length() / (fs * 0.5)
				var cloud := n.get_noise_3d(float(x), float(y), f * 31.0) * 0.5 + 0.5
				var a := clampf((1.0 - r) * 1.6 - (1.0 - cloud) * 0.9, 0.0, 1.0)
				var shade := lerpf(0.75, 1.0, cloud)
				img.set_pixel(ox + x, oy + y, Color(shade, shade, shade, a * a))
	_smoke = ImageTexture.create_from_image(img)
	return _smoke


## A particle quad drawing the flame flipbook (additive, unshaded, coloured by the particle's
## colour ramp). Particles using it need anim_speed (1: the flipbook once over their life).
static func flame_mesh(size: Vector2) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = size
	# Its foot at the particle's position, so flames rise from the wood.
	q.center_offset = Vector3(0.0, size.y * 0.4, 0.0)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.particles_anim_h_frames = FLAME_FRAMES.x
	m.particles_anim_v_frames = FLAME_FRAMES.y
	m.particles_anim_loop = false
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = flame_texture()
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	q.material = m
	return q


## A particle quad drawing the smoke flipbook, lit per vertex so it is darker on the side away
## from the sun (a flat puff looked painted on).
static func smoke_mesh(size: Vector2) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = size
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.particles_anim_h_frames = SMOKE_FRAMES.x
	m.particles_anim_v_frames = SMOKE_FRAMES.y
	m.particles_anim_loop = true
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = smoke_texture()
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	q.material = m
	return q
