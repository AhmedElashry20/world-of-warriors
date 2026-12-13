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


# --- Street level ----------------------------------------------------------------------------------
# Where a player lands in the old cities, the ground floor and the lane (the lead, Dec 13: "a
# street-level realism pass"). All of it is drawn with the building's own facade (CityMap._facade
# calls shops, shopfront, window_extra and wall_extra), so it costs no draw call of its own; and only
# in the fighting area, so the plane's view of the rest stays as light as it was.

## The kinds of street a shop opens on: the souq's and the main streets (not the service lanes).
const SHOP_STREETS := ["pedestrian", "living_street", "primary", "secondary", "tertiary", "unclassified", "trunk"]
## Of the buildings on such a street, how many in a hundred have shops below.
const SHOP_SHARE := 70
## A shop bay's width (a medina's shops are narrower than a modern block's).
const BAY := 3.3
## Of a hundred shop bays, how many are shut behind their roller shutter.
const SHUT := 45
## (The colours here are linear, as the openings' shader takes vertex colours: their sRGB values were
## drawn half as dark again, a green shutter sky blue.)
## The shutters' paint: the Maghreb's green and blue, grey, a dull red; the awnings' cloth.
const SHUTTER_PAINT := [Color(0.022, 0.107, 0.055), Color(0.025, 0.073, 0.179), Color(0.214, 0.233, 0.233), Color(0.147, 0.027, 0.017),
	Color(0.033, 0.147, 0.163), Color(0.296, 0.296, 0.263)]
const AWNING_CLOTH := [[Color(0.393, 0.033, 0.022), Color(0.711, 0.638, 0.477)], [Color(0.027, 0.119, 0.073), Color(0.674, 0.604, 0.448)],
	[Color(0.033, 0.084, 0.233), Color(0.711, 0.674, 0.570)], [Color(0.477, 0.274, 0.073), Color(0.477, 0.274, 0.073)]]
const DARK_INSIDE := Color(0.007, 0.005, 0.004)
const IRON := Color(0.012, 0.010, 0.009)
const STONE_STEP := Color(0.448, 0.420, 0.355)
const CABLE := Color(0.006, 0.006, 0.006)


## Which buildings have shops and each one's look, by its outline's middle: kept in the map's data
## before the facades are drawn on other threads (they may not touch the node).
static func prepare(map: CityMap) -> void:
	var data: Dictionary = map.data
	var grid := {}
	for s: Dictionary in data["streets"]:
		if String(s["kind"]) not in SHOP_STREETS or float(s["width"]) < 4.5:
			continue
		var pts: Array = s["pts"]
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var seg := [a, b, float(s["width"]) * 0.5]
			var r := Rect2(a, Vector2.ZERO).expand(b).grow(6.0)
			for gx in range(floori(r.position.x / 25.0), floori(r.end.x / 25.0) + 1):
				for gz in range(floori(r.position.y / 25.0), floori(r.end.y / 25.0) + 1):
					(grid.get_or_add(Vector2i(gx, gz), []) as Array).append(seg)
	var shops := {}
	var looks := {}
	var area := Rect2(map._play_centre - Vector2.ONE * map.area_half, Vector2.ONE * map.area_half * 2.0)
	for b: Dictionary in data["buildings"]:
		var poly := CityMap._poly(b["poly"])
		if poly.size() < 3:
			continue
		var key := _key(poly)
		looks[key] = String(b.get("look", "white"))
		if String(b["kind"]) not in ["house", "commercial"] or float(b["height"]) / maxi(1, int(b["levels"])) < 2.9:
			continue
		var mid := _mid(poly)
		if not area.has_point(mid) or posmod(hash(key), 100) >= SHOP_SHARE:
			continue
		if Geometry2D.is_polygon_clockwise(poly):
			poly.reverse()
		var on := false
		for i in poly.size():
			var e := poly[(i + 1) % poly.size()] - poly[i]
			if e.length() < 3.0:
				continue
			var p := poly[i] + e * 0.5 + Vector2(e.y, -e.x).normalized() * 1.5
			for seg: Array in grid.get(Vector2i(floori(p.x / 25.0), floori(p.y / 25.0)), []):
				if p.distance_to(Geometry2D.get_closest_point_to_segment(p, seg[0], seg[1])) < float(seg[2]) + 1.5:
					on = true
					break
			if on:
				break
		if on:
			shops[key] = true
	data["maghrebi_shops"] = shops
	data["maghrebi_looks"] = looks


