extends RefCounted
## What the hands hold besides weapons, drawn here from turned and bent shapes (nobody's models, no
## maker's marks): the fragmentation, smoke and stun grenades (each with its lever and its pin's
## ring apart, so that they can come off), a rolled bandage and the winding it leaves on the
## forearm, a medic's injector, a bottle of tablets. For Tools/godot/export_weapons.gd. Metres; a
## grenade stands on +Y; a thing in the fist lies along +Y.

const SIDES := 40

static var _looks := {}


static func look(name: String, colour: String, rough: float, metal := 0.0, alpha := 1.0, glow := "") -> StandardMaterial3D:
	if not _looks.has(name):
		var m := StandardMaterial3D.new()
		m.resource_name = "prop_" + name
		m.albedo_color = Color(colour, alpha)
		m.roughness = rough
		m.metallic = metal
		if alpha < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if glow != "":
			m.emission_enabled = true
			m.emission = Color(glow)
		_looks[name] = m
	return _looks[name]


static func _add(to: Node3D, mesh: Mesh, mat: Material, at := Transform3D.IDENTITY) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.transform = at
	to.add_child(mi)


## A shape turned about +Y: `line` its outline from the bottom up, (radius, height) each. An outline
## point given twice makes a sharp edge there. `sides` 6 makes a nut.
static func turned(line: Array, sides := SIDES, sharp_round := false) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in line.size() - 1:
		var a: Vector2 = line[i]
		var b: Vector2 = line[i + 1]
		if a.is_equal_approx(b):
			continue
		var before: Vector2 = line[i - 1] if i > 0 else a
		var after: Vector2 = line[i + 2] if i + 2 < line.size() else b
		var face := Vector2(b.y - a.y, a.x - b.x).normalized()
		var na := face if before.is_equal_approx(a) else (face + Vector2(a.y - before.y, before.x - a.x).normalized()).normalized()
		var nb := face if after.is_equal_approx(b) else (face + Vector2(after.y - b.y, b.x - after.x).normalized()).normalized()
		for s in sides:
			var u0 := TAU * s / sides
			var u1 := TAU * (s + 1) / sides
			var mid := (u0 + u1) * 0.5
			var put := func(p: Vector2, n: Vector2, u: float) -> void:
				var nu := mid if sharp_round else u
				st.set_normal(Vector3(n.x * cos(nu), n.y, n.x * sin(nu)))
				st.set_uv(Vector2(u / TAU * 2.0, p.y * 12.0))
				st.add_vertex(Vector3(p.x * cos(u), p.y, p.x * sin(u)))
			put.call(a, na, u0)
			put.call(b, nb, u1)
			put.call(b, nb, u0)
			put.call(a, na, u0)
			put.call(a, na, u1)
			put.call(b, nb, u1)
	st.index()     # (joined later with the engine's own shapes, which are indexed)
	return st.commit()


