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
	close_worship(map)
	map.set_meta("tiled_roofs", tiled_roofs(map))
	map.set_meta("souq_vault_bays", souq_vaults(map))
	map.set_meta("roof_slabs", roof_slabs(map))
	_street_spots(map)


## Churches are closed as the mosques are (the owner, Dec 12: "no going into mosques or
## churches"). The mosques are closed by CityMap for every city; here every other place of worship
## of the three cities joins them in the map's no_combat: Beirut's churches, cathedrals, chapel,
## synagogue and the Hariri mausoleum (kind "worship"), Amman's one, and Amman's Byzantine church
## at the citadel, drawn as a house (see closed). No shells fall on them and anyone found on one (its
## roof, from the house next door or a parachute) is put down in the street outside
## (CityMap.out_of_mosque). They are solid and never opened (city_map.gd asks closed before it opens
## a house).
const CLOSED_WORDS := ["church", "cathedral", "chapel", "synagogue", "كنيسة", "كاتدرائية", "كنيس"]
static func closed(b: Dictionary) -> bool:
	if String(b.get("kind", "")) == "worship":
		return true
	if String(b.get("kind", "")) == "mosque":
		return false
	var names := (String(b.get("name", "")) + " " + String(b.get("name_ar", ""))).to_lower()
	for word: String in CLOSED_WORDS:
		if names.contains(word):
			return true
	return false


static func close_worship(map: CityMap) -> void:
	var shut := 0
	for b: Dictionary in map.data["buildings"]:
		# (Kind "worship" is closed by CityMap itself since v12.1; only the churches drawn as
		# something else, Amman's Byzantine church, are left to close here.)
		if String(b.get("kind", "")) == "worship" or not closed(b):
			continue
		var poly := CityMap._poly(b["poly"])
		if poly.size() < 3:
			continue
		map.no_combat.append(poly)
		var box := Rect2(poly[0], Vector2.ZERO)
		for q in poly:
			box = box.expand(q)
		map._no_combat_boxes.append(box.grow(0.01))
		shut += 1
	map.set_meta("closed_worship", shut)


## A camera place and the point it looks at, kept as the map's "levant_spots" meta for screenshot
## tools (what this style added, seen from close).
static func _spot(map: CityMap, cam: Vector3, look: Vector3) -> void:
	var spots: Array = map.get_meta("levant_spots", [])
	spots.append([cam, look])
	map.set_meta("levant_spots", spots)


## A few views of Amman's and Beirut's shop streets (their awnings, balconies and cornices) near the
## fighting area's middle: the longest wall of a tall block, from across the street.
static func _street_spots(map: CityMap) -> void:
	var city := String(map.data.get("city", ""))
	if city not in ["Amman", "Beirut"]:
		return
	var centre := map.play_centre()
	var picked := 0
	var blocks: Array = map.data["buildings"].duplicate()
	blocks.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		return CityMap._centroid(CityMap._poly(x["poly"])).distance_to(centre) < CityMap._centroid(CityMap._poly(y["poly"])).distance_to(centre))
	for b: Dictionary in blocks:
		if picked >= 3 or String(b["kind"]) not in ["house", "commercial"] or float(b["height"]) < 9.0:
			continue
		var poly := CityMap._poly(b["poly"])
		var cc := CityMap._centroid(poly)
		var best := -1
		for i in poly.size():
			if best < 0 or poly[i].distance_to(poly[(i + 1) % poly.size()]) > poly[best].distance_to(poly[(best + 1) % poly.size()]):
				best = i
		var p0 := poly[best]
		var p1 := poly[(best + 1) % poly.size()]
		if p0.distance_to(p1) < 12.0:
			continue
		var mid := (p0 + p1) * 0.5
		var n := (p1 - p0).orthogonal().normalized()
		if n.dot(mid - cc) < 0.0:
			n = -n
		if map._in_building(mid + n * 8.0):
			continue
		var along := (p1 - p0).normalized()
		_spot(map, Vector3(mid.x + n.x * 9.0 - along.x * 6.0, 1.7, mid.y + n.y * 9.0 - along.y * 6.0), Vector3(mid.x, 5.0, mid.y))
		picked += 1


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
const TRIPLE_STONE := Color(0.62, 0.55, 0.45)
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
		map._merlon(st, p.call(x, (y0 + spring) * 0.5, 0.1), d3, o3, w, TRIPLE_SPRING * 0.5, 0.06, Color(0.72, 0.7, 0.66))
		map._merlon(st, p.call(x, spring + 0.05, 0.12), d3, o3, w + 0.04, 0.05, 0.08, stone)
	# The sill, the length of the three, and a moulded cornice over the arches.
	map._merlon(st, p.call(0.0, y0 - 0.06, 0.12), d3, o3, half + 0.06, 0.06, 0.12, stone)
	map._merlon(st, p.call(0.0, spring + r + 0.2, 0.1), d3, o3, half + 0.04, 0.05, 0.08, stone)


