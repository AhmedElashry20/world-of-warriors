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
	if _round_kiosk(map, b, poly, faces):
		return true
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


# --- Round kiosks (Dec 14) ------------------------------------------------------------------------
# OpenStreetMap has a few small round buildings standing alone in the squares (in Place des Martyrs one
# 3.7 m across, tagged only building=yes). Drawn as houses they were blank white towers 7.6 m high.
# Each round one under 16 m2 with no other building within 1.2 m of it is now a round kiosk of the
# French-era squares: a stone plinth, a drum in dark green paint, a band of posters, a cornice and a
# shallow green dome, 3.6 m to its top. Solid as a drum to the dome's foot. (Domes packed together,
# such as a market's, touch one another and stay as they were.) WOW_OLD_KIOSKS=1: the house.
const KIOSK_MAX_AREA := 16.0
const KIOSK_SIDES := 16
const KIOSK_DRUM := 2.6
const KIOSK_TOP := 3.6
const KIOSK_STONE := Color(0.6, 0.57, 0.52, 0.6)
const KIOSK_PAPER := Color(0.84, 0.81, 0.73)
static var _old_kiosks := OS.get_environment("WOW_OLD_KIOSKS") == "1"


static func _round_kiosk(map: CityMap, b: Dictionary, poly: PackedVector2Array, faces: PackedVector3Array) -> bool:
	if _old_kiosks or poly.size() < 12 or String(b["kind"]) != "house":
		return false
	var area := 0.0
	for i in poly.size():
		area += poly[i].cross(poly[(i + 1) % poly.size()])
	if absf(area) * 0.5 > KIOSK_MAX_AREA:
		return false
	var c := map._centroid(poly)
	var r := 0.0
	for q in poly:
		r += q.distance_to(c) / poly.size()
	for q in poly:
		if absf(q.distance_to(c) - r) > r * 0.15:
			return false
	for k in 12:
		var ang := TAU * k / 12.0
		if map._in_building(c + Vector2(cos(ang), sin(ang)) * (r + 1.2)):
			return false
	for k in KIOSK_SIDES:
		var a0 := TAU * k / KIOSK_SIDES
		var a1 := TAU * (k + 1) / KIOSK_SIDES
		var e0 := c + Vector2(cos(a0), sin(a0)) * r
		var e1 := c + Vector2(cos(a1), sin(a1)) * r
		var out := Vector3(cos((a0 + a1) * 0.5), 0.0, sin((a0 + a1) * 0.5))
		map._quad_facing(null, faces, _v3(e0, 0.0), _v3(e1, 0.0), _v3(e1, KIOSK_DRUM), _v3(e0, KIOSK_DRUM), out)
	if not map.server_only:
		var list: Array = map.get_meta("round_kiosks", [])
		list.append([c, r, posmod(hash(Vector2i(roundi(c.x), roundi(c.y))), 1000003)])
		map.set_meta("round_kiosks", list)
	b["kind"] = "landmark"
	b["height"] = KIOSK_TOP
	return true


## A round kiosk about `c`, `r` across its drum, into the seafront's ground chunk.
static func _kiosk_round(map: CityMap, st: SurfaceTool, c: Vector2, r: float, hp: int) -> void:
	var none := PackedVector3Array()
	# Rings up from the ground: [radius, height, colour of the band below it (by side, or one)].
	var rings := [[r + 0.1, 0.0, null], [r + 0.1, 0.3, KIOSK_STONE], [r, 0.3, KIOSK_STONE], [r, 0.9, COLUMN_GREEN],
		[r, 1.6, "posters"], [r, 2.3, "posters"], [r, KIOSK_DRUM, COLUMN_GREEN], [r + 0.2, KIOSK_DRUM, COLUMN_GREEN.darkened(0.2)],
		[r + 0.2, KIOSK_DRUM + 0.2, COLUMN_GREEN], [r * 0.85, KIOSK_TOP - 0.45, COLUMN_GREEN.lightened(0.08)],
		[r * 0.45, KIOSK_TOP - 0.12, COLUMN_GREEN.lightened(0.08)], [0.06, KIOSK_TOP, COLUMN_GREEN.lightened(0.08)]]
	for j in range(1, rings.size()):
		var lo: Array = rings[j - 1]
		var hi: Array = rings[j]
		for k in KIOSK_SIDES:
			var a0 := TAU * k / KIOSK_SIDES
			var a1 := TAU * (k + 1) / KIOSK_SIDES
			var d0 := Vector2(cos(a0), sin(a0))
			var d1 := Vector2(cos(a1), sin(a1))
			var col: Color
			if hi[2] is String:
				# (Posters pasted over one another, faded by the sun: the paints half way to paper, one
				# in four sides bare paper.)
				var pick := posmod(hp + k * 7 + j * 3 + k / 3, POSTERS.size() + 1)
				col = KIOSK_PAPER if pick == POSTERS.size() else (POSTERS[pick] as Color).lerp(KIOSK_PAPER, 0.45)
			else:
				col = hi[2]
			var p0 := _v3(c + d0 * float(lo[0]), lo[1])
			var p1 := _v3(c + d1 * float(lo[0]), lo[1])
			var p2 := _v3(c + d1 * float(hi[0]), hi[1])
			var p3 := _v3(c + d0 * float(hi[0]), hi[1])
			# (Outward across the band: out by its height, up by how far it steps in.)
			var mid := (d0 + d1).normalized()
			var dy := float(hi[1]) - float(lo[1])
			var out := Vector3(mid.x * dy, float(lo[0]) - float(hi[0]), mid.y * dy)
			map._quad_facing(st, none, p0, p1, p2, p3, out, col)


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


## The roads kept clear (part 17, Dec 14): an OpenStreetMap house drawn across a car road (Algiers'
## Ahmed Bouzrima Street ran into three of them, a 7 m two-lane road; Tripoli's lanes into sheds of
## 15-60 m2) blocks it for a player, a bot's route and a car, so it goes: an unnamed house or
## commercial block with more than ROAD_THROUGH metres of a car road's middle inside it. A gate, a
## mosque, a public or a named building stays (Bab Jdid is a gate the road runs under).
const ROAD_THROUGH := 3.0
## The roads that count: not the footways, steps, service lanes and walks OpenStreetMap draws
## through passages and courtyards (CityMap drops those mostly inside a building already).
const THROUGH_KINDS := ["footway", "path", "steps", "corridor", "service", "pedestrian", "track", "cycleway"]
static var _old_roads := OS.get_environment("WOW_OLD_ROADS") == "1"


## The buildings dropped off the car roads (their outlines' middles), for the tests and the report.
static func clear_roads(data: Dictionary) -> Array:
	var cells := {}
	for s: Dictionary in data["streets"]:
		if String(s.get("kind", "")) in THROUGH_KINDS:
			continue
		var pts: Array = s["pts"]
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var n := maxi(1, ceili(a.distance_to(b) / 0.5))
			var step := a.distance_to(b) / n
			for k in n:
				var p := a.lerp(b, (k + 0.5) / n)
				(cells.get_or_add(Vector2i(floori(p.x / 25.0), floori(p.y / 25.0)), []) as Array).append(Vector3(p.x, p.y, step))
	var kept: Array = []
	var gone: Array = []
	for bd: Dictionary in data["buildings"]:
		var poly := CityMap._poly(bd["poly"])
		if poly.size() < 3 or String(bd["kind"]) not in ["house", "commercial"] or String(bd.get("name", "")) != "" \
				or String(bd.get("name_ar", "")) != "":
			kept.append(bd)
			continue
		var r := Rect2(poly[0], Vector2.ZERO)
		for q in poly:
			r = r.expand(q)
		var inside := 0.0
		for gx in range(floori(r.position.x / 25.0), floori(r.end.x / 25.0) + 1):
			for gz in range(floori(r.position.y / 25.0), floori(r.end.y / 25.0) + 1):
				for p: Vector3 in cells.get(Vector2i(gx, gz), []):
					if r.has_point(Vector2(p.x, p.y)) and Geometry2D.is_point_in_polygon(Vector2(p.x, p.y), poly):
						inside += p.z
		if inside > ROAD_THROUGH:
			gone.append(_mid(poly))
		else:
			kept.append(bd)
	data["buildings"] = kept
	return gone


## The Casbah's overhangs (part 18, Dec 14): in Algiers' Casbah and Tripoli's medina the floors over
## the ground floor stand out over the lane, carried on rows of round timber beams (thuya logs, the
## Casbah's kbou), so a lane's houses lean in toward each other. Here on a whitewashed house of two
## floors or more in the fighting area, on a wall that faces a lane 2.4-6 m across (another house's
## wall that near) with nothing against it: about JUT_SHARE in 100 such walls stand out 0.45-0.7 m
## (never more than a fifth of the lane) from the first floor up, solid (they stop shots), a row of
## logs under them and every other one a short one below that. The windows on them stand out with
## them (CityMap._facade asks jut_at). On a house one can go up into, only the door's wall (the others'
## upstairs windows are open through them). WOW_OLD_JUT=1: none.
const JUT_SHARE := 60
const JUT_LANE := Vector2(2.4, 6.0)
const JUT_INSET := 0.3
const KBOU := Color(0.2, 0.13, 0.08)
const KBOU_LIMED := Color(0.7, 0.68, 0.63)
const KBOU_STEP := 0.3
const KBOU_BOARDS := Color(0.13, 0.09, 0.06)
const KBOU_BOARDS_LIMED := Color(0.44, 0.4, 0.35)
static var _old_kbou := OS.get_environment("WOW_OLD_KBOU") == "1"
static var _old_pipes := OS.get_environment("WOW_OLD_PIPES") == "1"
static var _old_jut := OS.get_environment("WOW_OLD_JUT") == "1"


static func _edge_key(a: Vector2, b: Vector2) -> Vector2i:
	return Vector2i(roundi((a.x + b.x) * 5.0), roundi((a.y + b.y) * 5.0))


## A wall's outward side: (dir.y, -dir.x), or the other way if that points into the building.
static func _outward(poly: PackedVector2Array, a: Vector2, dir: Vector2, edge: float) -> Vector2:
	var out := Vector2(dir.y, -dir.x)
	return -out if Geometry2D.is_point_in_polygon(a + dir * edge * 0.5 + out * 0.3, poly) else out


## Which walls stand out and how far, by the wall's middle: data["maghrebi_juts"] (worked out once,
## before the buildings and their facades are drawn on other threads).
static func plan_juts(map: CityMap) -> void:
	var juts := {}
	for bd: Dictionary in map.data["buildings"]:
		if String(bd["kind"]) != "house" or String(bd.get("look", "white")) != "white" or int(bd["levels"]) < 2:
			continue
		var poly := CityMap._poly(bd["poly"])
		if poly.size() < 3 or not _in_area(map, _mid(poly)):
			continue
		var h := float(bd["height"])
		var floor_h := h / clampi(int(bd["levels"]), 1, 40)
		if floor_h < 2.9 or floor_h > 4.2:
			continue
		for i in poly.size():
			var a := poly[i]
			var b := poly[(i + 1) % poly.size()]
			var edge := a.distance_to(b)
			if edge < 3.0 or edge > 16.0:
				continue
			var dir := (b - a) / edge
			var out := _outward(poly, a, dir, edge)
			var mid := (a + b) * 0.5
			var hw := posmod(hash(_edge_key(a, b)), 100000)
			if hw % 100 >= JUT_SHARE or map._in_building(mid + out * 1.2):
				continue
			# The lane: the wall across it, measured at three points along this one.
			var lane := INF
			for t: float in [0.2, 0.5, 0.8]:
				var p := a + dir * edge * t
				var d := 1.0
				var hit := 0.0
				while d <= JUT_LANE.y:
					if map._in_building(p + out * d):
						hit = d
						break
					d += 0.25
				if hit == 0.0 and t == 0.5:
					lane = 0.0
					break
				if hit > 0.0:
					lane = minf(lane, hit)
			if lane < JUT_LANE.x or lane == INF:
				continue
			# Nothing standing against it up past the first floor.
			var clear := true
			for t: float in [0.08, 0.5, 0.92]:
				if map.beside_height(a + dir * edge * t, out) > floor_h - 0.3:
					clear = false
					break
			if clear:
				juts[_edge_key(a, b)] = minf(0.45 + float((hw / 100) % 6) * 0.05, lane * 0.2)
	map.data["maghrebi_juts"] = juts


## How far the wall from `a` to `b` stands out over its lane from the first floor up (0: not).
static func jut_at(map: CityMap, a: Vector2, b: Vector2) -> float:
	return float((map.data.get("maghrebi_juts", {}) as Dictionary).get(_edge_key(a, b), 0.0))


## A house's standing-out walls, with the house's own walls (its plaster, solid): the box from the
## first floor's foot to the roof, JUT_INSET in from each corner, and the logs under it (`only`: that
## wall alone).
static func juts(map: CityMap, st: SurfaceTool, faces: PackedVector3Array, poly: PackedVector2Array, h: float, levels: int, only := -1) -> int:
	var all := map.data.get("maghrebi_juts", {}) as Dictionary
	if all.is_empty():
		return 0
	var y0 := h / clampi(levels, 1, 40)
	var made := 0
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var jut := float(all.get(_edge_key(a, b), 0.0))
		if jut <= 0.0 or (only >= 0 and i != only):
			continue
		made += 1
		var edge := a.distance_to(b)
		var dir := (b - a) / edge
		var out := _outward(poly, a, dir, edge)
		var o3 := Vector3(out.x, 0.0, out.y)
		var d3 := Vector3(dir.x, 0.0, dir.y)
		var a2 := a + dir * JUT_INSET
		var b2 := b - dir * JUT_INSET
		var fa := a2 + out * jut
		var fb := b2 + out * jut
		var v := func(p: Vector2, y: float) -> Vector3: return Vector3(p.x, y, p.y)
		map._quad_facing(st, faces, v.call(fa, y0), v.call(fb, y0), v.call(fb, h), v.call(fa, h), o3)
		map._quad_facing(st, faces, v.call(a2, y0), v.call(fa, y0), v.call(fa, h), v.call(a2, h), -d3)
		map._quad_facing(st, faces, v.call(b2, y0), v.call(fb, y0), v.call(fb, h), v.call(b2, h), d3)
		map._quad_facing(st, faces, v.call(a2, y0), v.call(b2, y0), v.call(fb, y0), v.call(fa, y0), Vector3.DOWN)
		map._quad_facing(st, faces, v.call(a2, h), v.call(b2, h), v.call(fb, h), v.call(fa, h), Vector3.UP)
	return made


## The logs under a standing-out wall (drawn with the facade, near only). A dark board ceiling
## under the floor, then round logs packed close at uneven gaps, each its own length and thickness,
## a little sagging at its end, here and there a shorter one under it (the corbel's second course);
## whitewashed with the wall on most houses, bare thuya on one in three. (Part 18's even row of
## pale logs read as a stair from the lane.) Each log is its lower half only, the upper half
## being hidden by the boards, with a lid on the bit that stands out past the wall.
static func kbou(st: SurfaceTool, a: Vector2, dir: Vector2, out: Vector2, edge: float, y0: float, jut: float) -> void:
	var o3 := Vector3(out.x, 0.0, out.y)
	var d3 := Vector3(dir.x, 0.0, dir.y)
	var run := edge - JUT_INSET * 2.0 - 0.2
	var hw := posmod(hash(Vector2i(roundi(a.x * 10.0), roundi(a.y * 10.0))), 1000)
	var col := KBOU if hw % 3 == 0 else KBOU_LIMED
	var cut := col.lightened(0.25) if hw % 3 == 0 else col.darkened(0.12)
	var ceiling_a := a + dir * (JUT_INSET + 0.02)
	var ceiling_b := a + dir * (JUT_INSET + run + 0.18)
	if _old_kbou:
		_old_logs(st, a, dir, o3, run, hw, y0, jut, KBOU if hw % 3 == 0 else KBOU_LIMED, (KBOU if hw % 3 == 0 else KBOU_LIMED).lightened(0.25))
		return
	var ceiling := y0 - 0.012
	_board(st, ceiling_a, ceiling_b, out, jut, ceiling, KBOU_BOARDS if hw % 3 == 0 else KBOU_BOARDS_LIMED)
	var along := 0.0
	var k := 0
	while along <= run + 0.001:
		var hk := posmod(hash(Vector3i(hw, k, 7)), 1000)
		var r := 0.062 + float(hk % 5) * 0.006
		var at := a + dir * (JUT_INSET + 0.1 + along)
		var foot := Vector3(at.x, ceiling - 0.002, at.y)
		var reach := jut + 0.04 + float((hk / 5) % 6) * 0.02
		var tip := foot + o3 * reach + Vector3.DOWN * float((hk / 30) % 4) * 0.008 + d3 * (float((hk / 120) % 5) - 2.0) * 0.008
		_half_log(st, foot, tip, r, r * 0.9, col)
		_lid(st, foot + o3 * jut, tip, r * 0.9, col)
		_half_cap(st, tip, o3, r * 0.9, cut)
		if hk % 7 == 3 and reach > 0.3:
			var low := foot - Vector3.UP * (r + r * 0.85)
			var low_tip := low + o3 * (reach * (0.45 + float(hk % 3) * 0.08))
			_half_log(st, low, low_tip, r * 0.85, r * 0.8, col, true)
			_cap(st, low_tip, o3, r * 0.7, cut)
		along += KBOU_STEP * (0.75 + float((hk / 600) % 2) * 0.1 + float(hk % 4) * 0.06)
		k += 1


## Part 18's logs (WOW_OLD_KBOU=1, for the before/after): an even row, full round.
static func _old_logs(st: SurfaceTool, a: Vector2, dir: Vector2, o3: Vector3, run: float, hw: int, y0: float, jut: float, col: Color, cut: Color) -> void:
	var n := maxi(2, floori(run / 0.36) + 1)
	var gap := run / (n - 1)
	for k in n:
		var at := a + dir * (JUT_INSET + 0.1 + gap * k)
		var r := 0.06 + float(posmod(hash(Vector2i(hw, k)), 3)) * 0.008
		var foot := Vector3(at.x, y0 - r, at.y)
		_round_limb(st, foot, foot + o3 * (jut + 0.07), r, r * 0.92, col)
		_cap(st, foot + o3 * (jut + 0.07), o3, r * 0.85, cut)
		if k % 3 == 1:
			var low := foot - Vector3.UP * (r * 2.1)
			_round_limb(st, low, low + o3 * (jut * 0.5), r * 0.9, r * 0.85, col)
			_cap(st, low + o3 * (jut * 0.5), o3, r * 0.75, cut)


## The boards under a standing-out floor, from the wall out to its face along `a`..`b`, facing down
static func _board(st: SurfaceTool, a: Vector2, b: Vector2, out: Vector2, jut: float, y: float, col: Color) -> void:
	var p0 := Vector3(a.x, y, a.y)
	var p1 := Vector3(b.x, y, b.y)
	var q0 := p0 + Vector3(out.x, 0.0, out.y) * jut
	var q1 := p1 + Vector3(out.x, 0.0, out.y) * jut
	# (Measured in the render: the quad shows from below when its turn from `p1 - p0` to `q0 - p0`
	# is clockwise seen from above.)
	var up := (p1 - p0).cross(q0 - p0).y > 0.0
	var tri := [p0, q1, p1, p0, q0, q1] if not up else [p0, p1, q1, p0, q1, q0]
	for v: Vector3 in tri:
		st.set_color(col)
		st.set_normal(Vector3.DOWN)
		st.add_vertex(v)