## A strip bent along `path` (points in the YZ plane, X across), `wide` and `thick`.
static func strip(path: PackedVector3Array, wide: float, thick: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for i in path.size() - 1:
		var along := (path[i + 1] - path[i]).normalized()
		var out := along.cross(Vector3.RIGHT).normalized() * thick * 0.5
		var x := Vector3.RIGHT * wide * 0.5
		var c := [path[i] - x - out, path[i] + x - out, path[i] + x + out, path[i] - x + out,
			path[i + 1] - x - out, path[i + 1] + x - out, path[i + 1] + x + out, path[i + 1] - x + out]
		for q: Array in [[0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7], [0, 3, 2, 1], [4, 5, 6, 7]]:
			for k: int in [0, 2, 1, 0, 3, 2]:
				st.set_uv(Vector2(0.5, 0.5))
				st.add_vertex(c[q[k]])
	st.generate_normals()
	st.index()
	return st.commit()


static func hoop(r: float, wire: float) -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = r - wire
	t.outer_radius = r + wire
	t.rings = 28
	t.ring_segments = 8
	return t


static func rod(r: float, long: float, sides := 12) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = long
	c.radial_segments = sides
	c.rings = 1
	return c


static func box(x: float, y: float, z: float) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3(x, y, z)
	return b


static func _part(root: Node3D, name: String) -> Node3D:
	var n := Node3D.new()
	n.name = name
	root.add_child(n)
	return n


## The striker's head every grenade shares, its foot at height `y`: the collar, the body with its
## spring's end, the lever down the side over `reach` to `out` from the middle, the pin and its ring.
static func _fuze(root: Node3D, y: float, reach: float, out: float) -> void:
	var body := _part(root, "body")
	var zinc := look("zinc", "8c8b84", 0.42, 0.85)
	var dark := look("fuze", "3a3c34", 0.55, 0.6)
	_add(body, turned([Vector2(0.0, y), Vector2(0.0115, y), Vector2(0.0115, y), Vector2(0.0125, y + 0.001), Vector2(0.0125, y + 0.006), Vector2(0.0115, y + 0.007),
		Vector2(0.0115, y + 0.007), Vector2(0.0092, y + 0.007), Vector2(0.0092, y + 0.007), Vector2(0.0088, y + 0.019), Vector2(0.0078, y + 0.021), Vector2(0.0, y + 0.021)]), zinc)
	_add(body, box(0.0135, 0.013, 0.012), dark, Transform3D(Basis.IDENTITY, Vector3(0, y + 0.0155, 0.002)))
	_add(body, rod(0.0022, 0.0165), zinc, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(0, y + 0.019, 0.006)))
	# The lever: over the head and down the grenade's side, standing a finger's width off it.
	var lever := _part(root, "lever")
	var path := PackedVector3Array()
	for p: Vector2 in [Vector2(0.009, y + 0.0195), Vector2(0.004, y + 0.0235), Vector2(-0.004, y + 0.0242), Vector2(-0.012, y + 0.0225), Vector2(-out * 0.62, y + 0.0165),
			Vector2(-out * 0.9, y + 0.006), Vector2(-out, y - 0.008), Vector2(-out - 0.0008, y - reach * 0.55), Vector2(-out + 0.001, y - reach)]:
		path.append(Vector3(0, p.y, p.x))
	_add(lever, strip(path, 0.0115, 0.0011), look("lever", "4d5138", 0.5, 0.45))
	# The pin across the head, its ring hanging on the right.
	var pin := _part(root, "pin")
	_add(pin, rod(0.0012, 0.021, 8), zinc, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(0.0, y + 0.0135, 0.0045)))
	_add(pin, hoop(0.0118, 0.00085), zinc, Transform3D(Basis(Vector3(0, 0, 1), 1.2) * Basis(Vector3(1, 0, 0), 0.25), Vector3(0.0165, y + 0.004, 0.0045)))


## Fragmentation: a smooth steel ball, a seam round its middle, a yellow band under the head.
static func frag(root: Node3D) -> void:
	var body := _part(root, "body")
	var line := []
	for i in 25:
		var a := -PI * 0.5 + (PI * 0.5 + 1.22) * i / 24.0
		line.append(Vector2(0.0318 * cos(a), 0.0305 * sin(a)))
	line[0] = Vector2(0.0, -0.0305)
	var olive := look("olive", "4a5034", 0.62, 0.25)
	_add(body, turned(line), olive)
	_add(body, turned([Vector2(0.0316, -0.0016), Vector2(0.0327, -0.0009), Vector2(0.0327, 0.0009), Vector2(0.0316, 0.0016)]), olive)
	_add(body, turned([Vector2(0.0212, 0.0232), Vector2(0.0188, 0.0252)]), look("yellow", "b8962a", 0.6))
	_add(body, turned([Vector2(0.0125, 0.0262), Vector2(0.0125, 0.0262), Vector2(0.0125, 0.0300)]), olive)
	_fuze(root, 0.0285, 0.052, 0.0335)


