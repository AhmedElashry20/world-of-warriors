class_name DamasceneStyle
extends RefCounted
## The Levant's three districts, all of style "damascene" (Damascus's old city, Amman's Al-Balad,
## Beirut's centre), each given its own look here (city_map.gd calls in by data.style):
##  * Damascus: plaster fallen off in patches over the stone under it, the monuments (mosques, the
##    Azm Palace, public buildings) in "ablaq", white limestone and black basalt courses in turn
##    (damascus_ablaq, tools/assets/make_damascene_textures.py).
##  * Amman: everything in white limestone ashlar (the city's building law still asks for it), its
##    blocks smaller.
##  * Beirut: ochre sandstone and plaster, and red Marseille-tile hip roofs on the low old blocks
##    (clay_roof_tiles), as the restored centre and the Ottoman houses round it have.


## Walls, monuments and ground for the district (CityMap._style_materials's).
static func materials(data: Dictionary) -> Dictionary:
	match String(data.get("city", "")):
		"Amman":
			# (chroma 0.55: the sandstone scan's yellow taken down toward the city's grey-white.)
			return {"wall": MapKit.building("large_sandstone_blocks_01", 1.25, "1k", Color(1.0, 0.98, 0.93), "", 0.0, 0.0, Color(0.88, 0.88, 0.88), 0.55, 0.7),
				"stone": MapKit.building("large_sandstone_blocks_01", 1.6, "1k", Color(1.0, 0.99, 0.95), "", 0.0, 0.0, Color(0.88, 0.88, 0.88), 0.5, 0.65),
				"ground": "cobblestone_square"}
		"Beirut":
			# Old ochre plaster, fallen off in patches over the sandstone (Ramleh stone) under it.
			return {"wall": MapKit.building("grey_plaster_03", 2.0, "1k", Color(0.98, 0.86, 0.66), "large_sandstone_blocks_01", 0.0, 0.03, Color(0.95, 0.85, 0.7)),
				"stone": MapKit.building("large_sandstone_blocks_01", 1.6, "1k", Color(0.98, 0.88, 0.72)), "ground": "cobblestone_square"}
	# Damascus (and any other district of the style).
	var ablaq := MapKit.building("damascus_ablaq", 2.6, "1k", Color(0.97, 0.96, 0.93))
	# (Without the shader's second, turned look at the stone: turned, its courses ran slanting.)
	if not MapKit.bare:
		ablaq.set_shader_parameter("second_look", 0.0)
	return {"wall": MapKit.building("grey_plaster_03", 2.0, "1k", Color(0.92, 0.88, 0.78), "large_sandstone_blocks_01", 0.0, 0.02, Color(0.92, 0.9, 0.86)),
		"stone": ablaq, "ground": "cobblestone_square"}


## What the style adds once the buildings stand (CityMap.build, after _buildings): Beirut's tiled
## roofs, Damascus's covered souqs. Counts left as the map's metadata (for tests and tools).
static func dress(map: CityMap) -> void:
	map.set_meta("tiled_roofs", tiled_roofs(map))
	map.set_meta("souq_vault_bays", souq_vaults(map))


## A camera place and the point it looks at, kept as the map's "levant_spots" meta for screenshot
## tools (what this style added, seen from close).
static func _spot(map: CityMap, cam: Vector3, look: Vector3) -> void:
	var spots: Array = map.get_meta("levant_spots", [])
	spots.append([cam, look])
	map.set_meta("levant_spots", spots)


# --- Facades ----------------------------------------------------------------------------------

## Whether the monuments' ablaq is painted on as bands (CityMap._facade): not in these three any
## more. Damascus's is in its stone (damascus_ablaq); Amman and Beirut have none.
static func painted_ablaq(_data: Dictionary) -> bool:
	return false


## What CityMap._facade does with a window place (facade_window's answer): as it would (a wooden
## bay on every other upper window, the style's), a plain window there (no bay), or nothing more
## (drawn here, or left as wall beside a triple arch).
const KEEP := 0
const PLAIN := 1
const DRAWN := 2
## Beirut's triple arches: a wall at least TRIPLE_EDGE long with three window places or more gets
## one in the middle place on each upper floor (its neighbours' places left as wall).
const TRIPLE_EDGE := 7.0
const TRIPLE_R := 0.4
const TRIPLE_COLUMN := 0.14
const TRIPLE_SPRING := 1.3
const TRIPLE_STONE := Color(0.8, 0.72, 0.6)
const TRIPLE_PAINTS := [Color(0.16, 0.34, 0.28, CityMap.PART_PAINT), Color(0.16, 0.27, 0.42, CityMap.PART_PAINT),
	Color(0.4, 0.18, 0.13, CityMap.PART_PAINT), Color(0.82, 0.8, 0.74, CityMap.PART_PAINT)]


