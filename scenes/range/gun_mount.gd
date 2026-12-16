class_name GunMount
extends RefCounted
## The gun in a technical's bed, built from shapes: a post standing up from the bed to a turning
## head, and on it a heavy machine gun (a long barrel with its cooling fins and flash hider, the
## receiver, spade grips and the belt's ammunition box, as the DShK on the region's pickups) or a
## pod of rocket tubes (three by three). Nose to -Z, as the car's.

const METAL := Color(0.16, 0.17, 0.16)
const STEEL := Color(0.3, 0.31, 0.3)
const OLIVE := Color(0.27, 0.3, 0.2)


## Adds the gun to `car` with its head at `pivot` (in the car's space); returns the turning head.
## Drawn as one mesh for what does not turn (the post) and one for the head (built from about 20
## shapes, each a draw call and a shadow caster: 20 draw calls a technical, then 4 as one surface a
## material; 2 now, the parts' colours painted on their vertices, _merge_painted).
static var _joined := {}


static func build(car: Node3D, pivot: Vector3, rockets: bool) -> Node3D:
	var key := "%s|%s" % [pivot, rockets]
	if not _joined.has(key):
		var holder := Node3D.new()
		var head := _build_parts(holder, pivot, rockets)
		# (The post in the car's space; the head's parts in the head's, which turns.)
		head.get_parent().remove_child(head)
		_joined[key] = [_merge_painted(holder), _merge_painted(head)]
		holder.free()
		head.free()
	var post := MeshInstance3D.new()
	post.name = "GunPost"
	post.mesh = _joined[key][0]
	car.add_child(post)
	var turning := Node3D.new()
	turning.position = pivot
	car.add_child(turning)
	var gun := MeshInstance3D.new()
	gun.name = "Gun"
	gun.mesh = _joined[key][1]
	turning.add_child(gun)
	return turning


## The gun as separate shapes (joined by build): the post's under `car`, the rest under the head it
## returns.
static func _build_parts(car: Node3D, pivot: Vector3, rockets: bool) -> Node3D:
	var metal := _mat(METAL, 0.6, 0.45)
	var steel := _mat(STEEL, 0.75, 0.35)
	var olive := _mat(OLIVE, 0.1, 0.8)
	# The post, from the bed's floor to the head (does not turn).
	_part(car, _cyl(0.06, 0.06, pivot.y - 0.95), Vector3(pivot.x, (pivot.y + 0.95) * 0.5, pivot.z), steel)
	_part(car, _box(Vector3(0.5, 0.06, 0.5)), Vector3(pivot.x, 0.98, pivot.z), steel)
	var head := Node3D.new()
	head.position = pivot
	car.add_child(head)
	_part(head, _cyl(0.1, 0.1, 0.14), Vector3.ZERO, steel)
	if rockets:
		# A pod of nine tubes, olive, its open ends dark, on a cradle.
		_part(head, _box(Vector3(0.66, 0.6, 1.25)), Vector3(0.0, 0.28, -0.25), olive)
		for row in 3:
			for col in 3:
				var at := Vector3(-0.2 + col * 0.2, 0.08 + row * 0.2, -0.88)
				var tube := _part(head, _cyl(0.075, 0.075, 0.04), at, metal)
				tube.rotation.x = PI * 0.5
		_part(head, _box(Vector3(0.12, 0.3, 0.12)), Vector3(0.38, 0.2, 0.25), steel)
		return head
	# The heavy machine gun: barrel, fins, flash hider.
	var barrel := _part(head, _cyl(0.028, 0.028, 1.15), Vector3(0.0, 0.12, -0.85), metal)
	barrel.rotation.x = PI * 0.5
	for k in 7:
		var fin := _part(head, _cyl(0.055, 0.055, 0.025), Vector3(0.0, 0.12, -0.42 - k * 0.07), metal)
		fin.rotation.x = PI * 0.5
	var hider := _part(head, _cyl(0.05, 0.045, 0.14), Vector3(0.0, 0.12, -1.45), metal)
	hider.rotation.x = PI * 0.5
	# The receiver, its top cover, the rear sight and the spade grips.
	_part(head, _box(Vector3(0.16, 0.18, 0.62)), Vector3(0.0, 0.12, -0.02), metal)
	_part(head, _box(Vector3(0.17, 0.04, 0.5)), Vector3(0.0, 0.23, -0.02), steel)
	_part(head, _box(Vector3(0.03, 0.08, 0.03)), Vector3(0.0, 0.29, 0.18), steel)
	for side: float in [-1.0, 1.0]:
		_part(head, _cyl(0.022, 0.022, 0.16), Vector3(side * 0.09, 0.08, 0.36), steel)
	_part(head, _box(Vector3(0.22, 0.03, 0.04)), Vector3(0.0, 0.16, 0.36), steel)
	# The cradle under it and the belt's ammunition box on its left.
	_part(head, _box(Vector3(0.12, 0.1, 0.4)), Vector3(0.0, 0.0, -0.05), steel)
	_part(head, _box(Vector3(0.16, 0.24, 0.3)), Vector3(-0.2, 0.06, -0.08), olive)
	return head


static func _mat(col: Color, metallic: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metallic
	m.roughness = rough
	return m


static func _part(parent: Node3D, mesh: Mesh, at: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = at
	parent.add_child(mi)
	return mi


static func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


static func _cyl(top: float, bottom: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = 12
	return c


## The parts under `root` as one surface: each part's material's colour on its vertices, one
## material for them all (the gun's three paints were three draw calls and three shadow casters a
## technical: four technicals down Al-Batha drew 20 for their guns, Dec 16). Metal and the olive
## box share one metallic and roughness, between theirs.
static var _painted: StandardMaterial3D
static func _merge_painted(root: Node3D) -> ArrayMesh:
	if _painted == null:
		_painted = StandardMaterial3D.new()
		_painted.vertex_color_use_as_albedo = true
		# (The colours as the materials had them: in sRGB.)
		_painted.vertex_color_is_srgb = true
		_painted.metallic = 0.5
		_painted.roughness = 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		var xf := Transform3D.IDENTITY
		var n: Node = mi
		while n != root and n is Node3D:
			xf = (n as Node3D).transform * xf
			n = n.get_parent()
		var mat := mi.material_override as StandardMaterial3D
		var col := mat.albedo_color if mat else Color.WHITE
		for s in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var nr: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var order: PackedInt32Array = idx
			if order.is_empty():
				order.resize(v.size())
				for i in v.size():
					order[i] = i
			for i in order:
				st.set_color(col)
				st.set_normal((xf.basis * nr[i]).normalized())
				st.add_vertex(xf * v[i])
	st.index()
	var mesh := st.commit()
	mesh.surface_set_material(0, _painted)
	return mesh
