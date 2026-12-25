class_name HavenView
extends Node3D
## The guest houses seen from the street (Havens): both doors of each carved, and by the first a brass
## lantern lit day and night and a woven band, taken in when the house has had its guest.

const DOOR := Vector2(1.36, 2.45)
## The portal: how wide, how tall under its teeth, how far out from the wall.
const WIDE := 3.3
const HEAD := 3.4
const DEEP := 0.44
const LANTERN := Vector3(1.2, 2.2, -DEEP - 0.26)
const FAR := 170.0

static var _shared := {}
## By house: the node with the lantern and the band, the glare, the band.
var _marks: Array = []


static func material(lit: bool) -> ShaderMaterial:
	var key := "lit" if lit else "out"
	if not _shared.has(key):
		var m := ShaderMaterial.new()
		m.shader = load("res://scenes/maps/haven.gdshader")
		m.set_shader_parameter("door_tex", load("res://assets/textures/haven/door.png"))
		m.set_shader_parameter("band_tex", load("res://assets/textures/haven/band.png"))
		m.set_shader_parameter("noise_tex", MapKit.wear_noise())
		m.set_shader_parameter("lit", 1.0 if lit else 0.0)
		_shared[key] = m
	return _shared[key]


func build(h: Havens) -> void:
	name = "Havens"
	var door := door_mesh()
	var lantern := lantern_mesh()
	var band := band_mesh()
	var halo := NightLight.halo_mesh(1.7, Vector3(0.01, 0.01, 0.01))
	for i in h.houses.size():
		for d in 2:
			var leaf := _piece(door, material(false), self)
			leaf.transform = _on_the_wall(h.houses[i][d])
		var mark := Node3D.new()
		mark.transform = _on_the_wall(h.houses[i][0])
		add_child(mark)
		var lamp := _piece(lantern, material(true), mark)
		var cloth := _piece(band, material(true), mark)
		var glare := _piece(halo, null, mark)
		glare.position = LANTERN
		_marks.append([lamp, cloth, glare])


static func _on_the_wall(door: Array) -> Transform3D:
	var at: Vector2 = door[0]
	var out: Vector2 = door[1]
	return Transform3D(Basis(Vector3.UP, atan2(-out.x, -out.y)), Vector3(at.x, 0.0, at.y))


static func _piece(mesh: Mesh, mat: Material, parent: Node) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = FAR
	parent.add_child(mi)
	return mi


## The house's lantern lit and its band out, or not.
func show_open(i: int, open: bool) -> void:
	if i >= _marks.size():
		return
	(_marks[i][0] as MeshInstance3D).material_override = material(open)
	(_marks[i][1] as MeshInstance3D).visible = open
	(_marks[i][2] as MeshInstance3D).visible = open


static func box(st: SurfaceTool, mid: Vector3, size: Vector3, colour: Color) -> void:
	var b := BoxMesh.new()
	b.size = size
	var arrays := b.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i: int in arrays[Mesh.ARRAY_INDEX] as PackedInt32Array:
		st.set_color(colour)
		st.set_uv(Vector2.ZERO)
		st.set_normal(normals[i])
		st.add_vertex(verts[i] + mid)


## A flat piece facing `normal`, its picture laid once over it from `uv` (`a` top left as one looks at
## it, `b` top right, `c` bottom right, `d` bottom left).
static func sheet(st: SurfaceTool, corners: Array, normal: Vector3, colour: Color, uv := Rect2(0, 0, 1, 1)) -> void:
	var uvs := [uv.position, Vector2(uv.end.x, uv.position.y), uv.end, Vector2(uv.position.x, uv.end.y)]
	for i: int in [0, 1, 2, 0, 2, 3]:
		st.set_color(colour)
		st.set_uv(uvs[i])
		st.set_normal(normal)
		st.add_vertex(corners[i])


static func begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