## CityMap._facade's window place `k` of `count` at `t` along a wall (a, dir, out, edge) on floor
## `f`: KEEP, PLAIN or DRAWN (above). Runs on the facades' worker threads: reads only.
static func facade_window(map: CityMap, st: SurfaceTool, glass_st: SurfaceTool, a: Vector2, dir: Vector2, out: Vector2, edge: float,
		t: float, k: int, count: int, f: int, floors: int, floor_h: float, y0: float, h: float) -> int:
	var city := String(map.data.get("city", ""))
	if city == "Amman":
		return PLAIN
	if city != "Beirut":
		return KEEP
	if f < 1 or count < 3 or edge < TRIPLE_EDGE or floor_h < 2.9:
		return PLAIN
	var km := count / 2
	if absi(k - km) > 1:
		return PLAIN
	if k != km:
		return DRAWN
	var half := TRIPLE_R * 3.0 + TRIPLE_COLUMN + 0.25
	var top := y0 + TRIPLE_SPRING + TRIPLE_R + 0.2
	var at := a + dir * t
	if top > h - 0.3 or t < half or t > edge - half \
			or map.beside_height(at - dir * half, out) > y0 - 0.3 or map.beside_height(at + dir * half, out) > y0 - 0.3:
		return PLAIN
	var wh := hash(Vector3i(roundi(at.x * 4.0), f, roundi(at.y * 4.0)))
	triple_arch(map, st, glass_st, at, dir, out, y0, wh)
	return DRAWN


## Beirut's triple arch (the central hall's three windows, as on the Ottoman and mandate houses):
## three round-headed openings side by side on slender white columns, a stone surround and sill,
## painted wooden frames and fanlights.
static func triple_arch(map: CityMap, st: SurfaceTool, glass_st: SurfaceTool, at: Vector2, dir: Vector2, out: Vector2, y0: float, wh: int) -> void:
	var d3 := Vector3(dir.x, 0, dir.y)
	var o3 := Vector3(out.x, 0, out.y)
	var base := Vector3(at.x, 0.0, at.y)
	var p := func(x: float, y: float, z: float) -> Vector3:
		return base + d3 * x + Vector3.UP * y + o3 * z
	var r := TRIPLE_R
	var pitch := r * 2.0 + TRIPLE_COLUMN
	var spring := y0 + TRIPLE_SPRING
	var paint: Color = TRIPLE_PAINTS[posmod(wh / 3, TRIPLE_PAINTS.size())]
	var stone := TRIPLE_STONE
	var dark := Color(0.07, 0.065, 0.06)
	var half := pitch + r + 0.16
	# The surround's face behind it all, a little out from the wall.
	map._face(st, p.call(0.0, (y0 - 0.12 + spring + r + 0.16) * 0.5, 0.025), o3, Vector3.UP, half, (spring + r + 0.28 - y0) * 0.5, stone.darkened(0.06))
	for j in 3:
		var cx := (j - 1) * pitch
		# The glass, with its own room and curtain behind (openings.gdshader).
		map._opening(glass_st, at + dir * cx, dir, out, r * 2.0, y0, TRIPLE_SPRING, CityMap._glass_of(dark), glass_st != st, CityMap._window_number(wh + j * 5))
		# The fanlight: the round head, dark, its glazing bars fanning out.
		var c: Vector3 = p.call(cx, spring, 0.04)
		var segs := 10
		for s in segs:
			var a0 := PI * float(s) / segs
			var a1 := PI * float(s + 1) / segs
			map._tri_facing(st, c, p.call(cx + cos(a0) * r, spring + sin(a0) * r, 0.04), p.call(cx + cos(a1) * r, spring + sin(a1) * r, 0.04), o3, dark)
			# The arch's stone ring.
			var i0: Vector3 = p.call(cx + cos(a0) * r, spring + sin(a0) * r, 0.1)
			var i1: Vector3 = p.call(cx + cos(a1) * r, spring + sin(a1) * r, 0.1)
			var q0: Vector3 = p.call(cx + cos(a0) * (r + 0.1), spring + sin(a0) * (r + 0.1), 0.1)
			var q1: Vector3 = p.call(cx + cos(a1) * (r + 0.1), spring + sin(a1) * (r + 0.1), 0.1)
			map._tri_facing(st, i0, q0, q1, o3, stone)
			map._tri_facing(st, i0, q1, i1, o3, stone)
		for s in 3:
			var ang := PI * (s + 1) / 4.0
			map._face(st, p.call(cx + cos(ang) * r * 0.5, spring + sin(ang) * r * 0.5, 0.05), o3, d3 * cos(ang) + Vector3.UP * sin(ang), 0.015, r * 0.5, paint)
		# The wooden frame: the transom at the springing, the middle upright, the sides.
		map._face(st, p.call(cx, spring, 0.06), o3, Vector3.UP, r, 0.03, paint)
		map._face(st, p.call(cx, (y0 + spring) * 0.5, 0.06), o3, Vector3.UP, 0.025, TRIPLE_SPRING * 0.5, paint)
		for sd: float in [-1.0, 1.0]:
			map._face(st, p.call(cx + sd * (r - 0.03), (y0 + spring) * 0.5, 0.06), o3, Vector3.UP, 0.03, TRIPLE_SPRING * 0.5, paint)
	# The columns between the openings (white marble) and the jambs at the ends.
	for x: float in [-pitch * 1.5 + TRIPLE_COLUMN * 0.5 - 0.05, -pitch * 0.5, pitch * 0.5, pitch * 1.5 - TRIPLE_COLUMN * 0.5 + 0.05]:
		var w := TRIPLE_COLUMN * 0.5 if absf(x) < pitch else 0.1
		map._merlon(st, p.call(x, (y0 + spring) * 0.5, 0.1), d3, o3, w, TRIPLE_SPRING * 0.5, 0.06, Color(0.88, 0.86, 0.82))
		map._merlon(st, p.call(x, spring + 0.05, 0.12), d3, o3, w + 0.04, 0.05, 0.08, stone)
	# The sill, the length of the three, and a moulded cornice over the arches.
	map._merlon(st, p.call(0.0, y0 - 0.06, 0.12), d3, o3, half + 0.06, 0.06, 0.12, stone)
	map._merlon(st, p.call(0.0, spring + r + 0.2, 0.1), d3, o3, half + 0.04, 0.05, 0.08, stone)


