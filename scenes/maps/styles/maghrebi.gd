extends RefCounted
## The Maghreb's walls (the "maghrebi" style: Tripoli's old city and Italian quarter, the Casbah of
## Algiers and the French blocks round it).
##
## Inside the medina the houses are lime-washed white every year (the style's own wall, CityMap's
## "maghrebi" materials). Outside it the colonial city: Tripoli's Italian blocks and arcades and
## Algiers' Haussmann-like boulevards are a smooth cream-white render ("Alger la Blanche"), some
## washed ochre or sand, and since the 1970s plain concrete flats stand among them. Each building's
## wall is chosen when the map is imported ("look", by tools/maps/import_city.py's vary_maghrebi):
## "white", "colonial", "ochre", "concrete".


## Its flat roof terraces: lime-washed too, a light grey from the plane.
const ROOF := Vector3(0.88, 0.87, 0.84)


static func roofed(m: Material) -> Material:
	if m is ShaderMaterial:
		(m as ShaderMaterial).set_shader_parameter("roof_tint", ROOF)
	return m


## A building's own wall by its "look"; any other look keeps `mat` (the medina's lime-wash).
static func look(name: String, mat: Material) -> Material:
	match name:
		# The colonial render: smooth, cream-white, lime-washed half over (its relief kept).
		"colonial":
			return roofed(MapKit.building("grey_plaster_03", 2.0, "1k", Color(1.0, 0.97, 0.9), "", 0.55))
		# Washed ochre or sand (Tripoli's Italian villas, some of Bab El Oued's blocks).
		"ochre":
			return roofed(MapKit.building("grey_plaster_03", 2.0, "1k", Color(1.0, 0.86, 0.66), "", 0.15))
		# Bare concrete flats, grey-beige.
		"concrete":
			return roofed(MapKit.building("concrete_wall_008", 2.4, "1k", Color(0.96, 0.93, 0.86)))
	return mat


## Tripoli's Red Castle (Assaraya al-Hamra), on its rock over the old harbour: its walls plastered
## a warm red-ochre, the colour it is named for (it was the stone of a mosque, sand-yellow blocks).
const RED_CASTLE := "السراي الحمراء"
static func castle(b: Dictionary, mat: Material) -> Material:
	if String(b.get("name_ar", "")) != RED_CASTLE:
		return mat
	return roofed(MapKit.building("grey_plaster_03", 2.2, "1k", Color(1.0, 0.9, 0.8), "", 0.0))


# --- Landmarks -------------------------------------------------------------------------------------

## The Arch of Marcus Aurelius (Oea, AD 163-164) by Tripoli's harbour: a four-way arch of big marble
## blocks laid without mortar, one round arch on each face, a niche either side of it, a cornice and
## an attic over them, and the low octagonal cupola over the crossing. It was drawn as a plain stone
## box with a house's window in it.
const ARCH := "قوس ماركوس أوريليوس"
## Its marble, weathered grey-cream: the old sandstone blocks' scan, laid a little smaller.
static func arch_marble() -> Material:
	return MapKit.building("large_sandstone_blocks_01", 1.3, "1k", Color(0.93, 0.91, 0.87))


## A landmark drawn as itself (only the arch so far); false for any other building.
static func landmark(map: CityMap, b: Dictionary, poly: PackedVector2Array, faces: PackedVector3Array) -> bool:
	if String(b.get("name_ar", "")) != ARCH or poly.size() < 4:
		return false
	var st: SurfaceTool = null
	if not map.server_only:
		st = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_tetrapylon(map, st, faces, poly)
	if st:
		var list: Array = map.get_meta("landmark_meshes", [])
		list.append([ARCH, st])
		map.set_meta("landmark_meshes", list)
	b["kind"] = "landmark"
	b["height"] = ARCH_TOP
	var done: Array = map.get_meta("landmarks", [])
	done.append(ARCH)
	map.set_meta("landmarks", done)
	return true


## The landmarks' meshes, after CityMap._buildings.
static func dress(map: CityMap) -> void:
	if map.server_only or MapKit.bare:
		map.remove_meta("landmark_meshes")
		return
	for e: Array in map.get_meta("landmark_meshes", []):
		var mi := MeshInstance3D.new()
		mi.name = "Landmark_%d" % map.get_child_count()
		(e[1] as SurfaceTool).index()
		mi.mesh = (e[1] as SurfaceTool).commit()
		mi.material_override = arch_marble()
		map.add_child(mi)
	if map.has_meta("landmark_meshes"):
		map.remove_meta("landmark_meshes")


