class_name LobbyYard
extends RefCounted
## The yard the lobby's soldier stands in (Dec 25): the sun going down behind an old fort, a fire
## in a barrel beside him, light coming over the wall through the dust, the town's roofs and lit
## windows beyond, the war's smoke lit from under. Everything still is a mesh with no script; what
## moves is in shaders and three small particle systems.

## Toward the sun, low and to the left of the soldier as one looks at him: the sky's sun, the
## light on the ground and the shafts all take it from here.
const TOWARD_SUN := Vector3(-0.36, 0.235, -0.92)
const FLAME := preload("res://scenes/main_menu/lobby/flame.gdshader")
const SHAFTS := preload("res://scenes/main_menu/lobby/sun_shafts.gdshader")
const SKY := preload("res://scenes/main_menu/lobby/lobby_sky.gdshader")
const FIRE_AT := Vector3(1.75, 0.0, -3.4)
const FIRE_LIGHT := Color("ff8a3c")


static func sky() -> Sky:
	var s := Sky.new()
	var m := ShaderMaterial.new()
	m.shader = SKY
	m.set_shader_parameter("panorama", load("res://assets/hdri/industrial_sunset_puresky_1k.hdr"))
	m.set_shader_parameter("toward_sun", TOWARD_SUN.normalized())
	s.sky_material = m
	return s


## The town beyond the wall: flat-roofed blocks and two watch towers as dark shapes in the haze,
## a few windows lit, all one mesh (its light is its vertex colour).
static func skyline() -> MeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in 2:
		var z := -75.0 - row * 30.0
		var x := -95.0
		# (Farther is paler and warmer: the evening's haze.)
		var dark := Color(0.3, 0.215, 0.24) if row == 0 else Color(0.46, 0.31, 0.29)
		while x < 95.0:
			var w := rng.randf_range(6.0, 13.0)
			var h := rng.randf_range(7.0, 15.0) + row * 6.0
			_card(st, Vector3(x + w * 0.5, 0.0, z), w, h, dark)
			if rng.randf() < 0.35:  # (a room on the roof)
				_card(st, Vector3(x + w * 0.35, h, z), w * 0.35, 2.6, dark)
			for i in rng.randi_range(0, 3):
				var at := Vector3(x + rng.randf_range(0.2, 0.8) * w, rng.randf_range(0.55, 0.85) * h, z + 0.1)
				_card(st, at, 0.7, 1.1, Color(1.0, 0.78, 0.45) * rng.randf_range(0.5, 1.0))
			x += w + (rng.randf_range(0.0, 5.0) if rng.randf() < 0.3 else 0.0)
	for at: Vector3 in [Vector3(-30.0, 0.0, -72.0), Vector3(27.0, 0.0, -78.0)]:
		_card(st, at, 3.6, 25.0, Color(0.27, 0.2, 0.23))
		_card(st, at + Vector3(0, 25.0, 0), 5.0, 1.0, Color(0.27, 0.2, 0.23))
		_card(st, at + Vector3(0, 26.0, 0), 2.8, 4.0, Color(0.27, 0.2, 0.23))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.disable_fog = true
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func _card(st: SurfaceTool, foot: Vector3, w: float, h: float, c: Color) -> void:
	var a := foot + Vector3(-w * 0.5, 0, 0)
	var b := foot + Vector3(w * 0.5, 0, 0)
	var up := Vector3(0, h, 0)
	st.set_color(c)
	for v: Vector3 in [a, a + up, b + up, a, b + up, b]:
		st.add_vertex(v)


## The light over the wall in the dust: cards along the sun's way, from the wall's top to the yard.
static func shafts() -> Node3D:
	var root := Node3D.new()
	var down := -TOWARD_SUN.normalized()
	for i in 4:
		var q := QuadMesh.new()
		q.size = Vector2([3.2, 1.8, 4.2, 2.4][i], 34.0)
		var m := ShaderMaterial.new()
		m.shader = SHAFTS
		m.set_shader_parameter("noise_tex", TimeOfDay.cloud_noise())
		m.set_shader_parameter("power", [0.34, 0.42, 0.26, 0.34][i])
		m.set_shader_parameter("seed", i * 0.37)
		q.material = m
		var mi := MeshInstance3D.new()
		mi.mesh = q
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Its length along the light, its face to the eye.
		var from := Vector3([-12.5, -8.0, -3.5, 1.5][i], 8.5, -27.0 + i * 0.6)
		var mid := from + down * 17.0
		var face := (Vector3(0, 1.4, 4.0) - mid).slide(down).normalized()
		mi.basis = Basis(-down.cross(face).normalized(), -down, face).orthonormalized()
		mi.position = mid
		root.add_child(mi)
	return root


## A fire in a barrel: the flame's card, its light (its flicker is the stage's: flicker()), sparks.
static func fire(parent: Node3D) -> OmniLight3D:
	var card := QuadMesh.new()
	card.size = Vector2.ONE
	card.center_offset = Vector3(0, 0.5, 0)
	for i in 2:
		var m := ShaderMaterial.new()
		m.shader = FLAME
		m.set_shader_parameter("noise_tex", TimeOfDay.cloud_noise())
		m.set_shader_parameter("seed", i * 3.7)
		m.set_shader_parameter("power", [1.0, 0.7][i])
		var mi := MeshInstance3D.new()
		mi.mesh = card
		mi.material_override = m
		mi.position = FIRE_AT + Vector3([0.0, 0.07][i], 0.78, [0.0, 0.05][i])
		mi.scale = Vector3([0.95, 0.7][i], [1.0, 0.72][i], 1.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-1, 0, -1), Vector3(2, 1.5, 2))
		parent.add_child(mi)
	parent.add_child(_sparks())
	var l := OmniLight3D.new()
	l.position = FIRE_AT + Vector3(-0.1, 1.35, 0.25)
	l.light_color = FIRE_LIGHT
	l.light_energy = 2.2
	l.omni_range = 6.5
	l.omni_attenuation = 1.3
	parent.add_child(l)
	return l


## The fire's light at `t` seconds: never still, never out.
static func flicker(t: float) -> float:
	return 2.2 + 0.3 * sin(t * 8.3) + 0.22 * sin(t * 19.1 + 0.7) + 0.15 * sin(t * 3.1 + 2.0)


static func _sparks() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 26
	p.lifetime = 2.6
	p.preprocess = 2.6
	p.position = FIRE_AT + Vector3(0, 1.0, 0)
	p.visibility_aabb = AABB(Vector3(-3, -1, -3), Vector3(6, 6, 6))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.2
	pm.direction = Vector3(0.15, 1, 0)
	pm.spread = 22.0
	pm.initial_velocity_min = 0.6
	pm.initial_velocity_max = 1.7
	pm.gravity = Vector3(0.12, 0.25, 0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.6
	pm.turbulence_noise_scale = 1.6
	pm.scale_min = 0.5
	pm.scale_max = 1.3
	var g := Gradient.new()
	g.set_color(0, Color(2.6, 1.5, 0.6, 1.0))
	g.set_color(1, Color(1.2, 0.2, 0.02, 0.0))
	g.add_point(0.6, Color(2.2, 0.8, 0.2, 1.0))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	gt.use_hdr = true
	pm.color_ramp = gt
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.018, 0.018)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	q.material = m
	p.draw_pass_1 = q
	return p
