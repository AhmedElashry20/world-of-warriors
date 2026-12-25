class_name RadioView
extends Node3D
## The radios seen and heard (Radios): an old wooden set of our own on a shelf, its dial lit, playing its
## station; hanging askew and silent once a round has gone through it.

const FAR := 60.0
## As loud as a set in a doorway, gone a street and a half away.
const DB := -5.0
const HEARD := 42.0

static var _mesh: ArrayMesh
static var _woods: Array[StandardMaterial3D] = []
var of: Radios
var _sets: Array[MeshInstance3D] = []
var _voices: Array[AudioStreamPlayer3D] = []
## (All sets on one station play the same bar of it.)
var _began := 0.0


func build(r: Radios) -> void:
	name = "Radios"
	of = r
	_began = Time.get_ticks_msec() / 1000.0
	for i in r.places.size():
		var at: Vector3 = r.places[i][0]
		var out: Vector2 = r.places[i][1]
		var mi := MeshInstance3D.new()
		mi.mesh = mesh()
		mi.transform = _stands(i)
		mi.visibility_range_end = FAR
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_sets.append(mi)
		var v := AudioStreamPlayer3D.new()
		v.stream = load("res://assets/audio/ambience/radio_%d.wav" % (int(r.places[i][2]) + 1))
		v.bus = AudioSetup.AMBIENCE
		v.unit_size = 4.0
		v.max_distance = HEARD
		v.volume_db = DB
		v.attenuation_filter_cutoff_hz = 3500.0
		v.position = at + Vector3(out.x, 0, out.y) * 0.15
		add_child(v)
		_voices.append(v)


func _stands(i: int) -> Transform3D:
	var at: Vector3 = of.places[i][0]
	var out: Vector2 = of.places[i][1]
	var b := Basis(Vector3.UP, atan2(out.x, out.y))
	return Transform3D(b * Basis(Vector3.BACK, 0.42) if of.broken[i] else b, at)


## What plays now: `live` (Callable(int) -> bool): whether set `i` has its power. Voices start where their
## station has got to; only those near `ear` play at all.
func step(ear: Vector3, live: Callable) -> void:
	for i in _voices.size():
		var v := _voices[i]
		var on: bool = of.broken[i] == 0 and live.call(i) and ear.distance_to(of.places[i][0]) < HEARD + 6.0
		if on and not v.playing and is_inside_tree():
			v.play(fmod(Time.get_ticks_msec() / 1000.0 - _began, maxf(v.stream.get_length(), 1.0)))
		elif not on and v.playing:
			v.stop()


func show_set(i: int) -> void:
	if i < _sets.size():
		_sets[i].transform = _stands(i)
		_sets[i].set_surface_override_material(1, _wood(Color(0.03, 0.03, 0.03)) if of.broken[i] else null)


static func _wood(c: Color, glow := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.55
	if glow:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


## The set (0.46 m wide) on its shelf, its middle at the origin, facing +Z. Surface 0: wood, cloth, knobs (vertex
## colours); 1: the lit dial.
static func mesh() -> ArrayMesh:
	if _mesh:
		return _mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wood := Color(0.30, 0.16, 0.075)
	for p: Array in [
			# The shelf and its two brackets.
			[Vector3(0, -0.175, -0.01), Vector3(0.62, 0.025, 0.30), Color(0.36, 0.27, 0.18)],
			[Vector3(-0.24, -0.25, -0.06), Vector3(0.025, 0.13, 0.20), Color(0.12, 0.12, 0.12)], [Vector3(0.24, -0.25, -0.06), Vector3(0.025, 0.13, 0.20), Color(0.12, 0.12, 0.12)],
			# The case, its lighter frame, the loudspeaker's cloth with three bars, the knobs.
			[Vector3(0, -0.015, 0), Vector3(0.46, 0.29, 0.18), wood], [Vector3(0, 0.138, 0.002), Vector3(0.48, 0.02, 0.20), wood * 1.35],
			[Vector3(0, -0.153, 0.002), Vector3(0.48, 0.016, 0.20), wood * 0.7],
			[Vector3(-0.105, 0.005, 0.092), Vector3(0.20, 0.23, 0.006), Color(0.62, 0.50, 0.30)],
			[Vector3(-0.155, 0.005, 0.097), Vector3(0.012, 0.23, 0.008), wood * 1.2], [Vector3(-0.105, 0.005, 0.097), Vector3(0.012, 0.23, 0.008), wood * 1.2], [Vector3(-0.055, 0.005, 0.097), Vector3(0.012, 0.23, 0.008), wood * 1.2],
			[Vector3(0.065, -0.085, 0.10), Vector3(0.042, 0.042, 0.03), Color(0.75, 0.66, 0.45)], [Vector3(0.175, -0.085, 0.10), Vector3(0.042, 0.042, 0.03), Color(0.75, 0.66, 0.45)],
			# A small cup of tea gone cold beside it, and the wire up the wall.
			[Vector3(0.275, -0.135, 0.06), Vector3(0.045, 0.06, 0.045), Color(0.55, 0.22, 0.07)], [Vector3(-0.19, 0.55, -0.15), Vector3(0.012, 0.85, 0.012), Color(0.08, 0.08, 0.08)]]:
		_box(st, p[0], p[1], p[2])
	# The dial's marks and its needle.
	for k in 7:
		_box(st, Vector3(0.045 + k * 0.025, 0.07 if k % 2 == 0 else 0.075, 0.096), Vector3(0.003, 0.028 if k % 2 == 0 else 0.016, 0.004), Color(0.25, 0.13, 0.05))
	_box(st, Vector3(0.138, 0.045, 0.097), Vector3(0.004, 0.09, 0.004), Color(0.75, 0.08, 0.04))
	var body := _wood(Color.WHITE)
	body.vertex_color_use_as_albedo = true
	body.vertex_color_is_srgb = true
	st.set_material(body)
	_mesh = st.commit()
	var dial := SurfaceTool.new()
	dial.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(dial, Vector3(0.12, 0.045, 0.092), Vector3(0.19, 0.105, 0.006), Color.WHITE)
	dial.set_material(_wood(Color(1.0, 0.56, 0.2), true))
	dial.commit(_mesh)
	return _mesh


static func _box(st: SurfaceTool, at: Vector3, size: Vector3, c: Color) -> void:
	var box := BoxMesh.new()
	box.size = size
	var a := box.get_mesh_arrays()
	st.set_color(c)
	for i: int in a[Mesh.ARRAY_INDEX] as PackedInt32Array:
		st.set_normal((a[Mesh.ARRAY_NORMAL] as PackedVector3Array)[i])
		st.add_vertex((a[Mesh.ARRAY_VERTEX] as PackedVector3Array)[i] + at)