## Its springing, the arches' crown, the cornice and the attic's top (metres up), and the cupola.
const ARCH_SPRING := 3.9
const ARCH_CORNICE := 7.2
const ARCH_TOP := 8.4
const CUPOLA_R := 3.0
const CUPOLA_H := 1.5


static func _tetrapylon(map: CityMap, st: SurfaceTool, faces: PackedVector3Array, poly: PackedVector2Array) -> void:
	var c := map._centroid(poly)
	# Its own square frame: u along its longest side, v across.
	var longest := 0
	for i in poly.size():
		if poly[i].distance_to(poly[(i + 1) % poly.size()]) > poly[longest].distance_to(poly[(longest + 1) % poly.size()]):
			longest = i
	var u := (poly[(longest + 1) % poly.size()] - poly[longest]).normalized()
	var v := Vector2(-u.y, u.x)
	var hu := 0.0
	var hv := 0.0
	for p in poly:
		hu = maxf(hu, absf((p - c).dot(u)))
		hv = maxf(hv, absf((p - c).dot(v)))
	var w := func(x: float, y: float, h: float) -> Vector3:
		var q := c + u * x + v * y
		return Vector3(q.x, h, q.y)
	# The arches: one through each pair of faces, as wide as about 0.38 of the face.
	var ru := minf(hu * 0.38, 3.0)  # half the opening through the v faces (the passage along v)
	var rv := minf(hv * 0.38, 3.0)
	var r := minf(ru, rv)
	ru = r
	rv = r
	var spring := ARCH_SPRING
	var crown := spring + r
	var marble := Color(1.0, 1.0, 1.0)
	var shade := Color(0.72, 0.7, 0.67)
	var none := PackedVector3Array()
	var U := Vector3(u.x, 0.0, u.y)
	var V := Vector3(v.x, 0.0, v.y)
	# The four piers, corner to opening, ground to springing (and solid for the walkers to there).
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			var x0 := sx * ru
			var x1 := sx * hu
			var y0 := sy * rv
			var y1 := sy * hv
			# Outer faces.
			map._quad_facing(st, faces, w.call(x0, y1, 0.0), w.call(x1, y1, 0.0), w.call(x1, y1, spring), w.call(x0, y1, spring), V * sy, marble)
			map._quad_facing(st, faces, w.call(x1, y0, 0.0), w.call(x1, y1, 0.0), w.call(x1, y1, spring), w.call(x1, y0, spring), U * sx, marble)
			# Inner faces (the passages' sides).
			map._quad_facing(st, faces, w.call(x0, y0, 0.0), w.call(x0, y1, 0.0), w.call(x0, y1, spring), w.call(x0, y0, spring), -U * sx, shade)
			map._quad_facing(st, faces, w.call(x0, y0, 0.0), w.call(x1, y0, 0.0), w.call(x1, y0, spring), w.call(x0, y0, spring), -V * sy, shade)
			# A niche on each outer face of the pier (a statue stood in each), its round head dark.
			if st:
				_niche(map, st, w, Vector2((x0 + x1) * 0.5, y1), Vector2(1.0, 0.0), V * sy, minf(absf(x1 - x0) * 0.32, 1.0), 0.9, 2.4)
				_niche(map, st, w, Vector2(x1, (y0 + y1) * 0.5), Vector2(0.0, 1.0), U * sx, minf(absf(y1 - y0) * 0.32, 1.0), 0.9, 2.4)
	# Above the springing: the four faces, each with its arch's half circle out of its foot.
	var segs := 12
	for f: Array in [[V, Vector2(1.0, 0.0), hv, hu, ru], [-V, Vector2(1.0, 0.0), -hv, hu, ru], [U, Vector2(0.0, 1.0), hu, hv, rv], [-U, Vector2(0.0, 1.0), -hu, hv, rv]]:
		var n3: Vector3 = f[0]
		var along: Vector2 = f[1]
		var at: float = f[2]
		var half: float = f[3]
		var rr: float = f[4]
		var to3 := func(s: float, h: float) -> Vector3:
			return w.call(s, at, h) if along.x != 0.0 else w.call(at, s, h)
		# The face outline: corner, along the foot to the arch, round it, on to the far corner, up.
		var outline := PackedVector2Array([Vector2(-half, spring), Vector2(-rr, spring)])
		for k in range(1, segs):
			var t := PI - PI * k / segs
			outline.append(Vector2(cos(t) * rr, spring + sin(t) * rr))
		outline.append_array([Vector2(rr, spring), Vector2(half, spring), Vector2(half, ARCH_CORNICE), Vector2(-half, ARCH_CORNICE)])
		var tris := Geometry2D.triangulate_polygon(outline)
		for k in range(0, tris.size(), 3):
			_tri_facing(map, st, faces, to3.call(outline[tris[k]].x, outline[tris[k]].y), to3.call(outline[tris[k + 1]].x, outline[tris[k + 1]].y), to3.call(outline[tris[k + 2]].x, outline[tris[k + 2]].y), n3, marble)
		# The arch's moulded ring (archivolt): a band standing a little out round it.
		if st:
			for k in segs:
				var t0 := PI - PI * k / segs
				var t1 := PI - PI * (k + 1) / segs
				var p0 := Vector2(cos(t0), sin(t0))
				var p1 := Vector2(cos(t1), sin(t1))
				var a0: Vector3 = to3.call(p0.x * rr, spring + p0.y * rr) + n3 * 0.12
				var a1: Vector3 = to3.call(p1.x * rr, spring + p1.y * rr) + n3 * 0.12
				var b1: Vector3 = to3.call(p1.x * (rr + 0.45), spring + p1.y * (rr + 0.45)) + n3 * 0.12
				var b0: Vector3 = to3.call(p0.x * (rr + 0.45), spring + p0.y * (rr + 0.45)) + n3 * 0.12
				map._quad_facing(st, none, a0, a1, b1, b0, n3, Color(0.95, 0.93, 0.9))
				# Its soffit, from the face out to the ring, facing the arch's middle.
				var pm := (p0 + p1).normalized()
				var along3: Vector3 = (U if along.x != 0.0 else V) * pm.x + Vector3(0.0, pm.y, 0.0)
				map._quad_facing(st, none, to3.call(p0.x * rr, spring + p0.y * rr), to3.call(p1.x * rr, spring + p1.y * rr), a1, a0, -along3, shade)
	# The two barrel vaults, each the whole way through (where they cross they make the groin of a
	# cross vault: the lower of the two is the one seen).
	for along_v: bool in [true, false]:
		var half_len := hv if along_v else hu
		for k in segs:
			var t0 := PI * k / segs
			var t1 := PI * (k + 1) / segs
			var s0 := cos(t0) * r
			var s1 := cos(t1) * r
			var h0 := spring + sin(t0) * r
			var h1 := spring + sin(t1) * r
			var p := [w.call(s0, -half_len, h0), w.call(s1, -half_len, h1), w.call(s1, half_len, h1), w.call(s0, half_len, h0)] if along_v \
				else [w.call(-half_len, s0, h0), w.call(-half_len, s1, h1), w.call(half_len, s1, h1), w.call(half_len, s0, h0)]
			var mid := (cos((t0 + t1) * 0.5) * (U if along_v else V)) + Vector3(0.0, sin((t0 + t1) * 0.5), 0.0)
			map._quad_facing(st, none, p[0], p[1], p[2], p[3], -mid, shade)
	# Its walkers' solid above the arches (the faces' collision leaves the opening's top round).
	map._extrude(null, faces, PackedVector2Array([c + u * -hu + v * -hv, c + u * hu + v * -hv, c + u * hu + v * hv, c + u * -hu + v * hv]), crown, ARCH_CORNICE, false)
	# The cornice standing out, the attic over it, its top.
	var co := 0.35
	var corn := PackedVector2Array([c + u * -(hu + co) + v * -(hv + co), c + u * (hu + co) + v * -(hv + co), c + u * (hu + co) + v * (hv + co), c + u * -(hu + co) + v * (hv + co)])
	if st:
		_slab(map, st, faces, corn, ARCH_CORNICE, ARCH_CORNICE + 0.45, marble, true)
		_slab(map, st, faces, PackedVector2Array([c + u * -(hu - 0.25) + v * -(hv - 0.25), c + u * (hu - 0.25) + v * -(hv - 0.25), c + u * (hu - 0.25) + v * (hv - 0.25), c + u * -(hu - 0.25) + v * (hv - 0.25)]), ARCH_CORNICE + 0.45, ARCH_TOP, marble)
		# The octagonal cupola over the crossing: a low drum and a shallow dome of stone rings.
		var oct := PackedVector2Array()
		for k in 8:
			var a := TAU * (k + 0.5) / 8.0
			oct.append(c + u * cos(a) * CUPOLA_R + v * sin(a) * CUPOLA_R)
		_slab(map, st, faces, oct, ARCH_TOP, ARCH_TOP + 0.7, marble)
		var rings := 4
		for j in rings:
			var k0 := 1.0 - float(j) / rings
			var k1 := 1.0 - float(j + 1) / rings
			var y0 := ARCH_TOP + 0.7 + CUPOLA_H * sin(PI * 0.5 * float(j) / rings)
			var y1 := ARCH_TOP + 0.7 + CUPOLA_H * sin(PI * 0.5 * float(j + 1) / rings)
			for k in 8:
				var a0 := c.lerp(oct[k], sqrt(k0))
				var a1 := c.lerp(oct[(k + 1) % 8], sqrt(k0))
				var b1 := c.lerp(oct[(k + 1) % 8], sqrt(maxf(k1, 0.0)))
				var b0 := c.lerp(oct[k], sqrt(maxf(k1, 0.0)))
				var mid := ((a0 + a1) * 0.5 - c).normalized()
				map._quad_facing(st, none, Vector3(a0.x, y0, a0.y), Vector3(a1.x, y0, a1.y), Vector3(b1.x, y1, b1.y), Vector3(b0.x, y1, b0.y), Vector3(mid.x, 1.0, mid.y), marble)
	else:
		map._extrude(null, faces, corn, ARCH_CORNICE, ARCH_TOP, false)