static func _mid(poly: PackedVector2Array) -> Vector2:
	var s := Vector2.ZERO
	for q in poly:
		s += q
	return s / poly.size()


static func _key(poly: PackedVector2Array) -> Vector2i:
	var m := _mid(poly)
	return Vector2i(roundi(m.x * 10.0), roundi(m.y * 10.0))


static func shops(map: CityMap, poly: PackedVector2Array, kind: String, floor_h: float) -> bool:
	if kind not in ["house", "commercial"] or floor_h < 2.9:
		return false
	return (map.data.get("maghrebi_shops", {}) as Dictionary).has(_key(poly))


static func _in_area(map: CityMap, p: Vector2) -> bool:
	return absf(p.x - map._play_centre.x) <= map.area_half and absf(p.y - map._play_centre.y) <= map.area_half


## A box `size` (along, up, out) standing on `base` (its foot's middle), its sides along d3 and o3;
## no underside.
static func _box(map: CityMap, st: SurfaceTool, base: Vector3, d3: Vector3, o3: Vector3, size: Vector3, col: Color) -> void:
	var c := base + Vector3.UP * size.y * 0.5
	map._face(st, c + Vector3.UP * size.y * 0.5, Vector3.UP, o3, size.x * 0.5, size.z * 0.5, col.lightened(0.06))
	for s: float in [-1.0, 1.0]:
		map._face(st, c + o3 * s * size.z * 0.5, o3 * s, Vector3.UP, size.x * 0.5, size.y * 0.5, col)
		map._face(st, c + d3 * s * size.x * 0.5, d3 * s, Vector3.UP, size.z * 0.5, size.y * 0.5, col.darkened(0.12))


