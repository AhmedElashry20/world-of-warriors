class_name ChuteModel
extends RefCounted
## A square parachute (a ram-air canopy, PUBG's): CELLS cells across an arched span, an aerofoil
## section thicker near the front, their mouths open (dark) along the front edge, two colours
## by turns, and the lines fanning down from under it to the shoulders. Our own, built in code.
## Nose of the canopy to -Z (the way the body faces); its lowest edge about 4 m over the feet.

const CELLS := 9
const SPAN := 7.4
const CHORD := 2.7
const THICK := 0.42
## The arch: the span bent over a circle of this radius (the tips lower than the middle).
const ARCH := 6.0
const HEIGHT := 5.6
const COLOURS := [Color(0.42, 0.45, 0.3), Color(0.74, 0.66, 0.46)]
## Where the lines meet: the risers on each shoulder (feet at 0).
const RISERS := [Vector3(-0.22, 1.55, 0.05), Vector3(0.22, 1.55, 0.05)]

static var _cloth: StandardMaterial3D
static var _lines: StandardMaterial3D
## The canopy's meshes by paint and kind ("paint|hi" billowing, "paint|lo" plain): a paint is
## only its cells' vertex colours, so every paint shares the one material (no new shader).
static var _canopies := {}
static var _cords: ArrayMesh


## Only the soft upper panels move. The seams and every suspension point
## stay on the original arch, even while the player banks the whole wing.
class Fabric extends MeshInstance3D:
	var phase := 0.0

	func _ready() -> void:
		phase = fmod(float(get_instance_id() % 997) * 0.37, TAU)

	func _process(dt: float) -> void:
		if not is_visible_in_tree():
			return
		phase = fmod(phase + dt * TAU, TAU * 10.0)
		set_blend_shape_value(0, 0.5 + 0.32 * sin(phase * 1.3) + 0.18 * sin(phase * 2.7))


## The colour of cell `c` (across), `k` of `along` back from the front edge: the two colours by
## turns, or a city's four laid in its own figure, the same on both sides of the middle.
static func cell_colour(cols: Array, c: int, k: int, along: int) -> Color:
	if cols.size() < 5:
		return cols[c % 2]
	var lay: Array = cols[4]
	var out := absi(c - CELLS / 2)
	var seq := String(lay[1])
	var i := 0
	match String(lay[0]):
		"chevron":
			i = k + out * int(lay[2])
		"diamond":
			i = int(absf(k - (along - 1) * 0.5)) + out
		"check":
			i = (k / 2 + out) % 2 * 2 + (k % 2)
		"arcade":
			i = 0 if k == 0 else (1 + out % 2 + (2 if k > along / 2 else 0))
	return cols[int(seq[i % seq.length()])]


## The two colours of paint `paint` (Outfits.CHUTES), the issued pair for "default".
static func colours(paint: String) -> Array:
	var st: Array = Outfits.CHUTES.get(paint, [])
	if st.size() < 4:
		return COLOURS
	# (A city's canopy, CityLooks: all four, and how they are laid over it.)
	var city := CityLooks.city_of(paint)
	if city != "":
		var out: Array = st.map(func(h: String) -> Color: return Color(h))
		out.append(CityLooks.CHUTE_LAY[city])
		return out
	return [Color(String(st[0])), Color(String(st[st.size() - 1]))]


static func _mesh(paint: String, hi: bool) -> ArrayMesh:
	if not Outfits.CHUTES.has(paint):
		paint = "default"
	var key := "%s|%s" % [paint, "hi" if hi else "lo"]
	if not _canopies.has(key):
		_canopies[key] = _billowing_mesh(colours(paint)) if hi else _canopy_mesh(0.0, colours(paint))
	return _canopies[key]


## Paints a canopy that build() made: its cells' colours (the lines stay).
static func repaint(root: Node3D, paint: String) -> void:
	if root == null or root.get_child_count() == 0:
		return
	var canopy := root.get_child(0) as MeshInstance3D
	if canopy == null or String(root.get_meta("paint", "default")) == paint:
		return
	canopy.mesh = _mesh(paint, canopy is Fabric)
	root.set_meta("paint", paint)


