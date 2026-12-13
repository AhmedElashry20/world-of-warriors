extends RefCounted
## Modern Gulf landmarks as they really stand, put right on the map's data before it is built
## (city_map.gd, first thing for the "gulf_modern" style). The open map gives a building it has
## no height for a guessed one: Abu Dhabi's Cultural Foundation, a long low building of two and
## three storeys beside Qasr Al Hosn (1981), came out eight storeys high, and the House of
## Artisans in the fort's grounds the same.
##
## Each fix: the building named `name` in `city` gets `levels` storeys, `height` metres, and, where
## given, `name_ar`; with `look`, it (and its wings) is drawn as itself (landmark). Its showcase
## view (meta "walk_spots"[`view`], set by dress): from up to VIEW_OFF metres out in front of its
## longest side, looking at it.

const FIXES := [
	{"city": "abudhabi", "name": "Abu Dhabi Cultural Foundation", "name_ar": "المجمع الثقافي",
		"levels": 3, "height": 13.5, "view": "cultural", "look": "cultural"},
	{"city": "abudhabi", "name": "House of Artisans", "name_ar": "بيت الحرفيين",
		"levels": 2, "height": 8.0, "view": "artisans"},
	# (Kingdom Centre, 2002: 302 m, the map's outline at 24.7114 N 46.6744 E gave 205 m, no name.)
	# (Its name is a business's, so it is never given: the owner's rule, no real brand names.)
	{"city": "riyadh_olaya", "at": Vector2(-110.0, -92.0),
		"levels": 99, "height": 302.0, "view": "kingdom", "view_off": 330.0, "look_y": 130.0, "look": "kingdom"},
	# (Abu Dhabi's tallest, on the corniche, 2013: 324 m and 72 storeys; the map gave 95 storeys.
	# A developer's tower, so nameless too.)
	{"city": "abudhabi", "at": Vector2(-441.0, -258.0),
		"levels": 72, "height": 324.0, "view": "tower", "view_off": 300.0, "look_y": 150.0, "look": "slant"},
]
const VIEW_OFF := 45.0
## Past this, a view from afar (_far_view).
const FAR_VIEW := 120.0
## How near another outline's wall comes for a wing (touching, give or take the map's gaps).
const WING_GAP := 4.0
## The Cultural Foundation's front: bays BAY m wide along every wall; a round-arched arcade below
## (ARCADE_W wide, springing at ARCADE_SPRING), the floors over it with a tall round-arched
## window to a bay; a cornice over the arcade and a band under the parapet. White plaster.
const BAY := 4.5
const ARCADE_W := 3.2
const ARCADE_SPRING := 2.7
const CORNICE_Y := 4.8
const WINDOW_W := 1.15
const WINDOWS := [[5.7, 2.0], [9.4, 2.0]]
const WHITE := Color(0.82, 0.8, 0.75)
## The shade in an arch (the arcade's depth, a window's glass in shadow).
const SHADE := Color(0.2, 0.19, 0.18)
const GLASS := Color(0.2, 0.24, 0.27)


## Puts the city's landmarks right. Returns how many were changed.
static func fix(map: Node3D) -> int:
	var data: Dictionary = map.data
	var city := String(map.city)
	var n := 0
	for f: Dictionary in FIXES:
		if String(f["city"]) != city:
			continue
		# (By a point: the smallest outline holding it, a tower over its podium.)
		var pick: Dictionary = {}
		if f.has("at"):
			var least := INF
			for b: Dictionary in data["buildings"]:
				var p := CityMap._poly(b["poly"])
				if p.size() >= 3 and Geometry2D.is_point_in_polygon(f["at"], p) and absf(CityMap._area(p)) < least:
					least = absf(CityMap._area(p))
					pick = b
		for b: Dictionary in data["buildings"]:
			if f.has("at"):
				if b != pick:
					continue
				pass
			elif String(b.get("name", "")) != String(f["name"]):
				continue
			b["levels"] = int(f["levels"])
			b["height"] = float(f["height"])
			# (A house's height is not varied again: CityMap._vary_heights.)
			b["varied"] = true
			if f.has("name_ar"):
				b["name_ar"] = f["name_ar"]
			if f.has("look"):
				b["gulf_landmark"] = f["look"]
				# (Its wings: the map's other public buildings it touches, drawn the same.)
				var own := CityMap._poly(b["poly"])
				for w: Dictionary in data["buildings"]:
					if f["look"] == "cultural" and w != b and String(w["kind"]) == "public" and _touch(own, CityMap._poly(w["poly"])):
						w["levels"] = b["levels"]
						w["height"] = b["height"]
						w["gulf_landmark"] = f["look"]
			b["gulf_view"] = [f["view"], float(f.get("view_off", VIEW_OFF)), float(f.get("look_y", 1.6))]
			n += 1
			break
	return n