## A log's lower half (three faces) from `a` to `b`; with `whole` the upper half too (a log of the
## second course hangs free under the first).
static func _half_log(st: SurfaceTool, a: Vector3, b: Vector3, r0: float, r1: float, col: Color, whole := false) -> void:
	var axis := (b - a).normalized()
	var u := axis.cross(Vector3.UP).normalized()
	var v := axis.cross(u).normalized()
	# (v points down, so the first three faces are the lower half; wound as _round_limb's.)
	var sides := 6 if whole else 3
	for s in sides:
		var a0 := PI * s / 3.0
		var a1 := PI * (s + 1) / 3.0
		var c0 := u * cos(a0) + v * sin(a0)
		var c1 := u * cos(a1) + v * sin(a1)
		for q: Array in [[a + c0 * r0, c0], [a + c1 * r0, c1], [b + c1 * r1, c1], [a + c0 * r0, c0], [b + c1 * r1, c1], [b + c0 * r1, c0]]:
			st.set_color(col)
			st.set_normal(q[1])
			st.add_vertex(q[0])


## The flat top of a half log where it stands out past the wall's face, from `a` to `b`, facing up.
static func _lid(st: SurfaceTool, a: Vector3, b: Vector3, r: float, col: Color) -> void:
	var axis := (b - a).normalized()
	var u := axis.cross(Vector3.UP).normalized() * r
	for q: Vector3 in [a - u, b + u, b - u, a - u, a + u, b + u]:
		st.set_color(col)
		st.set_normal(Vector3.UP)
		st.add_vertex(q)


## A half log's cut end facing `o3`: the square's lower half, from the log's middle down `r`.
static func _half_cap(st: SurfaceTool, c: Vector3, o3: Vector3, r: float, col: Color) -> void:
	var u := o3.cross(Vector3.UP).normalized() * r
	var v := Vector3.UP * r
	for q: Vector3 in [c - u - v, c - u, c + u, c - u - v, c + u, c + u - v]:
		st.set_color(col)
		st.set_normal(o3)
		st.add_vertex(q)


## A log's cut end facing `o3`: a square across it (two triangles), wound to be seen from outside.
static func _cap(st: SurfaceTool, c: Vector3, o3: Vector3, r: float, col: Color) -> void:
	var u := o3.cross(Vector3.UP).normalized() * r
	var v := Vector3.UP * r
	for q: Vector3 in [c - u - v, c - u + v, c + u + v, c - u - v, c + u + v, c + u - v]:
		st.set_color(col)
		st.set_normal(o3)
		st.add_vertex(q)


## Which buildings have shops and each one's look, by its outline's middle: kept in the map's data
## before the facades are drawn on other threads (they may not touch the node).
static func prepare(map: CityMap) -> void:
	var data: Dictionary = map.data
	if not _old_roads:
		clear_roads(map.data)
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
	plazas(map)
	if not _old_jut:
		plan_juts(map)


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
		elif st.has_meta("wares"):
			# (Our own room full of goods behind it, and what it sells on the step: OwnWares. Its board
			# says the same, shop_signs.)
			var wares: OwnWares.Batch = st.get_meta("wares")
			var fall := (st.get_meta("fall_tag") as Color).r if st.has_meta("fall_tag") else 0.0
			var room := OwnWares.room_at(at)
			wares.front(room, Vector3(at.x, 0.13, at.y) + o3 * 0.035, d3, o3, w, top - 0.45, fall)
			OwnWares.set_out(wares, room, Vector3(at.x, 0.0, at.y) + o3 * 0.42, d3, o3, w * 0.9, 0.4, top - 0.35, h, fall)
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
		if not shut and (h / 100000 + h / 7) % 2 == 0:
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


## Window shutters (Dec 14): the wooden persiennes of Algiers' and Tripoli's houses, louvred (fixed
## slanted slats in a frame), in the house's own paint, its door's (maghrebi_shutter: the style's
## four paints in one 2 x 2 atlas, drawn by tools/assets/maghrebi_shutter_texture.py; the openings
## shader's shutter panel, its UV riding in the vertex colour). Of ten windows four shut, three
## with both leaves folded back against the wall beside it, two with one leaf open, one with none
## (the iron bars). They were two flat painted planks with three lines down them, shut on two in
## three windows, each window its own colour; two quads a window now where those were ten.
const SHUTTER_SET := "maghrebi_shutter"
const SHUTTERS_SHUT := 4
const SHUTTERS_OPEN := 3
const SHUTTERS_HALF := 2
static var _old_shutters := OS.get_environment("WOW_OLD_SHUTTERS") == "1"
static var _shutter_ok := not _old_shutters and ResourceLoader.exists(MapKit.TEXTURES % [SHUTTER_SET, SHUTTER_SET, "diff", "1k"])


## The shutters' atlas on the openings' material (CityMap._openings_material).
static func shutter_textures(mat: ShaderMaterial) -> void:
	if not _shutter_ok:
		return
	for map: String in ["diff", "rough"]:
		var path := MapKit.TEXTURES % [SHUTTER_SET, SHUTTER_SET, map, "1k"]
		if ResourceLoader.exists(path):
			mat.set_shader_parameter("shutter_tex" if map == "diff" else "shutter_rough", load(path))


## A window's shutters (CityMap._window_dress), `face` the window's middle at the shutters' depth,
## `paint` the house's paint (0..3, its door's). False where the window has none (its bars instead).
static func shutters(st: SurfaceTool, face: Vector2, dir: Vector2, out: Vector2, width: float, y0: float, height: float, paint: int, wh: int) -> bool:
	if not _shutter_ok or paint < 0:
		return false
	var pick := posmod(wh / 7, 10)
	if pick >= SHUTTERS_SHUT + SHUTTERS_OPEN + SHUTTERS_HALF:
		return false
	var cu := float(paint % 2) * 0.5
	var cv := float(paint / 2) * 0.5
	var leaf := width * 0.5
	# Which leaves are open: both, or one (the left or the right, by the window).
	var open_l := pick >= SHUTTERS_SHUT and (pick < SHUTTERS_SHUT + SHUTTERS_OPEN or posmod(wh / 3, 2) == 0)
	var open_r := pick >= SHUTTERS_SHUT and (pick < SHUTTERS_SHUT + SHUTTERS_OPEN or not open_l)
	for side: float in [-1.0, 1.0]:
		var open := open_l if side < 0.0 else open_r
		# Its half of the pair in the atlas; open, folded back flat against the wall outside the
		# window's surround, it shows the same face turned about its hinge (mirrored).
		var u0 := cu + (0.004 if side < 0.0 else 0.25)
		var u1 := cu + (0.25 if side < 0.0 else 0.496)
		var c := face + dir * side * leaf * 0.5
		if open:
			c = face - out * 0.02 + dir * side * (width * 0.5 + 0.1 + leaf * 0.5)
			var tmp := u0
			u0 = u1
			u1 = tmp
		_shutter_leaf(st, c, dir, out, leaf - 0.02, y0 + 0.01, height - 0.02, u0, u1, cv + 0.004, cv + 0.496)
	return true


## One leaf as a quad carrying its part of the atlas (u0..u1 across, v0..v1 down).
static func _shutter_leaf(st: SurfaceTool, c: Vector2, dir: Vector2, out: Vector2, width: float, y0: float, height: float, u0: float, u1: float, v0: float, v1: float) -> void:
	if dir.y * out.x - dir.x * out.y < 0.0:
		dir = -dir
		var tmp := u0
		u0 = u1
		u1 = tmp
	var l := c - dir * width * 0.5
	var r := c + dir * width * 0.5
	var n3 := Vector3(out.x, 0, out.y)
	var vs := [Vector3(l.x, y0, l.y), Vector3(r.x, y0, r.y), Vector3(r.x, y0 + height, r.y),
			Vector3(l.x, y0, l.y), Vector3(r.x, y0 + height, r.y), Vector3(l.x, y0 + height, l.y)]
	var us := [u0, u1, u1, u0, u1, u0]
	var vv := [v1, v1, v0, v1, v0, v0]
	for k in 6:
		st.set_color(Color(us[k], vv[k], 0.0, CityMap.PART_SHUTTER))
		st.set_normal(n3)
		st.add_vertex(vs[k])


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
		kind: String, door: bool, jut := 0.0, y0 := 0.0) -> void:
	if kind in ["mosque", "worship", "fort", "landmark", "roof"] or edge < 2.2 or not _in_area(map, a + dir * edge * 0.5):
		return
	var o3 := Vector3(out.x, 0.0, out.y)
	var d3 := Vector3(dir.x, 0.0, dir.y)
	if door:
		var m := a + dir * edge * 0.5
		_box(map, st, Vector3(m.x, 0.0, m.y) + o3 * 0.2, d3, o3, Vector3(1.6, 0.16, 0.36), STONE_STEP)
	var eh := posmod(hash(Vector2i(roundi(a.x * 5.0), roundi(a.y * 5.0))), 100000)
	# (A wall that stands out from `y0` up, `jut` out: what hangs on the wall up there goes on its face
	# instead, or under its logs; part 19 had them inside it. WOW_OLD_PIPES=1: as part 19.)
	if _old_pipes:
		jut = 0.0
	# The cable along the wall, under the roof's edge (one wall in three), or under the logs.
	var cable_y := minf(h - 0.45, 3.3)
	if jut > 0.0:
		cable_y = minf(cable_y, y0 - 0.35)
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
		var lantern_at := mid
		var lantern_y := minf(h - 0.5, 3.4)
		if jut > 0.0 and _under_jut(piece * (p + 0.5), edge):
			lantern_at = mid + out * jut
			lantern_y = y0 + 0.45
		if lantern:
			_lantern(map, st, lantern_at, dir, out, lantern_y)
		elif (hp / 100) % 100 < 9 and h >= 3.0:
			if jut > 0.0 and _under_jut(piece * (p + 0.85), edge):
				_pipe_jut(map, st, mid + dir * (piece * 0.35), dir, out, h, y0, jut)
			else:
				_pipe(map, st, mid + dir * (piece * 0.35), dir, out, h)
		if (hp / 10000) % 100 < 7 and not door:
			_box(map, st, Vector3(mid.x, 1.25, mid.y) + o3 * 0.03, d3, o3, Vector3(0.34, 0.44, 0.16), Color(0.342, 0.342, 0.319))
			map._opening(st, mid + dir * 0.1 + out * 0.01, dir, out, 0.025, 1.69, cable_y - 1.69, CABLE)
		# A wire across the lane to the house opposite.
		if (lantern or eh % 3 == 0) and (hp / 7) % 100 < 35:
			_wire(map, st, lantern_at if lantern else mid, out, cable_y if not lantern else lantern_y + 0.3, hp)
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


## Whether a point `t` along a standing-out wall of length `edge` is under its box (JUT_INSET in from
## each corner, and a pipe's width more).
static func _under_jut(t: float, edge: float) -> bool:
	return t > JUT_INSET - 0.1 and t < edge - JUT_INSET + 0.1


## A drainpipe on a wall that stands out from `y0` up: up the wall to under the logs, a bend out past
## them (the swan neck) and up the standing-out face to the roof's edge.
static func _pipe_jut(map: CityMap, st: SurfaceTool, at: Vector2, dir: Vector2, out: Vector2, h: float, y0: float, jut: float) -> void:
	var o3 := Vector3(out.x, 0.0, out.y)
	var d3 := Vector3(dir.x, 0.0, dir.y)
	var col := Color(0.42, 0.42, 0.4) if posmod(hash(at), 2) == 0 else Color(0.2, 0.17, 0.14)
	var low := y0 - 0.4
	_box(map, st, Vector3(at.x, 0.25, at.y) + o3 * 0.08, d3, o3, Vector3(0.1, low - 0.25, 0.1), col)
	_box(map, st, Vector3(at.x, 0.06, at.y) + o3 * 0.16, d3, o3, Vector3(0.11, 0.2, 0.26), col)
	var foot := Vector3(at.x, low - 0.02, at.y) + o3 * 0.08
	var top := Vector3(at.x, y0 + 0.12, at.y) + o3 * (jut + 0.08)
	_round_limb(st, foot, top, 0.055, 0.055, col)
	_box(map, st, Vector3(at.x, y0 + 0.08, at.y) + o3 * (jut + 0.08), d3, o3, Vector3(0.1, h - 0.1 - (y0 + 0.08), 0.1), col)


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
				var aspect := OwnWares.SIGN_ASPECT
				if OwnWares.signs_ready():
					pick = OwnWares.sign_of(OwnWares.room_at(at), hh / 2) + 1
				else:
					if not texs.has(pick):
						texs[pick] = load(CityMap.SIGN_DIR % pick)
					var tex: Texture2D = texs[pick]
					aspect = float(tex.get_width()) / tex.get_height()
				var w := edge / bays - 0.5
				var height := 0.5
				var width := minf(height * aspect, w + 0.2)
				height = width / aspect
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


# --- The seafront where a player lands (Tripoli's corniche and its old harbour)

## Each bank of the water inside the fighting area (and SEA_REACH past it), in pieces SEA_STEP long:
## the open sea's faced with a sea wall, its coping and a painted iron railing, broken rocks piled
## in the water below, and a paved promenade behind it with benches toward the sea, lamps, bins and
## now and then a tea kiosk with plastic tables; a closed harbour's (smaller than HARBOUR_AREA) with
## a stone quay, iron bollards, crates and nets, and wooden fishing boats moored bow-in. Not where a
## street meets the bank or a house stands on it. Solid where it stands up (railing, benches,
## kiosks, lamps, boats) on the server too; drawn in SEA_CHUNK squares, SEA_FAR off at most.
const SEA_REACH := 30.0
const SEA_STEP := 3.0
const SEA_FAR := 520.0
## The seafront's and boulevards' meshes in squares this wide, not CityMap.FLAT_CHUNK's 600 m: a
## 600 m square was drawn whole whenever any corner of it was in range, its far end too (143k
## triangles seen from Tripoli's old streets, Dec 14).
const SEA_CHUNK := 120.0
## The small furniture (benches, lamps, bins, kiosks and their tables, rocks, nets and crates) in
## their own meshes, to this many metres at most, and half the tier's detail distance on a phone's
## low tier: from farther they are a few pixels.
const PROPS_FAR := 160.0
## Each chunk's furniture tool, by its ground's tool (seafront() fills and empties it).
static var _props := {}
const PROMENADE_W := 5.0
const COPING_W := 0.7
const COPING_Y := 0.35
const HARBOUR_AREA := 200000.0
const WATER_MIN := 5000.0
const SEA_WALL := Color(0.48, 0.46, 0.42, 0.6)
const COPING := Color(0.72, 0.7, 0.65, 0.6)
const PAVING := [Color(0.53, 0.5, 0.44, 0.8), Color(0.47, 0.31, 0.26, 0.8)]
const TILE := 1.5
const PAVING_BAND := Color(0.44, 0.31, 0.24, 0.8)
const RAIL_POST := Color(0.84, 0.84, 0.81)
const RAIL_BAR := Color(0.12, 0.4, 0.55)
const ROCKS := [Color(0.4, 0.38, 0.35, 0.4), Color(0.47, 0.44, 0.4, 0.4), Color(0.33, 0.31, 0.29, 0.4), Color(0.52, 0.49, 0.44, 0.4), Color(0.38, 0.34, 0.29, 0.4)]
const LAMP_IRON := Color(0.1, 0.16, 0.13)
const BENCH_WOOD := Color(0.5, 0.33, 0.2, 0.2)
const BIN_GREEN := Color(0.18, 0.36, 0.25)
## Cover on the walks (Dec 14): a cast-concrete planter (its stone part) with a clipped shrub, and
## now and then a sandbag nest the army left on the corniche.
const PLANTER := Color(0.6, 0.58, 0.54, 0.6)
const PLANTER_SOIL := Color(0.2, 0.15, 0.11)
const SHRUB := Color(0.2, 0.33, 0.15, 0.3)  # (alpha 0.3: the seafront material's leaves, as the street trees, Dec 14)
const SANDBAG := Color(0.6, 0.53, 0.38)
const PLANTER_SIZE := Vector3(1.4, 0.95, 1.2)
const NEST_W := 2.8
const NEST_WING := 1.4
const NEST_H := 1.05
static var _old_cover := OS.get_environment("WOW_OLD_COVER") == "1"
const KIOSK_PAINT := [[Color(0.92, 0.9, 0.84), Color(0.14, 0.42, 0.6)], [Color(0.9, 0.86, 0.74), Color(0.2, 0.45, 0.3)],
	[Color(0.95, 0.93, 0.88), Color(0.62, 0.18, 0.14)]]
const PLASTIC := [Color(0.94, 0.94, 0.92), Color(0.75, 0.15, 0.12), Color(0.16, 0.32, 0.62), Color(0.94, 0.94, 0.92)]
const QUAY_STONE := Color(0.55, 0.5, 0.42, 0.6)
const QUAY_PAVING := Color(0.43, 0.41, 0.37, 0.8)
const BOLLARD := Color(0.12, 0.1, 0.09)
## Fishing boats: [hull, band along the gunwale, trim], as Tripoli's are painted.
const BOAT_PAINT := [[Color(0.93, 0.93, 0.9), Color(0.14, 0.4, 0.66), Color(0.75, 0.16, 0.12)],
	[Color(0.16, 0.38, 0.62), Color(0.93, 0.93, 0.9), Color(0.85, 0.65, 0.15)],
	[Color(0.93, 0.93, 0.9), Color(0.2, 0.5, 0.3), Color(0.14, 0.4, 0.66)],
	[Color(0.85, 0.3, 0.18), Color(0.93, 0.93, 0.9), Color(0.14, 0.3, 0.55)],
	[Color(0.93, 0.9, 0.82), Color(0.75, 0.16, 0.12), Color(0.2, 0.2, 0.2)]]
const BOAT_WOOD := Color(0.55, 0.4, 0.26, 0.2)
const NETS := [Color(0.2, 0.36, 0.22), Color(0.85, 0.42, 0.12), Color(0.2, 0.3, 0.55)]


## The tool the furniture of `st`'s chunk is drawn with (null on the server, where `st` is).
static func _p(st: SurfaceTool) -> SurfaceTool:
	return _props.get(st, st) if st else null


## A chunk's tools: its ground's, and (in _props) its furniture's.
static func _chunk_tool(tools: Dictionary, mid: Vector2) -> SurfaceTool:
	var key := Vector2i(floori(mid.x / SEA_CHUNK), floori(mid.y / SEA_CHUNK))
	if not tools.has(key):
		var s2 := SurfaceTool.new()
		s2.begin(Mesh.PRIMITIVE_TRIANGLES)
		var s3 := SurfaceTool.new()
		s3.begin(Mesh.PRIMITIVE_TRIANGLES)
		tools[key] = s2
		_props[s2] = s3
	return tools[key]