## The door in its portal: a pier of plaster built out from the wall, the desert's stepped battlements
## along its head, the row of cut triangles over the lintel, a stone step. It stands before whatever
## the wall has there (a shop's shutter, its sign), so that the house is known from down the street.
## Origin on the ground at the wall, facing -z.
static func door_mesh() -> ArrayMesh:
	var st := begin()
	var w := DOOR.x * 0.5
	var h := DOOR.y
	var plaster := Color(0.7, 0.55, 0.38, 0.6)
	var stone := Color(0.6, 0.5, 0.37, 0.6)
	var white := Color(0.84, 0.77, 0.64, 0.6)
	var d := DEEP
	# (As one looks at it from outside, its left is at +x.)
	sheet(st, [Vector3(w, h, -d - 0.02), Vector3(-w, h, -d - 0.02), Vector3(-w, 0.08, -d - 0.02), Vector3(w, 0.08, -d - 0.02)], Vector3.FORWARD, Color(1, 1, 1, 1))
	box(st, Vector3(0, HEAD * 0.5, -d * 0.5), Vector3(WIDE, HEAD, d), plaster)
	for side: float in [-1.0, 1.0]:
		box(st, Vector3(side * (w + 0.09), h * 0.5, -d - 0.05), Vector3(0.18, h, 0.1), stone)
	box(st, Vector3(0, h + 0.1, -d - 0.06), Vector3(DOOR.x + 0.5, 0.2, 0.12), stone.lightened(0.08))
	box(st, Vector3(0, 0.04, -d - 0.2), Vector3(DOOR.x + 0.5, 0.08, 0.4), stone.darkened(0.1))
	# The band of triangles, white on the plaster, between two lines.
	for y: float in [h + 0.36, h + 0.68]:
		box(st, Vector3(0, y, -d - 0.008), Vector3(WIDE - 0.24, 0.035, 0.016), white)
	const TEETH := 13
	var step := (WIDE - 0.3) / TEETH
	for k in TEETH:
		var x := -(WIDE - 0.3) * 0.5 + step * (k + 0.5)
		for c: Vector3 in [Vector3(x + step * 0.42, h + 0.42, -d - 0.012), Vector3(x, h + 0.63, -d - 0.012), Vector3(x - step * 0.42, h + 0.42, -d - 0.012)]:
			st.set_color(white)
			st.set_uv(Vector2.ZERO)
			st.set_normal(Vector3.FORWARD)
			st.add_vertex(c)
	# Its head: stepped teeth, a taller one over each end.
	const MERLONS := 7
	var each := WIDE / MERLONS
	for k in MERLONS:
		var x := -WIDE * 0.5 + each * (k + 0.5)
		var tall := 1.45 if k == 0 or k == MERLONS - 1 else 1.0
		for r in 3:
			box(st, Vector3(x, HEAD + (0.06 + 0.12 * r) * tall, -d * 0.5), Vector3(each * (0.92 - 0.3 * r), 0.12 * tall, d), white if r == 2 else plaster.lightened(0.05))
	return st.commit()


## The lantern on its bracket: brass, eight-sided, wide at the shoulder.
static func lantern_mesh() -> ArrayMesh:
	var st := begin()
	var brass := Color(0.62, 0.44, 0.18, 0.5)
	var iron := Color(0.12, 0.1, 0.09, 0.5)
	box(st, Vector3(LANTERN.x, LANTERN.y + 0.42, -DEEP - 0.13), Vector3(0.035, 0.035, 0.34), iron)
	box(st, Vector3(LANTERN.x, LANTERN.y + 0.34, LANTERN.z), Vector3(0.02, 0.16, 0.02), iron)
	# [height, radius] up its side; the glass between its shoulder and its foot.
	turned(st, LANTERN, 8, [[-0.24, 0.03], [-0.2, 0.09], [-0.165, 0.13]], brass)
	turned(st, LANTERN, 8, [[-0.165, 0.115], [0.0, 0.155], [0.12, 0.115]], Color(1.0, 0.8, 0.45, 0.25))
	turned(st, LANTERN, 8, [[0.12, 0.14], [0.155, 0.11], [0.2, 0.05], [0.27, 0.02], [0.3, 0.0]], brass)
	for k in 8:
		var a := TAU * k / 8.0
		var out := Vector3(cos(a), 0, sin(a))
		box(st, LANTERN + out * 0.142 + Vector3(0, -0.02, 0), Vector3(0.014, 0.29, 0.014), brass)
	return st.commit()


## A shape turned on a wheel: rings of `sides` at [height, radius], from the foot up.
static func turned(st: SurfaceTool, at: Vector3, sides: int, rings: Array, colour: Color, smooth := false) -> void:
	for r in rings.size() - 1:
		var y0: float = rings[r][0]
		var r0: float = rings[r][1]
		var y1: float = rings[r + 1][0]
		var r1: float = rings[r + 1][1]
		for k in sides:
			var a0 := TAU * k / sides
			var a1 := TAU * (k + 1) / sides
			var am := (a0 + a1) * 0.5
			var rise := Vector2(y1 - y0, r0 - r1).normalized()
			var at_angle := func(a: float) -> Vector3: return Vector3(cos(a) * rise.x, rise.y, sin(a) * rise.x)
			var quad := [Vector3(cos(a0) * r0, y0, sin(a0) * r0), Vector3(cos(a1) * r0, y0, sin(a1) * r0),
				Vector3(cos(a1) * r1, y1, sin(a1) * r1), Vector3(cos(a0) * r1, y1, sin(a0) * r1)]
			var angles := [a0, a1, a1, a0]
			for i: int in [0, 1, 2, 0, 2, 3]:
				st.set_color(colour)
				st.set_uv(Vector2.ZERO)
				st.set_normal(at_angle.call(angles[i] if smooth else am))
				st.add_vertex(at + (quad[i] as Vector3))


## The woven band on its rod, on the door's other side.
static func band_mesh() -> ArrayMesh:
	var st := begin()
	var x := -LANTERN.x
	var z := -DEEP - 0.04
	box(st, Vector3(x, 2.42, z + 0.01), Vector3(0.62, 0.035, 0.035), Color(0.3, 0.19, 0.1, 0.5))
	const ROWS := 6
	for r in ROWS:
		var y0 := 2.4 - 1.7 * r / ROWS
		var y1 := 2.4 - 1.7 * (r + 1) / ROWS
		sheet(st, [Vector3(x + 0.21, y0, z), Vector3(x - 0.21, y0, z), Vector3(x - 0.21, y1, z), Vector3(x + 0.21, y1, z)],
			Vector3.FORWARD, Color(1, 1, 1, 0.75), Rect2(0, float(r) / ROWS, 1, 1.0 / ROWS))
	return st.commit()