## [where, the way to the building, across] in front of the outline's longest side, on open ground
## (stepped back toward the building till off every building, after they are all built); empty
## with none.
static func _view(map: CityMap, poly: PackedVector2Array, off: float, look_y: float) -> Array:
	if poly.size() < 3:
		return []
	var mid := CityMap._centroid(poly)
	var best := -1.0
	var side := Vector2.ZERO
	var at := Vector2.ZERO
	for i in poly.size():
		var e := poly[(i + 1) % poly.size()] - poly[i]
		if e.length() > best:
			best = e.length()
			side = e.normalized()
			at = poly[i] + e * 0.5
	var out := side.orthogonal()
	if out.dot(at - mid) < 0.0:
		out = -out
	if off > FAR_VIEW:
		return _far_view(map, poly, mid, off, look_y)
	var r := off
	while r > 8.0:
		var p := at + out * r
		if not map._in_building(p) and not map._in_building(p + side * 1.5) and not map._in_building(p - side * 1.5) \
				and not map._on_street(p):
			# (Its fourth: the height looked at 30 m out, on the line to look_y over the wall.)
			return [p, -out, side, 1.7 + (look_y - 1.7) * 30.0 / r]
		r -= 3.0
	return []


## A tower's view from afar: the open spot (off any building) at `off` metres or less, whose line
## to the tower crosses no building, looking down a road at it; searched round the tower every
## 10 degrees. Empty with none.
static func _far_view(map: CityMap, poly: PackedVector2Array, mid: Vector2, off: float, look_y: float) -> Array:
	var r := off
	while r >= off * 0.5:
		for k in 36:
			var d := Vector2.from_angle(TAU * k / 36.0)
			var p := mid + d * r
			if map._in_building(p) or map._in_building(p + d.orthogonal() * 2.0) or map._in_building(p - d.orthogonal() * 2.0):
				continue
			var clear := true
			var s := 4.0
			while s < r:
				var q := p - d * s
				if Geometry2D.is_point_in_polygon(q, poly):
					break
				if map._in_building(q):
					clear = false
					break
				s += 4.0
			if clear:
				return [p, -d, d.orthogonal(), 1.7 + (look_y - 1.7) * 30.0 / r]
		r -= 25.0
	return []


static func _touch(a: PackedVector2Array, b: PackedVector2Array) -> bool:
	var grown := Geometry2D.offset_polygon(a, WING_GAP)
	return not grown.is_empty() and not Geometry2D.intersect_polygons(grown[0], b).is_empty()