static func seafront(map: CityMap) -> Dictionary:
	var counts := {"wall_m": 0.0, "quay_m": 0.0, "benches": 0, "lamps": 0, "kiosks": 0, "boats": 0, "rocks": 0, "paved_m": 0.0, "trees": 0,
		"open_run_max_m": 0.0, "open_run_mean_m": 0.0}
	# (The promenade's longest stretch with nothing to crouch behind, and the mean stretch: a player
	# caught on it runs that far under fire.)
	var runs: Array[float] = []
	var segs: Array = CityMap.GulfStyle._street_segments(map, map._play_centre, map.area_half * 1.5 + 80.0)
	var body := StaticBody3D.new()
	body.name = "Seafront"
	body.set_meta("surface", 2)
	map.add_child(body)
	_young_palms.clear()
	for k in _own_trees.size():
		_own_trees[k].clear()
		_own_kiosks[k].clear()
	_own_shrubs.clear()
	var tools := {}
	var reach := map.area_half + SEA_REACH
	for e: Array in map._deep_water:
		var ring: PackedVector2Array = e[1]
		var area := absf(_ring_area(ring))
		# (A fountain's basin or a pond is no harbour: Algiers' square has one.)
		if area < WATER_MIN:
			continue
		var harbour := area < HARBOUR_AREA
		var carry := 0.0
		var k := 0
		var run := 0.0
		for i in ring.size():
			var a := ring[i]
			var b := ring[(i + 1) % ring.size()]
			var length := a.distance_to(b)
			if length < 0.5:
				continue
			var d := (b - a) / length
			var t := -carry
			while t + SEA_STEP <= length:
				var p0 := a + d * maxf(t, 0.0)
				var p1 := a + d * (t + SEA_STEP)
				t += SEA_STEP
				var mid := (p0 + p1) * 0.5
				if absf(mid.x - map._play_centre.x) > reach or absf(mid.y - map._play_centre.y) > reach:
					run = _end_run(runs, run)
					continue
				var n := Vector2(-d.y, d.x)
				if map._in_water(mid + n * 2.0):
					n = -n
				if map._in_water(mid + n * 2.0) or not map._in_water(mid - n * 2.0):
					run = _end_run(runs, run)
					continue
				if CityMap.GulfStyle._near_street(segs, mid + n * 1.5, 0.5) or map._in_building(mid + n * 1.5):
					run = _end_run(runs, run)
					continue
				k += 1
				var hp := posmod(hash(Vector2i(roundi(mid.x * 2.0), roundi(mid.y * 2.0))), 1000003)
				var st: SurfaceTool = null if map.server_only else _chunk_tool(tools, mid)
				if harbour:
					_quay_piece(map, st, body, p0, p1, d, n, k, hp, counts)
				elif _sea_piece(map, st, body, segs, p0, p1, d, n, k, hp, counts):
					run = _end_run(runs, run)
				else:
					run += SEA_STEP
			carry = length - t
		_end_run(runs, run)
	for r: float in runs:
		counts["open_run_max_m"] = maxf(counts["open_run_max_m"], r)
		counts["open_run_mean_m"] += r / runs.size()
	_plaza_ground(map, tools, segs, counts)
	_boulevards(map, tools, body, segs, counts)
	if not _old_streets and not _old_cover:
		_open_ground(map, tools, body, counts)
	if not _old_beds:
		_grass_beds(map, tools, map.area_half + PLAZA_FAR, counts)
	if map.server_only:
		return counts
	for e: Array in map.get_meta("round_kiosks", []):
		_kiosk_round(map, _chunk_tool(tools, e[0]), e[0], e[1], e[2])
		counts["round_kiosks"] = counts.get("round_kiosks", 0) + 1
	if map.has_meta("round_kiosks"):
		map.remove_meta("round_kiosks")
	var m := seafront_material()
	# (The ground to the tier's detail distance, as the houses' windows: on a phone's low tier 260 m,
	# not 520; the furniture to half that, PROPS_FAR at most.)
	var far := minf(SEA_FAR, map.detail_distance) if map.detail_distance > 0.0 else SEA_FAR
	var near := minf(PROPS_FAR, far * 0.5)
	for key: Vector2i in tools:
		var st: SurfaceTool = tools[key]
		for part in 2:
			var tool: SurfaceTool = st if part == 0 else _props[st]
			tool.set_material(m)
			var mesh := tool.commit()
			if mesh.get_surface_count() == 0:
				continue
			var mi := MeshInstance3D.new()
			mi.name = ("Seafront_%d_%d" if part == 0 else "SeafrontProps_%d_%d") % [key.x, key.y]
			mi.mesh = mesh
			mi.visibility_range_end = far if part == 0 else near
			mi.visibility_range_end_margin = 10.0
			map._detail_nodes.append(mi)
			map.add_child(mi)
	_props.clear()
	# The squares' young palms as the street palms' models, smaller, in the street palms' own
	# multimeshes (city_map.gd _street_props leaves them to be drawn here): no draws of their own.
	if map.has_meta("palms_pending"):
		var palms: Array[Transform3D] = map.get_meta("palms_pending")
		map.remove_meta("palms_pending")
		counts["young_palm_models"] = _young_palms.size()
		palms.append_array(_young_palms)
		map._draw_palms(palms)
	_young_palms.clear()
	# (Our own trees, OwnWares.tree: the two kinds a multimesh each a square.)
	var level := map._gfx_level()
	for k in _own_trees.size():
		if not _own_trees[k].is_empty():
			map._instances(OwnWares.tree("ficus_%d" % k), _own_trees[k], TREE_SEEN[level], level >= 1, 0.0, [], 100.0)
			_own_trees[k].clear()
		if not _own_kiosks[k].is_empty():
			map._instances(OwnWares.named_mesh("promenade_kiosk_%d" % k), _own_kiosks[k], TREE_SEEN[level], level >= 1, 0.0, [], 100.0)
			_own_kiosks[k].clear()
	if not _own_shrubs.is_empty():
		map._instances(OwnWares.tree("shrub"), _own_shrubs, TREE_SEEN[level] * 0.6, level >= 2, 0.0, [], 100.0)
		_own_shrubs.clear()
	return counts


## The seafront's and boulevards' material (maghrebi_seafront.gdshader): the parts' own colours, and
## where the vertex alpha says paving, masonry, rock or wood a scanned set's detail and relief over
## them (each set CC0, Poly Haven: docs/ASSETS.md). Plain vertex colour in the bare test maps.
const SEAFRONT_SETS := {"paving": ["concrete_wall_008", Vector3(0.266, 0.236, 0.162)],
	"stone": ["large_sandstone_blocks_01", Vector3(0.289, 0.235, 0.139)],
	"rock": ["rock_face_03", Vector3(0.226, 0.141, 0.081)], "wood": ["old_planks_02", Vector3(0.121, 0.09, 0.062)],
	"leaves": ["neem_leaves", Vector3(0.06, 0.116, 0.02)]}
static var _seafront_mat: Material
static func seafront_material() -> Material:
	if _seafront_mat and not MapKit.bare:
		return _seafront_mat
	if MapKit.bare:
		var plain := StandardMaterial3D.new()
		plain.vertex_color_use_as_albedo = true
		plain.vertex_color_is_srgb = true
		plain.roughness = 0.88
		plain.cull_mode = BaseMaterial3D.CULL_DISABLED
		return plain
	var m := ShaderMaterial.new()
	m.shader = load("res://scenes/maps/maghrebi_seafront.gdshader")
	for part: String in SEAFRONT_SETS:
		var set_name: String = SEAFRONT_SETS[part][0]
		m.set_shader_parameter(part + "_tex", load(MobileRes.pick(MapKit.TEXTURES % [set_name, set_name, "diff", "1k"])))
		if part != "leaves":
			m.set_shader_parameter(part + "_nor", load(MobileRes.pick(MapKit.TEXTURES % [set_name, set_name, "nor_gl", "1k"])))
		m.set_shader_parameter(part + "_mean", SEAFRONT_SETS[part][1])
	# (The relief off on the low tier, and on again when the player raises it.)
	var loop := Engine.get_main_loop() as SceneTree
	var settings: Node = loop.root.get_node_or_null("Settings") if loop else null
	if settings:
		var tier := func() -> void: m.set_shader_parameter("fine", int(settings.get("graphics")) > 0)  # (Quality.LOW; by number: the scripts the test runners load before the autoloads cannot name Quality, which names Settings)
		tier.call()
		settings.connect("changed", tier)
	_seafront_mat = m
	return m


## The Mediterranean off Tripoli's corniche and Algiers' port: clear blue, turquoise over the shallows
## by the wall, not the Gulf's green-grey the cities' water had (the owner, Dec 13: 4/10 on the look).
## On a phone the still water (CityMap._water's plain material) gets the same blue.
const SEA_DEEP := Color(0.02, 0.15, 0.27)
const SEA_SHALLOW := Color(0.07, 0.42, 0.5)
const SEA_BANK := Color(0.14, 0.47, 0.5)
static func sea(mat: Material) -> void:
	if mat is ShaderMaterial:
		(mat as ShaderMaterial).set_shader_parameter("deep", SEA_DEEP)
		(mat as ShaderMaterial).set_shader_parameter("shallow", SEA_SHALLOW)
		(mat as ShaderMaterial).set_shader_parameter("bank", SEA_BANK)
	elif mat is StandardMaterial3D:
		var still := mat as StandardMaterial3D
		still.albedo_color = Color(0.06, 0.3, 0.45)
		still.emission = Color(0.03, 0.15, 0.24)
		still.roughness = 0.18
		still.metallic_specular = 0.6


static func _ring_area(ring: PackedVector2Array) -> float:
	var s := 0.0
	for i in ring.size():
		var a := ring[i]
		var b := ring[(i + 1) % ring.size()]
		s += a.x * b.y - b.x * a.y
	return s * 0.5


static func _v3(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)


static func _solid(body: StaticBody3D, at: Vector3, size: Vector3, yaw: float) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.transform = Transform3D(Basis(Vector3.UP, yaw), at)
	body.add_child(shape)


## A piece of the open sea's bank: the wall, its coping and railing, the rocks, the promenade.
## A promenade's open stretch ended (by cover, a street, a house or the area's edge): kept, if any.
static func _end_run(runs: Array[float], run: float) -> float:
	if run > 0.0:
		runs.append(run)
	return 0.0


## True where the piece has something a player can crouch behind (a bench, a kiosk).
static func _sea_piece(map: CityMap, st: SurfaceTool, body: StaticBody3D, segs: Array, p0: Vector2, p1: Vector2,
		d: Vector2, n: Vector2, k: int, hp: int, counts: Dictionary) -> bool:
	var mid := (p0 + p1) * 0.5
	var d3 := Vector3(d.x, 0.0, d.y)
	var n3 := Vector3(n.x, 0.0, n.y)
	var yaw := atan2(d.x, d.y)
	counts["wall_m"] += SEA_STEP
	# The railing, solid along the coping (a little past the piece's ends, so no gap is left).
	_solid(body, _v3(mid + n * (COPING_W * 0.5), 0.75), Vector3(0.3, 1.5, SEA_STEP + 0.1), yaw)
	# How deep the promenade can be here: short of a street or a house behind it.
	var w := PROMENADE_W
	while w > 1.5 and (CityMap.GulfStyle._near_street(segs, mid + n * (COPING_W + w), 0.2) or map._in_building(mid + n * (COPING_W + w))):
		w -= 0.5
	# Benches toward the sea, a lamp, a bin (solid where they stand).
	var back := COPING_W + w
	_paved(map, PackedVector2Array([p0, p1, p1 + n * back, p0 + n * back]))
	var cover := false
	if k % 8 == 0 and w >= 3.0:
		_solid(body, _v3(mid + n * (COPING_W + 1.6), 0.45), Vector3(1.9, 0.9, 0.6), yaw + PI * 0.5)
		counts["benches"] += 1
		cover = true
	if k % 10 == 5:
		_solid(body, _v3(mid + n * (back - 0.35), 2.0), Vector3(0.2, 4.0, 0.2), yaw)
		counts["lamps"] += 1
	var kiosk := k % 40 == 20 and w >= 4.0
	var kc := mid + n * (back + 1.6)
	if kiosk and (map._in_building(kc) or CityMap.GulfStyle._near_street(segs, kc, 1.6) or map._in_water(kc)):
		kiosk = false
	if kiosk:
		_solid(body, _v3(kc, 1.35), Vector3(2.6, 2.7, 2.6), yaw)
		counts["kiosks"] += 1
		cover = true
	# A planter toward the land halfway between two benches (so the walk is never more than about
	# 9 m without something to crouch behind, and the long view down it is broken), and every 150 m
	# or so a sandbag nest across the middle of a wide walk, open toward the land.
	var planter := not _old_cover and k % 8 == 4 and w >= 3.5 and not kiosk
	var pc := mid + n * (back - 0.2 - PLANTER_SIZE.z * 0.5)
	if planter:
		_solid(body, _v3(pc, PLANTER_SIZE.y * 0.5), Vector3(PLANTER_SIZE.z, PLANTER_SIZE.y, PLANTER_SIZE.x), yaw)
		counts["planters"] = counts.get("planters", 0) + 1
		map.cover_spots.append(pc)
		cover = true
	var nest := not _old_cover and k % 50 == 30 and w >= 4.0
	var nc := mid + n * (COPING_W + 1.5)
	if nest:
		_solid(body, _v3(nc, NEST_H * 0.5), Vector3(0.6, NEST_H, NEST_W), yaw)
		for side: float in [-1.0, 1.0]:
			_solid(body, _v3(nc + d * side * (NEST_W * 0.5 - 0.3) + n * (NEST_WING * 0.5), NEST_H * 0.5), Vector3(NEST_WING, NEST_H, 0.6), yaw)
		counts["nests"] = counts.get("nests", 0) + 1
		map.cover_spots.append(nc + n * (NEST_WING * 0.5))
		cover = true
	if st == null:
		return cover
	# The wall's face into the water, the coping's top and its land-side lip.
	var w0 := p0 - n * 0.05
	var w1 := p1 - n * 0.05
	map._tri(st, _v3(w0, -1.4), _v3(w1, -1.4), _v3(w1, COPING_Y), SEA_WALL.darkened(0.1))
	map._tri(st, _v3(w0, -1.4), _v3(w1, COPING_Y), _v3(w0, COPING_Y), SEA_WALL.darkened(0.1))
	var c0 := p0 + n * COPING_W
	var c1 := p1 + n * COPING_W
	map._tri(st, _v3(w0, COPING_Y), _v3(w1, COPING_Y), _v3(c1, COPING_Y), COPING)
	map._tri(st, _v3(w0, COPING_Y), _v3(c1, COPING_Y), _v3(c0, COPING_Y), COPING)
	map._tri(st, _v3(c0, COPING_Y), _v3(c1, COPING_Y), _v3(c1, 0.0), SEA_WALL)
	map._tri(st, _v3(c0, COPING_Y), _v3(c1, 0.0), _v3(c0, 0.0), SEA_WALL)
	# The railing: white posts every 1.5 m, two blue bars.
	var rail := mid + n * (COPING_W * 0.4)
	for s: float in [-0.75, 0.75]:
		_box(map, st, _v3(rail + d * s, COPING_Y), d3, n3, Vector3(0.06, 1.0, 0.06), RAIL_POST)
	_box(map, st, _v3(rail, COPING_Y + 0.95), d3, n3, Vector3(SEA_STEP, 0.06, 0.07), RAIL_BAR)
	_box(map, st, _v3(rail, COPING_Y + 0.5), d3, n3, Vector3(SEA_STEP, 0.04, 0.04), RAIL_BAR)
	# The promenade's paving (a darker band along its back), a little over the ground.
	# (In squares TILE across, two tones by turns, as the corniche's are laid.)
	var y := 0.05
	var rows := maxi(1, roundi((w - 0.4) / TILE))
	var across := (w - 0.4) / rows
	for j in 2:
		var u0 := c0.lerp(c1, j * 0.5)
		var u1 := c0.lerp(c1, (j + 1) * 0.5)
		for r in rows:
			var pv: Color = PAVING[(k * 2 + j + r) % 2]
			var e0 := n * (r * across)
			var e1 := n * ((r + 1) * across)
			map._tri(st, _v3(u0 + e0, y), _v3(u1 + e0, y), _v3(u1 + e1, y), pv)
			map._tri(st, _v3(u0 + e0, y), _v3(u1 + e1, y), _v3(u0 + e1, y), pv)
	map._tri(st, _v3(c0 + n * (w - 0.4), y), _v3(c1 + n * (w - 0.4), y), _v3(c1 + n * w, y), PAVING_BAND)
	map._tri(st, _v3(c0 + n * (w - 0.4), y), _v3(c1 + n * w, y), _v3(c0 + n * w, y), PAVING_BAND)
	# Broken rocks heaped in the water below the wall.
	for r in 3 + hp % 2:
		var rr := posmod(hash(Vector3i(hp, r, 11)), 1000000)
		var at := mid + d * ((float(rr % 100) / 100.0 - 0.5) * SEA_STEP) - n * (0.6 + float((rr / 100) % 26) / 10.0)
		_rock(map, _p(st), at, 0.4 + float((rr / 3000) % 55) / 100.0, rr)
		counts["rocks"] += 1
	if k % 8 == 0 and w >= 3.0:
		_bench(map, _p(st), mid + n * (COPING_W + 1.6), d3, n3)
	if k % 10 == 5:
		_post_lamp(map, _p(st), mid + n * (back - 0.35), d3, -n3)
	if k % 6 == 3:
		var bin := mid + d * 1.0 + n * (back - 0.35)
		_box(map, _p(st), _v3(bin, y), d3, n3, Vector3(0.45, 0.8, 0.45), BIN_GREEN)
		_box(map, _p(st), _v3(bin, y + 0.8), d3, n3, Vector3(0.5, 0.06, 0.5), BIN_GREEN.darkened(0.3))
		if (hp / 7) % 3 == 0:
			_bag(map, _p(st), _v3(bin + n * 0.5 + d * 0.2, y), 0.22, Color(0.1, 0.1, 0.1))
	# (Cover is drawn with the ground, as far as it, not with the small furniture: a player crouched
	# behind it is seen from as far as the ground is, and must not seem to hide behind nothing.)
	if planter:
		_planter(map, st, pc, d3, n3, PLANTER_SIZE, hp)
	if nest:
		_sandbag_nest(map, st, nc, d3, n3, hp)
	if kiosk:
		_kiosk(map, _p(st), kc, d3, n3, hp)
		# Its plastic tables out on the promenade toward the sea.
		for j in 2:
			var tc := mid + d * (float(j) * 2.6 - 1.3 + 0.0) + n * (COPING_W + w * 0.5)
			_table(map, _p(st), tc, d3, n3, hp + j * 31, j == 0)
	return cover