## A wall's ground floor as shops: bays BAY wide, each a painted frame round either a roller shutter
## pulled down (its slats' grooves, a rusted foot, the box over it) or the shop open (the dark room
## inside, the shutter rolled up in its box, crates of goods out on the step, now and then a cloth
## awning over it), a painted band over it for the sign (CityMap._shopfront_signs hangs the
## pictures) and a stone step along the front. The bay where the house's door is left to the door.
static func shopfront(map: CityMap, st: SurfaceTool, a: Vector2, dir: Vector2, out: Vector2, edge: float, floor_h: float, with_door: bool) -> void:
	var bays := maxi(1, floori((edge - 0.5) / BAY))
	var top := minf(2.75, floor_h - 0.6)
	var o3 := Vector3(out.x, 0.0, out.y)
	var d3 := Vector3(dir.x, 0.0, dir.y)
	for k in bays:
		var t := (k + 0.5) / bays * edge
		if with_door and absf(t - edge * 0.5) < BAY * 0.5 + 0.3:
			continue
		var at := a + dir * t
		if map.beside_height(at, out) > 0.5:
			continue
		var w := edge / bays - 0.5
		var h := posmod(hash(Vector2i(roundi(at.x * 3.0), roundi(at.y * 3.0))), 100000)
		var paint: Color = SHUTTER_PAINT[h % SHUTTER_PAINT.size()]
		var shut := (h / 10) % 100 < SHUT
		# The frame, the sign band over it, the step along it.
		map._opening(st, at - out * 0.012, dir, out, w + 0.24, 0.0, top + 0.12, paint.darkened(0.25))
		if floor_h - top > 0.9:
			map._opening(st, at - out * 0.012, dir, out, w + 0.3, top + 0.2, 0.55, paint.lerp(Color(0.692, 0.638, 0.507), 0.75))
		_box(map, st, Vector3(at.x, 0.0, at.y) + o3 * 0.2, d3, o3, Vector3(w + 0.3, 0.14, 0.4), STONE_STEP)
		if shut:
			map._opening(st, at, dir, out, w, 0.12, top - 0.14, paint)
			for g in 10:
				map._opening(st, at + out * 0.004, dir, out, w, 0.2 + g * (top - 0.42) / 9.0, 0.035, paint.darkened(0.4))
			# Rust and dirt at its foot, the bottom bar and its lock.
			map._opening(st, at + out * 0.006, dir, out, w, 0.12, 0.3, paint.lerp(Color(0.095, 0.040, 0.017), 0.45))
			map._opening(st, at + out * 0.01, dir, out, w, 0.12, 0.07, IRON)
			map._opening(st, at + out * 0.016, dir, out, 0.07, 0.19, 0.1, Color(0.319, 0.263, 0.133))
		else:
			map._opening(st, at, dir, out, w, 0.12, top - 0.45, DARK_INSIDE)
			# A counter or shelves seen just inside (a lighter band low down).
			map._opening(st, at + out * 0.004, dir, out, w * 0.8, 0.12, 0.85, Color(0.047, 0.030, 0.017))
			# The goods out on the step: crates or sacks, one to three.
			var goods := 1 + (h / 1000) % 3
			for g in goods:
				var side := (float(g) - (goods - 1) * 0.5) * 0.62
				var sack := (h / (3000 + g * 7)) % 2 == 0
				var col: Color = [Color(0.692, 0.196, 0.013), Color(0.064, 0.196, 0.033), Color(0.342, 0.020, 0.010), Color(0.507, 0.367, 0.147)][(h / (11 + g)) % 4]
				if sack:
					_box(map, st, Vector3(at.x, 0.12, at.y) + o3 * 0.55 + d3 * side, d3, o3, Vector3(0.45, 0.5, 0.4), Color(0.477, 0.367, 0.196))
					map._face(st, Vector3(at.x, 0.63, at.y) + o3 * 0.55 + d3 * side, Vector3.UP, o3, 0.17, 0.15, col)
				else:
					_box(map, st, Vector3(at.x, 0.12, at.y) + o3 * 0.55 + d3 * side, d3, o3, Vector3(0.52, 0.3, 0.36), Color(0.342, 0.171, 0.064))
					map._face(st, Vector3(at.x, 0.43, at.y) + o3 * 0.55 + d3 * side, Vector3.UP, o3, 0.22, 0.14, col)
			# The awning: cloth sloping out and down from over the frame, in stripes, a valance.
			if (h / 100000 + h / 7) % 2 == 0:
				var cloth: Array = AWNING_CLOTH[(h / 13) % AWNING_CLOTH.size()]
				var y0 := top + 0.18
				var reach := 1.1
				var drop := 0.42
				var stripes := maxi(2, roundi((w + 0.2) / 0.45))
				for s in stripes:
					var x0 := -(w + 0.2) * 0.5 + (w + 0.2) * s / stripes
					var x1 := -(w + 0.2) * 0.5 + (w + 0.2) * (s + 1) / stripes
					var col: Color = cloth[s % 2]
					var p0 := Vector3(at.x, y0, at.y) + o3 * 0.04 + d3 * x0
					var p1 := Vector3(at.x, y0, at.y) + o3 * 0.04 + d3 * x1
					var q0 := p0 + o3 * reach - Vector3.UP * drop
					var q1 := p1 + o3 * reach - Vector3.UP * drop
					_quad2(map, st, p0, p1, q1, q0, col)
					_quad2(map, st, q0, q1, q1 - Vector3.UP * 0.2, q0 - Vector3.UP * 0.2, col.darkened(0.1))
		# The box the shutter rolls into, over the opening.
		_box(map, st, Vector3(at.x, top - 0.3, at.y) + o3 * 0.1, d3, o3, Vector3(w + 0.1, 0.3, 0.2), paint.darkened(0.15))


## A quad seen from both sides (cloth, a wire).
static func _quad2(map: CityMap, st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, col: Color) -> void:
	map._tri(st, p0, p1, p2, col)
	map._tri(st, p0, p2, p3, col)
	map._tri(st, p0, p2, p1, col)
	map._tri(st, p0, p3, p2, col)