## Draws a building fix marked "gulf_landmark" as itself (CityMap._buildings asks here first, as
## for Baghdad's landmarks): walls into the map's collision, its mesh kept for dress. True when
## drawn here; its kind becomes "landmark" (no flats' fronts, shops, signs or roof tanks, not
## opened).
static func landmark(map: CityMap, b: Dictionary, poly: PackedVector2Array, faces: PackedVector3Array) -> bool:
	if String(b.get("gulf_landmark", "")) == "kingdom":
		return _kingdom(map, b, poly, faces)
	if String(b.get("gulf_landmark", "")) == "slant":
		return _slant(map, b, poly, faces)
	if String(b.get("gulf_landmark", "")) != "cultural":
		return false
	var st: SurfaceTool = null
	if not map.server_only:
		st = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var keep: Color = map._tint
	map._tint = WHITE
	var h := float(b["height"])
	map._extrude(st, faces, poly, 0.0, h, true)
	if st:
		var p := poly.duplicate()
		if Geometry2D.is_polygon_clockwise(p):
			p.reverse()
		for i in p.size():
			var a := p[i]
			var e := p[(i + 1) % p.size()]
			var length := a.distance_to(e)
			var dir := (e - a) / maxf(length, 0.001)
			var out := Vector2(dir.y, -dir.x)
			if Geometry2D.is_point_in_polygon((a + e) * 0.5 + out * 0.3, p):
				out = -out
			_band(map, st, a, e, out, CORNICE_Y, 0.4, 0.3)
			_band(map, st, a, e, out, h - 0.7, 0.5, 0.22)
			if length < BAY:
				continue
			var bays := floori(length / BAY)
			var pad := (length - bays * BAY) * 0.5
			for k in bays:
				var at := a + dir * (pad + (k + 0.5) * BAY)
				_arch(st, at, dir, out, ARCADE_W, 0.0, ARCADE_SPRING, SHADE)
				for w: Array in WINDOWS:
					if float(w[0]) + float(w[1]) + WINDOW_W * 0.5 < h - 0.9:
						_arch(st, at, dir, out, WINDOW_W, float(w[0]), float(w[1]), GLASS)
		var list: Array = map.get_meta("gulf_landmark_meshes", [])
		list.append([st, "plaster"])
		map.set_meta("gulf_landmark_meshes", list)
	map._tint = keep
	b["kind"] = "landmark"
	return true


## The landmarks' meshes added (after CityMap._buildings), white plaster.
static func dress(map: CityMap) -> int:
	var spots: Dictionary = map.get_meta("walk_spots", {})
	for b: Dictionary in map.data["buildings"]:
		if b.has("gulf_view"):
			var v: Array = b["gulf_view"]
			var view := _view(map, CityMap._poly(b["poly"]), float(v[1]), float(v[2]))
			if not view.is_empty():
				spots[v[0]] = [view]
	map.set_meta("walk_spots", spots)
	var list: Array = map.get_meta("gulf_landmark_meshes", [])
	if map.has_meta("gulf_landmark_meshes"):
		map.remove_meta("gulf_landmark_meshes")
	if map.server_only or list.is_empty():
		return 0
	var plaster := StandardMaterial3D.new()
	plaster.vertex_color_use_as_albedo = true
	plaster.vertex_color_is_srgb = true
	plaster.roughness = 0.85
	var glass := StandardMaterial3D.new()
	glass.vertex_color_use_as_albedo = true
	glass.vertex_color_is_srgb = true
	glass.metallic = 0.55
	glass.roughness = 0.18
	glass.metallic_specular = 0.7
	var n := 0
	for e: Array in list:
		var mi := MeshInstance3D.new()
		mi.name = "GulfLandmark_%d" % n
		mi.mesh = (e[0] as SurfaceTool).commit()
		mi.material_override = glass if e[1] == "glass" else plaster
		map.add_child(mi)
		n += 1
	return n


## Kingdom Centre's tower: the map's outline (an ellipse's lens) rising GLASS_STEP metres a slice,
## each slice the outline cut to the tower's outer width along its long axis (narrowing toward the
## top, KINGDOM_TOP of the base's width at the crown) less the opening (from KINGDOM_HOLE of the
## height up, widening as a parabola to the crown), and the sky bridge across the opening's top.
## Silver-blue glass, a lighter band at every few floors.
const KINGDOM_TOP := 0.72
const KINGDOM_HOLE := 0.6
## The opening's half width at the crown, as a share of the tower's there.
const KINGDOM_HOLE_W := 0.8
const GLASS_STEP := 4.0
const GLASS_A := Color(0.26, 0.33, 0.4)
const GLASS_B := Color(0.4, 0.47, 0.53)
const BRIDGE := Color(0.62, 0.66, 0.68)