## Smoke: a grey-green can, its lids rolled at the edges, a white band.
static func smoke(root: Node3D) -> void:
	var body := _part(root, "body")
	var can := look("can", "56604a", 0.55, 0.35)
	_add(body, turned([Vector2(0.0, -0.055), Vector2(0.024, -0.055), Vector2(0.024, -0.055), Vector2(0.0262, -0.0585), Vector2(0.0285, -0.0585), Vector2(0.0297, -0.0565), Vector2(0.0297, -0.054),
		Vector2(0.0287, -0.0525), Vector2(0.0287, 0.0525), Vector2(0.0297, 0.054), Vector2(0.0297, 0.0565), Vector2(0.0285, 0.0585), Vector2(0.0262, 0.0585), Vector2(0.024, 0.055), Vector2(0.024, 0.055), Vector2(0.0, 0.055)]), can)
	_add(body, turned([Vector2(0.02885, 0.022), Vector2(0.02885, 0.034)]), look("band", "c9ccc4", 0.6))
	_add(body, turned([Vector2(0.02885, 0.038), Vector2(0.02885, 0.041)]), look("band", "c9ccc4", 0.6))
	_fuze(root, 0.054, 0.082, 0.0325)


## Stun: a dark steel tube full of holes between two nuts.
static func flash(root: Node3D) -> void:
	var body := _part(root, "body")
	var steel := look("gunsteel", "2b2d2f", 0.45, 0.75)
	var hole := look("hole", "0a0a0b", 0.9)
	_add(body, turned([Vector2(0.0205, -0.05), Vector2(0.0205, 0.05)]), steel)
	for y: float in [-0.053, 0.053]:
		_add(body, turned([Vector2(0.0, y - 0.0075), Vector2(0.0225, y - 0.0075), Vector2(0.0245, y - 0.0055), Vector2(0.0245, y - 0.0055), Vector2(0.0245, y + 0.0055),
			Vector2(0.0245, y + 0.0055), Vector2(0.0225, y + 0.0075), Vector2(0.0, y + 0.0075)], 6, true), steel)
	for row in 4:
		for k in 6:
			var a := TAU * (k + 0.5 * (row % 2)) / 6.0
			var out := Vector3(cos(a), 0, sin(a))
			var turn := Basis(Quaternion(Vector3.UP, out))
			_add(body, rod(0.0056, 0.0012, 16), hole, Transform3D(turn, out * 0.0203 + Vector3(0, -0.0335 + row * 0.0223, 0)))
			_add(body, hoop(0.0056, 0.0006), steel, Transform3D(turn, out * 0.0206 + Vector3(0, -0.0335 + row * 0.0223, 0)))
	_fuze(root, 0.0595, 0.09, 0.028)


## A rolled field bandage, lying along +Y in the fist, its loose end off the roll toward -Z; and
## what is wound round a forearm (round +Y, open at both ends).
static func bandage(root: Node3D) -> void:
	var body := _part(root, "body")
	var cloth := look("gauze", "cfc8b4", 0.95)
	_add(body, turned([Vector2(0.0, -0.036), Vector2(0.0185, -0.036), Vector2(0.021, -0.0345), Vector2(0.0215, -0.033), Vector2(0.0215, 0.033), Vector2(0.021, 0.0345), Vector2(0.0185, 0.036), Vector2(0.0, 0.036)]), cloth)
	for i in 4:
		for y: float in [-0.0362, 0.0362]:
			_add(body, hoop(0.005 + i * 0.0042, 0.0005), look("gauze_line", "a39c88", 0.95), Transform3D(Basis.IDENTITY, Vector3(0, y, 0)))
	var tail := _part(root, "tail")
	var path := PackedVector3Array()
	for i in 13:
		var k := i / 12.0
		path.append(Vector3(0.0, 0.0215 - 0.012 * k * k, -0.008 - 0.10 * k))
	var flat := strip(path, 0.066, 0.0012)
	_add(tail, flat, cloth, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3.ZERO))
	var wound := _part(root, "wound")
	for i in 5:
		var y := -0.05 + i * 0.022
		var lean := Basis(Vector3(0.3, 0, 1).normalized(), 0.16 if i % 2 == 0 else -0.12)
		var r := 0.0465 + 0.0012 * (i % 3)
		_add(wound, turned([Vector2(r - 0.0015, y - 0.018), Vector2(r, y - 0.0175), Vector2(r + 0.0006, y), Vector2(r, y + 0.0175), Vector2(r - 0.0015, y + 0.018)]), cloth, Transform3D(lean, Vector3.ZERO))