## An upper-floor window's own dressing: a split air conditioner under one in three, the stain its
## drip has run down the lime-wash below it; the French and Italian blocks' (looks "colonial" and
## "ochre") wrought-iron balconies under every other one. True when drawn (the style's own instead).
static func window_extra(map: CityMap, st: SurfaceTool, poly: PackedVector2Array, kind: String, at: Vector2, dir: Vector2, out: Vector2,
		width: float, y0: float, f: int, floor_h: float, wh: int) -> bool:
	# (None on the Red Castle, a mosque, a church or a public building: an air conditioner hung on the castle.)
	if f < 1 or kind not in ["house", "commercial"] or not _in_area(map, at):
		return false
	var look := String((map.data.get("maghrebi_looks", {}) as Dictionary).get(_key(poly), "white"))
	if look in ["colonial", "ochre"] and posmod(wh / 11, 2) == 0 and floor_h >= 2.8:
		CaireneStyle._iron_balcony(map, st, at, dir, out, width + 0.5, f * floor_h)
		return true
	if posmod(wh / 7, 3) == 0:
		var spot := at + dir * (width * 0.3)
		var y := y0 - CityMap.AC_SIZE.y - 0.05
		map._ac_unit(st, spot, dir, out, y)
		var run := minf(1.4 + float(posmod(wh / 5, 10)) * 0.12, y - 0.4)
		if run > 0.3:
			map._opening(st, spot + dir * (CityMap.AC_SIZE.x * 0.3) - out * 0.018, dir, out, 0.13, y - run, run, Color(0.319, 0.285, 0.233))
		return true
	return false


## A wall's own street dressing, once per wall on the street (nothing where a house stands against
## it): in pieces of about 4 m, now and then an iron lantern on a bracket, a drainpipe down from the
## roof, an electricity meter box and the cable along the wall, a wire across the lane to the house
## opposite; at its foot litter (paper, cardboard, plastic, a bottle), a dark wet patch, a pile of
## rubbish bags at a corner; a stone step at the door.
static func wall_extra(map: CityMap, st: SurfaceTool, a: Vector2, dir: Vector2, out: Vector2, edge: float, h: float,
		kind: String, door: bool) -> void:
	if kind in ["mosque", "worship", "fort", "landmark", "roof"] or edge < 2.2 or not _in_area(map, a + dir * edge * 0.5):
		return
	var o3 := Vector3(out.x, 0.0, out.y)
	var d3 := Vector3(dir.x, 0.0, dir.y)
	if door:
		var m := a + dir * edge * 0.5
		_box(map, st, Vector3(m.x, 0.0, m.y) + o3 * 0.2, d3, o3, Vector3(1.6, 0.16, 0.36), STONE_STEP)
	var eh := posmod(hash(Vector2i(roundi(a.x * 5.0), roundi(a.y * 5.0))), 100000)
	# The cable along the wall, under the roof's edge (one wall in three).
	var cable_y := minf(h - 0.45, 3.3)
	if eh % 3 == 0 and h > 3.0:
		map._opening(st, a + dir * edge * 0.5 + out * 0.01, dir, out, edge, cable_y, 0.025, CABLE)
	var pieces := maxi(1, roundi(edge / 4.0))
	var piece := edge / pieces
	for p in pieces:
		var mid := a + dir * (piece * (p + 0.5))
		if map.beside_height(mid, out) > 2.0:
			continue
		var hp := posmod(hash(Vector2i(roundi(mid.x * 7.0), roundi(mid.y * 7.0))), 1000000)
		var lantern := h >= 3.6 and hp % 100 < 14
		if lantern:
			_lantern(map, st, mid, dir, out, minf(h - 0.5, 3.4))
		elif (hp / 100) % 100 < 9 and h >= 3.0:
			_pipe(map, st, mid + dir * (piece * 0.35), dir, out, h)
		if (hp / 10000) % 100 < 7 and not door:
			_box(map, st, Vector3(mid.x, 1.25, mid.y) + o3 * 0.03, d3, o3, Vector3(0.34, 0.44, 0.16), Color(0.342, 0.342, 0.319))
			map._opening(st, mid + dir * 0.1 + out * 0.01, dir, out, 0.025, 1.69, cable_y - 1.69, CABLE)
		# A wire across the lane to the house opposite.
		if (lantern or eh % 3 == 0) and (hp / 7) % 100 < 35:
			_wire(map, st, mid, out, cable_y if not lantern else minf(h - 0.5, 3.4) + 0.3, hp)
		_litter(map, st, mid, dir, out, piece, hp)