static func _kingdom(map: CityMap, b: Dictionary, poly: PackedVector2Array, faces: PackedVector3Array) -> bool:
	var h := float(b["height"])
	var mid := CityMap._centroid(poly)
	# The long axis: the way the outline reaches furthest from its middle.
	var axis := Vector2.RIGHT
	var far := 0.0
	for q in poly:
		if q.distance_to(mid) > far:
			far = q.distance_to(mid)
			axis = (q - mid).normalized()
	var across := axis.orthogonal()
	var half := 0.0
	var thick := 0.0
	for q in poly:
		half = maxf(half, absf((q - mid).dot(axis)))
		thick = maxf(thick, absf((q - mid).dot(across)))
	var st: SurfaceTool = null
	if not map.server_only:
		st = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var keep: Color = map._tint
	var y := 0.0
	var k := 0
	while y < h - 0.01:
		var y1 := minf(y + GLASS_STEP, h)
		var t := (y + y1) * 0.5 / h
		var outer := half * (1.0 - (1.0 - KINGDOM_TOP) * t * t)
		var hole := 0.0
		if t > KINGDOM_HOLE:
			hole = half * KINGDOM_TOP * KINGDOM_HOLE_W * sqrt((t - KINGDOM_HOLE) / (1.0 - KINGDOM_HOLE))
		map._tint = GLASS_B if k % 3 == 0 else GLASS_A
		for piece in _slice(poly, mid, axis, across, thick, outer, hole):
			# (Solid all the way up: a parachute can come down on its horns.)
			map._extrude(st, faces, piece, y, y1, false)
		y = y1
		k += 1
	# The sky bridge: across the opening a little under the crown, a fifth of the tower's thickness.
	if st:
		map._tint = BRIDGE
		var bh := half * KINGDOM_TOP
		var c0 := mid - axis * bh
		var c1 := mid + axis * bh
		var w := across * thick * 0.1
		var bridge := PackedVector2Array([c0 - w, c1 - w, c1 + w, c0 + w])
		map._extrude(st, faces, bridge, h - 12.0, h - 6.0, false)
		var list: Array = map.get_meta("gulf_landmark_meshes", [])
		list.append([st, "glass"])
		map.set_meta("gulf_landmark_meshes", list)
	map._tint = keep
	b["kind"] = "landmark"
	return true


## Abu Dhabi's corniche tower: dark sea-green glass a storey a band, every fourth a paler line
## where its floors show, the body narrowing a little toward the top, and its crown cut on a slant
## (SLANT_CROWN metres, high on the sea side, falling to the land) so from the beach and the
## plane it reads as itself, not as one more box.
const SLANT_CROWN := 70.0
const SLANT_TAPER := 0.9
const SLANT_FLOOR := 4.5
const SLANT_A := Color(0.08, 0.17, 0.19)
const SLANT_B := Color(0.3, 0.38, 0.39)


static func _slant(map: CityMap, b: Dictionary, poly: PackedVector2Array, faces: PackedVector3Array) -> bool:
	var h := float(b["height"])
	var mid := CityMap._centroid(poly)
	# The crown falls from the sea side (north: z falls northward) to the land, so it shows side on
	# from along the beach and the corniche road.
	var high := Vector2(0.0, -1.0)
	var reach := 0.0
	for q in poly:
		reach = maxf(reach, absf((q - mid).dot(high)))
	var st: SurfaceTool = null
	if not map.server_only:
		st = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var keep: Color = map._tint
	var y := 0.0
	var k := 0
	while y < h - 0.01:
		var y1 := minf(y + SLANT_FLOOR, h)
		var t := (y + y1) * 0.5 / h
		var scale := lerpf(1.0, SLANT_TAPER, t)
		var piece := PackedVector2Array()
		for q in poly:
			piece.append(mid + (q - mid) * scale)
		# (In the crown: only the part above the slant's line at this height stays.)
		var from := h - SLANT_CROWN
		if y1 > from:
			var f := (y - from) / SLANT_CROWN
			# The cut runs from the land edge (f 0) to the sea edge (f 1).
			var cut := lerpf(-reach - 1.0, reach, clampf(f, 0.0, 1.0))
			var side := high.orthogonal() * (reach * 3.0)
			var keep_half := PackedVector2Array([mid + high * cut - side, mid + high * cut + side, mid + high * (reach * 2.0) + side, mid + high * (reach * 2.0) - side])
			var cut_pieces := Geometry2D.intersect_polygons(piece, keep_half)
			map._tint = SLANT_B if k % 4 == 0 else SLANT_A
			for c: PackedVector2Array in cut_pieces:
				map._extrude(st, faces, c, y, y1, false)
		else:
			map._tint = SLANT_B if k % 4 == 0 else SLANT_A
			map._extrude(st, faces, piece, y, y1, false)
		y = y1
		k += 1
	if st:
		var list: Array = map.get_meta("gulf_landmark_meshes", [])
		list.append([st, "glass"])
		map.set_meta("gulf_landmark_meshes", list)
	map._tint = keep
	b["kind"] = "landmark"
	return true