## The open squares (Tripoli's Martyrs' Square by the castle is 150 m across with nothing on it):
## on an OPEN_STEP grid, any open spot farther than OPEN_REACH from a wall, a car or a piece of cover
## gets one, alternately a big planter with a palm and a sandbag nest, off the streets' lines, doors,
## props and the fighting-free places. tools/cover_exposure.gd measures the same reach.
const OPEN_STEP := 8.0
const OPEN_REACH := 12.0
const OPEN_PLANTER := Vector3(2.2, 1.0, 2.2)


static func _open_ground(map: CityMap, tools: Dictionary, body: StaticBody3D, counts: Dictionary) -> void:
	var grid := {}
	var add := func(q: Vector2) -> void:
		var k := Vector2i(floori(q.x / 8.0), floori(q.y / 8.0))
		if not grid.has(k):
			grid[k] = []
		(grid[k] as Array).append(q)
	for car: Array in map.cars:
		add.call(car[0])
	for q: Vector2 in map.cover_spots:
		add.call(q)
	for cs: Array in map.clutter_spots:
		if bool(cs[1]):
			add.call(cs[0])
	for b: Array in map.barrier_spots:
		add.call(b[0])
	var half: Vector2 = map.play_half()
	var ctr: Vector2 = map._play_centre
	var made := 0
	# (The streets' middle lines by grid cell: asking every street for each of thirty thousand
	# places took a sixth of a second.)
	var center: Array = []
	for s: Dictionary in map.data["streets"]:
		var sp: Array = s["pts"]
		for i in sp.size() - 1:
			center.append([Vector2(sp[i][0], sp[i][1]), Vector2(sp[i + 1][0], sp[i + 1][1]), 0.0])
	var lines := _seg_cells(center)
	var x := ctr.x - half.x + OPEN_STEP * 0.5
	while x < ctr.x + half.x:
		var z := ctr.y - half.y + OPEN_STEP * 0.5
		while z < ctr.y + half.y:
			var g := Vector2(x, z)
			z += OPEN_STEP
			if map._in_building(g) or map._in_water(g) or map.in_no_combat(Vector3(g.x, 0.0, g.y)):
				continue
			if DamasceneStyle._covered(grid, g, OPEN_REACH) or _wall_within(map, g, OPEN_REACH):
				continue
			# (On the point, or OPEN_NUDGE off it where a footpath's line crosses the square there.)
			var p := Vector2.INF
			for o: Vector2 in OPEN_TRIES:
				if _open_spot(map, lines, g + o * OPEN_NUDGE):
					p = g + o * OPEN_NUDGE
					break
			if p == Vector2.INF:
				continue
			var hp := posmod(hash(Vector2i(roundi(p.x), roundi(p.y))), 1000003)
			# (Which way its open side faces: by the spot's hash, a quarter turn at a time.)
			var ang := float(hp % 4) * PI * 0.5 + float(hp % 7) * 0.05
			var d := Vector2.from_angle(ang)
			var n := Vector2(-d.y, d.x)
			var d3 := Vector3(d.x, 0.0, d.y)
			var n3 := Vector3(n.x, 0.0, n.y)
			var yaw := atan2(d.x, d.y)
			var nest := made % 2 == 1
			if nest:
				_solid(body, _v3(p, NEST_H * 0.5), Vector3(0.6, NEST_H, NEST_W), yaw)
				for side: float in [-1.0, 1.0]:
					_solid(body, _v3(p + d * side * (NEST_W * 0.5 - 0.3) + n * (NEST_WING * 0.5), NEST_H * 0.5), Vector3(NEST_WING, NEST_H, 0.6), yaw)
				counts["square_nests"] = counts.get("square_nests", 0) + 1
			else:
				_solid(body, _v3(p, OPEN_PLANTER.y * 0.5), Vector3(OPEN_PLANTER.z, OPEN_PLANTER.y, OPEN_PLANTER.x), yaw)
				counts["square_planters"] = counts.get("square_planters", 0) + 1
			map.cover_spots.append(p)
			add.call(p)
			made += 1
			if map.server_only:
				continue
			var st := _chunk_tool(tools, p)
			if nest:
				_sandbag_nest(map, st, p, d3, n3, hp)
			else:
				_planter(map, st, p, d3, n3, OPEN_PLANTER, hp)
				if hp % 3 != 0:
					_square_palm(map, st, p, hp)
		x += OPEN_STEP


## Where a square's piece may go off its grid point, and how far.
const OPEN_TRIES := [Vector2.ZERO, Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]
const OPEN_NUDGE := 4.0


## Not on a street's line, where the bots walk; not before a door, on a prop or a car; clear of the
## houses, the water and the closed places all round.
static func _open_spot(map: CityMap, lines: Dictionary, p: Vector2) -> bool:
	if _near_seg(lines, p, 3.0) or map._door_distance(p) < 4.0 or map._by_a_prop(p, 2.0) or map._in_a_car(p, 2.0):
		return false
	for k in 9:
		var q := p + (Vector2.from_angle(k * TAU / 8.0) * 1.8 if k < 8 else Vector2.ZERO)
		if map._in_building(q) or map._in_water(q) or map.in_no_combat(Vector3(q.x, 0.0, q.y)):
			return false
	return true


## True where a building's wall is within `r` of `p`: the buildings of the grid cells round it whose
## bounds come that near, then the footprint's nearest edge (not eight rays of sixty points: those
## made the open-ground pass cost a third of a second on a full city).
static func _wall_within(map: CityMap, p: Vector2, r: float) -> bool:
	map._near(p)
	var g := CityMap.GRID
	for gx in range(floori((p.x - r) / g), floori((p.x + r) / g) + 1):
		for gz in range(floori((p.y - r) / g), floori((p.y + r) / g) + 1):
			for e: Array in map._grid.get(Vector2i(gx, gz), []):
				var box: Rect2 = e[0]
				if not box.grow(r).has_point(p):
					continue
				var poly: PackedVector2Array = e[1]
				if Geometry2D.is_point_in_polygon(p, poly):
					return true
				for i in poly.size():
					var q := Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % poly.size()])
					if p.distance_squared_to(q) <= r * r:
						return true
	return false


## A young palm in a square planter: a ringed trunk and a crown of drooping fronds.
## (Dec 14: the drawn one, seven flat fronds, read as a black star against the sky; where the street
## palms' model is there, the palm is that model at 0.36 to 0.42 of its 11 m, drawn after the
## seafront in the street palms' multimeshes. WOW_OLD_PALMS=1: the drawn one, for before/after.)
const YOUNG_PALM_MODEL := "date_palm_01"  # (present: the street palms' models are; they choose 01 or 02 by place)
static var _old_palms := OS.get_environment("WOW_OLD_PALMS") == "1"
static var _young_palms: Array[Transform3D] = []
static func _square_palm(map: CityMap, st: SurfaceTool, at: Vector2, hp: int) -> void:
	if not _old_palms and not MapKit.bare and MapKit.mesh(YOUNG_PALM_MODEL) != null:
		var s := 0.36 + float(hp % 7) / 100.0
		var yaw := float(hp % 628) / 100.0
		_young_palms.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), _v3(at, OPEN_PLANTER.y)))
		return
	var tall := 3.2 + float(hp % 15) / 10.0
	var foot := _v3(at, OPEN_PLANTER.y)
	var top := foot + Vector3.UP * tall + Vector3(float(hp % 5 - 2), 0.0, float((hp / 5) % 5 - 2)) * 0.06
	_limb(map, st, foot, top, 0.2, 0.15, TREE_BARK.lightened(0.1))
	for k in 7:
		var ang := float(hp % 628) / 100.0 + TAU * k / 7.0
		var out := Vector3(cos(ang), 0.0, sin(ang))
		var tip := top + out * 1.9 - Vector3.UP * 0.7
		var mid := top + out * 1.0 + Vector3.UP * 0.25
		var side := out.cross(Vector3.UP) * 0.28
		var leaf: Color = TREE_LEAVES[(hp + k) % TREE_LEAVES.size()]
		map._tri(st, top, mid + side, mid - side, leaf)
		map._tri(st, top, mid - side, mid + side, leaf)
		map._tri(st, mid + side, tip, mid - side, leaf.darkened(0.1))
		map._tri(st, mid - side, tip, mid + side, leaf.darkened(0.1))


## A cast-concrete planter `size` (along, up, out) on `at`: its chamfered lip, the soil and a clipped
## shrub in it.
static func _planter(map: CityMap, st: SurfaceTool, at: Vector2, d3: Vector3, n3: Vector3, size: Vector3, hp: int) -> void:
	var c := _v3(at, 0.04)
	_box(map, st, c, d3, n3, Vector3(size.x, size.y - 0.1, size.z), PLANTER)
	_box(map, st, c + Vector3.UP * (size.y - 0.1), d3, n3, Vector3(size.x + 0.08, 0.1, size.z + 0.08), PLANTER.lightened(0.08))
	_box(map, st, c + Vector3.UP * (size.y - 0.06), d3, n3, Vector3(size.x - 0.2, 0.08, size.z - 0.2), PLANTER_SOIL)
	var r := minf(size.x, size.z) * (0.42 + float(hp % 9) / 100.0)
	if OwnWares.tree("shrub") != null:
		# (Our own, a multimesh with the trees: OwnWares.tree.)
		_own_shrubs.append(Transform3D(Basis(Vector3.UP, float(hp % 628) / 100.0).scaled(Vector3(r, r * (0.95 + float(hp % 5) * 0.08), r) * 1.12), c + Vector3.UP * (size.y - 0.02)))
		return
	_clump(map, st, c + Vector3.UP * (size.y + r * 0.35), r, SHRUB.lightened(float(hp % 5) * 0.02))


## A sandbag nest across the walk: a wall NEST_W long facing the sea and two wings back toward the
## land (`n3`), four courses of bags laid like bricks, each course a little in from the one under it.
static func _sandbag_nest(map: CityMap, st: SurfaceTool, at: Vector2, d3: Vector3, n3: Vector3, hp: int) -> void:
	const BAG := Vector3(0.56, 0.26, 0.36)
	var base := _v3(at, 0.04)
	for row in 4:
		var y := row * (NEST_H / 4.0)
		var inset := row * 0.03
		var shift := 0.0 if row % 2 == 0 else BAG.x * 0.5
		# The front wall, along d3.
		var count := floori((NEST_W - shift) / BAG.x)
		for j in count:
			var along := -NEST_W * 0.5 + shift + BAG.x * (j + 0.5)
			var tone := SANDBAG.darkened(float((hp + row * 7 + j * 3) % 5) * 0.03)
			_box(map, st, base + d3 * along + n3 * inset + Vector3.UP * y, d3, n3, Vector3(BAG.x - 0.03, BAG.y - 0.01, BAG.z), tone)
		# The wings, along n3.
		for side: float in [-1.0, 1.0]:
			var foot := base + d3 * side * (NEST_W * 0.5 - BAG.z * 0.5 - inset)
			for j in floori((NEST_WING - shift) / BAG.x):
				var out := BAG.z * 0.5 + shift + BAG.x * (j + 0.5)
				var tone := SANDBAG.darkened(float((hp + row * 5 + j) % 5) * 0.03)
				_box(map, st, foot + n3 * out + Vector3.UP * y, n3, d3, Vector3(BAG.x - 0.03, BAG.y - 0.01, BAG.z), tone)


## A broken rock in the water: a squat, uneven eight-sided lump, its top `r` up out of the water.
static func _rock(map: CityMap, st: SurfaceTool, at: Vector2, r: float, rr: int) -> void:
	var col: Color = ROCKS[rr % ROCKS.size()]
	var turn := float(rr % 628) / 100.0
	var low: Array[Vector3] = []
	var high: Array[Vector3] = []
	for s in 8:
		var ang := turn + TAU * s / 8.0
		var k := 0.75 + float((rr / (s + 2)) % 50) / 100.0
		low.append(Vector3(at.x + cos(ang) * r * k * 1.2, -0.6, at.y + sin(ang) * r * k * 1.2))
		high.append(Vector3(at.x + cos(ang + 0.3) * r * k * 0.7, r * 0.55 + float((rr / (s + 5)) % 20) / 100.0, at.y + sin(ang + 0.3) * r * k * 0.7))
	var tip := Vector3(at.x, r * 0.75, at.y)
	for s in 8:
		var t := (s + 1) % 8
		map._tri(st, low[s], high[s], high[t], col)
		map._tri(st, low[s], high[t], low[t], col.darkened(0.08))
		map._tri(st, high[s], tip, high[t], col.lightened(0.07))


## A bench: two iron ends, a wooden seat and back, its back to the land (`n3` toward the land).
static func _bench(map: CityMap, st: SurfaceTool, at: Vector2, d3: Vector3, n3: Vector3) -> void:
	var c := _v3(at, 0.05)
	for s: float in [-0.85, 0.85]:
		_box(map, st, c + d3 * s, d3, n3, Vector3(0.07, 0.45, 0.5), LAMP_IRON)
		_box(map, st, c + d3 * s + n3 * 0.22, d3, n3, Vector3(0.07, 0.85, 0.07), LAMP_IRON)
	for j in 3:
		_box(map, st, c + Vector3.UP * 0.43 + n3 * (-0.16 + j * 0.15), d3, n3, Vector3(1.9, 0.04, 0.12), BENCH_WOOD.darkened(j * 0.05))
	for j in 2:
		_box(map, st, c + Vector3.UP * (0.6 + j * 0.18) + n3 * 0.25, d3, n3, Vector3(1.9, 0.12, 0.04), BENCH_WOOD)


## A promenade lamp: a dark green post, its crook over the walk (`out3`) and a lantern on it.
static func _post_lamp(map: CityMap, st: SurfaceTool, at: Vector2, d3: Vector3, out3: Vector3) -> void:
	var c := _v3(at, 0.05)
	_box(map, st, c, d3, out3, Vector3(0.32, 0.4, 0.32), LAMP_IRON)
	_box(map, st, c, d3, out3, Vector3(0.12, 4.0, 0.12), LAMP_IRON)
	_box(map, st, c + Vector3.UP * 3.9 + out3 * 0.35, d3, out3, Vector3(0.06, 0.06, 0.75), LAMP_IRON)
	var head := c + Vector3.UP * 3.45 + out3 * 0.7
	_box(map, st, head, d3, out3, Vector3(0.3, 0.4, 0.3), Color(0.95, 0.88, 0.62))
	_box(map, st, head + Vector3.UP * 0.4, d3, out3, Vector3(0.4, 0.08, 0.4), LAMP_IRON)


## A tea kiosk: a painted box with its hatch open toward the sea (`n3` toward the land), a flat roof
## over, the trim along its top and a blank sign band.
static var _own_shrubs: Array[Transform3D] = []
static var _own_kiosks: Array[Array] = [[] as Array[Transform3D], [] as Array[Transform3D]]
static func _kiosk(map: CityMap, st: SurfaceTool, at: Vector2, d3: Vector3, n3: Vector3, hp: int) -> void:
	if OwnWares.named_mesh("promenade_kiosk_0") != null:
		_own_kiosks[hp % 2].append(Transform3D(Basis(Vector3.UP, atan2(-n3.x, -n3.z)), _v3(at, 0.0)))
		return
	var paint: Array = KIOSK_PAINT[hp % KIOSK_PAINT.size()]
	var c := _v3(at, 0.0)
	_box(map, st, c, d3, n3, Vector3(2.6, 2.7, 2.6), paint[0])
	_box(map, st, c + Vector3.UP * 2.7, d3, n3, Vector3(3.3, 0.14, 3.3), paint[1])
	_box(map, st, c + Vector3.UP * 2.2, d3, n3, Vector3(2.66, 0.45, 2.66), paint[1])
	# The hatch: the dark inside, the counter, the flap propped up over it.
	var face := c - n3 * 1.31
	map._face(st, face + Vector3.UP * 1.45, -n3, Vector3.UP, 0.95, 0.5, DARK_INSIDE)
	_box(map, st, face + Vector3.UP * 0.92 - n3 * 0.15, d3, n3, Vector3(2.0, 0.06, 0.32), paint[1].lightened(0.2))
	_box(map, st, face + Vector3.UP * 2.05 - n3 * 0.35, d3, n3, Vector3(2.0, 0.05, 0.7), paint[1])
	# A cooler and a stack of crates by it.
	_box(map, st, c + d3 * 1.75 - n3 * 0.6, d3, n3, Vector3(0.7, 0.85, 0.6), Color(0.85, 0.85, 0.85))
	_box(map, st, c - d3 * 1.7 - n3 * 0.3, d3, n3, Vector3(0.5, 0.3, 0.4), Color(0.2, 0.45, 0.25))
	_box(map, st, c - d3 * 1.7 - n3 * 0.3 + Vector3.UP * 0.3, d3, n3, Vector3(0.5, 0.3, 0.4), Color(0.75, 0.2, 0.15))


## A plastic table with its chairs round it, and now and then a sunshade over it.
static func _table(map: CityMap, st: SurfaceTool, at: Vector2, d3: Vector3, n3: Vector3, hp: int, shade: bool) -> void:
	var col: Color = PLASTIC[hp % PLASTIC.size()]
	var c := _v3(at, 0.05)
	_box(map, st, c, d3, n3, Vector3(0.08, 0.7, 0.08), col.darkened(0.1))
	_box(map, st, c + Vector3.UP * 0.7, d3, n3, Vector3(0.8, 0.04, 0.8), col)
	for s in 3 + hp % 2:
		var ang := TAU * s / 4.0 + 0.3
		var u := d3 * cos(ang) + n3 * sin(ang)
		var v := Vector3.UP.cross(u)
		var ch := c + u * 0.7
		var cc: Color = PLASTIC[(hp / 3 + s) % PLASTIC.size()]
		_box(map, st, ch, v, u, Vector3(0.42, 0.42, 0.42), cc)
		_box(map, st, ch + Vector3.UP * 0.42 + u * 0.19, v, u, Vector3(0.42, 0.42, 0.05), cc)
	if shade:
		var top := c + Vector3.UP * 2.3
		_box(map, st, c, d3, n3, Vector3(0.04, 2.3, 0.04), Color(0.8, 0.8, 0.78))
		var cloth: Color = [Color(0.85, 0.2, 0.15), Color(0.95, 0.95, 0.92), Color(0.15, 0.4, 0.7)][hp % 3]
		for s in 8:
			var a0 := TAU * s / 8.0
			var a1 := TAU * (s + 1) / 8.0
			var e0 := c + Vector3(cos(a0) * 1.2, 1.95, sin(a0) * 1.2)
			var e1 := c + Vector3(cos(a1) * 1.2, 1.95, sin(a1) * 1.2)
			map._tri(st, top, e0, e1, cloth if s % 2 == 0 else Color(0.95, 0.95, 0.92))