## An iron lantern on a bracket out from the wall at `y`: the arm, a scroll under it, the lantern's
## cap, its four glass sides (warm) and its foot.
static func _lantern(map: CityMap, st: SurfaceTool, at: Vector2, dir: Vector2, out: Vector2, y: float) -> void:
	var o3 := Vector3(out.x, 0.0, out.y)
	var d3 := Vector3(dir.x, 0.0, dir.y)
	var base := Vector3(at.x, y, at.y)
	map._face(st, base + o3 * 0.04, o3, Vector3.UP, 0.07, 0.12, IRON)
	_box(map, st, base + o3 * 0.3 + Vector3.UP * 0.02, d3, o3, Vector3(0.04, 0.04, 0.55), IRON)
	map._face(st, base + o3 * 0.18 - Vector3.UP * 0.12, d3, Vector3.UP, 0.13, 0.12, IRON)
	var c := base + o3 * 0.52
	_box(map, st, c - Vector3.UP * 0.42, d3, o3, Vector3(0.2, 0.06, 0.2), IRON)
	_box(map, st, c - Vector3.UP * 0.36, d3, o3, Vector3(0.17, 0.3, 0.17), Color(0.890, 0.604, 0.214))
	_box(map, st, c - Vector3.UP * 0.06, d3, o3, Vector3(0.24, 0.07, 0.24), IRON)
	_box(map, st, c + Vector3.UP * 0.01, d3, o3, Vector3(0.05, 0.05, 0.05), IRON)


## A drainpipe from the roof's edge down the wall, its shoe at the foot.
static func _pipe(map: CityMap, st: SurfaceTool, at: Vector2, dir: Vector2, out: Vector2, h: float) -> void:
	var o3 := Vector3(out.x, 0.0, out.y)
	var d3 := Vector3(dir.x, 0.0, dir.y)
	var col := Color(0.42, 0.42, 0.4) if posmod(hash(at), 2) == 0 else Color(0.2, 0.17, 0.14)
	_box(map, st, Vector3(at.x, 0.25, at.y) + o3 * 0.08, d3, o3, Vector3(0.1, h - 0.35, 0.1), col)
	_box(map, st, Vector3(at.x, 0.06, at.y) + o3 * 0.16, d3, o3, Vector3(0.11, 0.2, 0.26), col)


## A sagging wire from the wall at `y` across the lane to the first wall it meets (2.5 to 10 m off).
static func _wire(map: CityMap, st: SurfaceTool, at: Vector2, out: Vector2, y: float, hp: int) -> void:
	var reach := 0.0
	var d := 2.5
	while d <= 10.0:
		if map._in_building(at + out * d):
			reach = d
			break
		d += 0.5
	if reach == 0.0:
		return
	var y1 := y + float(hp % 5) * 0.15
	var sag := 0.25 + reach * 0.04
	var prev := Vector3(at.x, y, at.y) + Vector3(out.x, 0.0, out.y) * 0.03
	for s in range(1, 5):
		var t := s / 4.0
		var q := at + out * (reach * t)
		var p := Vector3(q.x, lerpf(y, y1, t) - sag * 4.0 * t * (1.0 - t), q.y)
		_quad2(map, st, prev, p, p + Vector3.UP * 0.022, prev + Vector3.UP * 0.022, CABLE)
		prev = p