## Shops on the ground floor (CityMap._shopfront): Amman's downtown blocks of two floors or more,
## Beirut's of three or more; none in old Damascus (its shops are the souqs').
static func shops(map: CityMap, floors: int, kind: String, floor_h: float) -> bool:
	if kind not in ["house", "commercial"] or floor_h < 2.9:
		return false
	match String(map.data.get("city", "")):
		"Amman":
			return floors >= 2
		"Beirut":
			return floors >= 3
	return false


## Beirut's balconies: a thin stone slab on two consoles with a wrought-iron railing (bars and a
## band of rings), under one upper window in BEIRUT_BALCONY; the others none (the old houses have no
## concrete balconies).
const BEIRUT_BALCONY := 2
const BEIRUT_IRON := Color(0.07, 0.075, 0.07)
const BEIRUT_SLAB := Color(0.6, 0.55, 0.47)
const BALCONY_OUT := 0.75
const RAIL_H := 1.0
const BAR_GAP := 0.14


## A window's own dressing after its frame. True when it replaces the style's balcony there.
static func window_extra(map: CityMap, st: SurfaceTool, at: Vector2, dir: Vector2, out: Vector2, width: float, y0: float,
		_height: float, f: int, floor_h: float, wh: int) -> bool:
	if String(map.data.get("city", "")) != "Beirut":
		return false
	if f >= 1 and floor_h >= 2.8 and posmod(wh / 11, BEIRUT_BALCONY) == 0:
		iron_balcony(map, st, at, dir, out, width + 0.6, f * floor_h)
	return true