## A piece of the closed harbour's bank: the quay's wall and paving, a bollard, crates and nets, and
## the fishing boats moored bow-in to it.
static func _quay_piece(map: CityMap, st: SurfaceTool, body: StaticBody3D, p0: Vector2, p1: Vector2,
		d: Vector2, n: Vector2, k: int, hp: int, counts: Dictionary) -> void:
	var mid := (p0 + p1) * 0.5
	var d3 := Vector3(d.x, 0.0, d.y)
	var n3 := Vector3(n.x, 0.0, n.y)
	var yaw := atan2(d.x, d.y)
	counts["quay_m"] += SEA_STEP
	var boat := hp % 5 != 0
	var length := 5.0 + float(hp % 17) / 10.0
	var bc := mid - n * (length * 0.5 + 0.5)
	var surface := CityMap.water_level_at(100.0)
	if boat and not map._in_water(bc - n * (length * 0.5 + 0.5)):
		boat = false
	if boat:
		_solid(body, _v3(bc, surface + 0.1), Vector3(1.9, 0.9, length * 0.9), yaw + PI * 0.5)
		counts["boats"] += 1
	if k % 3 == 0:
		_solid(body, _v3(mid + n * 0.5, 0.35), Vector3(0.4, 0.7, 0.4), yaw)
	var crates := k % 7 == 3 and not map._in_building(mid + n * 3.0)
	if crates:
		_solid(body, _v3(mid + n * 2.6, 0.4), Vector3(1.6, 0.8, 1.1), yaw)
	if st == null:
		return
	var w0 := p0 - n * 0.05
	var w1 := p1 - n * 0.05
	var top := 0.3
	map._tri(st, _v3(w0, -1.4), _v3(w1, -1.4), _v3(w1, top), QUAY_STONE.darkened(0.2))
	map._tri(st, _v3(w0, -1.4), _v3(w1, top), _v3(w0, top), QUAY_STONE.darkened(0.2))
	var c0 := p0 + n * 0.6
	var c1 := p1 + n * 0.6
	map._tri(st, _v3(w0, top), _v3(w1, top), _v3(c1, top), QUAY_STONE)
	map._tri(st, _v3(w0, top), _v3(c1, top), _v3(c0, top), QUAY_STONE)
	map._tri(st, _v3(c0, top), _v3(c1, top), _v3(c1, 0.05), QUAY_STONE.darkened(0.1))
	map._tri(st, _v3(c0, top), _v3(c1, 0.05), _v3(c0, 0.05), QUAY_STONE.darkened(0.1))
	var q := 3.5
	if map._in_building(mid + n * q) or map._in_building(mid + n * 2.0):
		q = 1.5
	map._tri(st, _v3(c0, 0.05), _v3(c1, 0.05), _v3(c1 + n * q, 0.05), QUAY_PAVING.lightened(0.04 * (k % 2)))
	map._tri(st, _v3(c0, 0.05), _v3(c1 + n * q, 0.05), _v3(c0 + n * q, 0.05), QUAY_PAVING.lightened(0.04 * (k % 2)))
	if k % 3 == 0:
		_box(map, st, _v3(mid + n * 0.35, top), d3, n3, Vector3(0.26, 0.45, 0.26), BOLLARD)
		_box(map, st, _v3(mid + n * 0.35, top + 0.45), d3, n3, Vector3(0.38, 0.07, 0.38), BOLLARD)
		_box(map, st, _v3(p0.lerp(p1, 0.3) - n * 0.12, -0.6), d3, n3, Vector3(0.7, 0.7, 0.18), Color(0.08, 0.08, 0.08))
	if crates:
		var cc := mid + n * 2.6
		for j in 3:
			var col: Color = [Color(0.16, 0.36, 0.62), Color(0.2, 0.5, 0.3), Color(0.85, 0.85, 0.82)][(hp + j) % 3]
			_box(map, _p(st), _v3(cc + d * (float(j) - 1.0) * 0.52, 0.05), d3, n3, Vector3(0.5, 0.3, 0.38), col)
			if j != 1:
				_box(map, _p(st), _v3(cc + d * (float(j) - 1.0) * 0.52, 0.35), d3, n3, Vector3(0.5, 0.3, 0.38), col.darkened(0.1))
		_bag(map, _p(st), _v3(cc + n * 0.8, 0.05), 0.42, NETS[hp % NETS.size()])
	if boat:
		_boat(map, st, bc, -n3, d3, length, surface, hp)


## A wooden fishing boat afloat, its bow toward `fwd`: the hull's two sides (its painted band along
## the gunwale), the transom, the floor and thwarts inside, now and then a small wheelhouse aft,
## an outboard on the stern and its nets in the bottom.
static func _boat(map: CityMap, st: SurfaceTool, at: Vector2, fwd: Vector3, side: Vector3, length: float, surface: float, hp: int) -> void:
	var paint: Array = BOAT_PAINT[hp % BOAT_PAINT.size()]
	var beam := 0.85 + float(hp % 7) / 40.0
	var c := _v3(at, surface)
	# Sections from the stern (u -0.5) to the bow (u 0.5): [u, half beam, gunwale up, keel up].
	var secs := [[-0.5, 0.82, 0.5, -0.18], [-0.3, 0.98, 0.45, -0.32], [0.0, 1.0, 0.45, -0.36], [0.25, 0.85, 0.5, -0.3], [0.42, 0.45, 0.62, -0.12], [0.5, 0.0, 0.75, 0.15]]
	var pts: Array = []
	for s: Array in secs:
		var o := c + fwd * float(s[0]) * length
		var hb := float(s[1]) * beam
		var gun := float(s[2])
		var keel := float(s[3])
		pts.append([o + Vector3.UP * gun, o + Vector3.UP * (gun - 0.16), o + Vector3.UP * (keel + 0.22), o + Vector3.UP * keel, side, hb])
	for i in pts.size() - 1:
		var A: Array = pts[i]
		var B: Array = pts[i + 1]
		for sgn: float in [-1.0, 1.0]:
			var sa: Vector3 = side * sgn * float(A[5])
			var sb: Vector3 = side * sgn * float(B[5])
			var a0: Vector3 = A[0] + sa
			var a1: Vector3 = A[1] + sa
			var a2: Vector3 = A[2] + sa * 0.7
			var a3: Vector3 = A[3]
			var b0: Vector3 = B[0] + sb
			var b1: Vector3 = B[1] + sb
			var b2: Vector3 = B[2] + sb * 0.7
			var b3: Vector3 = B[3]
			map._tri(st, a0, b0, b1, paint[1])
			map._tri(st, a0, b1, a1, paint[1])
			map._tri(st, a1, b1, b2, paint[0])
			map._tri(st, a1, b2, a2, paint[0])
			map._tri(st, a2, b2, b3, paint[0].darkened(0.25))
			map._tri(st, a2, b3, a3, paint[0].darkened(0.25))
			# The gunwale's trim along the top.
			map._tri(st, a0 + Vector3.UP * 0.05, b0 + Vector3.UP * 0.05, b0, paint[2])
			map._tri(st, a0 + Vector3.UP * 0.05, b0, a0, paint[2])
	# The transom, the floor inside (its planks' wood), two thwarts.
	var S: Array = pts[0]
	var hs := float(S[5])
	map._tri(st, S[0] - side * hs, S[0] + side * hs, S[2] + side * hs * 0.7, paint[1])
	map._tri(st, S[0] - side * hs, S[2] + side * hs * 0.7, S[2] - side * hs * 0.7, paint[1])
	map._tri(st, S[2] - side * hs * 0.7, S[2] + side * hs * 0.7, S[3], paint[0].darkened(0.25))
	var floor_y := surface + 0.02
	var f0 := c + fwd * (-0.48 * length)
	var f1 := c + fwd * (0.36 * length)
	map._tri(st, Vector3(f0.x, floor_y, f0.z) - side * beam * 0.75, Vector3(f1.x, floor_y, f1.z) - side * beam * 0.6, Vector3(f1.x, floor_y, f1.z) + side * beam * 0.6, BOAT_WOOD)
	map._tri(st, Vector3(f0.x, floor_y, f0.z) - side * beam * 0.75, Vector3(f1.x, floor_y, f1.z) + side * beam * 0.6, Vector3(f0.x, floor_y, f0.z) + side * beam * 0.75, BOAT_WOOD)
	for u: float in [-0.15, 0.15]:
		_box(map, st, c + fwd * u * length + Vector3.UP * 0.3, fwd, side, Vector3(0.22, 0.05, beam * 1.9), BOAT_WOOD.lightened(0.1))
	# An outboard on the transom, or a little wheelhouse aft.
	if hp % 3 == 0:
		var wh := c + fwd * (-0.3 * length) + Vector3.UP * 0.05
		_box(map, st, wh, side, fwd, Vector3(beam * 1.4, 1.5, 1.1), paint[0])
		_box(map, st, wh + Vector3.UP * 1.5, side, fwd, Vector3(beam * 1.6, 0.08, 1.4), paint[1])
		map._face(st, wh + Vector3.UP * 1.1 + fwd * 0.56, fwd, Vector3.UP, beam * 0.55, 0.22, Color(0.1, 0.14, 0.18))
	else:
		var ob := c + fwd * (-0.5 * length - 0.12)
		_box(map, st, ob - Vector3.UP * 0.5, side, fwd, Vector3(0.12, 0.9, 0.16), Color(0.15, 0.15, 0.15))
		_box(map, st, ob + Vector3.UP * 0.4, side, fwd, Vector3(0.32, 0.45, 0.42), [Color(0.12, 0.12, 0.12), Color(0.9, 0.9, 0.88), Color(0.8, 0.45, 0.1)][hp % 3])
	if hp % 2 == 0:
		_bag(map, st, c + fwd * (0.18 * length) + Vector3.UP * 0.02, 0.35, NETS[(hp / 5) % NETS.size()])


# --- The wide streets' sides where a player lands (Algiers' boulevards, Tripoli's avenues)

## Along each side of a street BOULEVARD_W wide or more (not a lane), in the fighting area, in pieces
## SEA_STEP long: the bare ground between the road and the houses paved (stone tiles, two tones by
## turns, up to BOULEVARD_DEEP), and where it is ROW_ROOM deep a row of street trees (the ficus and
## plane trees of Algiers' and Tripoli's French and Italian streets) in square pits TREE_STEP apart,
## their trunks solid; not before a door, a car or where another street comes in.
const BOULEVARD_W := 10.0
const BOULEVARD_DEEP := 9.0
const ROW_ROOM := 3.0
const TREE_STEP := 9.0
const SIDE_PAVING := [Color(0.5, 0.48, 0.44, 0.8), Color(0.44, 0.42, 0.39, 0.8)]
const TREE_BARK := Color(0.3, 0.25, 0.2)
## (Alpha 0.3: the seafront shader's leaves, the drawn neem leaf set over the colour, Dec 14; KNOWN_ISSUES M6.)
const TREE_LEAVES := [Color(0.2, 0.32, 0.14, 0.3), Color(0.25, 0.36, 0.15, 0.3), Color(0.17, 0.28, 0.12, 0.3)]
const TREE_PIT := Color(0.24, 0.19, 0.14)
const LANES := ["pedestrian", "footway", "steps", "living_street", "path", "service", "track"]


static func _boulevards(map: CityMap, tools: Dictionary, body: StaticBody3D, all_segs: Array, counts: Dictionary) -> void:
	# (Footways drawn along a boulevard's sides, as OpenStreetMap has some, do not stop its paving.)
	var segs: Array = []
	for s: Dictionary in map.data["streets"]:
		if String(s["kind"]) in ["footway", "path", "steps", "track"]:
			continue
		var sp: Array = s["pts"]
		for i in sp.size() - 1:
			var a := Vector2(sp[i][0], sp[i][1])
			var b := Vector2(sp[i + 1][0], sp[i + 1][1])
			if _in_area(map, a) or _in_area(map, b):
				segs.append([a, b, float(s["width"])])
	# (By grid cell: every street asked at each half metre of every boulevard's depth took Algiers
	# 1.7 s to build.)
	var cells := _seg_cells(segs)
	# (And every street's middle line, footways too, which a kiosk must keep off: the bots walk them.)
	var center: Array = []
	for s: Dictionary in map.data["streets"]:
		var sp: Array = s["pts"]
		for i in sp.size() - 1:
			center.append([Vector2(sp[i][0], sp[i][1]), Vector2(sp[i + 1][0], sp[i + 1][1]), 0.0])
	cells["lines"] = _seg_cells(center)
	for s: Dictionary in map.data["streets"]:
		var width := float(s["width"])
		if width < BOULEVARD_W or String(s["kind"]) in LANES:
			continue
		var pts: Array = s["pts"]
		var run := 0.0
		var gaps := [0.0, 0.0]
		var tall := [0.0, 0.0]
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var length := a.distance_to(b)
			if length < 1.0:
				continue
			var d := (b - a) / length
			var t := 0.0
			while t + SEA_STEP <= length + 0.01:
				var mid := a + d * (t + SEA_STEP * 0.5)
				var p0 := a + d * t
				var p1 := a + d * minf(t + SEA_STEP, length)
				t += SEA_STEP
				run += SEA_STEP
				if not _in_area(map, mid):
					continue
				for j in 2:
					var n := Vector2(-d.y, d.x) * (-1.0 if j == 0 else 1.0)
					# (How far along the paving one walks with nothing to crouch behind: ended by cover
					# and by the paving's end, where a house or a side street is.)
					var got := _side_piece(map, tools, body, cells, p0, p1, d, n, width * 0.5, run, counts, gaps[j] >= OVERDUE, tall[j] >= TALL_GAP)
					if got == 0:
						gaps[j] += SEA_STEP
					else:
						_end_gap(counts, gaps[j])
						gaps[j] = 0.0
					# (Standing: only a kiosk, a house or the paving's end stops the view along it.)
					if got == 0 or got == 1:
						tall[j] += SEA_STEP
					else:
						_end_gap(counts, tall[j], "blvd_sight")
						tall[j] = 0.0
		for j in 2:
			_end_gap(counts, gaps[j])
			_end_gap(counts, tall[j], "blvd_sight")
	for key: String in ["blvd_gap", "blvd_sight"]:
		if counts.get(key + "s", 0) > 0:
			counts[key + "_mean_m"] = snappedf(counts[key + "_sum"] / counts[key + "s"], 0.1)
		counts.erase(key + "_sum")


## Street segments ([a, b, width]) by SEG_CELL grid cell: each in every cell its bounds, grown by
## half its width and SEG_MARGIN, touch, so a test looks in one cell. Same answer as
## GulfStyle._near_street for a margin up to SEG_MARGIN.
const SEG_CELL := 16.0
const SEG_MARGIN := 4.0


static func _seg_cells(segs: Array) -> Dictionary:
	var cells := {}
	for sg: Array in segs:
		var a: Vector2 = sg[0]
		var b: Vector2 = sg[1]
		var box := Rect2(a, Vector2.ZERO).expand(b).grow(float(sg[2]) * 0.5 + SEG_MARGIN)
		for gx in range(floori(box.position.x / SEG_CELL), floori(box.end.x / SEG_CELL) + 1):
			for gz in range(floori(box.position.y / SEG_CELL), floori(box.end.y / SEG_CELL) + 1):
				var key := Vector2i(gx, gz)
				if not cells.has(key):
					cells[key] = []
				(cells[key] as Array).append(sg)
	return cells


static func _near_seg(cells: Dictionary, p: Vector2, margin: float) -> bool:
	for sg: Array in cells.get(Vector2i(floori(p.x / SEG_CELL), floori(p.y / SEG_CELL)), []):
		var q := Geometry2D.get_closest_point_to_segment(p, sg[0], sg[1])
		if p.distance_to(q) < float(sg[2]) * 0.5 + margin:
			return true
	return false


## How far along a boulevard pavement one may see, standing, before a kiosk goes in (a planter hides
## a crouching man only); its size, how far from the kerb, and the walk kept behind it.
const TALL_GAP := 60.0
const KIOSK_SIZE := 2.6
const KIOSK_KERB := 0.4
const KIOSK_WALK := 1.6
static var _old_sight := OS.get_environment("WOW_OLD_SIGHT") == "1"
const COLUMN_R := 0.6
## The slim column of a narrow pavement: its radius, how near the kerb, the walk left behind it (a
## man is 0.64 m across). WOW_OLD_NARROW=1 leaves them out (before/after).
const SLIM_R := 0.42
const SLIM_KERB := 0.15
const SLIM_WALK := 1.0
static var _old_narrow := OS.get_environment("WOW_OLD_NARROW") == "1"


## The boulevards' kiosks and columns, with the way along the pavement there, kept on the map as
## "maghrebi_tall" (for the tests and the screenshot views).
static func _tall_spot(map: CityMap, cells: Dictionary, edge: Vector2, d: Vector2, n: Vector2, deep: float,
		half: float, prop: float, door: float, kerb := KIOSK_KERB, walk := KIOSK_WALK) -> Vector2:
	# (From the kerb inward, half a metre at a time: off a footway's line drawn along the pavement,
	# with `walk` of pavement open on one side of it.)
	var o := kerb + half
	while o + half <= deep:
		var at := edge + n * o
		o += 0.5
		if maxf(o - 0.5 - half, deep - (o - 0.5 + half)) < walk:
			continue
		var ok := true
		for q: Vector2 in [at, at + d * half, at - d * half, at + n * half, at - n * half]:
			if map._in_building(q) or map._in_a_car(q, 0.5) or map._by_a_door(q) or map._by_a_prop(q, prop) or _near_seg(cells["lines"], q, 1.0):
				ok = false
				break
		# (Its middle half a metre further from a line: a slim column's edge a metre off it still had the
		# bots brushing it.)
		if ok and _near_seg(cells["lines"], at, 1.5):
			ok = false
		if ok and map._door_distance(at) >= door and map._door_distance(at + n * (half + 1.0)) >= door - 1.0:
			return at
	return Vector2.INF


static func _mark_tall(map: CityMap, at: Vector2, d: Vector2, kind: String) -> void:
	var list: Array = map.get_meta("maghrebi_tall", [])
	list.append([at, d, kind])
	map.set_meta("maghrebi_tall", list)


const COLUMN_H := 2.9
const COLUMN_GREEN := Color(0.16, 0.27, 0.2)
## Paper colours of the posters round a column (plain colour fields: no words, no names).
const POSTERS := [Color(0.88, 0.84, 0.72), Color(0.78, 0.3, 0.22), Color(0.3, 0.45, 0.62), Color(0.9, 0.72, 0.3)]


## A poster column: a green base and cornice, the drum papered in a few bands, a small dome.
static func _poster_column(map: CityMap, st: SurfaceTool, at: Vector2, hp: int, r := COLUMN_R) -> void:
	var foot := _v3(at, 0.0)
	var up := Vector3.UP
	_limb(map, st, foot, foot + up * 0.35, r + 0.06, r + 0.04, COLUMN_GREEN)
	var y := 0.35
	for k in 3:
		var h: float = [0.75, 0.7, 0.75][k]
		_limb(map, st, foot + up * y, foot + up * (y + h), r, r, POSTERS[(hp / (k + 1)) % POSTERS.size()])
		y += h
	_limb(map, st, foot + up * y, foot + up * (y + 0.2), r + 0.1, r + 0.12, COLUMN_GREEN)
	_limb(map, st, foot + up * (y + 0.2), foot + up * COLUMN_H, r * 0.8, 0.08, COLUMN_GREEN.lightened(0.1))