const LITTER := [Color(0.711, 0.692, 0.604), Color(0.296, 0.171, 0.073), Color(0.040, 0.119, 0.342), Color(0.393, 0.022, 0.013),
	Color(0.787, 0.787, 0.748), Color(0.214, 0.214, 0.196)]


## What has gathered at a wall's foot over `piece` metres from `mid`: bits of paper, cardboard and
## plastic flat on the ground, a bottle lying, a dark wet patch, and at a piece's end now and then a
## pile of rubbish bags. Drawn only (stepped over).
static func _litter(map: CityMap, st: SurfaceTool, mid: Vector2, dir: Vector2, out: Vector2, piece: float, hp: int) -> void:
	var o3 := Vector3(out.x, 0.0, out.y)
	var d3 := Vector3(dir.x, 0.0, dir.y)
	if (hp / 13) % 100 < 55:
		var bits := 1 + (hp / 17) % 3
		for k in bits:
			var r := posmod(hash(Vector3i(hp, k, 3)), 100000)
			var p := mid + dir * ((float(r % 100) / 100.0 - 0.5) * piece * 0.9) + out * (0.15 + float((r / 100) % 60) / 100.0)
			if map._in_building(p):
				continue
			var ang := float((r / 6000) % 314) / 100.0
			var u := Vector3(cos(ang), 0.0, sin(ang))
			var size := 0.08 + float((r / 10) % 14) / 100.0
			if (r / 7) % 5 == 0:
				# A plastic bottle lying.
				_box(map, st, Vector3(p.x, 0.03, p.y), u, u.cross(Vector3.UP), Vector3(0.24, 0.07, 0.07), [Color(0.147, 0.342, 0.393), Color(0.073, 0.214, 0.064), Color(0.692, 0.711, 0.711)][(r / 3) % 3])
			else:
				map._face(st, Vector3(p.x, 0.045 + k * 0.003, p.y), Vector3.UP, u, size * 1.3, size, LITTER[(r / 11) % LITTER.size()])
	if (hp / 19) % 100 < 10:
		var p := mid + out * 0.5 + dir * ((float((hp / 23) % 100) / 100.0 - 0.5) * piece * 0.6)
		var r := 0.35 + float((hp / 29) % 30) / 100.0
		var prev := Vector3.ZERO
		var c := Vector3(p.x, 0.04, p.y)
		for s in 8:
			var ang := TAU * s / 8.0
			var rr := r * (0.7 + float(posmod(hash(Vector2i(hp, s)), 50)) / 100.0)
			var q := c + Vector3(cos(ang) * rr * 1.3, 0.0, sin(ang) * rr)
			if s > 0:
				map._tri(st, c, q, prev, Color(0.133, 0.113, 0.095))
			else:
				prev = c + Vector3(rr * 1.3, 0.0, 0.0)
			prev = q
		map._tri(st, c, c + Vector3(r * 1.3, 0.0, 0.0), prev, Color(0.133, 0.113, 0.095))
	if (hp / 31) % 100 < 6:
		var p := mid + out * 0.45 + dir * piece * 0.4
		if not map._in_building(p + out * 0.4):
			for k in 2 + (hp / 37) % 2:
				var q := p + dir * (k * 0.42 - 0.3) + out * ((k % 2) * 0.3)
				var col := Color(0.006, 0.006, 0.007) if k != 2 else Color(0.051, 0.133, 0.342)
				_bag(map, st, Vector3(q.x, 0.03, q.y), 0.26 + (k % 2) * 0.05, col)


## A rubbish bag: a squat eight-sided lump tied at the top.
static func _bag(map: CityMap, st: SurfaceTool, at: Vector3, r: float, col: Color) -> void:
	var ring: Array[Vector3] = []
	var top: Array[Vector3] = []
	for s in 8:
		var ang := TAU * s / 8.0
		ring.append(at + Vector3(cos(ang) * r, r * 0.55, sin(ang) * r))
		top.append(at + Vector3(cos(ang) * r * 0.55, r * 1.25, sin(ang) * r * 0.55))
	var tip := at + Vector3.UP * r * 1.55
	for s in 8:
		var n := (s + 1) % 8
		var foot0 := at + (ring[s] - at) * Vector3(0.8, 0.0, 0.8)
		var foot1 := at + (ring[n] - at) * Vector3(0.8, 0.0, 0.8)
		map._tri(st, foot0, ring[s], ring[n], col)
		map._tri(st, foot0, ring[n], foot1, col)
		map._tri(st, ring[s], top[s], top[n], col.lightened(0.08))
		map._tri(st, ring[s], top[n], ring[n], col.lightened(0.08))
		map._tri(st, top[s], tip, top[n], col.lightened(0.15))