## A shallow round-headed niche on a face: centre `at` (local), running `along`, facing `n3`.
static func _niche(map: CityMap, st: SurfaceTool, w: Callable, at: Vector2, along: Vector2, n3: Vector3, half: float, y0: float, tall: float) -> void:
	var dark := Color(0.5, 0.48, 0.45)
	var pts := PackedVector2Array([Vector2(-half, y0), Vector2(half, y0)])
	for k in range(0, 9):
		var t := PI * k / 8.0
		pts.append(Vector2(cos(t) * half, y0 + tall + sin(t) * half))
	var none := PackedVector3Array()
	var to3 := func(p: Vector2) -> Vector3:
		return w.call(at.x + along.x * p.x, at.y + along.y * p.x, p.y) + n3 * 0.02
	var mid: Vector3 = to3.call(Vector2(0.0, y0 + tall * 0.6))
	for k in pts.size():
		_tri_facing(map, st, none, mid, to3.call(pts[k]), to3.call(pts[(k + 1) % pts.size()]), n3, dark)


static func _tri_facing(map: CityMap, st: SurfaceTool, faces: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, want: Vector3, col: Color) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-8:
		return
	if n.dot(want) < 0.0:
		var t := b
		b = c
		c = t
		n = -n
	# (Godot's front faces wind clockwise seen from the front: as _quad's p0, p2, p1.)
	faces.append_array(PackedVector3Array([a, c, b]))
	if st:
		var col2 := map._tinted(col)
		for p in [a, c, b]:
			st.set_color(col2)
			st.set_normal(n.normalized())
			st.add_vertex(p)