## How long a walk may go without cover before a planter goes in wherever it can (by a door or on a
## narrow pavement the even spacing skips).
const OVERDUE := 24.0


static func _end_gap(counts: Dictionary, gap: float, key := "blvd_gap") -> void:
	if gap <= 0.0:
		return
	counts[key + "_max_m"] = maxf(counts.get(key + "_max_m", 0.0), gap)
	counts[key + "_sum"] = counts.get(key + "_sum", 0.0) + gap
	counts[key + "s"] = counts.get(key + "s", 0) + 1


## -1 where no paving is laid, 1 where the piece has cover (a planter), 0 otherwise.
static func _side_piece(map: CityMap, tools: Dictionary, body: StaticBody3D, cells: Dictionary, p0: Vector2, p1: Vector2,
		d: Vector2, n: Vector2, half: float, run: float, counts: Dictionary, overdue := false, tall_overdue := false) -> int:
	var mid := (p0 + p1) * 0.5
	var edge := mid + n * (half + 0.1)
	if map._in_water(edge) or map._in_building(edge):
		return -1
	# How deep the ground is to the houses (or another street, or the water).
	var deep := 0.0
	while deep < BOULEVARD_DEEP:
		var q := edge + n * (deep + 0.5)
		if map._in_building(q) or map._in_water(q) or _near_seg(cells, q, 0.0):
			break
		deep += 0.5
	if deep < 1.0:
		return -1
	var hp := posmod(hash(Vector2i(roundi(mid.x * 2.0 + n.x * 7.0), roundi(mid.y * 2.0 + n.y * 7.0))), 1000003)
	var tree := deep >= ROW_ROOM and fposmod(run, TREE_STEP) < SEA_STEP - 0.01
	var tc := edge + n * 1.1
	if tree and (map._by_a_door(tc) or map._in_a_car(tc, 1.0) or map._door_distance(tc + n * 1.5) < 2.0):
		tree = false
	if tree:
		_solid(body, Vector3(tc.x, 1.5, tc.y), Vector3(0.4, 3.0, 0.4), 0.0)
		counts["trees"] += 1
	# A square planter in the tree row halfway between every other pair of trees (a trunk hides no
	# one): about every 18 m.
	# Where a walk has gone OVERDUE without one, a smaller planter goes in at the next piece with room,
	# a little along from a door it would block.
	var planter := not _old_cover and deep >= ROW_ROOM + 0.5 and fposmod(run - TREE_STEP * 0.5, TREE_STEP * 2.0) < SEA_STEP - 0.01
	var size := Vector3(1.2, 0.9, 1.2)
	if not planter and overdue and not tree and not _old_cover and deep >= 2.4:
		planter = true
		size = Vector3(1.2, 0.9, 0.9 if deep < ROW_ROOM + 0.5 else 1.2)
	var pc := edge + n * (0.2 + size.z * 0.5) if size.z < 1.2 else tc
	if planter and (map._by_a_door(pc) or map._in_a_car(pc, 1.0) or map._door_distance(pc + n * 1.5) < 2.0):
		planter = false
	# Where a pavement has gone TALL_GAP with nothing a standing man hides behind, a kiosk (the tobacco
	# and paper kiosks of both cities' boulevards); on a pavement too narrow for one, a poster column
	# (the old boulevards' advertising pillars). Each where the walk stays open beside it.
	var kiosk := false
	var column := false
	var kc := Vector2.INF
	var cc := Vector2.INF
	# (Before the planter: a kiosk hides a crouching man too, and the planter would take its place.)
	var slim := false
	if tall_overdue and not tree and not _old_sight:
		kc = _tall_spot(map, cells, edge, d, n, deep, KIOSK_SIZE * 0.5, 1.2, 3.0)
		kiosk = kc != Vector2.INF
		if not kiosk:
			cc = _tall_spot(map, cells, edge, d, n, deep, COLUMN_R, 0.8, 2.0)
			column = cc != Vector2.INF
		# (On the ramps' and old streets' pavements of two metres or so: a slimmer column at the kerb,
		# a metre of pavement left behind it, the road beside it.)
		if not kiosk and not column and not _old_narrow:
			cc = _tall_spot(map, cells, edge, d, n, deep, SLIM_R, 0.8, 2.0, SLIM_KERB, SLIM_WALK)
			column = cc != Vector2.INF
			slim = column
		if kiosk or column:
			planter = false
	if kiosk:
		_solid(body, Vector3(kc.x, 1.35, kc.y), Vector3(KIOSK_SIZE, 2.7, KIOSK_SIZE), atan2(d.x, d.y))
		counts["blvd_kiosks"] = counts.get("blvd_kiosks", 0) + 1
		map.cover_spots.append(kc)
		_mark_tall(map, kc, d, "kiosk")
	if column:
		var r := SLIM_R if slim else COLUMN_R
		_solid(body, Vector3(cc.x, COLUMN_H * 0.5, cc.y), Vector3(r * 1.8, COLUMN_H, r * 1.8), atan2(d.x, d.y))
		var key := "blvd_slim_columns" if slim else "blvd_columns"
		counts[key] = counts.get(key, 0) + 1
		map.cover_spots.append(cc)
		_mark_tall(map, cc, d, "slim" if slim else "column")
	if planter:
		_solid(body, Vector3(pc.x, 0.45, pc.y), Vector3(size.z, 0.9, size.x), atan2(d.x, d.y))
		counts["blvd_planters"] = counts.get("blvd_planters", 0) + 1
		map.cover_spots.append(pc)
	counts["paved_m"] += SEA_STEP
	_paved(map, PackedVector2Array([p0 + n * half, p1 + n * half, p1 + n * (half + 0.1 + deep), p0 + n * (half + 0.1 + deep)]))
	var got := 2 if kiosk or column else (1 if planter else 0)
	if map.server_only:
		return got
	var st := _chunk_tool(tools, mid)
	# The paving from the road's edge to the houses (a little short of the walls, under their steps).
	var e0 := p0 + n * (half + 0.1)
	var e1 := p1 + n * (half + 0.1)
	var y := 0.045
	var rows := maxi(1, roundi(deep / TILE))
	var across := deep / rows
	for r in rows:
		var col: Color = SIDE_PAVING[(roundi(run / SEA_STEP) + r) % 2]
		var f0 := n * (r * across)
		var f1 := n * ((r + 1) * across)
		map._tri(st, _v3(e0 + f0, y), _v3(e1 + f0, y), _v3(e1 + f1, y), col)
		map._tri(st, _v3(e0 + f0, y), _v3(e1 + f1, y), _v3(e0 + f1, y), col)
	if tree:
		_street_tree(map, st, tc, hp)
	if planter:
		_planter(map, st, pc, Vector3(d.x, 0.0, d.y), Vector3(n.x, 0.0, n.y), size, hp)
	if column:
		_poster_column(map, st, cc, hp, SLIM_R if slim else COLUMN_R)
	elif kiosk:
		# (Its hatch toward the road, `n3` toward the houses; drawn with the ground, as the planters.)
		_kiosk(map, st, kc, Vector3(d.x, 0.0, d.y), Vector3(n.x, 0.0, n.y), hp)
	return got


## A street tree: its square pit, a leaning trunk forking into limbs, and its crown.
## The crowns were three big eight-sided lumps on a black stick (the owner's Algiers boulevards read
## as toy trees, Dec 14). Now (part 16) a crown of a dozen smaller clumps over the limbs' ends, lit as
## one mass (each clump's normals out from the crown's middle), lighter on top, darker under, its
## edge broken; the bark a weathered grey-brown, the limbs lit round. WOW_OLD_TREES=1: the old tree.
const TREE_BARK_NEW := Color(0.42, 0.38, 0.32)
const CROWN_CLUMPS := 12
static var _old_trees := OS.get_environment("WOW_OLD_TREES") == "1"


const TREE_SEEN := [150.0, 200.0, 280.0, 340.0]
static var _own_trees: Array[Array] = [[] as Array[Transform3D], [] as Array[Transform3D]]
static func _street_tree(map: CityMap, st: SurfaceTool, at: Vector2, hp: int) -> void:
	var d3 := Vector3(1.0, 0.0, 0.0)
	var o3 := Vector3(0.0, 0.0, 1.0)
	_box(map, st, _v3(at, 0.0), d3, o3, Vector3(1.2, 0.06, 1.2), TREE_PIT)
	_box(map, st, _v3(at, 0.0), d3, o3, Vector3(1.3, 0.1, 0.08), SIDE_PAVING[1].darkened(0.2))
	var tall := 4.6 + float(hp % 25) / 10.0
	var lean := Vector3(float(hp % 7 - 3), 0.0, float((hp / 7) % 7 - 3)) * 0.04
	var foot := _v3(at, 0.0)
	var fork := foot + Vector3.UP * tall * 0.45 + lean * tall
	var leaves: Color = TREE_LEAVES[hp % TREE_LEAVES.size()]
	var spread := 1.15 + float((hp / 11) % 8) / 10.0
	if not _old_trees and OwnWares.tree("ficus_0") != null:
		var s := tall / 5.7
		_own_trees[hp % 2].append(Transform3D(Basis(Vector3.UP, float(hp % 628) / 100.0).scaled(Vector3(s, s, s)), foot))
		return
	if _old_trees:
		_limb(map, st, foot, fork, 0.18, 0.14, TREE_BARK)
		for k in 3:
			var ang := float(hp % 628) / 100.0 + TAU * k / 3.0
			var top := fork + Vector3(cos(ang) * spread * 0.55, tall * 0.35, sin(ang) * spread * 0.55)
			if k < 2:
				_limb(map, st, fork, top, 0.12, 0.07, TREE_BARK)
			_clump(map, st, top + Vector3.UP * 0.4, spread * (0.95 + 0.1 * k), leaves.lightened(0.05 * k))
		return
	_round_limb(st, foot, fork, 0.19, 0.14, TREE_BARK_NEW)
	# The crown: a squat dome over the fork, about two spreads across and one and a half high.
	var mid := fork + Vector3.UP * (tall * 0.42) + lean * tall * 0.3
	var rx := spread * 1.15
	var ry := spread * 0.75
	# Three main limbs to the crown's underside, and the clumps over and round them.
	for k in 3:
		var ang := float(hp % 628) / 100.0 + TAU * k / 3.0
		var end := mid + Vector3(cos(ang) * rx * 0.45, -ry * 0.35, sin(ang) * rx * 0.45)
		_round_limb(st, fork, end, 0.12, 0.06, TREE_BARK_NEW)
	var rng := hp
	for k in CROWN_CLUMPS:
		rng = posmod(rng * 1103515245 + 12345, 2147483647)
		var ang := TAU * (float(k) / CROWN_CLUMPS) + float(rng % 100) / 100.0 * 0.5
		# Round the dome: an outer ring low, an inner ring higher up, and the top.
		var ring := 0.85 if k % 3 != 2 else 0.45
		var lift := -0.1 if k % 3 != 2 else 0.5
		if k == CROWN_CLUMPS - 1:
			ring = 0.0
			lift = 0.65
		var p := mid + Vector3(cos(ang) * rx * ring, ry * lift, sin(ang) * rx * ring)
		p += Vector3(float(rng % 7 - 3), float((rng / 7) % 5 - 2), float((rng / 35) % 7 - 3)) * 0.05 * spread
		var r := spread * (0.72 + float((rng / 245) % 5) * 0.05)
		# Lighter where the sun reaches (high in the crown), darker low.
		var shade := clampf(0.5 + (p.y - mid.y) / (ry * 1.4), 0.0, 1.0)
		var col := leaves.darkened(0.18 * (1.0 - shade)).lightened(0.08 * shade)
		_crown_clump(map, st, p, r, mid, col)


## A clump of the crown about `c`, `r` across, a six-sided lump a little flatter underneath; its normals out
## from the crown's middle `crown`, bent a little toward its own so the clumps still read.
static func _crown_clump(map: CityMap, st: SurfaceTool, c: Vector3, r: float, crown: Vector3, col: Color) -> void:
	var ring: Array[Vector3] = []
	for s in 6:
		var ang := TAU * s / 6.0 + 0.3
		var k := 0.85 + 0.15 * float((s * 37) % 5) / 4.0
		ring.append(c + Vector3(cos(ang) * r * k, 0.0, sin(ang) * r * k))
	var top := c + Vector3.UP * r * 0.85
	var under := c - Vector3.UP * r * 0.65
	var tc := map._tinted(col)
	var low := map._tinted(col.darkened(0.15))
	for s in 6:
		var t := (s + 1) % 6
		for tri: Array in [[top, ring[s], ring[t]], [under, ring[t], ring[s]]]:
			var a: Vector3 = tri[0]
			var b: Vector3 = tri[1]
			var d: Vector3 = tri[2]
			# (Wound as _leafy's, so its front faces out.)
			if (b - a).cross(d - a).dot((a + b + d) / 3.0 - c) > 0.0:
				var sw := b
				b = d
				d = sw
			for v: Vector3 in [a, b, d]:
				st.set_color(low if v == under else tc)
				# (Bent upward a little: from below the crown's underside was black.)
				st.set_normal(((v - crown).normalized() * 0.65 + (v - c).normalized() * 0.35 + Vector3.UP * 0.35).normalized())
				st.add_vertex(v)


## A limb from `a` to `b`, six-sided, lit round (each corner's normal out from its axis).
static func _round_limb(st: SurfaceTool, a: Vector3, b: Vector3, r0: float, r1: float, col: Color) -> void:
	var axis := (b - a).normalized()
	var u := axis.cross(Vector3.FORWARD if absf(axis.z) < 0.9 else Vector3.RIGHT).normalized()
	var v := axis.cross(u)
	for s in 6:
		var a0 := TAU * s / 6.0
		var a1 := TAU * (s + 1) / 6.0
		var c0 := u * cos(a0) + v * sin(a0)
		var c1 := u * cos(a1) + v * sin(a1)
		# (Wound as _limb's: seen from outside.)
		for q: Array in [[a + c0 * r0, c0], [a + c1 * r0, c1], [b + c1 * r1, c1], [a + c0 * r0, c0], [b + c1 * r1, c1], [b + c0 * r1, c0]]:
			st.set_color(col)
			st.set_normal(q[1])
			st.add_vertex(q[0])


## A limb from `a` to `b`, six-sided, `r0` thick at its foot and `r1` at its end.
static func _limb(map: CityMap, st: SurfaceTool, a: Vector3, b: Vector3, r0: float, r1: float, col: Color) -> void:
	var axis := (b - a).normalized()
	var u := axis.cross(Vector3.FORWARD if absf(axis.z) < 0.9 else Vector3.RIGHT).normalized()
	var v := axis.cross(u)
	for s in 6:
		var a0 := TAU * s / 6.0
		var a1 := TAU * (s + 1) / 6.0
		var c0 := u * cos(a0) + v * sin(a0)
		var c1 := u * cos(a1) + v * sin(a1)
		map._tri(st, a + c0 * r0, a + c1 * r0, b + c1 * r1, col)
		map._tri(st, a + c0 * r0, b + c1 * r1, b + c0 * r1, col.darkened(0.05))


## One triangle of a crown, its corners' normals pointing out from `c` (flattened a little upward),
## wound so its front faces out the same way (wound the other way the outside was drawn as its back,
## the normals turned inward: pale grey crowns, Dec 13).
static func _leafy(map: CityMap, st: SurfaceTool, c: Vector3, corners: Array, col: Color) -> void:
	var a: Vector3 = corners[0]
	var b: Vector3 = corners[1]
	var d: Vector3 = corners[2]
	if (b - a).cross(d - a).dot((a + b + d) / 3.0 - c) > 0.0:
		var t := b
		b = d
		d = t
	var tc := map._tinted(col)
	for v: Vector3 in [a, b, d]:
		st.set_color(tc)
		st.set_normal(((v - c) * Vector3(1.0, 1.4, 1.0) + Vector3.UP * 0.1).normalized())
		st.add_vertex(v)


## A clump of leaves round `c`, `r` across: an eight-sided lump, flatter underneath.
static func _clump(map: CityMap, st: SurfaceTool, c: Vector3, r: float, col: Color) -> void:
	var mid: Array[Vector3] = []
	var low: Array[Vector3] = []
	for s in 8:
		var ang := TAU * s / 8.0
		var k := 0.85 + 0.15 * float((s * 37) % 5) / 4.0
		mid.append(c + Vector3(cos(ang) * r * k, 0.0, sin(ang) * r * k))
		low.append(c + Vector3(cos(ang + 0.39) * r * 0.6, -r * 0.45, sin(ang + 0.39) * r * 0.6))
	var top := c + Vector3.UP * r * 0.75
	var under := c - Vector3.UP * r * 0.55
	# (Smooth: each corner's normal out from the crown's middle, so it is lit round as a mass of leaves,
	# not in the eight flat facets of a cut stone, Dec 13.)
	for s in 8:
		var t := (s + 1) % 8
		_leafy(map, st, c, [top, mid[t], mid[s]], col.lightened(0.08))
		_leafy(map, st, c, [mid[s], mid[t], low[s]], col)
		_leafy(map, st, c, [mid[t], low[t], low[s]], col.darkened(0.08))
		_leafy(map, st, c, [low[s], low[t], under], col.darkened(0.2))


# --- Cover along the open streets (Dec 14) -------------------------------------------------------
# The medinas' lanes and the newer quarters' streets ran up to 300 m (Tripoli) and 146 m (Algiers)
# with nothing solid in reach (tools/maps/levant_cover_audit.gd's measure). Once a street has run
# DamasceneStyle.COVER_GAP metres open, a piece goes in at the next spot that takes one, placed as
# the Levant's (DamasceneStyle._cover_spot: against the wall, the way kept clear, off doors, cars
# and other streets' lines): in the medina's lanes and souqs a fruit seller's stand, on the other
# streets a pair of concrete road barriers along the kerb, a checkpoint's. Called after seafront()
# so its planters count. Solid on the server too. (WOW_OLD_STREETS=1 builds without it, for
# before/after runs.)

## The stands and barriers batched in squares this wide: the Levant's 40 m drew a street view of
## Algiers' lanes 31 draw calls more (its stand is several surfaces); twice that, about half.
const STREET_COVER_CELL := 80.0
const SOUQ_WORDS := ["souq", "souk", "suq", "سوق"]
static var _old_streets := OS.get_environment("WOW_OLD_STREETS") == "1"