## The outline cut to |along the axis| <= outer, less |along| < hole: one piece or two.
static func _slice(poly: PackedVector2Array, mid: Vector2, axis: Vector2, across: Vector2, thick: float, outer: float, hole: float) -> Array:
	var w := across * (thick + 5.0)
	var band := PackedVector2Array([mid - axis * outer - w, mid + axis * outer - w, mid + axis * outer + w, mid - axis * outer + w])
	var out: Array = []
	for piece: PackedVector2Array in Geometry2D.intersect_polygons(poly, band):
		if hole <= 0.0:
			out.append(piece)
			continue
		var gap := PackedVector2Array([mid - axis * hole - w, mid + axis * hole - w, mid + axis * hole + w, mid - axis * hole + w])
		# (A strip across a lens cuts it in two, with no holes.)
		out.append_array(Geometry2D.clip_polygons(piece, gap))
	return out


## A round-arched opening on a wall, centred at `at`, `w` wide, its foot at y0 and springing
## `rise` over it: drawn a little out of the wall in `col`.
static func _arch(st: SurfaceTool, at: Vector2, dir: Vector2, out: Vector2, w: float, y0: float, rise: float, col: Color) -> void:
	var pts: Array[Vector2] = [Vector2(-w * 0.5, y0), Vector2(w * 0.5, y0)]
	for j in range(0, 9):
		var t := PI * j / 8.0
		pts.append(Vector2(cos(t) * w * 0.5, y0 + rise + sin(t) * w * 0.5))
	var base := at + out * 0.04
	var n3 := Vector3(out.x, 0.0, out.y)
	var to3 := func(q: Vector2) -> Vector3:
		var g := base + dir * q.x
		return Vector3(g.x, q.y, g.y)
	var mid: Vector3 = to3.call(Vector2(0.0, y0 + rise * 0.5))
	for j in pts.size():
		var tri: Array[Vector3] = [mid, to3.call(pts[j]), to3.call(pts[(j + 1) % pts.size()])]
		if (tri[1] - tri[0]).cross(tri[2] - tri[0]).dot(n3) > 0.0:
			tri = [tri[0], tri[2], tri[1]]
		for v in tri:
			st.set_color(col)
			st.set_normal(n3)
			st.add_vertex(v)


## A band standing `by` metres out of the wall a-e (outside `out`), `tall` high from `y`.
static func _band(map: CityMap, st: SurfaceTool, a: Vector2, e: Vector2, out: Vector2, y: float, tall: float, by: float) -> void:
	var none := PackedVector3Array()
	var a2 := a + out * by
	var e2 := e + out * by
	var o3 := Vector3(out.x, 0.0, out.y)
	map._quad_facing(st, none, Vector3(a2.x, y, a2.y), Vector3(e2.x, y, e2.y), Vector3(e2.x, y + tall, e2.y), Vector3(a2.x, y + tall, a2.y), o3, Color(1, 1, 1))
	map._quad_facing(st, none, Vector3(a.x, y + tall, a.y), Vector3(e.x, y + tall, e.y), Vector3(e2.x, y + tall, e2.y), Vector3(a2.x, y + tall, a2.y), Vector3.UP, Color(1, 1, 1))
	map._quad_facing(st, none, Vector3(a.x, y, a.y), Vector3(e.x, y, e.y), Vector3(e2.x, y, e2.y), Vector3(a2.x, y, a2.y), Vector3.DOWN, Color(0.7, 0.7, 0.7))
