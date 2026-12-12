class_name FX
extends RefCounted
## Shared particle helpers: soft round sprites and colour ramps, built in code (no textures);
## and the shared water and ground-patch materials (water.gdshader, ground_patch.gdshader).

static var _soft: Texture2D
static var _water: ShaderMaterial
static var _noise: Texture2D


## The one water material (its `wind` is set by the world as the wind changes).
static func water_material() -> ShaderMaterial:
	if _water == null:
		var tex := NoiseTexture2D.new()
		tex.width = 256
		tex.height = 256
		tex.seamless = true
		tex.as_normal_map = true
		tex.bump_strength = 6.0
		var n := FastNoiseLite.new()
		n.frequency = 0.035
		n.fractal_octaves = 3
		tex.noise = n
		_water = ShaderMaterial.new()
		_water.shader = load("res://scenes/world/water.gdshader")
		_water.set_shader_parameter("ripples", tex)
	return _water


## A round patch on the ground with a frayed edge (on a PlaneMesh as wide as the patch); `priority`
## orders patches laid over each other (higher on top).
static func ground_patch(a: Color, b: Color, solid: float, priority: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://scenes/world/ground_patch.gdshader")
	m.set_shader_parameter("color_a", a)
	m.set_shader_parameter("color_b", b)
	m.set_shader_parameter("solid", solid)
	m.set_shader_parameter("noise", soft_noise())
	m.render_priority = priority
	return m


## A dirt track on a PlaneMesh (track.gdshader): `texture` a diffuse map, `ruts` 1 for wheel ruts.
static func track(texture: String, tint: Color, ruts: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://scenes/world/track.gdshader")
	m.set_shader_parameter("dirt", load(texture))
	m.set_shader_parameter("noise", soft_noise())
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("ruts", ruts)
	return m


## A seamless soft noise (shared).
static func soft_noise() -> Texture2D:
	if _noise == null:
		var tex := NoiseTexture2D.new()
		tex.width = 256
		tex.height = 256
		tex.seamless = true
		var n := FastNoiseLite.new()
		n.frequency = 0.02
		n.fractal_octaves = 4
		tex.noise = n
		_noise = tex
	return _noise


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
	m.vertex_color_is_srgb = true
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