static func street_cover(map: CityMap) -> Dictionary:
	var grid := {}
	var add := func(q: Vector2) -> void:
		var k := Vector2i(floori(q.x / 8.0), floori(q.y / 8.0))
		if not grid.has(k):
			grid[k] = []
		(grid[k] as Array).append(q)
	for car: Array in map.cars:
		add.call(car[0])
	for s: Vector2 in map.cover_spots:
		add.call(s)
	for cs: Array in map.clutter_spots:
		if bool(cs[1]):
			add.call(cs[0])
	for b: Array in map.barrier_spots:
		add.call(b[0])
	var body := StaticBody3D.new()
	body.name = "MaghrebiStreetCover"
	body.set_meta("surface", 2)
	map.add_child(body)
	var area := Rect2(map.play_centre() - map.play_half(), map.play_half() * 2.0)
	var segs := DamasceneStyle._segment_grid(map)
	var fruits: Array[Transform3D] = []
	var jerseys: Array[Transform3D] = []
	var made := PackedVector2Array()
	for s: Dictionary in map.data["streets"]:
		var kind := String(s.get("kind", ""))
		if not kind in DamasceneStyle.COVER_KINDS:
			continue
		var w := float(s.get("width", 6.0))
		var names := (String(s.get("name", "")) + " " + String(s.get("name_ar", ""))).to_lower()
		var stall := kind in ["pedestrian", "living_street"] or SOUQ_WORDS.any(func(word: String) -> bool: return names.contains(word))
		var reach := maxf(DamasceneStyle.COVER_REACH, w * 0.5 + 1.5)
		var line: Array = s["pts"]
		var run := 0.0
		for i in line.size() - 1:
			var a := Vector2(line[i][0], line[i][1])
			var b := Vector2(line[i + 1][0], line[i + 1][1])
			var d := a.distance_to(b)
			if d < 0.5:
				continue
			var dir := (b - a) / d
			var t := 0.0
			while t < d:
				var p := a + dir * t
				t += DamasceneStyle.COVER_SAMPLE
				if not area.has_point(p) or map._in_building(p):
					run = 0.0
					continue
				if DamasceneStyle._covered(grid, p, reach):
					run = 0.0
					continue
				run += DamasceneStyle.COVER_SAMPLE
				if run < DamasceneStyle.COVER_GAP:
					continue
				var h := hash(Vector2i(roundi(p.x * 2.0), roundi(p.y * 2.0)))
				var first := 1.0 if h % 2 == 0 else -1.0
				# (A lane too narrow for a stand still takes the barriers' slimmer pair.)
				var pieces: Array = [DamasceneStyle.COVER_FRUIT, DamasceneStyle.COVER_JERSEY] if stall else [DamasceneStyle.COVER_JERSEY]
				var done := false
				for piece: Array in pieces:
					for side: float in [first, -first]:
						var o := Vector2(-dir.y, dir.x) * side
						var spot := DamasceneStyle._cover_spot(map, segs, p, dir, o, w, piece)
						if spot == Vector2.INF:
							continue
						var box: Vector3 = piece[2]
						var basis: Basis
						if piece != DamasceneStyle.COVER_JERSEY:
							basis = Basis.looking_at(Vector3(o.x, 0.0, o.y), Vector3.UP)
							fruits.append(Transform3D(basis, Vector3(spot.x, 0.0, spot.y)))
						else:
							basis = Basis(Vector3.UP, atan2(-dir.y, dir.x))
							for x: float in [-0.78, 0.78]:
								jerseys.append(Transform3D(basis, Vector3(spot.x, 0.0, spot.y) + basis * Vector3(x, 0.0, 0.0)))
						var col := CollisionShape3D.new()
						var shape := BoxShape3D.new()
						shape.size = box
						col.shape = shape
						col.transform = Transform3D(basis, Vector3(spot.x, box.y * 0.5, spot.y))
						body.add_child(col)
						map._prop_spots.append(spot)
						map.clutter_spots.append([spot, true])
						var key := Vector2i(floori(spot.x / 4.0), floori(spot.y / 4.0))
						for gx in range(-1, 2):
							for gz in range(-1, 2):
								var k2 := key + Vector2i(gx, gz)
								if not map._props_grid.has(k2):
									map._props_grid[k2] = []
								(map._props_grid[k2] as Array).append(spot)
						add.call(spot)
						made.append(spot)
						run = 0.0
						done = true
						break
					if done:
						break
	map.set_meta("maghrebi_cover", made)
	var counts := {"fruit_stands": fruits.size(), "barriers": jerseys.size() / 2}
	if map.server_only:
		return counts
	var settings: Node = map.get_tree().root.get_node_or_null("Settings") if map.is_inside_tree() else null
	var level := clampi(int(settings.graphics) if settings else 1, 0, 3)
	var no_tints: Array[Color] = []
	if not fruits.is_empty():
		var mesh: Mesh = OwnWares.street_mesh(String(DamasceneStyle.COVER_FRUIT[0]))
		if mesh == null:
			mesh = MapKit.merged_mesh(String(DamasceneStyle.COVER_FRUIT[0]))
		if mesh:
			map._instances(mesh, fruits, DamasceneStyle.COVER_FAR[level], level >= 1, 0.0, no_tints, STREET_COVER_CELL)
	if not jerseys.is_empty():
		map._instances(map._scanned_barrier(), jerseys, DamasceneStyle.COVER_FAR[level], level >= 1, 0.0, no_tints, STREET_COVER_CELL)
	return counts


# --- Squares and car parks -------------------------------------------------------------------------

## The cities' paved squares and car parks, which the import left as the district's bare sand
## (data/maps/<city>_plazas.json, from the OpenStreetMap extract by tools/maps/maghrebi_plazas.py):
## Tripoli's Martyrs' Square by the corniche and the asphalt car park beside it, Algiers' Place des
## Martyrs, its market places, the Casbah's little paved places and its car parks.
## A car park is laid in the roads' asphalt (CityMap._streets' scan, its material shared), its bays marked in white, and a car in most of them
## (CityMap._parked_cars, by lot_bays); PLAZA_Y over the ground, over the pavements' paving (0.045)
## and the promenade's (0.05), the streets cut out of it, so nothing flickers through it at a
## distance. The squares get large worn stone slabs (SQUARE_SET, the same way; part 8: hand-drawn
## two-tone slabs in part 6 read as washed-out patches, worse than the setts); no grass grows through them.
const PLAZA_Y := 0.065
const PLAZA_CELL := 3.0
const BAY_LINE := Color(0.8, 0.8, 0.76)
const BAY_W := 2.5
const BAY_D := 5.0
const LOT_ROW := 16.0
## How many bays in a hundred have a car in them, and how near the cars there are drawn as the real
## models (beyond, CarModel's light shapes, as the streets' past CityMap.CAR_DETAIL).
const LOT_FULL := 30
const LOT_DETAIL := 12.0
const LOT_CELL := 10.0
## Their light shapes cast shadows to LOT_SHADOW, and are drawn to LOT_FAR (a car park of a hundred
## and fifty cars, each shape 1600 triangles, drew half a million more with its shadows to 160 m;
## to 160 m without shadows, Tripoli's still added 200 thousand to the view over it from 70 m up).
const LOT_SHADOW := 40.0
const LOT_FAR := 110.0
## On the low tier (CityMap._gfx_level() 0): real models this near, no lot car shadows, none past LOT_FAR_LOW.
const LOT_DETAIL_LOW := 12.0
const LOT_FAR_LOW := 50.0
## How far past the fighting area a car park's asphalt is still laid (seen from in it).
const PLAZA_FAR := 160.0
static var _old_plazas := OS.get_environment("WOW_OLD_PLAZAS") == "1"
## The squares' own paving: large worn stone slabs (part 8; `WOW_OLD_SQUARES=1` leaves the setts).
const SQUARE_SET := "large_sandstone_blocks_01"
const SQUARE_METRES := 3.0
const SQUARE_TINT := Color(0.96, 0.92, 0.86)
## The slabs' tone (part 21): the sandstone set's yellow-brown taken to the light grey limestone of
## both Martyrs' Squares, and less drifted sand on them. `WOW_OLD_SQUARE_TONE=1`: part 8's.
const SQUARE_GREY := Color(0.68, 0.78, 1.08)
const SQUARE_SAND := 0.05
static var _old_square_tone := OS.get_environment("WOW_OLD_SQUARE_TONE") == "1"
const CAIRO_SQUARE := Color(0.56, 0.58, 0.68)
const CAIRO_SQUARE_SAND := 0.12
static var _old_squares := OS.get_environment("WOW_OLD_SQUARES") == "1"


## The car roads' segments within `reach` of `centre` ([a, b, width]): not THROUGH_KINDS.
static func _car_segments(map: CityMap, centre: Vector2, reach: float) -> Array:
	var out: Array = []
	for st: Dictionary in map.data["streets"]:
		if String(st["kind"]) in THROUGH_KINDS:
			continue
		var pts: Array = st["pts"]
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			if a.distance_to(centre) > reach and b.distance_to(centre) > reach:
				continue
			out.append([a, b, float(st["width"])])
	return out


## The squares and car parks: [kind ("square" or "parking"), outline, bounds, name]. Read once a map.
static func plazas(map: CityMap) -> Array:
	if map.has_meta("plazas"):
		return map.get_meta("plazas")
	var out: Array = []
	var f := FileAccess.open("res://data/maps/%s_plazas.json" % map.city, FileAccess.READ) if not _old_plazas else null
	if f:
		var d: Variant = JSON.parse_string(f.get_as_text())
		if d is Dictionary:
			for a: Dictionary in (d as Dictionary).get("areas", []):
				# (A lawn in the same file, Downtown Cairo's (CaireneStyle), is the map's ground, read
				# into its grounds: as a "plaza" every bed cell in it was left out, Tahrir's lawns bare.)
				if String(a["kind"]) not in ["square", "parking"]:
					continue
				var poly := CityMap._poly(a["poly"])
				if poly.size() < 3:
					continue
				var box := Rect2(poly[0], Vector2.ZERO)
				for q in poly:
					box = box.expand(q)
				out.append([String(a["kind"]), poly, box, String(a.get("name", ""))])
	map.set_meta("plazas", out)
	# (For the grass: no tufts grow through the paving, CityMap._grass_points.)
	var paved: Array = []
	for e: Array in out:
		# (A lawn in the same file, Downtown Cairo's (CaireneStyle), is not paving.)
		if e[0] in ["square", "parking"]:
			paved.append([e[2], e[1]])
	map.paved_areas = paved
	return out


## The kind of square or car park `p` is in, or "".
## Whether a mapped lawn inside a square is drawn over it (Downtown Cairo's, CaireneStyle), not left
## out under the square's slabs (the Maghreb's, part 22).
static func _lawn_wins(map: CityMap) -> bool:
	return String(map.data.get("style", "")) == "cairene"


static func _in_lawn(map: CityMap, p: Vector2) -> bool:
	if not map.has_meta("lawns"):
		var out: Array = []
		for g: Dictionary in map.data.get("grounds", []):
			if String(g.get("kind", "")) == "grass":
				var poly := CityMap._poly(g["poly"])
				if poly.size() >= 3:
					var box := Rect2(poly[0], Vector2.ZERO)
					for q in poly:
						box = box.expand(q)
					out.append([poly, box])
		map.set_meta("lawns", out)
	for e: Array in map.get_meta("lawns"):
		if (e[1] as Rect2).has_point(p) and Geometry2D.is_point_in_polygon(p, e[0]):
			return true
	return false


static func plaza_at(map: CityMap, p: Vector2) -> String:
	for e: Array in plazas(map):
		if (e[2] as Rect2).has_point(p) and Geometry2D.is_point_in_polygon(p, e[1]):
			return e[0]
	return ""


## The car parks' bays: [middle, the way a car in it points (across the aisle), its lot's outline].
## Along both sides of each service lane that runs through a car park (Tripoli's: its aisles are
## mapped), else in rows LOT_ROW apart along the car park's longest side, a bay deep each side of a
## six-metre aisle. Each bay wholly in its car park, clear of the houses, the streets and the bays
## before it. Made once a map.
static func lot_bays(map: CityMap) -> Array:
	if map.has_meta("lot_bays"):
		return map.get_meta("lot_bays")
	var bays: Array = []
	var segs: Array = CityMap.GulfStyle._street_segments(map, map._play_centre, map.area_half * 1.5 + 80.0)
	var cells := _seg_cells(segs)
	var taken := {}
	var reach := map.area_half + SEA_REACH
	for e: Array in plazas(map):
		if e[0] != "parking":
			continue
		var poly: PackedVector2Array = e[1]
		var box: Rect2 = e[2]
		if not box.intersects(Rect2(map._play_centre - Vector2.ONE * reach, Vector2.ONE * reach * 2.0)):
			continue
		var tries: Array = []   # [middle, along the row, across it]
		var aisles := 0
		for sg: Array in segs:
			var a: Vector2 = sg[0]
			var b: Vector2 = sg[1]
			var w := float(sg[2])
			if w > 6.0 or not box.grow(2.0).has_point((a + b) * 0.5) or not Geometry2D.is_point_in_polygon((a + b) * 0.5, poly):
				continue
			aisles += 1
			var length := a.distance_to(b)
			var d := (b - a) / length
			var n := Vector2(-d.y, d.x)
			var t := 1.0 + BAY_W * 0.5
			while t <= length - 1.0 - BAY_W * 0.5:
				for side: float in [-1.0, 1.0]:
					tries.append([a + d * t + n * side * (w * 0.5 + 0.3 + BAY_D * 0.5), d, n])
				t += BAY_W
		if aisles == 0:
			# The longest side's way, and rows across it from the outline's own edge.
			var d := Vector2.RIGHT
			var best := 0.0
			for i in poly.size():
				var edge := poly[(i + 1) % poly.size()] - poly[i]
				if edge.length() > best:
					best = edge.length()
					d = edge / best
			var n := Vector2(-d.y, d.x)
			var u0 := INF
			var u1 := -INF
			var v0 := INF
			var v1 := -INF
			for q in poly:
				u0 = minf(u0, q.dot(d))
				u1 = maxf(u1, q.dot(d))
				v0 = minf(v0, q.dot(n))
				v1 = maxf(v1, q.dot(n))
			var v := v0
			while v < v1:
				for off: float in [BAY_D * 0.5, LOT_ROW - BAY_D * 0.5]:
					var u := u0 + BAY_W * 0.5
					while u < u1:
						tries.append([d * u + n * (v + off), d, n])
						u += BAY_W
				v += LOT_ROW
		for tr: Array in tries:
			var at: Vector2 = tr[0]
			var d: Vector2 = tr[1]
			var n: Vector2 = tr[2]
			var key := Vector2i(floori(at.x / 4.0), floori(at.y / 4.0))
			var ok := true
			for gx in range(-1, 2):
				for gz in range(-1, 2):
					for q: Vector2 in taken.get(key + Vector2i(gx, gz), []):
						if q.distance_to(at) < BAY_W * 0.9:
							ok = false
			if not ok:
				continue
			for k in 5:
				var q := at if k == 4 else at + d * (BAY_W * 0.5 - 0.1) * (1.0 if k % 2 == 0 else -1.0) + n * (BAY_D * 0.5 - 0.1) * (1.0 if k < 2 else -1.0)
				if not Geometry2D.is_point_in_polygon(q, poly) or map._in_building(q) or map._in_water(q) or _near_seg(cells, q, 0.2):
					ok = false
					break
			if not ok:
				continue
			(taken.get_or_add(key, []) as Array).append(at)
			bays.append([at, n, poly])
	map.set_meta("lot_bays", bays)
	return bays


## The car parks' asphalt, in SEA_CHUNK squares of their own; the bays' white lines with the
## furniture (to its shorter distance).
static func _plaza_ground(map: CityMap, tools: Dictionary, segs: Array, counts: Dictionary) -> void:
	var cells := _seg_cells(segs)
	# (A square is cut by its car roads only: the footpaths OpenStreetMap draws across it are its own
	# paving, and were strips of bare sand over it; part 21. `WOW_OLD_SQUARE_TONE=1`: all cut.)
	var road_cells := cells if _old_square_tone else _seg_cells(_car_segments(map, map._play_centre, map.area_half * 1.5 + 80.0))
	var reach := map.area_half + PLAZA_FAR
	var ctr: Vector2 = map._play_centre
	var c := PLAZA_CELL
	var lots := {}
	var squares := {}
	for e: Array in plazas(map):
		var lot: bool = e[0] == "parking"
		if not lot and (e[0] != "square" or _old_squares):
			continue
		var poly: PackedVector2Array = e[1]
		var box: Rect2 = e[2]
		var x := floorf(box.position.x / c) * c
		while x < box.end.x:
			var z := floorf(box.position.y / c) * c
			while z < box.end.y:
				var mid := Vector2(x + c * 0.5, z + c * 0.5)
				var cell := PackedVector2Array([Vector2(x, z), Vector2(x + c, z), Vector2(x + c, z + c), Vector2(x, z + c)])
				z += c
				if absf(mid.x - ctr.x) > reach or absf(mid.y - ctr.y) > reach:
					continue
				if map._in_building(mid) or map._in_water(mid):
					continue
				if not lot and _lawn_wins(map) and _in_lawn(map, mid):
					continue
				var inside := true
				for q in cell:
					if not Geometry2D.is_point_in_polygon(q, poly):
						inside = false
						break
				var pieces: Array = [cell] if inside else Geometry2D.intersect_polygons(cell, poly)
				# The streets through it cut out (each segment's strip, squared off past its ends).
				var holed := false
				var uncut := pieces
				for sg: Array in (cells if lot else road_cells).get(Vector2i(floori(mid.x / SEG_CELL), floori(mid.y / SEG_CELL)), []):
					var a: Vector2 = sg[0]
					var b: Vector2 = sg[1]
					var hw := float(sg[2]) * 0.5
					if mid.distance_to(Geometry2D.get_closest_point_to_segment(mid, a, b)) > hw + c * 0.75:
						continue
					# (A car park's own aisles are its asphalt too.)
					if hw <= 3.0 and Geometry2D.is_point_in_polygon((a + b) * 0.5, poly):
						continue
					var d := (b - a).normalized()
					var n := Vector2(-d.y, d.x) * hw
					var a2 := a - d * hw
					var b2 := b + d * hw
					var strip := PackedVector2Array([a2 + n, b2 + n, b2 - n, a2 - n])
					var next: Array = []
					for pc: PackedVector2Array in pieces:
						for r: PackedVector2Array in Geometry2D.clip_polygons(pc, strip):
							if Geometry2D.is_polygon_clockwise(r) != Geometry2D.is_polygon_clockwise(pc):
								holed = true
							next.append(r)
					pieces = next
				# (A square's cell that a strip would leave with a hole in it is laid whole: it was left
				# out, a three-metre patch of sand. Part 8's squares, and a car park's, leave it out.)
				if holed and not lot and not _old_square_tone:
					pieces = uncut
					holed = false
				if holed or pieces.is_empty():
					continue
				var st: SurfaceTool = null
				var into: Dictionary = lots if lot else squares
				if not map.server_only:
					var key := Vector2i(floori(mid.x / SEA_CHUNK), floori(mid.y / SEA_CHUNK))
					if not into.has(key):
						into[key] = SurfaceTool.new()
						(into[key] as SurfaceTool).begin(Mesh.PRIMITIVE_TRIANGLES)
					st = into[key]
				for pc: PackedVector2Array in pieces:
					var area := absf(_ring_area(pc))
					var what := "lot_m2" if lot else "square_m2"
					counts[what] = counts.get(what, 0.0) + area
					if st == null:
						continue
					var idx := Geometry2D.triangulate_polygon(pc)
					for i in range(0, idx.size(), 3):
						_flat_tri(map, st, pc[idx[i]], pc[idx[i + 1]], pc[idx[i + 2]], PLAZA_Y, Color.WHITE)
			x += c
	if not squares.is_empty():
		var slabs := MapKit.ground(SQUARE_SET, SQUARE_METRES, "1k", SQUARE_TINT, 0.15, 0.3, Color(0.3, 0.27, 0.23), 0.5) if _old_square_tone \
				else MapKit.ground(SQUARE_SET, SQUARE_METRES, "1k", SQUARE_GREY, SQUARE_SAND, 0.3, Color(0.27, 0.26, 0.24), 0.5)
		# (Downtown Cairo's squares: the grey-brown concrete tiles of Tahrir's walks, darker than the
		# Maghreb's limestone, which read as ice beside its streets, Dec 19.)
		if String(map.data.get("style", "")) == "cairene":
			slabs = MapKit.ground(SQUARE_SET, SQUARE_METRES, "1k", CAIRO_SQUARE, CAIRO_SQUARE_SAND, 0.3, Color(0.25, 0.24, 0.22), 0.5)
		var sq_far := minf(SEA_FAR, map.detail_distance) if map.detail_distance > 0.0 else SEA_FAR
		for key: Vector2i in squares:
			var mi := MeshInstance3D.new()
			mi.name = "Square_%d_%d" % [key.x, key.y]
			# (Flat on the ground: its shadow is never seen, and was a draw call in each shadow pass.)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			(squares[key] as SurfaceTool).set_material(slabs)
			mi.mesh = (squares[key] as SurfaceTool).commit()
			mi.visibility_range_end = sq_far
			mi.visibility_range_end_margin = 10.0
			map._detail_nodes.append(mi)
			map.add_child(mi)
	if not lots.is_empty():
		var road := MapKit.ground("aerial_asphalt_01", 8.0, "2k", CityMap.ROAD_TINT, 0.25, 0.3, Color(0.12, 0.11, 0.1))
		var far := minf(SEA_FAR, map.detail_distance) if map.detail_distance > 0.0 else SEA_FAR
		for key: Vector2i in lots:
			var mi := MeshInstance3D.new()
			mi.name = "CarPark_%d_%d" % [key.x, key.y]
			# (Flat on the ground: its shadow is never seen, and was a draw call in each shadow pass.)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			(lots[key] as SurfaceTool).set_material(road)
			mi.mesh = (lots[key] as SurfaceTool).commit()
			mi.visibility_range_end = far
			mi.visibility_range_end_margin = 10.0
			map._detail_nodes.append(mi)
			map.add_child(mi)
	# The bays: a white line down each side (the asphalt's own scan has the oil stains).
	var bays := lot_bays(map)
	counts["lot_bays"] = bays.size()
	if map.server_only:
		return
	for bay: Array in bays:
		var at: Vector2 = bay[0]
		var n: Vector2 = bay[1]
		var d := Vector2(n.y, -n.x)
		var st := _p(_chunk_tool(tools, at))
		var y := PLAZA_Y + 0.02
		for side: float in [-1.0, 1.0]:
			var m := at + d * side * BAY_W * 0.5
			var p0 := m - n * BAY_D * 0.5
			var p1 := m + n * BAY_D * 0.5
			var w := d * 0.06
			_flat_tri(map, st, p0 - w, p1 - w, p1 + w, y, BAY_LINE)
			_flat_tri(map, st, p0 - w, p1 + w, p0 + w, y, BAY_LINE)
	if not _old_squares:
		_square_kerbs(map, tools, cells, reach, counts)