## A Beirut balcony at a floor's level `y` under a window at `at`, `width` wide. Drawn only.
static func iron_balcony(map: CityMap, st: SurfaceTool, at: Vector2, dir: Vector2, out: Vector2, width: float, y: float) -> void:
	var o3 := Vector3(out.x, 0.0, out.y)
	var d3 := Vector3(dir.x, 0.0, dir.y)
	var hw := width * 0.5
	var ho := BALCONY_OUT * 0.5
	var base := Vector3(at.x, y, at.y) + o3 * (0.03 + ho)
	var slab := BEIRUT_SLAB
	map._face(st, base + Vector3.UP * 0.12, Vector3.UP, o3, hw + 0.05, ho + 0.04, slab)
	map._face(st, base, Vector3.DOWN, o3, hw + 0.05, ho + 0.04, slab.darkened(0.3))
	map._face(st, base + o3 * (ho + 0.04) + Vector3.UP * 0.06, o3, Vector3.UP, hw + 0.05, 0.06, slab.darkened(0.05))
	# Two carved consoles under it, deeper at the wall.
	for side: float in [-0.75, 0.75]:
		var c := base + d3 * side * hw - o3 * ho * 0.45 - Vector3.UP * 0.22
		map._merlon(st, c, d3, o3, 0.07, 0.22, ho * 0.55, slab.darkened(0.12))
	var top := 0.12 + RAIL_H
	var front := base + o3 * (ho - 0.02)
	var iron := BEIRUT_IRON
	# The front: top rail, bottom rail, a band of rings near the top, bars (each drawn facing out and
	# in, as one sees the far side through the near).
	for n: Vector3 in [o3, -o3]:
		map._face(st, front + Vector3.UP * top, n, Vector3.UP, hw, 0.03, iron)
		map._face(st, front + Vector3.UP * 0.2, n, Vector3.UP, hw, 0.02, iron)
		map._face(st, front + Vector3.UP * (top - 0.2), n, Vector3.UP, hw, 0.015, iron)
	var bars := maxi(2, floori(width / BAR_GAP))
	for k in bars + 1:
		var x := -hw + width * k / bars
		map._face(st, front + d3 * x + Vector3.UP * (0.12 + RAIL_H * 0.5), o3, Vector3.UP, 0.01, RAIL_H * 0.5, iron)
		map._face(st, front + d3 * x + Vector3.UP * (0.12 + RAIL_H * 0.5), -o3, Vector3.UP, 0.01, RAIL_H * 0.5, iron)
	# The rings between the band and the top rail: a small diamond between each two bars.
	for k in bars:
		var x := -hw + width * (k + 0.5) / bars
		var c := front + d3 * x + Vector3.UP * (top - 0.1) + o3 * 0.005
		var r := minf(0.06, width / bars * 0.4)
		map._tri_facing(st, c + Vector3.UP * r, c + d3 * r, c - Vector3.UP * r, o3, iron)
		map._tri_facing(st, c + Vector3.UP * r, c - Vector3.UP * r, c - d3 * r, o3, iron)
	# The two ends: rails and bars.
	for side: float in [-1.0, 1.0]:
		var end := base + d3 * side * hw
		map._face(st, end + Vector3.UP * top, d3 * side, Vector3.UP, ho, 0.03, iron)
		map._face(st, end + Vector3.UP * top, -d3 * side, Vector3.UP, ho, 0.03, iron)
		for k in 4:
			var z := -ho + BALCONY_OUT * (k + 1) / 5.0
			map._face(st, end + o3 * z + Vector3.UP * (0.12 + RAIL_H * 0.5), d3 * side, Vector3.UP, 0.01, RAIL_H * 0.5, iron)


## A wall's own dressing after its windows: Amman's shops' striped awnings, Beirut's moulded cornice
## under the roof and a string course over the ground floor.
const AWNING_STRIPES := [[Color(0.16, 0.34, 0.22), Color(0.82, 0.8, 0.74)], [Color(0.5, 0.14, 0.12), Color(0.82, 0.8, 0.74)],
	[Color(0.14, 0.24, 0.42), Color(0.8, 0.78, 0.72)], [Color(0.62, 0.46, 0.16), Color(0.36, 0.22, 0.12)]]
const AWNING_OUT := 1.3
const CORNICE := Color(0.5, 0.45, 0.38)
static func wall_extra(map: CityMap, st: SurfaceTool, a: Vector2, dir: Vector2, out: Vector2, edge: float, h: float,
		floors: int, floor_h: float, kind: String, shops_here: bool) -> void:
	if kind in ["mosque", "worship"] or h < 3.0:
		return
	match String(map.data.get("city", "")):
		"Amman":
			if shops_here:
				_awnings(map, st, a, dir, out, edge, floor_h)
		"Beirut":
			if floors >= 2 and edge >= 3.0:
				_course(map, st, a, dir, out, edge, h - 0.25, 0.14, 0.22)
				_course(map, st, a, dir, out, edge, floor_h - 0.05, 0.06, 0.1)


## A stone band along the wall at height `y`, `out_by` proud, `half_h` half its height (broken where
## a neighbour stands against the wall).
static func _course(map: CityMap, st: SurfaceTool, a: Vector2, dir: Vector2, out: Vector2, edge: float, y: float, out_by: float, half_h: float) -> void:
	var o3 := Vector3(out.x, 0.0, out.y)
	var d3 := Vector3(dir.x, 0.0, dir.y)
	var pieces := maxi(1, roundi(edge / 4.0))
	var piece := edge / pieces
	for k in pieces:
		var mid := a + dir * (k + 0.5) * piece
		if map.beside_height(mid, out) > y - 0.2:
			continue
		var c := Vector3(mid.x, y, mid.y)
		map._merlon(st, c, d3, o3, piece * 0.5, half_h, out_by, CORNICE)
		map._face(st, c - Vector3.UP * half_h + o3 * out_by * 0.5, Vector3.DOWN, o3, piece * 0.5, out_by * 0.5, CORNICE.darkened(0.3))