## A flat-topped block from y0 to y1 over `poly`, its sides and its top.
## (`under`: its underside too, for one that stands out over the wall: from the street the sky
## showed through the cornice's open bottom.)
static func _slab(map: CityMap, st: SurfaceTool, faces: PackedVector3Array, poly: PackedVector2Array, y0: float, y1: float, col: Color, under := false) -> void:
	var c := map._centroid(poly)
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var out := ((a + b) * 0.5 - c).normalized()
		map._quad_facing(st, faces, Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(b.x, y1, b.y), Vector3(a.x, y1, a.y), Vector3(out.x, 0.0, out.y), col)
	var tris := Geometry2D.triangulate_polygon(poly)
	for k in range(0, tris.size(), 3):
		var p := [poly[tris[k]], poly[tris[k + 1]], poly[tris[k + 2]]]
		_tri_facing(map, st, faces, Vector3(p[0].x, y1, p[0].y), Vector3(p[1].x, y1, p[1].y), Vector3(p[2].x, y1, p[2].y), Vector3.UP, col)
		if under:
			_tri_facing(map, st, PackedVector3Array(), Vector3(p[0].x, y0, p[0].y), Vector3(p[1].x, y0, p[1].y), Vector3(p[2].x, y0, p[2].y), Vector3.DOWN, col.darkened(0.25))