# --- Damascus's covered souqs -------------------------------------------------------------------

## The souq vault's model (tools/assets/blender/props_damascene.py): one bay of VAULT_BAY metres
## along the street, made for a VAULT_SPAN metre span (scaled across, and up with it, to the gap
## between the facades it lands on).
const VAULT_MODEL := "damascene_souq_vault"
const VAULT_SPAN := 10.0
const VAULT_BAY := 4.0
## How far either side a facade is looked for, the spans drawn, the springing's heights.
const VAULT_REACH := 9.0
const VAULT_MIN_SPAN := 4.0
const VAULT_MAX_SPAN := 15.0
const VAULT_LOW := 5.0
const VAULT_HIGH := 10.0
## Which streets are covered: Damascus's souqs by name (Souq al-Hamidiyya, Medhat Pasha's, ...).
const VAULT_NAMES := ["Souq"]


## The iron vaults over Damascus's covered souqs: a bay every VAULT_BAY m along each souq street,
## wherever a facade stands on both sides (an open stretch, a square, a mosque's court: none), its
## springing on the lower of the two. Drawn only (one MultiMesh). Returns how many bays.
static func souq_vaults(map: CityMap) -> int:
	if String(map.data.get("city", "")) != "Damascus":
		return 0
	var xforms: Array[Transform3D] = []
	for s: Dictionary in map.data["streets"]:
		var name := String(s.get("name", ""))
		var covered := false
		for n: String in VAULT_NAMES:
			covered = covered or name.contains(n)
		if not covered:
			continue
		var pts := CityMap._poly(s["pts"])
		var bays: Array = []
		for i in pts.size() - 1:
			var a := pts[i]
			var seg := pts[i + 1] - a
			var n := floori(seg.length() / VAULT_BAY)
			if n < 1:
				continue
			var step := seg.length() / n
			var d := seg / seg.length()
			for k in n:
				bays.append(_vault_bay(map, a + d * step * (k + 0.5), d, step))
		# (The springing evened out along the street: no step of more than a metre between bays.)
		for k in bays.size():
			if bays[k].is_empty():
				continue
			var hs: Array[float] = []
			for j in range(maxi(0, k - 1), mini(bays.size(), k + 2)):
				if not bays[j].is_empty():
					hs.append(float(bays[j]["y"]))
			hs.sort()
			bays[k]["y"] = hs[0] + minf(1.0, hs[hs.size() - 1] - hs[0]) * 0.5
		for bay: Dictionary in bays:
			if bay.is_empty():
				continue
			var across: Vector2 = bay["across"]
			var along: Vector2 = bay["along"]
			var sc := float(bay["span"]) / VAULT_SPAN
			var basis := Basis(Vector3(across.x, 0, across.y) * sc, Vector3.UP * sc, Vector3(-along.x, 0, -along.y) * (float(bay["step"]) / VAULT_BAY * 1.02))
			# (Z against the street's way: a right-handed basis, the faces not turned inside out.)
			var at: Vector2 = bay["at"]
			xforms.append(Transform3D(basis, Vector3(at.x, float(bay["y"]), at.y)))
			# A view down the souq from under its vaults (for the screenshot tools: "levant_spots").
			if xforms.size() % 25 == 5:
				_spot(map, Vector3(at.x - along.x * 9.0, 1.7, at.y - along.y * 9.0), Vector3(at.x + along.x * 6.0, 3.2, at.y + along.y * 6.0))
				if xforms.size() == 5:
					_spot(map, Vector3(at.x, 1.7, at.y), Vector3(at.x + along.x * 2.5, 7.0, at.y + along.y * 2.5))
	if xforms.is_empty() or map.server_only:
		return xforms.size()
	var mesh := MapKit.mesh(VAULT_MODEL)
	if mesh == null:
		push_warning("DamasceneStyle: no %s model" % VAULT_MODEL)
		return 0
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for k in xforms.size():
		mm.set_instance_transform(k, xforms[k])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "SouqVaults"
	mmi.multimesh = mm
	map.add_child(mmi)
	return xforms.size()


