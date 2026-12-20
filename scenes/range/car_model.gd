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


## A pickup, 5.2 m long: the side profile of its nose and the cab's lower half (the bed behind is
## open, its sides and tailgate boxes, see build_pickup), and the cab's glass above.
const PICKUP_NOSE := [Vector2(-2.58, 0.36), Vector2(-2.6, 0.75), Vector2(-2.38, 0.98), Vector2(-1.15, 1.08),
	Vector2(0.15, 1.08), Vector2(0.15, 0.36)]
const PICKUP_CAB := [Vector2(-1.15, 1.08), Vector2(-0.62, 1.68), Vector2(0.05, 1.7), Vector2(0.15, 1.08)]
const PICKUP_WHEEL_Z := [-1.62, 1.55]
const PICKUP_WHEEL_R := 0.38


static var _parked: ArrayMesh
static var _parked_pickup: ArrayMesh
## The pickup as one mesh for the parked rows, painted by each instance's colour.
static func parked_pickup_mesh() -> ArrayMesh:
	if _parked_pickup:
		return _parked_pickup
	var holder := Node3D.new()
	var root := build_pickup(holder, Color.WHITE)
	_paint_by_instance(root)
	_parked_pickup = MapKit.merge_nodes(holder)
	holder.free()
	return _parked_pickup


static func _paint_by_instance(root: Node3D) -> void:
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi.material_override as StandardMaterial3D
		if m and m.albedo_color == Color.WHITE and m.metallic < 0.5:
			m.vertex_color_use_as_albedo = true


## A pickup truck (our own, as the sedan): nose and cab in paint, dark glass, an open bed with a
## floor and sides, big tyres, lights.
static func build_pickup(parent: Node3D, paint: Color) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = paint
	body_mat.metallic = 0.35
	body_mat.roughness = 0.4
	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.07, 0.09, 0.11)
	glass_mat.metallic = 0.8
	glass_mat.roughness = 0.08
	var dark_mat := StandardMaterial3D.new()
	dark_mat.albedo_color = Color(0.05, 0.05, 0.05)
	dark_mat.roughness = 0.85
	var chrome := StandardMaterial3D.new()
	chrome.albedo_color = Color(0.7, 0.71, 0.73)
	chrome.metallic = 0.9
	chrome.roughness = 0.25
	# The nose and the cab's lower half, full width; the bed's two sides and its tailgate.
	# The nose and the cab's lower half, lofted as the sedan's body (see build), with arches over
	# the front wheels; the rear wheels sit under the bed's boxes.
	var nose := []
	for sec: Array in _sections(PICKUP_NOSE, 0.95, 0.36, [PICKUP_WHEEL_Z[0]], PICKUP_WHEEL_R, 0.93):
		nose.append(sec)
	_add(root, _loft(nose, 5.5), body_mat)
	_add(root, _well(PICKUP_WHEEL_Z[0], PICKUP_WHEEL_R, PICKUP_WHEEL_R + 0.07, 0.86), dark_mat)
	for x: float in [-0.95, 0.83]:
		_add(root, _box(Vector3(x, 0.5, 0.15), Vector3(x + 0.12, 1.12, 2.58)), body_mat)
	_add(root, _box(Vector3(-0.95, 0.5, 2.48), Vector3(0.95, 1.1, 2.6)), body_mat)
	_add(root, _box(Vector3(-0.95, 0.36, 0.15), Vector3(0.95, 0.56, 2.6)), dark_mat)
	# The cab's glass, a little in from the sides, under a painted roof.
	_add(root, _loft(_sections(PICKUP_CAB, 0.86, 1.06, [], 0.0, 0.85), 2.6), glass_mat)
	var proof := []
	for sec: Array in _sections(PICKUP_CAB, 0.86, 1.06, [], 0.0, 0.85):
		if sec[0] > -0.6 and sec[0] < 0.1:
			proof.append([sec[0], sec[2] - 0.1, sec[2] + 0.014, sec[4] + 0.012, sec[4] * 0.97 + 0.01])
	_add(root, _loft(proof, 2.6), body_mat)
	_add(root, _box(Vector3(-0.55, 0.5, -2.62), Vector3(0.55, 0.72, -2.57)), dark_mat)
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
	for x: float in [-0.62, 0.62]:
		_add(root, _box(Vector3(x - 0.16, 0.74, -2.58), Vector3(x + 0.16, 0.88, -2.5)), head)
		_add(root, _box(Vector3(x * 1.2 - 0.06, 0.8, 2.6), Vector3(x * 1.2 + 0.06, 1.05, 2.64)), tail)
	for z: float in PICKUP_WHEEL_Z:
		for x: float in [-0.9, 0.9]:
			_wheel(root, Vector3(x, PICKUP_WHEEL_R, z), PICKUP_WHEEL_R, 0.27, signf(x), dark_mat, chrome)
	return root
## The same car as one mesh for the parked rows (a MultiMesh each): its paint is white, taken from
## each instance's colour instead (the body's material uses it; glass, tyres, lights do not).
static func parked_mesh() -> ArrayMesh:
	if _parked:
		return _parked
	var holder := Node3D.new()
	var root := build(holder, Color.WHITE)
	_paint_by_instance(root)
	_parked = MapKit.merge_nodes(holder)
	holder.free()
	return _parked