## A medic's injector along +Y, its needle down: an olive grip with ridges, a clear window on the red
## medicine, the stopper that follows it, a needle, a safety cap.
static func injector(root: Node3D) -> void:
	var body := _part(root, "body")
	var olive := look("olive_plastic", "545a3f", 0.5)
	var dark := look("dark_plastic", "26272a", 0.55)
	_add(body, turned([Vector2(0.0125, 0.008), Vector2(0.0142, 0.010), Vector2(0.0142, 0.066), Vector2(0.0135, 0.068), Vector2(0.0135, 0.068), Vector2(0.0135, 0.082), Vector2(0.012, 0.086), Vector2(0.0, 0.087)]), olive)
	for k in 5:
		_add(body, turned([Vector2(0.0141, 0.016 + k * 0.009), Vector2(0.0152, 0.0175 + k * 0.009), Vector2(0.0152, 0.0195 + k * 0.009), Vector2(0.0141, 0.021 + k * 0.009)]), dark)
	_add(body, turned([Vector2(0.0128, -0.041), Vector2(0.0128, 0.009)]), look("window", "d9e6ea", 0.08, 0.0, 0.25))
	_add(body, turned([Vector2(0.0, -0.058), Vector2(0.0045, -0.058), Vector2(0.006, -0.054), Vector2(0.0128, -0.044), Vector2(0.0128, -0.044), Vector2(0.0128, -0.040)]), olive)
	_add(body, rod(0.0009, 0.026, 8), look("needle", "c8ccd0", 0.2, 0.95), Transform3D(Basis.IDENTITY, Vector3(0, -0.071, 0)))
	var fluid := _part(root, "fluid")
	_add(fluid, turned([Vector2(0.0, -0.041), Vector2(0.0108, -0.041), Vector2(0.0108, -0.041), Vector2(0.0108, 0.004), Vector2(0.0108, 0.004), Vector2(0.0, 0.004)]), look("medicine", "8f0f12", 0.15, 0.0, 1.0, "2a0002"))
	var stopper := _part(root, "stopper")
	_add(stopper, turned([Vector2(0.0, 0.0035), Vector2(0.0115, 0.0035), Vector2(0.0115, 0.0035), Vector2(0.0115, 0.010), Vector2(0.0, 0.010)]), dark)
	var cap := _part(root, "cap")
	_add(cap, turned([Vector2(0.0, -0.090), Vector2(0.0085, -0.090), Vector2(0.0105, -0.088), Vector2(0.0138, -0.047), Vector2(0.0138, -0.044), Vector2(0.012, -0.043)]), look("safety", "c8561c", 0.5))


## A bottle of tablets standing on +Y, its lid apart.
static func bottle(root: Node3D) -> void:
	var body := _part(root, "body")
	_add(body, turned([Vector2(0.0, -0.040), Vector2(0.021, -0.040), Vector2(0.0235, -0.0375), Vector2(0.0235, 0.024), Vector2(0.0215, 0.030), Vector2(0.0175, 0.033), Vector2(0.0175, 0.038), Vector2(0.0, 0.038)]), look("white_plastic", "dcdcd4", 0.4))
	_add(body, turned([Vector2(0.0238, -0.026), Vector2(0.0238, 0.014)]), look("label", "2f6b4c", 0.65))
	_add(body, turned([Vector2(0.0243, -0.004), Vector2(0.0243, 0.000)]), look("band", "c9ccc4", 0.6))
	var lid := _part(root, "cap")
	_add(lid, turned([Vector2(0.0222, 0.034), Vector2(0.0232, 0.035), Vector2(0.0232, 0.050), Vector2(0.0215, 0.052), Vector2(0.0, 0.052)]), look("white_plastic", "dcdcd4", 0.4))
	for k in 24:
		var a := TAU * k / 24.0
		_add(lid, box(0.0012, 0.014, 0.0012), look("white_plastic", "dcdcd4", 0.4), Transform3D(Basis(Vector3.UP, -a), Vector3(cos(a), 0, sin(a)) * 0.0233 + Vector3(0, 0.0425, 0)))