## One bay at `p` on a street going `d`: {"at", "across", "along", "span", "y", "step"}, or {} when a
## side has no facade within VAULT_REACH (or the gap is too wide or narrow).
static func _vault_bay(map: CityMap, p: Vector2, d: Vector2, step: float) -> Dictionary:
	var side := Vector2(-d.y, d.x)
	var hits: Array = []
	for sgn: float in [1.0, -1.0]:
		var dir := side * sgn
		var best := INF
		var best_h := 0.0
		var seen := {}
		for k in 4:
			for e: Array in map._near(p + dir * (VAULT_REACH * k / 3.0)):
				if seen.has(e[1]):
					continue
				seen[e[1]] = true
				var b: Dictionary = e[2]
				if String(b["kind"]) in ["mosque", "worship", "roof"]:
					continue
				var poly: PackedVector2Array = e[1]
				for i in poly.size():
					var hit: Variant = Geometry2D.segment_intersects_segment(p, p + dir * VAULT_REACH, poly[i], poly[(i + 1) % poly.size()])
					if hit != null:
						var dist := p.distance_to(hit as Vector2)
						if dist < best:
							best = dist
							best_h = float(b["height"])
		if best == INF:
			return {}
		hits.append([best, best_h])
	var d0: float = hits[0][0]
	var d1: float = hits[1][0]
	var span := d0 + d1 + 0.6
	if span < VAULT_MIN_SPAN or span > VAULT_MAX_SPAN:
		return {}
	var mid := p + side * ((d0 - d1) * 0.5)
	return {"at": mid, "across": side, "along": d, "span": span, "step": step,
		"y": clampf(minf(float(hits[0][1]), float(hits[1][1])), VAULT_LOW, VAULT_HIGH)}


# --- Beirut's tiled roofs ----------------------------------------------------------------------

## Which buildings get one: houses and shops of at most ROOF_LEVELS floors, not entered, near
## rectangles (their footprint at least ROOF_SQUARE of the smallest rectangle round it), their
## narrow side ROOF_MIN_W to ROOF_MAX_W.
const ROOF_LEVELS := 5
const ROOF_SQUARE := 0.88
const ROOF_MIN_W := 5.0
const ROOF_MAX_W := 24.0
const ROOF_MAX_L := 48.0
## The slope (degrees), how far the eaves stand out past the walls, and the tile's size on the
## roof (the texture holds 8 x 4 tiles in ROOF_TILE metres).
const ROOF_PITCH := 26.0
const ROOF_EAVE := 0.35
const ROOF_TILE := 1.6
const ROOF_TEX := "res://assets/textures/clay_roof_tiles/clay_roof_tiles_%s_1k.jpg"