## `clear_glass`: tinted glass one sees the people inside through (the cars that are driven; the
## parked ones, always empty, keep the dark glass, drawn without transparency).
static func build(parent: Node3D, paint: Color, clear_glass := false) -> Node3D:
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
	if clear_glass:
		glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glass_mat.albedo_color = Color(0.1, 0.13, 0.15, 0.38)
		glass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var dark_mat := StandardMaterial3D.new()
	dark_mat.albedo_color = Color(0.05, 0.05, 0.05)
	dark_mat.roughness = 0.85
	var chrome := StandardMaterial3D.new()
	chrome.albedo_color = Color(0.75, 0.76, 0.78)
	chrome.metallic = 0.9
	chrome.roughness = 0.25
	# The body and the cabin are lofted through rounded cross-sections along the car (they were
	# the side profile drawn straight across, flat sided: "boxes, not natural", the owner
	# 2026-10-30): rounded in plan at the bumpers, the sides curving in towards the top, the
	# body lifted over the wheels as arches.
	_add(root, _loft(_sections(BODY, 0.9, 0.28, [-WHEEL_Z, WHEEL_Z], WHEEL_R, 0.92), 5.0), body_mat)
	# Dark wheel wells inside the arches.
	for z: float in [-WHEEL_Z, WHEEL_Z]:
		_add(root, _well(z, WHEEL_R, WHEEL_R + 0.06, 0.82), dark_mat)
	# The glasshouse, narrower than the body (tumblehome), and the roof over it in paint.
	_add(root, _loft(_sections(CABIN, 0.8, 0.9, [], 0.0, 0.83), 2.6), glass_mat)
	var roof := []
	for sec: Array in _sections(CABIN, 0.8, 0.9, [], 0.0, 0.83):
		if sec[0] > -0.2 and sec[0] < 0.8:
			roof.append([sec[0], sec[2] - 0.09, sec[2] + 0.012, sec[4] + 0.012, sec[4] * 0.97 + 0.01])
	_add(root, _loft(roof, 2.6), body_mat)
	# The B pillars between the doors' windows.
	for x: float in [-1.0, 1.0]:
		_add(root, _box(Vector3(x * 0.71 - 0.03, 0.92, 0.2), Vector3(x * 0.71 + 0.03, 1.42, 0.3)), body_mat)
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
	# (Set in from the corners, which are rounded now: on the corners they stood out in the air.)
	for x: float in [-0.56, 0.56]:
		_add(root, _box(Vector3(x - 0.16, 0.6, -2.28), Vector3(x + 0.16, 0.71, -2.21)), head)
		_add(root, _box(Vector3(x - 0.18, 0.64, 2.21), Vector3(x + 0.18, 0.75, 2.285)), tail)
		_add(root, _box(Vector3(x * 1.55 - 0.06, 0.98, -0.8), Vector3(x * 1.55 + 0.06, 1.06, -0.7)), body_mat)
	# The wheels: tyres and rims, standing a little out of the body.
	for z: float in [-WHEEL_Z, WHEEL_Z]:
		for x: float in [-0.84, 0.84]:
			_wheel(root, Vector3(x, WHEEL_R, z), WHEEL_R, 0.22, signf(x), dark_mat, chrome)
	return root


## Cross-sections for _loft from a side profile (z, y round its edge, as BODY): every 8 cm along
## the car, [z, bottom, top, half width at the bottom, half width at the top]. The top is the
## profile's upper edge at that z; the bottom is `floor`, lifted into an arch over each of
## `wheels` (z) of radius `wheel_r`; the half width `half` narrows in plan towards both ends
## (rounded bumpers) and by `tuck` towards the top (the sides curve in, as cars' do).
static func _sections(profile: Array, half: float, floor: float, wheels: Array, wheel_r: float, tuck: float) -> Array:
	var p := PackedVector2Array(profile)
	var z0 := INF
	var z1 := -INF
	for v: Vector2 in p:
		z0 = minf(z0, v.x)
		z1 = maxf(z1, v.x)
	var out := []
	var n := maxi(int((z1 - z0) / 0.08), 4)
	for i in n + 1:
		var z := lerpf(z0 + 0.004, z1 - 0.004, float(i) / n)
		var top := _profile_top(p, z)
		var bottom := floor
		for wz: float in wheels:
			var d := absf(z - wz)
			var r := wheel_r + 0.06
			if d < r:
				bottom = maxf(bottom, wheel_r + sqrt(r * r - d * d))
		# Rounded in plan over the last 40 cm at each end.
		var end := minf(z - z0, z1 - z)
		var k := 1.0 if end > 0.4 else sqrt(maxf(1.0 - pow((0.4 - end) / 0.46, 2.0), 0.0)) * 0.16 + 0.84
		var hw := half * k
		out.append([z, minf(bottom, top - 0.04), top, hw, hw * tuck])
	return out