## The lawns OpenStreetMap maps (grounds of kind grass: the beds round Place des Martyrs, the Grand
## Mosque's garden) were not drawn at all, only scattered tufts on the bare sand, so a square's edges
## read as desert (part 22). Each is now a bed of dark planted earth, BED_Y above the ground, cut by
## the streets and footways across it and left out under a square, a building or the water, with a
## low stone edge round it in runs as the squares' kerbs. `WOW_OLD_BEDS=1`: not drawn.
const BED_CELL := 1.5
const BED_Y := 0.055
const BED_EDGE_W := 0.22
const BED_EDGE_H := 0.13
const BED_MIN_M2 := 6.0
const BED_SET := "dirt"
const BED_TINT := Color(0.4, 0.6, 0.28)
const BED_METRES := 2.5
## The beds' earth in squares this large, one draw call each (in SEA_CHUNK's, 10-18 more in a view).
const BED_CHUNK := 480.0
static var _old_beds := OS.get_environment("WOW_OLD_BEDS") == "1"


## The mapped lawns within `reach` of the play centre: [poly, box] each.
static func beds(map: CityMap, reach: float) -> Array:
	var out: Array = []
	var ctr: Vector2 = map._play_centre
	var near := Rect2(ctr - Vector2(reach, reach), Vector2(reach, reach) * 2.0)
	for g: Dictionary in map.data.get("grounds", []):
		if String(g.get("kind", "")) != "grass":
			continue
		var poly := CityMap._poly(g["poly"])
		if poly.size() < 3 or absf(_ring_area(poly)) < BED_MIN_M2:
			continue
		var box := Rect2(poly[0], Vector2.ZERO)
		for q in poly:
			box = box.expand(q)
		if near.intersects(box):
			out.append([poly, box])
	return out


## Somewhere the promenade or a boulevard's pavement is laid (`quad`, on the ground), for the beds to
## keep off.
static func _paved(map: CityMap, quad: PackedVector2Array) -> void:
	if not map.has_meta("maghrebi_paved"):
		map.set_meta("maghrebi_paved", {})
	var grid: Dictionary = map.get_meta("maghrebi_paved")
	var box := Rect2(quad[0], Vector2.ZERO)
	for q in quad:
		box = box.expand(q)
	for gx in range(floori(box.position.x / SEG_CELL), floori(box.end.x / SEG_CELL) + 1):
		for gz in range(floori(box.position.y / SEG_CELL), floori(box.end.y / SEG_CELL) + 1):
			var key := Vector2i(gx, gz)
			if not grid.has(key):
				grid[key] = []
			(grid[key] as Array).append(quad)


## What a bed is cut by: each street's strip, an asphalt street's with its pavements (CityMap
## SIDEWALK_W each side) too; [a, b, width].
static func _bed_segments(map: CityMap, reach: float) -> Array:
	var out: Array = []
	var ctr: Vector2 = map._play_centre
	for st: Dictionary in map.data["streets"]:
		var w := float(st["width"]) + (CityMap.SIDEWALK_W * 2.0 + 0.4 if map._asphalt(st) else 0.2)
		var pts: Array = st["pts"]
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var mid := (a + b) * 0.5
			if a.distance_to(b) < 0.05 or absf(mid.x - ctr.x) > reach + 200.0 or absf(mid.y - ctr.y) > reach + 200.0:
				continue
			out.append([a, b, w])
	return out


static func _grass_beds(map: CityMap, tools: Dictionary, reach: float, counts: Dictionary) -> void:
	counts["bed_m2"] = 0.0
	counts["bed_edge_m"] = 0.0
	var ctr: Vector2 = map._play_centre
	var cells := _seg_cells(_bed_segments(map, reach))
	var paved: Dictionary = map.get_meta("maghrebi_paved", {})
	var c := BED_CELL
	var soil := {}
	for e: Array in beds(map, reach):
		var poly: PackedVector2Array = e[0]
		var box: Rect2 = e[1]
		var x := floorf(box.position.x / c) * c
		while x < box.end.x:
			var z := floorf(box.position.y / c) * c
			while z < box.end.y:
				var mid := Vector2(x + c * 0.5, z + c * 0.5)
				var cell := PackedVector2Array([Vector2(x, z), Vector2(x + c, z), Vector2(x + c, z + c), Vector2(x, z + c)])
				z += c
				if absf(mid.x - ctr.x) > reach or absf(mid.y - ctr.y) > reach:
					continue
				# (Downtown Cairo's lawns lie inside Tahrir's paved square, whose outline holds them:
				# there the lawn is drawn and the square left out round it, _plaza_ground.)
				var under := plaza_at(map, mid)
				if map._in_building(mid) or map._in_water(mid) or (under != "" and not (under == "square" and _lawn_wins(map))):
					continue
				var inside := true
				for q in cell:
					if not Geometry2D.is_point_in_polygon(q, poly):
						inside = false
						break
				var pieces: Array = [cell] if inside else Geometry2D.intersect_polygons(cell, poly)
				var holed := false
				for sg: Array in cells.get(Vector2i(floori(mid.x / SEG_CELL), floori(mid.y / SEG_CELL)), []):
					var a: Vector2 = sg[0]
					var b: Vector2 = sg[1]
					var hw := float(sg[2]) * 0.5
					if mid.distance_to(Geometry2D.get_closest_point_to_segment(mid, a, b)) > hw + c:
						continue
					var d := (b - a).normalized()
					var n := Vector2(-d.y, d.x) * hw
					var strip := PackedVector2Array([a - d * hw + n, b + d * hw + n, b + d * hw - n, a - d * hw - n])
					var next: Array = []
					for pc: PackedVector2Array in pieces:
						for r: PackedVector2Array in Geometry2D.clip_polygons(pc, strip):
							if Geometry2D.is_polygon_clockwise(r) != Geometry2D.is_polygon_clockwise(pc):
								holed = true
							next.append(r)
					pieces = next
				for quad: PackedVector2Array in paved.get(Vector2i(floori(mid.x / SEG_CELL), floori(mid.y / SEG_CELL)), []):
					var next: Array = []
					for pc: PackedVector2Array in pieces:
						for r: PackedVector2Array in Geometry2D.clip_polygons(pc, quad):
							if Geometry2D.is_polygon_clockwise(r) != Geometry2D.is_polygon_clockwise(pc):
								holed = true
							next.append(r)
					pieces = next
				# (A cell a path's end would leave with a hole in it is left as ground.)
				if holed or pieces.is_empty():
					continue
				var st: SurfaceTool = null
				if not map.server_only:
					var key := Vector2i(floori(mid.x / BED_CHUNK), floori(mid.y / BED_CHUNK))
					if not soil.has(key):
						soil[key] = SurfaceTool.new()
						(soil[key] as SurfaceTool).begin(Mesh.PRIMITIVE_TRIANGLES)
					st = soil[key]
				for pc: PackedVector2Array in pieces:
					counts["bed_m2"] += absf(_ring_area(pc))
					if st == null:
						continue
					var idx := Geometry2D.triangulate_polygon(pc)
					for i in range(0, idx.size(), 3):
						_flat_tri(map, st, pc[idx[i]], pc[idx[i + 1]], pc[idx[i + 2]], BED_Y, Color.WHITE)
			x += c
		_bed_edge(map, tools, cells, poly, reach, counts)
	counts["bed_meshes"] = soil.size()
	if map.server_only or soil.is_empty():
		return
	var earth := MapKit.ground(BED_SET, BED_METRES, "1k", BED_TINT, 0.0, 0.15, Color(0.16, 0.15, 0.1), 0.4)
	var far := minf(SEA_FAR, map.detail_distance) if map.detail_distance > 0.0 else SEA_FAR
	for key: Vector2i in soil:
		var mi := MeshInstance3D.new()
		mi.name = "Bed_%d_%d" % [key.x, key.y]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(soil[key] as SurfaceTool).set_material(earth)
		mi.mesh = (soil[key] as SurfaceTool).commit()
		mi.visibility_range_end = far
		mi.visibility_range_end_margin = 10.0
		map._detail_nodes.append(mi)
		map.add_child(mi)


static func _on_paved(map: CityMap, p: Vector2) -> bool:
	var paved: Dictionary = map.get_meta("maghrebi_paved", {})
	for quad: PackedVector2Array in paved.get(Vector2i(floori(p.x / SEG_CELL), floori(p.y / SEG_CELL)), []):
		if Geometry2D.is_point_in_polygon(p, quad):
			return true
	return false


## The stone edge round a bed, just inside it: runs of up to KERB_RUN, broken where a street or
## footway crosses it, and left out under a square, a building or the water.
static func _bed_edge(map: CityMap, tools: Dictionary, cells: Dictionary, poly: PackedVector2Array, reach: float, counts: Dictionary) -> void:
	var ctr: Vector2 = map._play_centre
	for i in poly.size():
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[(i + 1) % poly.size()]
		var length := a.distance_to(b)
		if length < 0.5:
			continue
		var d := (b - a) / length
		var n := Vector2(-d.y, d.x)
		if not Geometry2D.is_point_in_polygon((a + b) * 0.5 + n * 0.3, poly):
			n = -n
		var steps := maxi(1, ceili(length))
		var step := length / steps
		var run_from := -1
		for k in steps + 1:
			var ok := k < steps
			if ok:
				var m := a + d * step * (k + 0.5) + n * BED_EDGE_W * 0.5
				ok = absf(m.x - ctr.x) <= reach and absf(m.y - ctr.y) <= reach \
					and not map._in_building(m) and not map._in_water(m) and not _near_seg(cells, m, 0.05) \
					and plaza_at(map, m) == "" and not _on_paved(map, m)
			if ok and run_from < 0:
				run_from = k
			var long_enough := run_from >= 0 and (k - run_from) * step >= KERB_RUN
			if run_from >= 0 and (not ok or long_enough):
				var t0 := run_from * step
				var t1 := k * step
				var mid := a + d * (t0 + t1) * 0.5 + n * BED_EDGE_W * 0.5
				var size := Vector3(t1 - t0 - 0.03, BED_EDGE_H, BED_EDGE_W)
				if not map.server_only:
					_box(map, _p(_chunk_tool(tools, mid)), _v3(mid, 0.0), Vector3(d.x, 0.0, d.y), Vector3(n.x, 0.0, n.y), size, KERB_STONE)
				counts["bed_edge_m"] += size.x
				run_from = k if ok else -1


## Border stones round each paved square, just inside its edge: a low raised band in runs of up to
## KERB_RUN, broken where a street or footway crosses the edge and left out where the square meets
## another square or a car park, so a square no longer meets the sett lanes in a bare straight cut (M13).
const KERB_W := 0.32
const KERB_H := 0.04
const KERB_RUN := 4.0
const KERB_STONE := Color(0.6, 0.57, 0.52)
static func _square_kerbs(map: CityMap, tools: Dictionary, cells: Dictionary, reach: float, counts: Dictionary) -> void:
	var ctr: Vector2 = map._play_centre
	for e: Array in plazas(map):
		if e[0] != "square":
			continue
		var poly: PackedVector2Array = e[1]
		for i in poly.size():
			var a: Vector2 = poly[i]
			var b: Vector2 = poly[(i + 1) % poly.size()]
			var length := a.distance_to(b)
			if length < 0.5:
				continue
			var d := (b - a) / length
			var n := Vector2(-d.y, d.x)
			# (Its inside: the side a step in from the edge's middle lies on.)
			if not Geometry2D.is_point_in_polygon((a + b) * 0.5 + n * 0.5, poly):
				n = -n
			var steps := maxi(1, ceili(length))
			var step := length / steps
			var run_from := -1
			for k in steps + 1:
				var ok := k < steps
				if ok:
					var m := a + d * step * (k + 0.5) + n * KERB_W * 0.5
					ok = absf(m.x - ctr.x) <= reach and absf(m.y - ctr.y) <= reach \
						and not map._in_building(m) and not map._in_water(m) and not _near_seg(cells, m, 0.0) \
						and plaza_at(map, m - n * (KERB_W + 0.4)) == ""
				if ok and run_from < 0:
					run_from = k
				var long_enough := run_from >= 0 and (k - run_from) * step >= KERB_RUN
				if run_from >= 0 and (not ok or long_enough):
					var t0 := run_from * step
					var t1 := k * step
					var mid := a + d * (t0 + t1) * 0.5 + n * KERB_W * 0.5
					# (A hair short at each end: a joint between two runs.)
					var size := Vector3(t1 - t0 - 0.03, PLAZA_Y + KERB_H, KERB_W)
					_box(map, _p(_chunk_tool(tools, mid)), _v3(mid, 0.0), Vector3(d.x, 0.0, d.y), Vector3(n.x, 0.0, n.y), size, KERB_STONE)
					counts["kerb_m"] = counts.get("kerb_m", 0.0) + size.x
					run_from = k if ok else -1


## A flat triangle at height `y`, its face up.
static func _flat_tri(map: CityMap, st: SurfaceTool, a: Vector2, b: Vector2, c: Vector2, y: float, col: Color) -> void:
	if (b - a).cross(c - a) > 0.0:
		map._tri(st, _v3(a, y), _v3(b, y), _v3(c, y), col)
	else:
		map._tri(st, _v3(a, y), _v3(c, y), _v3(b, y), col)


## A car park car past its light shape's range: two boxes, body and cabin (20 triangles against the
## light shape's 1600), painted by the instance colour. Without them a car on the low tier was gone past
## LOT_FAR_LOW yet still stopped shots and men; on every tier, past LOT_FAR.
## (In 60 m squares: in 20 m ones the boxes were 40 more draw calls from inside Tripoli's car park.)
const FAR_CAR_CELL := 60.0
static var _far_cars := {}
static func far_car(pickup: bool) -> ArrayMesh:
	if _far_cars.has(pickup):
		return _far_cars[pickup]
	var hx := 1.04 if pickup else 0.99
	var hz := 2.6 if pickup else 2.3
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_far_box(st, Vector3(-hx, 0.18, -hz), Vector3(hx, 0.86 if pickup else 0.8, hz), Color.WHITE)
	var glass := Color(0.22, 0.24, 0.26)
	if pickup:
		_far_box(st, Vector3(-hx + 0.08, 0.86, -0.2), Vector3(hx - 0.08, 1.7, 1.3), glass)
	else:
		_far_box(st, Vector3(-hx + 0.14, 0.8, -1.1), Vector3(hx - 0.14, 1.42, 1.0), glass)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.45
	st.set_material(mat)
	var mesh := st.commit()
	_far_cars[pickup] = mesh
	return mesh


## A box's four sides and top (the ground hides its bottom), facing out (Godot's front faces are
## clockwise).
static func _far_box(st: SurfaceTool, lo: Vector3, hi: Vector3, col: Color) -> void:
	var c := [Vector3(lo.x, lo.y, lo.z), Vector3(hi.x, lo.y, lo.z), Vector3(hi.x, lo.y, hi.z), Vector3(lo.x, lo.y, hi.z),
		Vector3(lo.x, hi.y, lo.z), Vector3(hi.x, hi.y, lo.z), Vector3(hi.x, hi.y, hi.z), Vector3(lo.x, hi.y, hi.z)]
	for f: Array in [[4, 7, 6, 5], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]]:
		var a: Vector3 = c[f[0]]
		var b: Vector3 = c[f[1]]
		var d: Vector3 = c[f[2]]
		var e: Vector3 = c[f[3]]
		var mid := (a + b + d + e) * 0.25
		var out := mid - (lo + hi) * 0.5
		var n := (b - a).cross(d - a).normalized()
		var flip := n.dot(out) < 0.0
		if flip:
			n = -n
		st.set_color(col)
		st.set_normal(n)
		for v: Vector3 in ([a, b, d, a, d, e] if flip else [a, d, b, a, e, d]):
			st.add_vertex(v)
