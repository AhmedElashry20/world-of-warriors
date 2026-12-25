class_name FlockView
extends Node3D
## The pigeons drawn (Flocks): one mesh of our own, one draw call to a flock; feeding, going up, wheeling over
## the roofs and coming down are all the shader's (flock.gdshader), from the seconds since the flock went up.

## How far off they are drawn on the ground and in the air, by the graphics level; birds in a flock.
const NEAR := [55.0, 70.0, 95.0, 120.0]
const AIR := [150.0, 190.0, 240.0, 300.0]
const DRAWN := [11, 13, Flocks.BIRDS, Flocks.BIRDS]
## The body's parts (UV.x): what the shader moves.
const BODY := 0.0
const HEAD := 0.25
const FEET := 0.5
const WING := 0.75

static var _bird: ArrayMesh
var _of: Array[MultiMeshInstance3D] = []
var _level := 0


func build(f: Flocks, level: int) -> void:
	name = "Flocks"
	_level = clampi(level, 0, 3)
	for i in f.places.size():
		var at: Vector2 = f.places[i][0]
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(Vector2i(roundi(at.x * 4.0), roundi(at.y * 4.0)))
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = bird()
		mm.instance_count = DRAWN[_level]
		for k in mm.instance_count:
			mm.set_instance_transform(k, Transform3D(Basis.IDENTITY, Vector3.ZERO))
			mm.set_instance_custom_data(k, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
		var high := float(f.places[i][1])
		var wide := Flocks.WHEEL + 8.0
		mm.custom_aabb = AABB(Vector3(-wide, -0.1, -wide), Vector3(wide * 2.0, high + 6.0, wide * 2.0))
		var m := ShaderMaterial.new()
		m.shader = load("res://scenes/maps/flock.gdshader")
		m.set_shader_parameter("up_secs", Flocks.UP)
		m.set_shader_parameter("spread", Flocks.SPREAD)
		m.set_shader_parameter("wheel", Flocks.WHEEL)
		m.set_shader_parameter("high", high)
		m.set_shader_parameter("since", 1000.0)
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = m
		mi.position = Vector3(at.x, 0.045, at.y)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if _level >= 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_of.append(mi)
	settle()


func rise(i: int) -> void:
	if i < _of.size():
		_seen(i, AIR[_level])


func settle() -> void:
	for i in _of.size():
		_seen(i, NEAR[_level])
		(_of[i].material_override as ShaderMaterial).set_shader_parameter("since", 1000.0)


## (Measured to the middle of its room, which is up in the air.)
func _seen(i: int, far: float) -> void:
	_of[i].visibility_range_end = far
	_of[i].set_meta("far", far)


func step(f: Flocks, _sun: Light3D) -> void:
	for i in mini(_of.size(), f.since.size()):
		var s := f.since[i]
		if s < Flocks.UP + 1.0:
			(_of[i].material_override as ShaderMaterial).set_shader_parameter("since", s)
		elif float(_of[i].get_meta("far")) == AIR[_level]:
			(_of[i].material_override as ShaderMaterial).set_shader_parameter("since", 1000.0)
			_seen(i, NEAR[_level])


## One pigeon, 0.34 m long, facing -Z, standing on y 0, its wings open. UV: the part, and how far out along the
## wing or how far forward on the neck; UV2: the shade, and the side (0 left, 1 right). (Not in COLOR: a multimesh
## with custom data and no colours of its own reads that as nothing.)
static func bird() -> ArrayMesh:
	if _bird:
		return _bird
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Rings along the body, from the beak's root to the tail: [z, y, half width, half height, part, forward, shade].
	var rings := [
		[-0.170, 0.196, 0.006, 0.006, HEAD, 1.0, 0.15],
		[-0.140, 0.202, 0.021, 0.023, HEAD, 0.9, 0.3],
		[-0.112, 0.196, 0.022, 0.025, HEAD, 0.7, 0.3],
		[-0.092, 0.168, 0.030, 0.030, HEAD, 0.35, 0.42],
		[-0.060, 0.134, 0.050, 0.045, BODY, 0.0, 0.5],
		[0.000, 0.116, 0.058, 0.052, BODY, 0.0, 0.62],
		[0.060, 0.104, 0.042, 0.038, BODY, 0.0, 0.7],
		[0.105, 0.098, 0.024, 0.014, BODY, 0.0, 0.62],
		[0.180, 0.090, 0.046, 0.004, BODY, 0.0, 0.25]]
	const N := 6
	for i in rings.size() - 1:
		for k in N:
			var p: Array[Vector3] = []
			var n: Array[Vector3] = []
			var c: Array[Color] = []
			for q: Array in [[i, k], [i, k + 1], [i + 1, k + 1], [i + 1, k]]:
				var r: Array = rings[q[0]]
				var a := TAU * float(q[1]) / N
				p.append(Vector3(cos(a) * r[2], float(r[1]) + sin(a) * r[3], r[0]))
				n.append(Vector3(cos(a), sin(a), 0.0))
				c.append(Color(r[4], r[5], r[6], 0.5))
			for j: int in [0, 1, 2, 0, 2, 3]:
				_part(st, c[j])
				st.set_normal(n[j])
				st.add_vertex(p[j])
	# The wings, open: shoulder, wrist, tip; two feathers' breadths deep.
	for side: float in [-1.0, 1.0]:
		var w := [[Vector3(0.035 * side, 0.142, -0.050), 0.0, 0.55], [Vector3(0.150 * side, 0.146, -0.085), 0.45, 0.6], [Vector3(0.330 * side, 0.142, -0.010), 1.0, 0.2],
			[Vector3(0.185 * side, 0.140, 0.055), 0.55, 0.35], [Vector3(0.035 * side, 0.134, 0.070), 0.0, 0.45]]
		for tri: Array in [[0, 1, 4], [1, 3, 4], [1, 2, 3]]:
			for j: int in tri:
				_part(st, Color(WING, w[j][1], w[j][2], 0.0 if side < 0.0 else 1.0))
				st.set_normal(Vector3.UP)
				st.add_vertex(w[j][0])
	# The feet.
	for side: float in [-1.0, 1.0]:
		for v: Vector3 in [Vector3(0.018 * side - 0.004, 0.07, 0.0), Vector3(0.018 * side + 0.004, 0.07, 0.0), Vector3(0.020 * side, 0.0, -0.012)]:
			_part(st, Color(FEET, 0.0, 0.0, 0.5))
			st.set_normal(Vector3(0, 0, -1))
			st.add_vertex(v)
	_bird = st.commit()
	return _bird


static func _part(st: SurfaceTool, c: Color) -> void:
	st.set_uv(Vector2(c.r, c.g))
	st.set_uv2(Vector2(c.b, c.a))