## Amman's shop awnings: striped canvas sloping out over each shop bay (as CityMap._shopfront lays
## the bays out), its valance along the front.
static func _awnings(map: CityMap, st: SurfaceTool, a: Vector2, dir: Vector2, out: Vector2, edge: float, floor_h: float) -> void:
	var bays := maxi(1, floori((edge - 0.6) / CityMap.SHOP_BAY))
	var hi := minf(3.1, floor_h - 0.2)
	var lo := hi - 0.6
	for k in bays:
		var t := (k + 0.5) / bays * edge
		var at := a + dir * t
		if map.beside_height(at, out) > lo - 0.1 or map._in_building(at + out * (AWNING_OUT + 0.2)):
			continue
		var width := edge / bays - 0.35
		var hb := posmod(hash(Vector2i(roundi(at.x * 3.0), roundi(at.y * 3.0))), AWNING_STRIPES.size())
		# (Every third shop none: rolled up, or never had one.)
		if posmod(hb * 7 + k, 3) == 2:
			continue
		var cloth: Array = AWNING_STRIPES[hb]
		var stripes := maxi(4, roundi(width / 0.35))
		for p in stripes:
			var col: Color = cloth[p % 2]
			var x0 := -width * 0.5 + width * p / stripes
			var x1 := x0 + width / stripes
			var w0 := at + dir * x0
			var w1 := at + dir * x1
			var f0 := w0 + out * AWNING_OUT
			var f1 := w1 + out * AWNING_OUT
			var q: Array[Vector3] = [Vector3(w0.x, hi, w0.y), Vector3(w1.x, hi, w1.y), Vector3(f1.x, lo, f1.y), Vector3(f0.x, lo, f0.y)]
			var n: Vector3 = (q[1] - q[0]).cross(q[3] - q[0]).normalized()
			if n.y < 0.0:
				n = -n
			map._quad_facing(st, PackedVector3Array(), q[0], q[1], q[2], q[3], n, col)
			map._quad_facing(st, PackedVector3Array(), q[0], q[1], q[2], q[3], -n, col.darkened(0.4))
			# The valance's scallop: this stripe's own piece hanging along the front.
			var fc := (f0 + f1) * 0.5 + out * 0.02
			map._face(st, Vector3(fc.x, lo - 0.11, fc.y), Vector3(out.x, 0, out.y), Vector3.UP, width / stripes * 0.5, 0.11, col.darkened(0.1))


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