static func build(paint := "default") -> Node3D:
	if _cloth == null:
		_cloth = StandardMaterial3D.new()
		_cloth.vertex_color_use_as_albedo = true
		_cloth.vertex_color_is_srgb = true
		_cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
		_cloth.roughness = 0.85
		_lines = StandardMaterial3D.new()
		_lines.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_lines.albedo_color = Color(0.12, 0.12, 0.1)
	var root := Node3D.new()
	var canopy: MeshInstance3D
	if Settings.graphics >= Quality.HIGH:
		if _cords == null:
			_cords = _line_mesh()
		canopy = Fabric.new()
		canopy.mesh = _mesh(paint, true)
	else:
		canopy = MeshInstance3D.new()
		canopy.mesh = _mesh(paint, false)
	canopy.material_override = _cloth
	root.set_meta("paint", paint if Outfits.CHUTES.has(paint) else "default")
	root.add_child(canopy)
	var lines := MeshInstance3D.new()
	lines.mesh = _cords if canopy is Fabric else _line_mesh()
	lines.material_override = _lines
	lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(lines)
	return root


## A point of the canopy: `u` across the span (-1..1), `v` along the chord (0 front .. 1 back),
## on the top skin (`top`) or the bottom one.
static func point(u: float, v: float, top: bool) -> Vector3:
	var a := u * (SPAN * 0.5) / ARCH
	var up := Vector3(sin(a), cos(a), 0.0)
	var base := Vector3(sin(a) * ARCH, cos(a) * ARCH - ARCH + HEIGHT, 0.0)
	# An aerofoil: thickest a quarter of the way back, thinning to the trailing edge.
	var t := THICK * (pow(v, 0.35) * pow(1.0 - v, 1.2) * 2.6) if top else 0.0
	return base + up * t + Vector3(0, 0, -CHORD * 0.5 + v * CHORD)


## Build both poses once for the entire drop. Only the blend weight is per rider.
static func _billowing_mesh(cols: Array = COLOURS) -> ArrayMesh:
	var base := _canopy_mesh(0.085, cols).surface_get_arrays(0)
	var full := _canopy_mesh(0.125, cols).surface_get_arrays(0)
	var shape := []
	shape.resize(Mesh.ARRAY_MAX)
	shape[Mesh.ARRAY_VERTEX] = full[Mesh.ARRAY_VERTEX]
	shape[Mesh.ARRAY_NORMAL] = full[Mesh.ARRAY_NORMAL]
	var mesh := ArrayMesh.new()
	mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	mesh.add_blend_shape("Pressure")
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, base, [shape])
	return mesh


static func _canopy_mesh(crown := 0.0, cols: Array = COLOURS) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var along := 8
	for c in CELLS:
		var u0 := -1.0 + 2.0 * c / CELLS
		var u1 := -1.0 + 2.0 * (c + 1) / CELLS
		for k in along:
			var v0 := float(k) / along
			var v1 := float(k + 1) / along
			var col := cell_colour(cols, c, k, along)
			for top in [true, false]:
				var shade := col if top else col.darkened(0.25)
				if top and crown > 0.0:
					st.set_smooth_group(c + 1)
					var mid := (u0 + u1) * 0.5
					var axis := Vector3(sin(mid * SPAN / (2.0 * ARCH)), cos(mid * SPAN / (2.0 * ARCH)), 0.0)
					var a := point(mid, v0, true) + axis * crown * sin(PI * v0)
					var b := point(mid, v1, true) + axis * crown * sin(PI * v1)
					_quad(st, point(u0, v0, true), a, b, point(u0, v1, true), shade)
					_quad(st, a, point(u1, v0, true), point(u1, v1, true), b, shade)
					st.set_smooth_group(0)
					continue
				_quad(st, point(u0, v0, top), point(u1, v0, top), point(u1, v1, top), point(u0, v1, top), shade)
		# The cell's open mouth along the front edge.
		_quad(st, point(u0, 0.02, true), point(u1, 0.02, true), point(u1, 0.0, false), point(u0, 0.0, false), Color(0.08, 0.08, 0.07))
	# The ribs at the cells' sides (the outermost two close the tips).
	for c in CELLS + 1:
		var u := -1.0 + 2.0 * c / CELLS
		for k in along:
			var v0 := float(k) / along
			var v1 := float(k + 1) / along
			_quad(st, point(u, v0, true), point(u, v1, true), point(u, v1, false), point(u, v0, false), (cols[0] as Color).darkened(0.35))
	st.generate_normals()
	return st.commit()


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	for p: Vector3 in [a, b, c, a, c, d]:
		st.set_color(col)
		st.add_vertex(p)


## The lines: from each rib's underside, a front and a rear one, to the riser on its side.
static func _line_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_LINES)
	for c in CELLS + 1:
		var u := -1.0 + 2.0 * c / CELLS
		var riser: Vector3 = RISERS[0] if u < 0.0 else RISERS[1]
		for v in [0.1, 0.45, 0.85]:
			st.add_vertex(point(u, v, false))
			st.add_vertex(riser)
	return st.commit()
