class_name CarModel
extends RefCounted
## The drivable car's look (our own, built in code): a sedan 4.6 m long, nose to -Z, made from its
## side profile drawn out across its width: the body (bumper, hood, belt line, trunk) in paint, the
## cabin narrower above it in dark glass under a painted roof, round wheels with silver rims,
## headlights and tail lights that glow, a black grille and the mirrors.

## The body's side profile (z, y), round its edge: front bumper, hood, windscreen's foot, the belt
## line along the doors, the rear window's foot, the trunk, the rear bumper.
const BODY := [Vector2(-2.28, 0.3), Vector2(-2.3, 0.62), Vector2(-2.12, 0.8), Vector2(-0.86, 0.92),
	Vector2(1.42, 0.96), Vector2(2.18, 0.9), Vector2(2.3, 0.62), Vector2(2.28, 0.3)]
## The cabin's profile above the belt line: the windscreen raked back, the roof, the rear window.
const CABIN := [Vector2(-0.86, 0.92), Vector2(-0.22, 1.42), Vector2(0.78, 1.43), Vector2(1.42, 0.96)]
const WHEEL_Z := 1.42
const WHEEL_R := 0.33


static var _parked: ArrayMesh
## The same car as one mesh for the parked rows (a MultiMesh each): its paint is white, taken from
## each instance's colour instead (the body's material uses it; glass, tyres, lights do not).
static func parked_mesh() -> ArrayMesh:
	if _parked:
		return _parked
	var holder := Node3D.new()
	var root := build(holder, Color.WHITE)
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi.material_override as StandardMaterial3D
		if m and m.albedo_color == Color.WHITE and m.metallic < 0.5:
			if not m.has_meta("paint"):
				m.vertex_color_use_as_albedo = true
				m.set_meta("paint", true)
	_parked = MapKit.merge_nodes(holder)
	holder.free()
	return _parked


static func build(parent: Node3D, paint: Color) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = paint
	body_mat.metallic = 0.45
	body_mat.roughness = 0.32
	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.07, 0.09, 0.11)
	glass_mat.metallic = 0.8
	glass_mat.roughness = 0.08
	var dark_mat := StandardMaterial3D.new()
	dark_mat.albedo_color = Color(0.05, 0.05, 0.05)
	dark_mat.roughness = 0.85
	var chrome := StandardMaterial3D.new()
	chrome.albedo_color = Color(0.75, 0.76, 0.78)
	chrome.metallic = 0.9
	chrome.roughness = 0.25
	_add(root, _extrude(PackedVector2Array(BODY), 0.9, -0.9), body_mat)
	# The cabin, a little in from the sides (the body is wider at the doors than at the windows).
	var cab := PackedVector2Array(CABIN)
	cab.append(Vector2(1.2, 0.92))
	cab.append(Vector2(-0.7, 0.92))
	_add(root, _extrude(cab, 0.78, -0.78), glass_mat)
	# The roof over it in paint, and the pillars between the glass.
	_add(root, _box(Vector3(-0.74, 1.41, -0.2), Vector3(0.74, 1.45, 0.76)), body_mat)
	for x: float in [-0.77, 0.77]:
		_add(root, _box(Vector3(x - 0.02, 0.92, 0.2), Vector3(x + 0.02, 1.42, 0.3)), body_mat)
	# The grille, the lights, the mirrors.
	_add(root, _box(Vector3(-0.5, 0.42, -2.31), Vector3(0.5, 0.6, -2.26)), dark_mat)
	var head := StandardMaterial3D.new()
	head.albedo_color = Color(1.0, 0.97, 0.88)
	head.emission_enabled = true
	head.emission = Color(1.0, 0.95, 0.8)
	head.emission_energy_multiplier = 0.6
	var tail := StandardMaterial3D.new()
	tail.albedo_color = Color(0.6, 0.04, 0.03)
	tail.emission_enabled = true
	tail.emission = Color(0.8, 0.05, 0.03)
	tail.emission_energy_multiplier = 0.5
	for x: float in [-0.66, 0.66]:
		_add(root, _box(Vector3(x - 0.18, 0.58, -2.29), Vector3(x + 0.18, 0.7, -2.2)), head)
		_add(root, _box(Vector3(x - 0.2, 0.62, 2.22), Vector3(x + 0.2, 0.74, 2.31)), tail)
		_add(root, _box(Vector3(x * 1.42 - 0.06, 0.98, -0.82), Vector3(x * 1.42 + 0.06, 1.06, -0.7)), body_mat)
	# The wheels: tyres and rims, standing a little out of the body.
	var tyre := CylinderMesh.new()
	tyre.top_radius = WHEEL_R
	tyre.bottom_radius = WHEEL_R
	tyre.height = 0.24
	tyre.radial_segments = 18
	var rim := CylinderMesh.new()
	rim.top_radius = WHEEL_R * 0.6
	rim.bottom_radius = WHEEL_R * 0.6
	rim.height = 0.25
	rim.radial_segments = 12
	for z: float in [-WHEEL_Z, WHEEL_Z]:
		for x: float in [-0.84, 0.84]:
			for pair: Array in [[tyre, dark_mat], [rim, chrome]]:
				var w := MeshInstance3D.new()
				w.mesh = pair[0]
				w.material_override = pair[1]
				w.position = Vector3(x, WHEEL_R, z)
				w.rotation.z = PI * 0.5
				root.add_child(w)
	return root


static func _add(root: Node3D, mesh: Mesh, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = mesh.get_meta("at", Vector3.ZERO)
	root.add_child(mi)


## A profile (z, y), round its edge, drawn out from x = `right` to x = `left`, flat shaded.
static func _extrude(profile: PackedVector2Array, right: float, left: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var p := profile.duplicate()
	if Geometry2D.is_polygon_clockwise(p):
		p.reverse()
	var tris := Geometry2D.triangulate_polygon(p)
	for k in range(0, tris.size(), 3):
		var a := p[tris[k]]
		var b := p[tris[k + 1]]
		var c := p[tris[k + 2]]
		# The right side faces +X, the left -X (Godot's front faces wind clockwise).
		for v: Vector2 in [a, b, c]:
			st.add_vertex(Vector3(right, v.y, v.x))
		for v: Vector2 in [a, c, b]:
			st.add_vertex(Vector3(left, v.y, v.x))
	for i in p.size():
		var a := p[i]
		var b := p[(i + 1) % p.size()]
		var a0 := Vector3(left, a.y, a.x)
		var a1 := Vector3(right, a.y, a.x)
		var b0 := Vector3(left, b.y, b.x)
		var b1 := Vector3(right, b.y, b.x)
		for v: Vector3 in [a0, b0, b1, a0, b1, a1]:
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()


static func _box(lo: Vector3, hi: Vector3) -> BoxMesh:
	var bm := BoxMesh.new()
	bm.size = hi - lo
	return _offset_box(bm, (lo + hi) * 0.5)


## A box mesh with its middle at `at` (BoxMesh is centred on its origin).
static func _offset_box(bm: BoxMesh, at: Vector3) -> BoxMesh:
	bm.set_meta("at", at)
	return bm