## The flat roofs as the Levant's are from the air (the owner, Dec 12: the city seen from the plane
## should not read as boxes): a concrete slab, not the wall's stone carried over the top, each roof
## its own shade, from new pale grey and lime white to weathered grey, sun-warmed buff and here and
## there black tar. Drawn only (the roof under it is what stops feet and rays), 3 cm over it and
## 0.3 m in from the walls (the parapet's top showing round it from above), cast no shadow. In
## meshes of ROOF_SLAB_CELL metres a side with no range of their own: past the detail distance
## they lie on the plain far prisms (CityMap._proxy) as their roofs, so the far city is varied too.
## Not on a tiled or open roof (a stair comes up through it), a dome or a canopy. A handful of draw
## calls for the district (its roofs ~ 1,500 in Amman, ~ 6,000 triangles).
const ROOF_SLAB_CELL := 400.0
const ROOF_SLAB_IN := 0.3
const ROOF_SLAB_UP := 0.03
## Shades (sRGB, times the concrete): [colour, share out of 100]; each city leans its own way.
const ROOF_SHADES := {
	"Amman": [[Color(1.0, 1.0, 1.0), 30], [Color(0.74, 0.74, 0.73), 28], [Color(0.55, 0.55, 0.54), 20], [Color(0.92, 0.82, 0.66), 14], [Color(0.24, 0.24, 0.24), 8]],
	"Beirut": [[Color(0.95, 0.93, 0.9), 28], [Color(0.7, 0.68, 0.64), 26], [Color(0.95, 0.84, 0.66), 22], [Color(0.5, 0.48, 0.45), 16], [Color(0.24, 0.23, 0.22), 8]],
	"Damascus": [[Color(0.92, 0.86, 0.74), 30], [Color(0.72, 0.67, 0.58), 28], [Color(0.98, 0.96, 0.92), 18], [Color(0.52, 0.48, 0.42), 16], [Color(0.26, 0.24, 0.22), 8]],
}
static func roof_slabs(map: CityMap) -> int:
	if map.server_only or MapKit.bare:
		return 0
	var shades: Array = ROOF_SHADES.get(String(map.data.get("city", "")), ROOF_SHADES["Damascus"])
	# (A stair up to the roof comes through a hole in it: those roofs keep theirs.)
	var holes: Array[PackedVector2Array] = []
	for rs: Dictionary in map.roof_stairs:
		if rs.has("hole"):
			holes.append(rs["hole"])
	var cells := {}
	var made := 0
	for b: Dictionary in map.data["buildings"]:
		if String(b["kind"]) not in ["house", "commercial", "public"] or b.get("tiled", false):
			continue
		var h := float(b["height"])
		if h < 3.0:
			continue
		var poly := CityMap._poly(b["poly"])
		if poly.size() < 3:
			continue
		if Geometry2D.is_polygon_clockwise(poly):
			poly.reverse()
		var c := CityMap._centroid(poly)
		if map._under_another(c, b):
			continue
		if holes.any(func(hole: PackedVector2Array) -> bool: return hole.size() > 0 and Geometry2D.is_point_in_polygon(CityMap._centroid(hole), poly)):
			continue
		var inner := PackedVector2Array()
		for p: PackedVector2Array in Geometry2D.offset_polygon(poly, -ROOF_SLAB_IN):
			if absf(CityMap._area(p)) > absf(CityMap._area(inner)):
				inner = p
		if inner.size() < 3 or absf(CityMap._area(inner)) < 6.0:
			continue
		if Geometry2D.is_polygon_clockwise(inner):
			inner.reverse()
		var tri := Geometry2D.triangulate_polygon(inner)
		if tri.is_empty():
			continue
		var hh := posmod(hash(Vector2i(roundi(c.x * 5.0), roundi(c.y * 5.0))), 100000)
		var pick := hh % 100
		var shade: Color = shades[0][0]
		for e: Array in shades:
			if pick < int(e[1]):
				shade = e[0]
				break
			pick -= int(e[1])
		# (And a little of its own on top: no two the same.)
		shade = shade.darkened(0.06 * float((hh / 100) % 10) / 10.0)
		shade.a = 1.0
		var key := Vector2i(floori(c.x / ROOF_SLAB_CELL), floori(c.y / ROOF_SLAB_CELL))
		var st: SurfaceTool = cells.get(key)
		if st == null:
			st = SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			cells[key] = st
		var y := h + ROOF_SLAB_UP
		for k in range(0, tri.size(), 3):
			# (Wound to face up: Godot draws a triangle from the side its corners run clockwise,
			# which seen from above is (b - a) x (c - a) pointing down. Whichever way round the
			# triangulation came out, each is put that way: wound the other way, none showed.)
			var order: Array[int] = [tri[k], tri[k + 1], tri[k + 2]]
			var a2 := inner[order[0]]
			if (inner[order[1]] - a2).cross(inner[order[2]] - a2) < 0.0:
				order = [tri[k], tri[k + 2], tri[k + 1]]
			for i: int in order:
				st.set_color(shade)
				st.set_normal(Vector3.UP)
				st.set_uv(inner[i])
				st.add_vertex(Vector3(inner[i].x, y, inner[i].y))
		made += 1
	if made == 0:
		return 0
	var mat := MapKit.building("concrete_wall_008", 3.0, "1k", Color.WHITE)
	for key: Vector2i in cells:
		var mi := MeshInstance3D.new()
		mi.name = "RoofSlabs_%d_%d" % [key.x, key.y]
		mi.mesh = (cells[key] as SurfaceTool).commit()
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