## The shop signs (CityMap.SIGN_DIR's pictures, Arabic names of shops that do not exist) on the bands
## over about half the shops' bays, laid out as shopfront lays them: into `by_sign` (one multimesh a
## picture, with the house fronts' signs).
static func shop_signs(map: CityMap, by_sign: Dictionary) -> int:
	var hung := 0
	var keys: Dictionary = map.data.get("maghrebi_shops", {})
	var texs := {}
	for b: Dictionary in map.data["buildings"]:
		var poly := CityMap._poly(b["poly"])
		if poly.size() < 3 or not keys.has(_key(poly)):
			continue
		var h: float = b["height"]
		var floor_h := h / clampi(int(b["levels"]), 1, 40)
		var top := minf(2.75, floor_h - 0.6)
		if floor_h - top <= 0.9:
			continue
		if Geometry2D.is_polygon_clockwise(poly):
			poly.reverse()
		var n := poly.size()
		var longest := 0
		var longest_len := 0.0
		for i in n:
			var len_i := poly[i].distance_to(poly[(i + 1) % n])
			if len_i > longest_len:
				longest_len = len_i
				longest = i
		for i in n:
			var a := poly[i]
			var edge := poly[(i + 1) % n].distance_to(a)
			if edge < 2.2:
				continue
			var dir := (poly[(i + 1) % n] - a) / edge
			var out := Vector2(dir.y, -dir.x)
			if map._in_building(a + dir * edge * 0.5 + out * 1.2):
				continue
			var bays := maxi(1, floori((edge - 0.5) / BAY))
			for k in bays:
				var t := (k + 0.5) / bays * edge
				if i == longest and absf(t - edge * 0.5) < BAY * 0.5 + 0.3:
					continue
				var at := a + dir * t
				if map.beside_height(at, out) > 0.5:
					continue
				var hh := posmod(hash(Vector2i(roundi(at.x * 5.0), roundi(at.y * 5.0))), 1000)
				if hh % 2 != 0:
					continue
				var pick := hh / 2 % CityMap.SIGNS + 1
				if not texs.has(pick):
					texs[pick] = load(CityMap.SIGN_DIR % pick)
				var tex: Texture2D = texs[pick]
				var w := edge / bays - 0.5
				var height := 0.5
				var width := minf(height * tex.get_width() / tex.get_height(), w + 0.2)
				height = width * tex.get_height() / tex.get_width()
				var at3 := Vector3(at.x + out.x * 0.05, top + 0.2 + 0.275, at.y + out.y * 0.05)
				var basis := Basis(Vector3.UP, atan2(out.x, out.y)) * Basis.from_scale(Vector3(width, height, 1.0))
				by_sign.get_or_add(pick, []).append(Transform3D(basis, at3))
				hung += 1
	return hung


## Cars parked along streets this wide and over (CityMap._parked_cars; elsewhere 12 m).
const CAR_STREET := 12.0
static func car_paints(city: String) -> Array:
	var list := [Color(0.92, 0.92, 0.9), Color(0.92, 0.92, 0.9), Color(0.9, 0.9, 0.88), Color(0.7, 0.71, 0.72),
		Color(0.55, 0.56, 0.58), Color(0.18, 0.22, 0.36), Color(0.52, 0.2, 0.16), Color(0.78, 0.74, 0.64), Color(0.14, 0.14, 0.15)]
	if city == "Algiers":
		list.append(Color(0.92, 0.74, 0.14))
		list.append(Color(0.92, 0.74, 0.14))
	return list