## Beirut's roofs over its district (after CityMap._buildings, before its roof props: a tiled
## building is marked "tiled" and gets no tanks or stair room). Returns how many were made.
static func tiled_roofs(map: CityMap) -> int:
	if String(map.data.get("city", "")) != "Beirut":
		return 0
	var chunks := {}
	var faces := PackedVector3Array()
	var made := 0
	for b: Dictionary in map.data["buildings"]:
		if String(b["kind"]) not in ["house", "commercial"] or b.get("entered", false):
			continue
		if int(b["levels"]) > ROOF_LEVELS or float(b["height"]) < 4.0:
			continue
		var poly := CityMap._poly(b["poly"])
		if poly.size() < 4 or poly.size() > 10:
			continue
		var rect := min_rect(poly)
		if rect.is_empty():
			continue
		var half: Vector2 = rect["half"]
		var area := absf(CityMap._area(poly))
		if area < ROOF_SQUARE * half.x * half.y * 4.0:
			continue
		var w := minf(half.x, half.y) * 2.0
		var l := maxf(half.x, half.y) * 2.0
		if w < ROOF_MIN_W or w > ROOF_MAX_W or l > ROOF_MAX_L:
			continue
		var c: Vector2 = rect["centre"]
		# (Not under another building's footprint: the maps hold a few twice, a little apart.)
		if map._under_another(c, b):
			continue
		b["tiled"] = true
		made += 1
		if made % 30 == 7:
			_spot(map, Vector3(c.x + 16.0, 9.0, c.y + 12.0), Vector3(c.x, float(b["height"]) * 0.7, c.y))
		var key := Vector2i(floori(c.x / CityMap.CHUNK), floori(c.y / CityMap.CHUNK))
		var st: SurfaceTool = chunks.get(key)
		if st == null and not map.server_only:
			st = SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			chunks[key] = st
		var hh := hash(Vector2i(roundi(c.x * 3.0), roundi(c.y * 3.0)))
		var shade := 1.0 - 0.16 * float(hh % 100) / 100.0
		hip_roof(st, faces, rect, float(b["height"]) + CityMap.PARAPET + 0.04, Color(shade, shade * (0.97 + 0.03 * float((hh / 100) % 10) / 10.0), shade))
	if made == 0:
		return 0
	var body := StaticBody3D.new()
	body.name = "TiledRoofs"
	body.set_meta("surface", 2)
	map.add_child(body)
	var shape := CollisionShape3D.new()
	var tri := ConcavePolygonShape3D.new()
	tri.set_faces(faces)
	tri.backface_collision = true
	shape.shape = tri
	body.add_child(shape)
	if map.server_only:
		return made
	var mat := roof_material()
	for key: Vector2i in chunks:
		var st: SurfaceTool = chunks[key]
		st.generate_tangents()
		var mi := MeshInstance3D.new()
		mi.name = "TiledRoofs_%d_%d" % [key.x, key.y]
		mi.mesh = st.commit()
		mi.material_override = mat
		map.add_child(mi)
	return made


static var _roof_mat: StandardMaterial3D
static func roof_material() -> StandardMaterial3D:
	if _roof_mat:
		return _roof_mat
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(ROOF_TEX % "diff")
	m.normal_enabled = true
	m.normal_texture = load(ROOF_TEX % "nor_gl")
	m.roughness_texture = load(ROOF_TEX % "rough")
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_roof_mat = m
	return m


## The smallest rectangle round `poly` (one of its sides along an edge of the polygon):
## {"centre", "axis" (unit, along its long side), "half" (half its long, half its short side)}.
static func min_rect(poly: PackedVector2Array) -> Dictionary:
	var hull := Geometry2D.convex_hull(poly)
	var best := {}
	var best_area := INF
	for i in hull.size() - 1:
		var e := hull[i + 1] - hull[i]
		if e.length() < 0.01:
			continue
		var u := e.normalized()
		var v := Vector2(-u.y, u.x)
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for p in hull:
			var q := Vector2(p.dot(u), p.dot(v))
			lo = Vector2(minf(lo.x, q.x), minf(lo.y, q.y))
			hi = Vector2(maxf(hi.x, q.x), maxf(hi.y, q.y))
		var size := hi - lo
		if size.x * size.y < best_area:
			best_area = size.x * size.y
			var mid := (lo + hi) * 0.5
			var centre := u * mid.x + v * mid.y
			if size.x >= size.y:
				best = {"centre": centre, "axis": u, "half": size * 0.5}
			else:
				best = {"centre": centre, "axis": v, "half": Vector2(size.y, size.x) * 0.5}
	return best