## The highest y of the profile's edge at `z` (its outline crossed by a vertical line).
static func _profile_top(p: PackedVector2Array, z: float) -> float:
	var best := -INF
	for i in p.size():
		var a := p[i]
		var b := p[(i + 1) % p.size()]
		if (a.x - z) * (b.x - z) <= 0.0 and absf(b.x - a.x) > 0.0001:
			best = maxf(best, lerpf(a.y, b.y, (z - a.x) / (b.x - a.x)))
	return best if best > -INF else p[0].y


## A smooth-shaded body through `sections` ([z, bottom, top, half width low, half width high]):
## each a rounded rectangle (a superellipse of exponent `ex`), its ends closed.
static func _loft(sections: Array, ex: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var around := 24
	var rings := []
	for sec: Array in sections:
		var ring := PackedVector3Array()
		var cy := (float(sec[1]) + float(sec[2])) * 0.5
		var hh := (float(sec[2]) - float(sec[1])) * 0.5
		for j in around:
			var t := TAU * j / around
			var c := cos(t)
			var sn := sin(t)
			var sx := signf(c) * pow(absf(c), 2.0 / ex)
			var sy := signf(sn) * pow(absf(sn), 2.0 / ex)
			var y := cy + hh * sy
			var hw := lerpf(float(sec[3]), float(sec[4]), clampf((sy + 1.0) * 0.5, 0.0, 1.0))
			ring.append(Vector3(hw * sx, y, float(sec[0])))
		rings.append(ring)
	for i in rings.size() - 1:
		var a: PackedVector3Array = rings[i]
		var b: PackedVector3Array = rings[i + 1]
		for j in around:
			var j1 := (j + 1) % around
			for v: Vector3 in [a[j], b[j1], a[j1], a[j], b[j], b[j1]]:
				st.add_vertex(v)
	# The ends: fans to each ring's middle.
	for e: int in [0, rings.size() - 1]:
		var r: PackedVector3Array = rings[e]
		var mid := Vector3.ZERO
		for v in r:
			mid += v
		mid /= r.size()
		for j in around:
			var j1 := (j + 1) % around
			if e == 0:
				for v: Vector3 in [mid, r[j], r[j1]]:
					st.add_vertex(v)
			else:
				for v: Vector3 in [mid, r[j1], r[j]]:
					st.add_vertex(v)
	st.generate_normals()
	return st.commit()


## The dark half-drum of a wheel well, inside the arch at `z`, across the car's width.
static func _well(z: float, cy: float, r: float, half: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 12
	for i in segs:
		var a0 := PI * i / segs
		var a1 := PI * (i + 1) / segs
		var p0 := Vector2(cos(a0) * r, sin(a0) * r)
		var p1 := Vector2(cos(a1) * r, sin(a1) * r)
		var v := [Vector3(-half, cy + p0.y, z + p0.x), Vector3(-half, cy + p1.y, z + p1.x), Vector3(half, cy + p1.y, z + p1.x), Vector3(half, cy + p0.y, z + p0.x)]
		for k: int in [0, 2, 1, 0, 3, 2]:
			st.add_vertex(v[k])
	st.generate_normals()
	return st.commit()


## A wheel at `at` (its axle along x): a tyre with a rounded shoulder, a recessed silver rim with
## five spokes and a hub, on the `side` (+1 right, -1 left) facing out.
static func _wheel(root: Node3D, at: Vector3, r: float, width: float, side: float, rubber: Material, metal: Material) -> void:
	var tyre := CylinderMesh.new()
	tyre.top_radius = r * 0.94
	tyre.bottom_radius = r * 0.94
	tyre.height = width
	tyre.radial_segments = 28
	var shoulder := CylinderMesh.new()
	shoulder.top_radius = r
	shoulder.bottom_radius = r
	shoulder.height = width * 0.8
	shoulder.radial_segments = 28
	var rim := CylinderMesh.new()
	rim.top_radius = r * 0.62
	rim.bottom_radius = r * 0.62
	rim.height = 0.02
	rim.radial_segments = 24
	var hub := CylinderMesh.new()
	hub.top_radius = r * 0.16
	hub.bottom_radius = r * 0.2
	hub.height = 0.04
	hub.radial_segments = 12
	var face := at + Vector3(side * width * 0.5, 0, 0)
	for part: Array in [[tyre, rubber, at], [shoulder, rubber, at], [rim, metal, face - Vector3(side * 0.012, 0, 0)], [hub, metal, face]]:
		var w := MeshInstance3D.new()
		w.mesh = part[0]
		w.material_override = part[1]
		w.position = part[2]
		w.rotation.z = PI * 0.5
		root.add_child(w)
	# Five spokes from the hub to the rim's lip.
	for k in 5:
		var a := TAU * k / 5.0
		var spoke := BoxMesh.new()
		spoke.size = Vector3(0.03, r * 0.5, r * 0.11)
		var m := MeshInstance3D.new()
		m.mesh = spoke
		m.material_override = metal
		m.position = face + Vector3(-side * 0.004, cos(a) * r * 0.33, sin(a) * r * 0.33)
		m.rotation.x = -a
		root.add_child(m)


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
