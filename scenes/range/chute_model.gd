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


static func build() -> Node3D:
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
	var canopy := MeshInstance3D.new()
	canopy.mesh = _canopy_mesh()
	canopy.material_override = _cloth
	root.add_child(canopy)
	var lines := MeshInstance3D.new()
	lines.mesh = _line_mesh()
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


static func _canopy_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var along := 8
	for c in CELLS:
		var col: Color = COLOURS[c % 2]
		var u0 := -1.0 + 2.0 * c / CELLS
		var u1 := -1.0 + 2.0 * (c + 1) / CELLS
		for k in along:
			var v0 := float(k) / along
			var v1 := float(k + 1) / along
			for top in [true, false]:
				var shade := col if top else col.darkened(0.25)
				_quad(st, point(u0, v0, top), point(u1, v0, top), point(u1, v1, top), point(u0, v1, top), shade)
		# The cell's open mouth along the front edge.
		_quad(st, point(u0, 0.02, true), point(u1, 0.02, true), point(u1, 0.0, false), point(u0, 0.0, false), Color(0.08, 0.08, 0.07))
	# The ribs at the cells' sides (the outermost two close the tips).
	for c in CELLS + 1:
		var u := -1.0 + 2.0 * c / CELLS
		for k in along:
			var v0 := float(k) / along
			var v1 := float(k + 1) / along
			_quad(st, point(u, v0, true), point(u, v1, true), point(u, v1, false), point(u, v0, false), (COLOURS[0] as Color).darkened(0.35))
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