## A hip roof over `rect` (min_rect's) with its eaves at y0: two sloping trapezoids down the long
## sides, two triangles at the ends, the soffit under the eaves. Faces into `st` (UVs down the slope)
## when given, and into `faces`.
static func hip_roof(st: SurfaceTool, faces: PackedVector3Array, rect: Dictionary, y0: float, col: Color) -> void:
	var c: Vector2 = rect["centre"]
	var u: Vector2 = rect["axis"]
	var v := Vector2(-u.y, u.x)
	var half: Vector2 = rect["half"] + Vector2(ROOF_EAVE, ROOF_EAVE)
	var rise := half.y * tan(deg_to_rad(ROOF_PITCH))
	var ridge := half.x - half.y
	var y1 := y0 + rise
	var p := func(a: float, b: float, y: float) -> Vector3:
		var q := c + u * a + v * b
		return Vector3(q.x, y, q.y)
	var e0: Vector3 = p.call(-half.x, -half.y, y0)
	var e1: Vector3 = p.call(half.x, -half.y, y0)
	var e2: Vector3 = p.call(half.x, half.y, y0)
	var e3: Vector3 = p.call(-half.x, half.y, y0)
	var r0: Vector3 = p.call(-ridge, 0.0, y1)
	var r1: Vector3 = p.call(ridge, 0.0, y1)
	# The long sides (ridge's ends the same point on a square roof: a pyramid).
	_slope(st, faces, e0, e1, r1, r0, col)
	_slope(st, faces, e2, e3, r0, r1, col)
	_slope(st, faces, e1, e2, r1, r1, col)
	_slope(st, faces, e3, e0, r0, r0, col)
	# Under the eaves (seen from the street below).
	var under := col.darkened(0.35)
	_face(st, faces, e0, e2, e1, Vector3.DOWN, under, true)
	_face(st, faces, e0, e3, e2, Vector3.DOWN, under, true)


## One sloping face from its eave (a, b) up to its ridge (rb over b's end, ra over a's): tiles
## laid along the eave, their courses down the slope.
static func _slope(st: SurfaceTool, faces: PackedVector3Array, a: Vector3, b: Vector3, rb: Vector3, ra: Vector3, col: Color) -> void:
	var along := (b - a).normalized()
	var n := (b - a).cross(ra - a).normalized()
	if ra.is_equal_approx(rb):
		n = (b - a).cross(ra - a).normalized()
	if n.y < 0.0:
		n = -n
	var down := n.cross(along).normalized()
	if down.y > 0.0:
		down = -down
	var uv := func(q: Vector3) -> Vector2:
		return Vector2((q - a).dot(along), -(q - a).dot(down)) / ROOF_TILE
	_tri_uv(st, faces, a, b, rb, n, col, uv)
	if not ra.is_equal_approx(rb):
		_tri_uv(st, faces, a, rb, ra, n, col, uv)


static func _tri_uv(st: SurfaceTool, faces: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, n: Vector3, col: Color, uv: Callable) -> void:
	# (Godot's front face is wound clockwise as seen: (b - a) x (c - a) away from the viewer.)
	if (b - a).cross(c - a).dot(n) > 0.0:
		var t := b
		b = c
		c = t
	faces.append_array([a, b, c])
	if st == null:
		return
	for q: Vector3 in [a, b, c]:
		st.set_color(col)
		st.set_normal(n)
		st.set_uv(uv.call(q))
		st.add_vertex(q)


static func _face(st: SurfaceTool, faces: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, n: Vector3, col: Color, flat_uv: bool) -> void:
	var uv := func(q: Vector3) -> Vector2:
		# (Under the eaves: one tile's middle, a plain terracotta, not the pattern seen from below.)
		return Vector2(0.0625, 0.6) if flat_uv else Vector2.ZERO
	_tri_uv(st, faces, a, b, c, n, col, uv)
