class_name DamasceneStyle
extends RefCounted
## The Levant's three districts, all of style "damascene" (Damascus's old city, Amman's Al-Balad,
## Beirut's centre), each given its own look here (city_map.gd calls in by data.style):
##  * Damascus: plaster fallen off in patches over the stone under it, the monuments (mosques, the
##    Azm Palace, public buildings) in cream limestone with "ablaq" at the foot of their walls, a
##    few thin courses of warm basalt grey (paint_ablaq); the Umayyad Mosque's dome in lead.
##  * Amman: everything in white limestone ashlar (the city's building law still asks for it), its
##    blocks smaller.
##  * Beirut: ochre sandstone and plaster, and red Marseille-tile hip roofs on the low old blocks
##    (clay_roof_tiles), as the restored centre and the Ottoman houses round it have.


## The district's open ground (the cobbles between the streets, the squares and lots): taken
## down from white with 0.4 sand, which in full sun read as near-white glare (the owner: the
## ground; KNOWN_ISSUES "Overexposed ground", Dec 14), to a warm worn grey-beige with less sand.
const GROUND_TINT := Color(0.74, 0.69, 0.61)
const GROUND_SAND := 0.2

const AMMAN_STONE := "damascene_amman_ashlar"
const AMMAN_TINT := Color(1.06, 1.0, 0.86)

## Walls, monuments and ground for the district (CityMap._style_materials's).
static func materials(data: Dictionary) -> Dictionary:
	match String(data.get("city", "")):
		"Amman":
			# Amman's white city: dressed limestone ashlar, pale cream (ambientCG Bricks008, CC0,
			# warmed from its grey). The sandstone scan before it read yellow-brown with green-grey
			# lichen blotches, a wall of old Europe, not Amman's (Dec 14, docs reports part 9).
			return {"wall": _aged(MapKit.building(AMMAN_STONE, 1.6, "1k", AMMAN_TINT, "", 0.0, 0.0, Color(0.88, 0.88, 0.88), 0.8, 0.85), 0.75, 0.35),
				"stone": _aged(MapKit.building(AMMAN_STONE, 1.6, "1k", AMMAN_TINT, "", 0.0, 0.0, Color(0.88, 0.88, 0.88), 0.8, 0.85), 0.75, 0.3),
				"ground": "cobblestone_square", "ground_tint": GROUND_TINT, "ground_sand": GROUND_SAND}
		"Beirut":
			# Old ochre plaster, fallen off here and there over the sandstone (Ramleh stone) under it.
			# (Till Dec 13 the patches took a third of every wall and read as camouflage, and the
			# plaster a strong orange: fewer patches now, the plaster a paler ochre, greyer in shade.)
			return {"wall": _aged(MapKit.building("grey_plaster_03", 2.0, "1k", Color(0.97, 0.88, 0.72), "large_sandstone_blocks_01", HousePaint.coat(data), 0.14, Color(0.93, 0.84, 0.7), 0.8, 0.95), 0.75, 0.45),
				"stone": _aged(MapKit.building("large_sandstone_blocks_01", 1.6, "1k", Color(0.98, 0.9, 0.76), "", 0.0, 0.0, Color(0.88, 0.88, 0.88), 0.8, 0.95), 0.75, 0.35), "ground": "cobblestone_square", "ground_tint": GROUND_TINT, "ground_sand": GROUND_SAND}
	# Damascus (and any other district of the style): the monuments in plain cream limestone, their
	# ablaq only a few thin courses of warm basalt grey along the foot of their walls (paint_ablaq).
	# (The stone was all ablaq till Dec 13, damascus_ablaq: from the roofs and the plane every
	# mosque, dome and the city walls read as zebra stripes.) The houses' plaster has fewer bare
	# patches than before (Dec 13: they read as camouflage) and is greyer out of the sun.
	return {"wall": _aged(MapKit.building("grey_plaster_03", 2.0, "1k", Color(0.93, 0.89, 0.8), "large_sandstone_blocks_01", HousePaint.coat(data), 0.12, Color(0.92, 0.9, 0.86), 0.75, 0.9), 0.75, 0.45),
		"stone": _aged(MapKit.building("large_sandstone_blocks_01", 1.6, "1k", Color(1.0, 0.98, 0.92), "", 0.0, 0.0, Color(0.88, 0.88, 0.88), 0.6, 0.7), 0.75, 0.35),
		"ground": "cobblestone_square", "ground_tint": GROUND_TINT, "ground_sand": GROUND_SAND}


## The walls aged: their stone's relief darker in its joints out of the sun (ao, 0.5 by default)
## and the streaks from each floor's sills and the roof's edge darker (0.3 by default), so an old
## Levant street reads as old stone and plaster, not a clean print of one (the owner rated the
## graphics 4 of 10, Dec 13). Same draw calls, same textures.
static func _aged(m: ShaderMaterial, ao: float, streaks: float) -> ShaderMaterial:
	if m and m.shader and m.shader.resource_path.ends_with("building.gdshader"):
		m.set_shader_parameter("ao_strength", ao)
		m.set_shader_parameter("streaks", streaks)
	return m


## What the style adds once the buildings stand (CityMap.build, after _buildings): Beirut's tiled
## roofs, Damascus's covered souqs. Counts left as the map's metadata (for tests and tools).
static func dress(map: CityMap) -> void:
	close_worship(map)
	map.facades_done.connect(func() -> void: map.set_meta("facade_shadow_copies", near_facade_shadows(map)), CONNECT_ONE_SHOT)
	map.set_meta("tiled_roofs", tiled_roofs(map))
	map.set_meta("souq_vault_bays", souq_vaults(map))
	map.set_meta("roof_slabs", roof_slabs(map))
	landmark_meshes(map)
	map.set_meta("lane_wires", lane_wires(map))
	map.set_meta("souq_shops", souq_shops(map))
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

## Whether the monuments' ablaq is painted on as courses (CityMap._buildings, paint_ablaq): in Damascus.
## Amman and Beirut have none.
static func painted_ablaq(data: Dictionary) -> bool:
	return String(data.get("city", "")) == "Damascus"


## The ablaq's courses: the foot of a mosque's, church's or public building's walls, as on the
## Umayyad Mosque's gates and the Azm Palace (a few thin dark courses in the pale stone, not whole
## walls). [foot of the course, its height] in metres.
const ABLAQ_COURSES := [[0.55, 0.24], [1.25, 0.24], [1.95, 0.24]]
## Warm basalt grey (times the limestone under it: about a third as light, not black).
const ABLAQ_GREY := Color(0.53, 0.5, 0.46)
## The Umayyad Mosque's dome: lead sheet, a plain slightly blue grey (CityMap._great_mosque).
const LEAD_DOME := Color(0.6, 0.64, 0.7)


## Paints the ablaq courses on a building's walls that face the street (CityMap._buildings's, with
## painted_ablaq): quads in the wall's own mesh and stone (no draw call more), the vertex colour
## darkening the limestone; a little nearer the wall than its windows and doors (the facades', at
## 3 cm) so those stay in front of them.
static func paint_ablaq(map: CityMap, st: SurfaceTool, poly: PackedVector2Array, h: float) -> void:
	var n := poly.size()
	for i in n:
		var a := poly[i]
		var b := poly[(i + 1) % n]
		var e := a.distance_to(b)
		if e < 1.5:
			continue
		var d := (b - a) / e
		var out := Vector2(d.y, -d.x)
		var mid := (a + b) * 0.5
		# (None against the house next door.)
		if map._in_building(mid + out * 1.2):
			continue
		for c: Array in ABLAQ_COURSES:
			if float(c[0]) + float(c[1]) > h - 0.5:
				break
			map._opening_at(st, mid + out * 0.015, d, out, e, c[0], c[1], ABLAQ_GREY)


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
	# (Slim ones over the street's shops: the deep ones stood across the shops' boards.)
	var tall := 0.09 if OwnFronts.OWN and y < 4.6 else 0.22
	for side: float in [-0.75, 0.75]:
		var c := base + d3 * side * hw - o3 * ho * 0.45 - Vector3.UP * tall
		map._merlon(st, c, d3, o3, 0.07, tall, ho * 0.55, slab.darkened(0.12))
	var fronts := OwnFronts.tool_of(st)
	if fronts != null:
		var bh := posmod(hash(Vector3i(roundi(at.x * 4.0), roundi(y * 2.0), roundi(at.y * 4.0))), 99991)
		OwnFronts.railing(fronts, OwnFronts.Tile.RAIL_RINGS, Vector3(at.x, 0.0, at.y) + o3 * 0.03, o3, width, BALCONY_OUT - 0.03, y + 0.12, Color.WHITE, 0.0, bh)
		return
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


## Whether the street `s` is one of Damascus's covered souqs: laid in stone whatever OpenStreetMap calls it,
## with no centre line and no palm under the iron (Dec 25).
static func covered(map: CityMap, s: Dictionary) -> bool:
	if String(map.data.get("city", "")) != "Damascus":
		return false
	var name := String(s.get("name", ""))
	return VAULT_NAMES.any(func(n: String) -> bool: return name.contains(n))


## The iron vaults over Damascus's covered souqs: a bay every VAULT_BAY m along each souq street,
## wherever a facade stands on both sides (an open stretch, a square, a mosque's court: none), its
## springing on the lower of the two. Drawn only (one MultiMesh). Returns how many bays.
static func souq_vaults(map: CityMap) -> int:
	if String(map.data.get("city", "")) != "Damascus":
		return 0
	var xforms: Array[Transform3D] = []
	for s: Dictionary in map.data["streets"]:
		if not covered(map, s):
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
				var p := a + d * step * (k + 0.5)
				var bay := _vault_bay(map, p, d, step)
				# (Without one: where it would stand, for close_vaults.)
				bays.append(bay if not bay.is_empty() else {"none": true, "p": p, "along": d, "step": step})
				bays[-1]["p"] = p
		close_vaults(map, bays)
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
	# (The holes in the iron and the sun through them: SouqLight.)
	map.set_meta("souq_vault_xforms", xforms)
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


## The souq's roof made whole: a stretch of up to VAULT_GAP bays with no facade on one side, between two that
## have both (a lane's mouth, a small yard), is vaulted over too, going from the one's width to the other's;
## and the bays of a stretch share one width and height, so the iron runs on as one roof and not as hoops of
## every size with the sky between them (Dec 25). Longer openings stay open to the sky.
const VAULT_GAP := 6
static func close_vaults(map: CityMap, bays: Array) -> void:
	var last := -1
	for k in bays.size():
		if bays[k].has("none"):
			continue
		var gap := k - last - 1
		if last >= 0 and gap > 0 and gap <= VAULT_GAP and (bays[last]["along"] as Vector2).dot(bays[k]["along"]) > 0.9:
			var a: Dictionary = bays[last]
			var b: Dictionary = bays[k]
			for j in range(last + 1, k):
				var t := float(j - last) / (gap + 1)
				var d: Vector2 = bays[j]["along"]
				var p: Vector2 = bays[j]["p"]
				if map._in_building(p):
					continue
				var side := Vector2(-d.y, d.x)
				var off := lerpf(a["off"], b["off"], t)
				bays[j] = {"at": p + side * off, "p": p, "off": off, "across": side, "along": d, "step": bays[j]["step"],
					"span": lerpf(a["span"], b["span"], t), "y": lerpf(a["y"], b["y"], t)}
		last = k
	# One width, one height and one line for as long as the walls allow it, then a step to the next.
	var from := 0
	while from < bays.size():
		if bays[from].has("none"):
			bays[from] = {}
			from += 1
			continue
		var to := from
		var run: Array = []
		while to < bays.size() and not bays[to].has("none"):
			var next: Array = run + [bays[to]]
			if next.any(func(x: Dictionary) -> bool: return absf(float(x["span"]) - _middle(next, "span")) > VAULT_SWAY or absf(float(x["y"]) - _middle(next, "y")) > VAULT_SWAY):
				break
			run = next
			to += 1
		var span := _middle(run, "span") + 0.4
		var y := _middle(run, "y")
		var off := _middle(run, "off")
		for bay: Dictionary in run:
			bay["span"] = span
			bay["y"] = y
			bay["at"] = (bay["p"] as Vector2) + (bay["across"] as Vector2) * off
		from = maxi(to, from + 1)


## How far a bay's own width and height may be from its stretch's (m).
const VAULT_SWAY := 2.4
static func _middle(bays: Array, key: String) -> float:
	var all := bays.map(func(x: Dictionary) -> float: return float(x[key]))
	all.sort()
	return all[all.size() / 2]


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
	return {"at": mid, "off": (d0 - d1) * 0.5, "across": side, "along": d, "span": span, "step": step,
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
	# (Each house's share of the roofs' collision, [its number, from, to]: its roof goes with it
	# when the shelling brings it down, CityMap.add_carried.)
	var shares: Array = []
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
		# (In the roof slabs' big cells: Beirut's grown district had 75 roof meshes, each drawn
		# twice with its shadow; a few big ones cost a phone far less.)
		var key := Vector2i(floori(c.x / ROOF_SLAB_CELL), floori(c.y / ROOF_SLAB_CELL))
		var st: SurfaceTool = chunks.get(key)
		if st == null and not map.server_only:
			st = SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			st.set_custom_format(0, SurfaceTool.CUSTOM_R_FLOAT)
			chunks[key] = st
		if st:
			st.set_custom(0, Color(float(map.fall_of(b) + 1), 0.0, 0.0, 0.0))
		var hh := hash(Vector2i(roundi(c.x * 3.0), roundi(c.y * 3.0)))
		var shade := 1.0 - 0.16 * float(hh % 100) / 100.0
		var from := faces.size()
		hip_roof(st, faces, rect, float(b["height"]) + CityMap.PARAPET + 0.04, Color(shade, shade * (0.97 + 0.03 * float((hh / 100) % 10) / 10.0), shade))
		shares.append([map.fall_of(b), from, faces.size()])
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
	map.add_carried(shape, faces, shares)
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
			st.set_custom_format(0, SurfaceTool.CUSTOM_R_FLOAT)
			cells[key] = st
		# (Its building's number for the shelling: the slab comes down with it, CityMap.collapse.)
		st.set_custom(0, Color(float(int(map.call("fall_of", b)) + 1), 0.0, 0.0, 0.0))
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


## (Drawn as the StandardMaterial3D it was, and brought down with its house: tiled_roof.gdshader.)
static var _roof_mat: ShaderMaterial
static func roof_material() -> ShaderMaterial:
	if _roof_mat:
		return _roof_mat
	var m := ShaderMaterial.new()
	m.shader = load("res://scenes/maps/tiled_roof.gdshader")
	m.set_shader_parameter("texture_albedo", load(ROOF_TEX % "diff"))
	m.set_shader_parameter("texture_normal", load(ROOF_TEX % "nor_gl"))
	m.set_shader_parameter("texture_roughness", load(ROOF_TEX % "rough"))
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


## The landmarks drawn as themselves, not as their footprints raised into boxes (the owner, Dec 12:
## landing in a city should feel like being there): Amman's Roman Theater, the Temple of Hercules
## on the citadel and the Nymphaeum downtown, Beirut's Egg, Damascus's Bab Sharqi and Bab Touma and
## the Temple of Jupiter's gateways. CityMap._buildings asks here first for every building of the
## style; true means the landmark is drawn here (its faces into the map's
## collision now, its mesh kept in the map's "landmark_meshes" for dress to add) and not as a box.
## Its footprint stays in the map's data (no one is put down inside it, the map shows it), it is
## not opened, and it has no far proxy: one mesh each, drawn at any distance (seen from the plane).
const LANDMARKS := ["Roman Theater", "Temple of Hercules", "Nymphaeum", "The Egg", "Bab ash-Sharqi", "Bab Touma", "Jupiter Temple",
	"Eastern Temple Gate", "Roman Arch", "Roman Arch pier", "Marjeh Column", "Martyrs' Monument"]
static func landmark(map: CityMap, b: Dictionary, poly: PackedVector2Array, faces: PackedVector3Array) -> bool:
	var name := String(b.get("name", ""))
	# (On a dedicated server too, without its mesh: the same faces stop feet and shots there.)
	if not name in LANDMARKS:
		return false
	var st: SurfaceTool = null
	if not map.server_only:
		st = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mat := "stone"
	# (Damascus's gates and the temple's columns in the warm cream of their limestone, whatever the
	# footprint's own tint: its grey made the Roman gate look like concrete.)
	if name in ["Bab ash-Sharqi", "Bab Touma", "Jupiter Temple", "Eastern Temple Gate", "Roman Arch", "Marjeh Column", "Martyrs' Monument"]:
		map._tint = Color(1.0, 0.96, 0.88)
	match name:
		"Roman Theater":
			if not _theatre(map, st, faces, poly):
				return false
		"Temple of Hercules":
			_temple(map, st, faces, poly)
		"Nymphaeum":
			_nymphaeum(map, st, faces, poly)
		"The Egg":
			_egg(map, st, faces, poly)
			mat = "concrete"
		"Bab ash-Sharqi":
			_bab_sharqi(map, st, faces, poly)
			mat = "limestone"
		"Bab Touma":
			_bab_touma(map, st, faces, poly)
			mat = "limestone"
		"Jupiter Temple":
			_propylaeum(map, st, faces, poly, true)
			mat = "limestone"
		"Eastern Temple Gate":
			_propylaeum(map, st, faces, poly, false)
			mat = "limestone"
		"Roman Arch":
			_roman_arch(map, st, faces, poly)
			mat = "limestone"
		"Roman Arch pier":
			# (Drawn with the arch, from its other pier.)
			st = null
		"Marjeh Column":
			_marjeh_column(map, st, faces, poly)
			mat = "limestone"
		"Martyrs' Monument":
			_martyrs(map, st, faces, poly)
			mat = "limestone"
	if st:
		var list: Array = map.get_meta("landmark_meshes", [])
		list.append([name, st, mat])
		map.set_meta("landmark_meshes", list)
	# (Its kind changed so that nothing meant for a house's roof or front is put on it later: the
	# roof slabs, water tanks, shop signs and arches all took the theatre for a five-storey house.)
	b["kind"] = "landmark"
	b["levels"] = 1
	var done: Array = map.get_meta("landmarks", [])
	done.append(name)
	map.set_meta("landmarks", done)
	return true


## The landmarks' meshes added (CityMap.build, after _buildings): in the style's stone, the Egg in
## bare concrete, Damascus's Roman and Ayyubid gates in plain limestone (not the ablaq's courses). They cast shadows (a few large shapes; the shade under the theatre's tiers is
## half of how it looks).
static func landmark_meshes(map: CityMap) -> void:
	if map.server_only or MapKit.bare:
		return
	var stone: Material = materials(map.data)["stone"]
	for e: Array in map.get_meta("landmark_meshes", []):
		var st: SurfaceTool = e[1]
		var mi := MeshInstance3D.new()
		mi.name = "Landmark_" + String(e[0]).validate_node_name().replace(" ", "_")
		# (With levels of detail: seen over the roofs from across the district, a theatre's tiers
		# or a gate's arches a few pixels wide, Dec 14.)
		var made := _with_lods(st.commit_to_arrays())
		var lm := ArrayMesh.new()
		lm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, made[0], [], made[1])
		mi.mesh = lm
		match String(e[2]):
			"stone":
				mi.material_override = stone
			"limestone":
				mi.material_override = MapKit.building("large_sandstone_blocks_01", 1.6, "1k", Color(0.97, 0.94, 0.87), "", 0.0, 0.0, Color(0.88, 0.88, 0.88), 0.5, 0.65)
			"bronze":
				mi.material_override = bronze_material()
			_:
				mi.material_override = MapKit.building("concrete_wall_008", 3.0, "1k", Color(0.92, 0.92, 0.9))
		map.add_child(mi)
	map.remove_meta("landmark_meshes")


## The statues' and the column's bronze: dark, a little green, polished where it catches the light.
static var _bronze: StandardMaterial3D
static func bronze_material() -> StandardMaterial3D:
	if _bronze == null:
		_bronze = StandardMaterial3D.new()
		_bronze.albedo_color = Color(0.45, 0.4, 0.3)
		_bronze.vertex_color_use_as_albedo = true
		_bronze.metallic = 0.55
		_bronze.roughness = 0.42
	return _bronze


## A second mesh for the landmark `name` in material `mat` (its bronze), added with the rest by
## landmark_meshes; null on a dedicated server (the faces are still taken).
static func _part_st(map: CityMap, name: String, mat: String) -> SurfaceTool:
	if map.server_only:
		return null
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var list: Array = map.get_meta("landmark_meshes", [])
	list.append([name + " " + mat, st, mat])
	map.set_meta("landmark_meshes", list)
	return st


## The building's own tint times `k` (each landmark a little weathered, row by row).
static func _lc(map: CityMap, k: float) -> Color:
	return Color(map._tint.r * k, map._tint.g * k, map._tint.b * k, 1.0)


## A triangle drawn only, facing `n` (as CityMap._quad draws: colour and normal, no UV).
static func _lm_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, col: Color) -> void:
	if st == null:
		return
	if (b - a).cross(c - a).dot(n) > 0.0:
		var t := b
		b = c
		c = t
	for q: Vector3 in [a, b, c]:
		st.set_color(col)
		st.set_normal(n.normalized())
		st.add_vertex(q)


static func _v3(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)


## An upright box: its foot the rectangle round `c` (`hu` either way along `u`, `hv` across), from
## y0 to y1, its four sides and its top. Drawn into `st` (when given) and into `faces`.
static func _lm_box(map: CityMap, st: SurfaceTool, faces: PackedVector3Array, c: Vector2, u: Vector2, hu: float, hv: float,
		y0: float, y1: float, col: Color) -> void:
	var v := Vector2(-u.y, u.x)
	var k: Array[Vector2] = [c - u * hu - v * hv, c + u * hu - v * hv, c + u * hu + v * hv, c - u * hu + v * hv]
	for i in 4:
		var a := k[i]
		var b := k[(i + 1) % 4]
		var out := ((a + b) * 0.5 - c).normalized()
		map._quad_facing(st, faces, _v3(a, y0), _v3(b, y0), _v3(b, y1), _v3(a, y1), Vector3(out.x, 0.0, out.y), col)
	map._quad_facing(st, faces, _v3(k[0], y1), _v3(k[1], y1), _v3(k[2], y1), _v3(k[3], y1), Vector3.UP, col)


## A round column (eight-sided) of radius `r` at `at` from y0 to y1, its top cut flat: drawn, and a
## square post of its width for collision.
static func _lm_column(map: CityMap, st: SurfaceTool, faces: PackedVector3Array, at: Vector2, r: float, y0: float, y1: float, col: Color) -> void:
	var none := PackedVector3Array()
	var ring: Array[Vector2] = []
	for i in 8:
		var t := TAU * (float(i) + 0.5) / 8.0
		ring.append(at + Vector2(cos(t), sin(t)) * r)
	for i in 8:
		var a := ring[i]
		var b := ring[(i + 1) % 8]
		var out := ((a + b) * 0.5 - at).normalized()
		map._quad_facing(st, none, _v3(a, y0), _v3(b, y0), _v3(b, y1), _v3(a, y1), Vector3(out.x, 0.0, out.y), col)
	for i in range(1, 7):
		_lm_tri(st, _v3(ring[0], y1), _v3(ring[i], y1), _v3(ring[i + 1], y1), Vector3.UP, col)
	_lm_box(map, null, faces, at, Vector2.RIGHT, r * 0.92, r * 0.92, y0, y1, col)


## The longest straight side of `poly`: the run of its edges within 10 degrees of one another that
## spans furthest, as [from, to].
static func _straight_side(poly: PackedVector2Array) -> Array[Vector2]:
	var n := poly.size()
	var best: Array[Vector2] = [poly[0], poly[1 % n]]
	var best_len := 0.0
	for i in n:
		var d := (poly[(i + 1) % n] - poly[i]).normalized()
		var j := i
		for _k in n - 1:
			var nxt := (j + 1) % n
			if (poly[(nxt + 1) % n] - poly[nxt]).normalized().dot(d) < cos(deg_to_rad(10.0)):
				break
			j = nxt
		var end := poly[(j + 1) % n]
		if poly[i].distance_to(end) > best_len:
			best_len = poly[i].distance_to(end)
			best = [poly[i], end]
	return best


## How far `p` is from the nearest street's centre line.
static func _street_distance(map: CityMap, p: Vector2) -> float:
	var best := INF
	for s: Dictionary in map.data["streets"]:
		var pts: Array = s["pts"]
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)))
	return best


## Amman's Roman Theater (2nd century, for some 6,000): a half circle of stone tiers rising from the
## orchestra, in three bands parted by wider walks, the stage across the open side and the stage
## building's wall behind it with its three doors. The footprint's straight side is the stage
## building's front; the orchestra's centre is fitted to its curve. Tiers THEATRE_RISE high and
## THEATRE_RUN deep, walked up on a slope through their middles (a step of half a metre is no
## step for a soldier).
const THEATRE_RISE := 0.5
const THEATRE_RUN := 0.8
const THEATRE_SEGS := 48
static func _theatre(map: CityMap, st: SurfaceTool, faces: PackedVector3Array, poly: PackedVector2Array) -> bool:
	var side := _straight_side(poly)
	var u := (side[1] - side[0]).normalized()
	var m := (side[0] + side[1]) * 0.5
	var nv := Vector2(-u.y, u.x)
	if (CityMap._centroid(poly) - m).dot(nv) < 0.0:
		nv = -nv
	var depth := 0.0
	for p in poly:
		depth = maxf(depth, (p - m).dot(nv))
	# (The orchestra's centre on the axis where the curve's points are most nearly one distance.)
	var best_s := 0.0
	var best_var := INF
	var radius := 0.0
	for k in int(depth / 0.25):
		var s := k * 0.25
		var o := m + nv * s
		var ds: Array[float] = []
		for p in poly:
			if (p - m).dot(nv) > depth * 0.3:
				ds.append(p.distance_to(o))
		if ds.size() < 4:
			return false
		var mean := 0.0
		for d in ds:
			mean += d
		mean /= ds.size()
		var vr := 0.0
		for d in ds:
			vr += (d - mean) * (d - mean)
		if vr < best_var:
			best_var = vr
			best_s = s
			radius = mean
	if radius < 15.0 or best_s < 4.0:
		return false
	var o := m + nv * best_s
	var r_orch := radius * 0.3
	var none := PackedVector3Array()
	var dir := func(t: float) -> Vector2: return u * cos(t) + nv * sin(t)
	# The tiers: [inner radius, outer radius, top].
	var rows: Array = []
	var count := int((radius - 0.6 - r_orch - 3.2) / THEATRE_RUN)
	var band := ceili(count / 3.0)
	var r := r_orch
	var h := 0.0
	for i in count:
		var w := THEATRE_RUN + (1.6 if i == band - 1 or i == 2 * band - 1 else 0.0)
		h += THEATRE_RISE
		rows.append([r, r + w, h])
		r += w
	var top := h
	var r_back := radius
	for g in THEATRE_SEGS:
		var t0 := PI * g / THEATRE_SEGS
		var t1 := PI * (g + 1) / THEATRE_SEGS
		var d0: Vector2 = dir.call(t0)
		var d1: Vector2 = dir.call(t1)
		var dm: Vector2 = dir.call((t0 + t1) * 0.5)
		# (The stairs up between the wedges of seats, every eighth: a paler stone, a band of it.)
		var aisle := g % 8 == 0
		for i in rows.size():
			var row: Array = rows[i]
			var ri: float = row[0]
			var ro: float = row[1]
			var y: float = row[2]
			var k := 0.86 + 0.08 * float((i * 7 + g * 3) % 5) / 4.0
			if aisle:
				k = 1.02
			var col := _lc(map, k)
			map._quad_facing(st, none, _v3(o + d0 * ri, y), _v3(o + d0 * ro, y), _v3(o + d1 * ro, y), _v3(o + d1 * ri, y), Vector3.UP, col)
			# (The risers darker than the seats: the rings that make the tiers read from the air.)
			map._quad_facing(st, none, _v3(o + d0 * ri, y - THEATRE_RISE), _v3(o + d1 * ri, y - THEATRE_RISE), _v3(o + d1 * ri, y), _v3(o + d0 * ri, y),
				_v3(-dm, 0.0), _lc(map, k * 0.55))
		# The walk round the top, the parapet's inner face and the curved outer wall.
		var col_top := _lc(map, 0.92)
		map._quad_facing(st, none, _v3(o + d0 * r, top), _v3(o + d0 * r_back, top), _v3(o + d1 * r_back, top), _v3(o + d1 * r, top), Vector3.UP, col_top)
		map._quad_facing(st, none, _v3(o + d0 * (r_back - 0.5), top), _v3(o + d1 * (r_back - 0.5), top), _v3(o + d1 * (r_back - 0.5), top + 1.0),
			_v3(o + d0 * (r_back - 0.5), top + 1.0), _v3(-dm, 0.0), col_top)
		map._quad_facing(st, none, _v3(o + d0 * (r_back - 0.5), top + 1.0), _v3(o + d1 * (r_back - 0.5), top + 1.0), _v3(o + d1 * r_back, top + 1.0),
			_v3(o + d0 * r_back, top + 1.0), Vector3.UP, col_top)
		map._quad_facing(st, none, _v3(o + d0 * r_back, 0.0), _v3(o + d1 * r_back, 0.0), _v3(o + d1 * r_back, top + 1.0), _v3(o + d0 * r_back, top + 1.0),
			_v3(dm, 0.0), _lc(map, 0.84))
		# Collision: up through the tiers' middles, the walk, the parapet and the wall.
		var prof: Array[Vector2] = [Vector2(r_orch, 0.0)]
		for row: Array in rows:
			prof.append(Vector2((float(row[0]) + float(row[1])) * 0.5, float(row[2])))
		prof.append(Vector2(r_back - 0.5, top))
		prof.append(Vector2(r_back - 0.5, top + 1.0))
		prof.append(Vector2(r_back, top + 1.0))
		prof.append(Vector2(r_back, 0.0))
		for j in prof.size() - 1:
			var a := prof[j]
			var b := prof[j + 1]
			var q := [_v3(o + d0 * a.x, a.y), _v3(o + d1 * a.x, a.y), _v3(o + d1 * b.x, b.y), _v3(o + d0 * b.x, b.y)]
			faces.append_array([q[0], q[1], q[2], q[0], q[2], q[3]])
	# The two ends of the half circle: each tier's side face, stepped, toward the stage.
	for t: float in [0.0, PI]:
		var d: Vector2 = dir.call(t)
		var out := -nv
		var steps: Array = rows.duplicate()
		steps.append([r, r_back, top + 1.0])
		for row: Array in steps:
			var ri: float = row[0]
			var ro: float = row[1]
			var y: float = row[2]
			map._quad_facing(st, faces, _v3(o + d * ri, 0.0), _v3(o + d * ro, 0.0), _v3(o + d * ro, y), _v3(o + d * ri, y), _v3(out, 0.0), _lc(map, 0.84))
	# The stage: a platform from the orchestra's edge to the stage building, and that building's wall
	# (two storeys of it standing, as in Amman), pierced by its three doors.
	var half_stage := minf(radius, m.distance_to(side[0]) - 1.0)
	var stage_front := best_s - r_orch * 0.35
	var wall_in := 2.5
	var stage_c := m + nv * ((stage_front + wall_in) * 0.5)
	_lm_box(map, st, faces, stage_c, u, half_stage, (stage_front - wall_in) * 0.5, 0.0, 1.3, _lc(map, 0.9))
	var doors := [-half_stage * 0.45, 0.0, half_stage * 0.45]
	var door_w := 1.6
	var x := -half_stage
	for dx: float in doors + [half_stage + door_w]:
		var x1 := dx - door_w
		if x1 > x:
			_lm_box(map, st, faces, m + nv * (wall_in * 0.5) + u * ((x + x1) * 0.5), u, (x1 - x) * 0.5, wall_in * 0.5, 0.0, 9.0, _lc(map, 0.88))
		x = dx + door_w
	for dx: float in doors:
		_lm_box(map, st, faces, m + nv * (wall_in * 0.5) + u * dx, u, door_w, wall_in * 0.5, 4.2, 9.0, _lc(map, 0.88))
	# (Columns before it on the stage, a row of them, some whole.)
	var n_col := int(half_stage * 2.0 / 6.0)
	for i in n_col + 1:
		var at := m + nv * (wall_in + 1.6) + u * (-half_stage + 2.0 + i * (half_stage * 2.0 - 4.0) / maxf(1.0, n_col))
		var hh := 7.0 if posmod(i * 37 + 11, 5) < 3 else 2.2 + float(posmod(i * 13, 4))
		_lm_column(map, st, faces, at, 0.45, 1.3, 1.3 + hh, _lc(map, 0.95))
	return true


## The Temple of Hercules on Amman's citadel (2nd century): a podium a man and a half high (its
## footprint), steps up to it at the end toward the fighting, and of its colonnade the stumps all round and, at the far corner,
## three columns standing their full height under a piece of their architrave.
static func _temple(map: CityMap, st: SurfaceTool, faces: PackedVector3Array, poly: PackedVector2Array) -> void:
	var rect := min_rect(poly)
	var c: Vector2 = rect["centre"]
	var u: Vector2 = rect["axis"]
	var half: Vector2 = rect["half"] - Vector2(0.5, 0.5)
	var v := Vector2(-u.y, u.x)
	if (map.play_centre() - c).dot(u) > 0.0:
		u = -u
		v = -v
	# (u now points away from the fighting: the steps at -u, before the podium, which is the
	# footprint itself raised.)
	var steps_len := 4.0
	var podium := 3.2
	map._extrude(st, faces, poly, 0.0, podium, false)
	var pc := c
	var phu := half.x
	var n_steps := 8
	var none := PackedVector3Array()
	var sw := half.y * 0.6
	for i in n_steps:
		var x0 := -half.x - steps_len + i * steps_len / n_steps
		var y1 := podium * (i + 1) / n_steps
		_lm_box(map, st, none, c + u * (x0 + steps_len / n_steps * 0.5), u, steps_len / n_steps * 0.5, sw, 0.0, y1, _lc(map, 0.95))
	# (Walked up as a slope.)
	var s0 := c + u * (-half.x - steps_len)
	var s1 := c + u * (-half.x)
	faces.append_array([_v3(s0 - v * sw, 0.0), _v3(s0 + v * sw, 0.0), _v3(s1 + v * sw, podium),
		_v3(s0 - v * sw, 0.0), _v3(s1 + v * sw, podium), _v3(s1 - v * sw, podium)])
	# The colonnade, inset from the podium's edge.
	var inset := 1.6
	var lu := phu - inset
	var lv := half.y - inset
	var nu := maxi(2, roundi(lu * 2.0 / 4.4))
	var nvv := maxi(2, roundi(lv * 2.0 / 4.4))
	var spots: Array[Vector2] = []
	for i in nu + 1:
		spots.append(pc + u * (-lu + i * lu * 2.0 / nu) - v * lv)
		spots.append(pc + u * (-lu + i * lu * 2.0 / nu) + v * lv)
	for j in range(1, nvv):
		spots.append(pc + u * (-lu) + v * (-lv + j * lv * 2.0 / nvv))
		spots.append(pc + u * lu + v * (-lv + j * lv * 2.0 / nvv))
	var standing: Array[Vector2] = [pc + u * lu + v * lv, pc + u * (lu - lu * 2.0 / nu) + v * lv, pc + u * (lu - lu * 4.0 / nu) + v * lv]
	for p in spots:
		var tall := standing.any(func(q: Vector2) -> bool: return q.distance_to(p) < 0.1)
		_lm_box(map, st, faces, p, u, 0.95, 0.95, podium, podium + 0.45, _lc(map, 0.92))
		var hh := 10.5 if tall else 0.5 + 0.35 * float(posmod(roundi(p.x * 3.0 + p.y * 7.0), 6))
		_lm_column(map, st, faces, p, 0.75, podium + 0.45, podium + 0.45 + hh, _lc(map, 0.97))
		if tall:
			_lm_box(map, st, faces, p, u, 1.0, 1.0, podium + 0.45 + hh, podium + 0.45 + hh + 1.1, _lc(map, 0.9))
	var top := podium + 0.45 + 10.5 + 1.1
	var a_mid := (standing[0] + standing[2]) * 0.5
	_lm_box(map, st, faces, a_mid, u, standing[0].distance_to(standing[2]) * 0.5 + 1.0, 0.9, top, top + 1.3, _lc(map, 0.86))
	# (Drums of the fallen columns lying on the podium: cover on the open top.)
	for i in 3:
		var p := pc + u * (-lu * 0.4 + i * lu * 0.5) + v * (lv * (0.35 if i % 2 == 0 else -0.3))
		_lm_box(map, st, faces, p, u.rotated(0.6 * i + 0.3), 0.8, 0.75, podium, podium + 1.5, _lc(map, 0.9))


## Amman's Nymphaeum (191 AD), the great fountain downtown: what stands of its two-storey wall of
## niches, a half dome's apse in the middle and a niche either side on each storey between columns,
## its ledges, the wall returning at both ends, columns before it (some broken off) and the low
## wall of the pool along the street, open in the middle.
static func _nymphaeum(map: CityMap, st: SurfaceTool, faces: PackedVector3Array, poly: PackedVector2Array) -> void:
	var rect := min_rect(poly)
	var c: Vector2 = rect["centre"]
	var u: Vector2 = rect["axis"]
	var half: Vector2 = rect["half"] - Vector2(0.4, 0.4)
	var v := Vector2(-u.y, u.x)
	# The front is the long side nearer a street; the wall stands along the other.
	if _street_distance(map, c + v * half.y) < _street_distance(map, c - v * half.y):
		v = -v
	var thick := 2.4
	var wall_h := 13.0
	var back := c - v * (half.y - thick * 0.5)
	var hu := half.x - 1.0
	_lm_box(map, st, faces, back, u, hu, thick * 0.5, 0.0, wall_h, _lc(map, 0.9))
	var face := c - v * (half.y - thick)
	var none := PackedVector3Array()
	var dark := Color(0.28, 0.25, 0.22)
	# The niches: dark recesses, a round head on each (the centre one an apse of 9 m).
	var niches: Array = [[0.0, 3.8, 0.0, 9.0]]
	for sgn: float in [-1.0, 1.0]:
		niches.append([sgn * hu * 0.55, 1.6, 0.6, 4.6])
		niches.append([sgn * hu * 0.55, 1.3, 7.6, 3.4])
		niches.append([sgn * hu * 0.85, 1.2, 1.0, 3.8])
	for nn: Array in niches:
		var nx: float = nn[0]
		var nw: float = nn[1]
		var y0: float = nn[2]
		var nh: float = nn[3]
		var p := face + v * 0.03 + u * nx
		var a := p - u * nw
		var b := p + u * nw
		map._quad_facing(st, none, _v3(a, y0), _v3(b, y0), _v3(b, y0 + nh), _v3(a, y0 + nh), _v3(v, 0.0), dark)
		var segs := 8
		for i in segs:
			var t0 := PI * i / segs
			var t1 := PI * (i + 1) / segs
			var q0 := Vector3(p.x, y0 + nh, p.y) + _v3(u * cos(t0) * nw, sin(t0) * nw)
			var q1 := Vector3(p.x, y0 + nh, p.y) + _v3(u * cos(t1) * nw, sin(t1) * nw)
			_lm_tri(st, _v3(p, y0 + nh), q0, q1, _v3(v, 0.0), dark)
		# Pilasters either side of each.
		for sgn: float in [-1.0, 1.0]:
			_lm_box(map, st, none, face + v * 0.25 + u * (nx + sgn * (nw + 0.45)), u, 0.4, 0.25, y0, y0 + nh + nw * 0.6, _lc(map, 0.96))
	# The ledges between the storeys and the cornice.
	_lm_box(map, st, faces, face + v * 0.4, u, hu, 0.4, 6.9, 7.5, _lc(map, 0.98))
	_lm_box(map, st, faces, face + v * 0.4, u, hu, 0.4, wall_h - 0.7, wall_h, _lc(map, 0.98))
	# The wall returning at each end toward the street.
	for sgn: float in [-1.0, 1.0]:
		_lm_box(map, st, faces, face + v * 3.0 + u * sgn * (hu - 1.2), u, 1.2, 3.0, 0.0, 10.0, _lc(map, 0.88))
	# The columns before it, four whole and two broken.
	var n_col := 6
	for i in n_col:
		var at := face + v * 4.2 + u * (-hu + 3.6 + i * (hu * 2.0 - 7.2) / (n_col - 1))
		var hh := 7.4 if i in [0, 2, 3, 5] else (2.4 if i == 1 else 3.6)
		_lm_box(map, st, faces, at, u, 0.7, 0.7, 0.0, 0.5, _lc(map, 0.92))
		_lm_column(map, st, faces, at, 0.5, 0.5, 0.5 + hh, _lc(map, 0.97))
		if hh > 7.0:
			_lm_box(map, st, faces, at, u, 0.75, 0.75, 0.5 + hh, 0.5 + hh + 0.7, _lc(map, 0.9))
	# The pool's low wall along the front, open in the middle.
	var front := c + v * (half.y - 0.4)
	for sgn: float in [-1.0, 1.0]:
		var mid := front + u * sgn * (hu * 0.5 + 1.25)
		_lm_box(map, st, faces, mid, u, hu * 0.5 - 1.25, 0.35, 0.0, 0.8, _lc(map, 0.9))


## Beirut's Egg (the 1960s cinema of the City Center, never finished, its shell scarred by the war):
## a long shell of bare concrete rising from a plinth, round at one end and cut open at the other.
static func _egg(map: CityMap, st: SurfaceTool, faces: PackedVector3Array, poly: PackedVector2Array) -> void:
	var rect := min_rect(poly)
	var c: Vector2 = rect["centre"]
	var u: Vector2 = rect["axis"]
	var half: Vector2 = rect["half"] - Vector2(0.3, 0.3)
	var v := Vector2(-u.y, u.x)
	# The open end is the wider: u from it toward the round end.
	var span := func(end: float) -> float:
		var lo := INF
		var hi := -INF
		for p in poly:
			var q := p - c
			if absf(q.dot(u) - end * half.x) < 3.0:
				lo = minf(lo, q.dot(v))
				hi = maxf(hi, q.dot(v))
		return hi - lo if hi > lo else 0.0
	if float(span.call(1.0)) > float(span.call(-1.0)):
		u = -u
		v = -v
	var plinth := 3.0
	_lm_box(map, st, faces, c, u, half.x, half.y, 0.0, plinth, _lc(map, 0.75))
	var h_max := 13.0
	var along := 14
	var around := 14
	var none := PackedVector3Array()
	var pt := func(s: float, th: float, scale: float) -> Vector3:
		var f := sqrt(maxf(0.0, 1.0 - pow(s, 2.4)))
		var w := half.y * f * scale
		var p := c + u * (-half.x + s * half.x * 2.0) + v * (cos(th) * w)
		return Vector3(p.x, plinth + sin(th) * h_max * f * scale, p.y)
	for i in along:
		var s0 := float(i) / along
		var s1 := float(i + 1) / along
		for j in around:
			var t0 := PI * j / around
			var t1 := PI * (j + 1) / around
			var k := 0.8 + 0.12 * float(posmod(i * 5 + j * 3, 4)) / 3.0
			var a: Vector3 = pt.call(s0, t0, 1.0)
			var b: Vector3 = pt.call(s1, t0, 1.0)
			var cc: Vector3 = pt.call(s1, t1, 1.0)
			var d: Vector3 = pt.call(s0, t1, 1.0)
			var mid: Vector3 = pt.call((s0 + s1) * 0.5, (t0 + t1) * 0.5, 1.0)
			var axis_pt := Vector3(mid.x, plinth, mid.z)
			var out := (mid - axis_pt).normalized()
			map._quad_facing(st, faces, a, b, cc, d, out, _lc(map, k))
			# Its inside, seen through the open end: darker.
			var ai: Vector3 = pt.call(s0, t0, 0.92)
			var bi: Vector3 = pt.call(s1, t0, 0.92)
			var ci: Vector3 = pt.call(s1, t1, 0.92)
			var di: Vector3 = pt.call(s0, t1, 0.92)
			map._quad_facing(st, none, ai, bi, ci, di, -out, _lc(map, 0.45))
	# The rim of the open end.
	for j in around:
		var t0 := PI * j / around
		var t1 := PI * (j + 1) / around
		map._quad_facing(st, faces, pt.call(0.0, t0, 0.92), pt.call(0.0, t0, 1.0), pt.call(0.0, t1, 1.0), pt.call(0.0, t1, 0.92), _v3(-u, 0.0), _lc(map, 0.7))


## A gate block (a city gate, a Roman arch): the rectangle round `c` (`hu` either way along `u`,
## its face; `hv` either way across, its depth, the way one walks through), `h` high, with arched
## passages right through it: each [offset along u, half width, spring height] (a round arch on
## it). Its piers, the faces over the arches, the arches' undersides, its top and a cornice, drawn
## and into `faces`; nothing in a passage below its arch.
static func _arched_gate(map: CityMap, st: SurfaceTool, faces: PackedVector3Array, c: Vector2, u: Vector2, hu: float, hv: float,
		h: float, arches: Array, col: Color) -> void:
	var v := Vector2(-u.y, u.x)
	arches.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var x := -hu
	var segs := 12
	for a: Array in arches:
		var o := float(a[0])
		var w := float(a[1])
		var s := float(a[2])
		if o - w - x > 0.05:
			_lm_box(map, st, faces, c + u * ((x + o - w) * 0.5), u, (o - w - x) * 0.5, hv, 0.0, h, col)
		x = o + w
		var dark := Color(col.r * 0.72, col.g * 0.72, col.b * 0.72)
		for k in segs:
			var t0 := PI - PI * k / segs
			var t1 := PI - PI * (k + 1) / segs
			var p0 := Vector2(o + w * cos(t0), s + w * sin(t0))
			var p1 := Vector2(o + w * cos(t1), s + w * sin(t1))
			for side: float in [-1.0, 1.0]:
				var e := c + v * (hv * side)
				map._quad_facing(st, faces, _v3(e + u * p0.x, p0.y), _v3(e + u * p1.x, p1.y), _v3(e + u * p1.x, h), _v3(e + u * p0.x, h),
					_v3(v * side, 0.0), col)
			# The arch's underside, facing in and down to its middle.
			var mid := (p0 + p1) * 0.5
			var inw := (Vector2(o, s) - mid).normalized()
			map._quad_facing(st, faces, _v3(c + u * p0.x - v * hv, p0.y), _v3(c + u * p1.x - v * hv, p1.y), _v3(c + u * p1.x + v * hv, p1.y),
				_v3(c + u * p0.x + v * hv, p0.y), Vector3(u.x * inw.x, inw.y, u.y * inw.x), dark)
		# Its top over the arch.
		map._quad_facing(st, faces, _v3(c + u * (o - w) - v * hv, h), _v3(c + u * (o + w) - v * hv, h), _v3(c + u * (o + w) + v * hv, h),
			_v3(c + u * (o - w) + v * hv, h), Vector3.UP, col)
	if hu - x > 0.05:
		_lm_box(map, st, faces, c + u * ((x + hu) * 0.5), u, (hu - x) * 0.5, hv, 0.0, h, col)
	# The cornice: a band standing out a little round the top.
	_lm_box(map, st, faces, c, u, hu + 0.25, hv + 0.25, h, h + 0.55, Color(col.r * 0.9, col.g * 0.9, col.b * 0.9))


## Merlons along both faces of a gate's top (the Ayyubid gates' battlements).
static func _merlons(map: CityMap, st: SurfaceTool, faces: PackedVector3Array, c: Vector2, u: Vector2, hu: float, hv: float, y: float, col: Color) -> void:
	var v := Vector2(-u.y, u.x)
	var n := maxi(2, floori(hu * 2.0 / 1.7))
	for i in n:
		var x := -hu + 0.45 + i * (hu * 2.0 - 0.9) / maxf(1.0, n - 1)
		for side: float in [-1.0, 1.0]:
			_lm_box(map, st, faces, c + u * x + v * (hv - 0.3) * side, u, 0.42, 0.3, y, y + 1.0, col)


## The nearest street to `p`: [the closest point on its centre line, its direction there, its width].
static func _nearest_street(map: CityMap, p: Vector2) -> Array:
	var best := INF
	var out := [p, Vector2.RIGHT, 6.0]
	for s: Dictionary in map.data["streets"]:
		var pts: Array = s["pts"]
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			if a.distance_to(b) < 0.05:
				continue
			var q := Geometry2D.get_closest_point_to_segment(p, a, b)
			if p.distance_to(q) < best:
				best = p.distance_to(q)
				out = [q, (b - a).normalized(), float(s["width"])]
	return out


## Damascus's Bab Sharqi, the East Gate where Straight Street ends (Roman, 2nd century): three round
## arches through a block of dressed stone, the middle one high and wide over the street, a lower
## one either side. The footprint is the gate; the middle arch is put on the street's line.
static func _bab_sharqi(map: CityMap, st: SurfaceTool, faces: PackedVector3Array, poly: PackedVector2Array) -> void:
	var rect := min_rect(poly)
	var c: Vector2 = rect["centre"]
	var u: Vector2 = rect["axis"]
	var half: Vector2 = rect["half"]
	var o := clampf((_nearest_street(map, c)[0] as Vector2 - c).dot(u), -half.x + 7.5, half.x - 7.5)
	_arched_gate(map, st, faces, c, u, half.x, maxf(half.y, 2.6), 11.5,
		[[o, 2.7, 6.2], [o - 6.3, 1.45, 3.7], [o + 6.3, 1.45, 3.7]], _lc(map, 0.95))


## Damascus's Bab Touma (Thomas's Gate, Ayyubid, 1227): a tall square block of stone with one
## round-arched passage through it and battlements along its top.
static func _bab_touma(map: CityMap, st: SurfaceTool, faces: PackedVector3Array, poly: PackedVector2Array) -> void:
	var rect := min_rect(poly)
	var c: Vector2 = rect["centre"]
	var u: Vector2 = rect["axis"]
	var half: Vector2 = rect["half"]
	# (The passage the short way through, as through a wall.)
	var hu := clampf(half.x, 5.0, 9.0)
	var hv := clampf(half.y, 2.5, 5.0)
	var o := clampf((_nearest_street(map, c)[0] as Vector2 - c).dot(u), -hu + 3.5, hu - 3.5)
	_arched_gate(map, st, faces, c, u, hu, hv, 11.0, [[o, 2.1, 4.2]], _lc(map, 0.93))
	_merlons(map, st, faces, c, u, hu, hv, 11.55, _lc(map, 0.9))


## The Temple of Jupiter's gateways (Roman, 1st to 3rd century): what stands is a row of tall
## Corinthian columns carrying their beam, the middle of it bent up into an arch, where Souq
## al-Hamidiyya ends before the Umayyad Mosque (its west propylaeum); a few columns of its east
## gate by Bab Jairun. Drawn across the street that runs through them, the street left open.
const COLUMN_H := 12.5
static func _propylaeum(map: CityMap, st: SurfaceTool, faces: PackedVector3Array, poly: PackedVector2Array, arched: bool) -> void:
	var rect := min_rect(poly)
	var c: Vector2 = rect["centre"]
	var half: Vector2 = rect["half"]
	var near: Array = _nearest_street(map, c)
	# (The row across the street; on its line when it runs within the footprint.)
	var d: Vector2 = near[1]
	var u := d.orthogonal()
	var along := (near[0] as Vector2 - c).dot(u)
	var reach := maxf(half.x, half.y)
	var mid := c + u * (along if absf(along) < reach else 0.0)
	var gap := clampf(float(near[2]) * 0.5 + 0.4, 2.6, 4.2)
	var col := _lc(map, 0.97)
	var spots: Array[float] = []
	var x := gap
	var count := 3 if arched else 2
	for i in count:
		spots.append(-x)
		spots.append(x)
		x += 3.4
	var top := COLUMN_H
	for s in spots:
		var p := mid + u * s
		_lm_box(map, st, faces, p, u, 0.95, 0.95, 0.0, 0.9, _lc(map, 0.9))
		_lm_column(map, st, faces, p, 0.62, 0.9, top - 0.9, col)
		# The capital: a block wider than the shaft.
		_lm_box(map, st, faces, p, u, 0.9, 0.9, top - 0.9, top, _lc(map, 0.88))
	# The beam on each side's columns, and over the middle the arch rising from it.
	var outer := x - 3.4
	for side: float in [-1.0, 1.0]:
		_lm_box(map, st, faces, mid + u * (side * (gap + outer) * 0.5), u, (outer - gap) * 0.5 + 1.0, 1.0, top, top + 1.6, _lc(map, 0.86))
	if arched:
		_arched_gate(map, st, faces, mid, u, gap + 1.0, 1.0, top + gap + 2.4, [[0.0, gap, top]], _lc(map, 0.86))
	else:
		_lm_box(map, st, faces, mid, u, gap + 1.0, 1.0, top, top + 1.6, _lc(map, 0.86))


# --- Wires and lanterns over the lanes --------------------------------------------------------

## The wires strung across the lanes from wall to wall, sagging, and an iron lantern on a bracket
## here and there: the Old City's lanes and Beirut's streets (its bundles of generator cables) look
## bare without them. Every WIRE_STEP along a street up to WIRE_MAX_SPAN wide between its walls
## (not the covered souqs, nor a mosque, church, fort or landmark), one to WIRES_BY_CITY wires
## under the lower roof. Drawn only, no collision; in WIRE_CELL squares seen to WIRE_SEEN past their square (none from
## the plane), the lanterns' glass in the street lamps' glass (lit at night with theirs).
const WIRE_STEP := 9.0
const WIRE_MAX_SPAN := 18.0
const WIRE_CELL := 160.0
const WIRE_SEEN := 100.0
const WIRE_SEGS := 6
const WIRE_R := 0.022
const WIRE_LOW := 3.8
const WIRE_COL := Color(0.045, 0.045, 0.045)
const WIRES_BY_CITY := {"Damascus": 2, "Beirut": 4, "Amman": 1}
const LANTERN_EVERY := 3
const LANTERN_CITIES := ["Damascus"]
const LANTERN_Y := 3.5
const IRON := Color(0.06, 0.06, 0.055)
const NO_WIRES_KINDS := ["mosque", "worship", "fort"]
static func lane_wires(map: CityMap) -> int:
	if map.server_only or MapKit.bare:
		return 0
	var most := int(WIRES_BY_CITY.get(String(map.data.get("city", "")), 1))
	# (Iron lanterns on brackets are the Old City's: Beirut and Amman have street lamps, and a
	# lantern's glass is a second batch for each square of wires.)
	var lanterns := String(map.data.get("city", "")) in LANTERN_CITIES
	var cells := {}
	var made := 0
	var spots: Array = []
	for s: Dictionary in map.data["streets"]:
		var w := float(s["width"])
		if w > WIRE_MAX_SPAN or String(s.get("kind", "")) == "steps":
			continue
		var name := String(s.get("name", ""))
		if VAULT_NAMES.any(func(v: String) -> bool: return name.contains(v)):
			continue
		var pts: Array = s["pts"]
		var carry := 4.0
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var d := a.distance_to(b)
			if d < 0.5:
				continue
			var dir := (b - a) / d
			var n := dir.orthogonal()
			var t := carry
			while t < d:
				var p := a + dir * t
				t += WIRE_STEP
				if absf(p.x) > map._half.x or absf(p.y) > map._half.y or map._in_building(p):
					continue
				var l := _wall_hit(map, p, n, w * 0.5 + 4.0)
				var r := _wall_hit(map, p, -n, w * 0.5 + 4.0)
				if l.is_empty() or r.is_empty():
					continue
				var pa: Vector2 = l[0]
				var pb: Vector2 = r[0]
				var span := pa.distance_to(pb)
				var top := minf(float(l[1]), float(r[1])) - 0.5
				if span < 2.0 or span > WIRE_MAX_SPAN or top < WIRE_LOW:
					continue
				var hh := posmod(hash(Vector2i(roundi(p.x * 4.0), roundi(p.y * 4.0))), 1000000)
				var key := Vector2i(floori(p.x / WIRE_CELL), floori(p.y / WIRE_CELL))
				if not cells.has(key):
					var iron := SurfaceTool.new()
					iron.begin(Mesh.PRIMITIVE_TRIANGLES)
					var glass := SurfaceTool.new()
					glass.begin(Mesh.PRIMITIVE_TRIANGLES)
					cells[key] = [iron, glass, 0]
				var cell: Array = cells[key]
				for k in 1 + hh % most:
					var y0 := minf(top, WIRE_LOW + 0.3 + float((hh / (7 + k)) % 28) / 10.0)
					var y1 := clampf(y0 + float((hh / (13 + k)) % 11) / 10.0 - 0.5, WIRE_LOW, top)
					# (A bundle's wires a hand apart along the lane, not one on another.)
					var off := dir * (0.12 * float(k))
					_wire(cell[0], _v3(pa + off, y0), _v3(pb + off, y1), 0.2 + span * 0.035 + 0.12 * float(k))
				if lanterns and (hh / 31) % LANTERN_EVERY == 0:
					var at := pa if (hh / 3) % 2 == 0 else pb
					_lantern(cell[0], cell[1], at, (p - at).normalized())
					cell[2] = int(cell[2]) + 1
				spots.append([p, dir])
				made += 1
			carry = t - d
	# (Where they hang, the lane's point and its way, for screenshot tools.)
	map.set_meta("lane_wire_spots", spots)
	if made == 0:
		return 0
	if CityMap._lamp_glow == null:
		CityMap._lamp_mesh()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.8
	for key: Vector2i in cells:
		var cell: Array = cells[key]
		var mesh := (cell[0] as SurfaceTool).commit()
		mesh.surface_set_material(0, mat)
		if int(cell[2]) > 0:
			(cell[1] as SurfaceTool).commit(mesh)
			mesh.surface_set_material(1, CityMap._lamp_glow)
		var mi := MeshInstance3D.new()
		mi.name = "LaneWires_%d_%d" % [key.x, key.y]
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# (To WIRE_SEEN past the edge of its square, measured to its middle: in 80 m squares a
		# street view in Beirut drew nine batches of wires.)
		mi.visibility_range_end = WIRE_SEEN + WIRE_CELL * 0.71
		map.add_child(mi)
	return made


## Where a lane's wall is, out from `p` along `n` within `reach`: [the point on its face, the
## building's height], or [] (none, or not one to hang a wire on).
static func _wall_hit(map: CityMap, p: Vector2, n: Vector2, reach: float) -> Array:
	var s := 0.4
	while s <= reach:
		var q := p + n * s
		for e: Array in map._near(q):
			if not Geometry2D.is_point_in_polygon(q, e[1]):
				continue
			var b: Dictionary = e[2]
			if String(b["kind"]) in NO_WIRES_KINDS or String(b.get("name", "")) in LANDMARKS or closed(b):
				return []
			# (Back to the face, by halves.)
			var lo := s - 0.4
			var hi := s
			for i in 4:
				var mid := (lo + hi) * 0.5
				if Geometry2D.is_point_in_polygon(p + n * mid, e[1]):
					hi = mid
				else:
					lo = mid
			return [p + n * (lo - 0.03), float(b["height"])]
		s += 0.4
	return []


## One wire from `a` to `b`, sagging by `sag` in its middle: WIRE_SEGS lengths, each two thin strips
## crossed (one flat, one upright), so it shows from the side and from below.
static func _wire(st: SurfaceTool, a: Vector3, b: Vector3, sag: float) -> void:
	var side := (b - a).cross(Vector3.UP).normalized() * WIRE_R
	var up := Vector3.UP * WIRE_R
	var prev := a
	for j in range(1, WIRE_SEGS + 1):
		var u := float(j) / float(WIRE_SEGS)
		var q := a.lerp(b, u) - Vector3(0.0, sag * 4.0 * u * (1.0 - u), 0.0)
		_strip(st, prev - side, prev + side, q + side, q - side, Vector3.UP, WIRE_COL)
		_strip(st, prev - up, prev + up, q + up, q - up, side.normalized(), WIRE_COL)
		prev = q
	return


static func _strip(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color) -> void:
	for v: Vector3 in [a, b, c, a, c, d]:
		st.set_color(col)
		st.set_normal(n)
		st.add_vertex(v)


## An iron lantern on a bracket from the wall at `at`, `out` into the lane: the arm, a rod down, the
## cap and the glass under it.
static func _lantern(iron: SurfaceTool, glass: SurfaceTool, at: Vector2, out: Vector2) -> void:
	var y := LANTERN_Y
	var tip := at + out * 0.6
	_box(iron, (at + tip) * 0.5, out, 0.3, 0.03, y + 0.5, y + 0.56, IRON)
	_box(iron, at + out * 0.08, out, 0.06, 0.06, y + 0.2, y + 0.62, IRON)
	_box(iron, tip, out, 0.015, 0.015, y + 0.3, y + 0.5, IRON)
	_box(iron, tip, out, 0.16, 0.16, y + 0.22, y + 0.3, IRON)
	_box(glass, tip, out, 0.11, 0.11, y - 0.1, y + 0.22, Color.WHITE)
	_box(iron, tip, out, 0.13, 0.13, y - 0.16, y - 0.1, IRON)


## A box `hu` by `hv` (half sizes) round `c`, `u` its long way, from y0 to y1, all six sides.
static func _box(st: SurfaceTool, c: Vector2, u: Vector2, hu: float, hv: float, y0: float, y1: float, col: Color) -> void:
	var v := Vector2(-u.y, u.x)
	var k: Array[Vector2] = [c - u * hu - v * hv, c + u * hu - v * hv, c + u * hu + v * hv, c - u * hu + v * hv]
	for i in 4:
		var a := k[i]
		var b := k[(i + 1) % 4]
		var o := ((a + b) * 0.5 - c).normalized()
		_strip(st, _v3(a, y0), _v3(b, y0), _v3(b, y1), _v3(a, y1), Vector3(o.x, 0.0, o.y), col)
	_strip(st, _v3(k[0], y1), _v3(k[1], y1), _v3(k[2], y1), _v3(k[3], y1), Vector3.UP, col)
	_strip(st, _v3(k[0], y0), _v3(k[1], y0), _v3(k[2], y0), _v3(k[3], y0), Vector3.DOWN, col)


## The Roman arch on Straight Street (the Via Recta's, 2nd century, set up again in the 1950s by
## Bab Sharqi's end of the street): one round arch of dressed stone over the street on two piers, a
## column against each pier's faces. Its footprint is one pier (the other is "Roman Arch pier"); the
## street is found from it and left open.
static func _roman_arch(map: CityMap, st: SurfaceTool, faces: PackedVector3Array, poly: PackedVector2Array) -> void:
	var c := CityMap._centroid(poly)
	var ns := _nearest_street(map, c)
	var mid: Vector2 = ns[0]
	var d: Vector2 = ns[1]
	var u := d.orthogonal()
	var gap := clampf(c.distance_to(mid) - 0.9, 2.2, 3.4)
	var h := 9.5
	var spring := minf(5.4, h - 1.6 - gap)
	_arched_gate(map, st, faces, mid, u, gap + 1.8, 1.3, h, [[0.0, gap, spring]], _lc(map, 0.95))
	for side: float in [-1.0, 1.0]:
		for face: float in [-1.0, 1.0]:
			var at := mid + u * (side * (gap + 0.9)) + d * (face * 1.55)
			_lm_box(map, st, faces, at, u, 0.5, 0.5, 0.0, 0.7, _lc(map, 0.88))
			_lm_column(map, st, faces, at, 0.36, 0.7, spring - 0.3, _lc(map, 0.97))
			_lm_box(map, st, faces, at, u, 0.48, 0.48, spring - 0.3, spring + 0.1, _lc(map, 0.9))


## Marjeh Square's monument (1907, for the Damascus to Medina telegraph): a bronze column on a stone
## pedestal, a little bronze mosque at its top.
static func _marjeh_column(map: CityMap, st: SurfaceTool, faces: PackedVector3Array, poly: PackedVector2Array) -> void:
	var c := CityMap._centroid(poly)
	var u := Vector2.RIGHT
	_lm_box(map, st, faces, c, u, 1.9, 1.9, 0.0, 0.5, _lc(map, 0.9))
	_lm_box(map, st, faces, c, u, 1.35, 1.35, 0.5, 3.2, _lc(map, 0.97))
	_lm_box(map, st, faces, c, u, 1.6, 1.6, 3.2, 3.55, _lc(map, 0.92))
	var br := _part_st(map, "Marjeh Column", "bronze")
	var col := Color(0.9, 0.9, 0.85)
	_lm_column(map, br, faces, c, 0.62, 3.55, 4.0, col)
	_lm_column(map, br, faces, c, 0.42, 4.0, 12.4, col)
	_lm_box(map, br, faces, c, u, 0.7, 0.7, 12.4, 12.8, col)
	_lm_box(map, br, faces, c, u, 0.55, 0.55, 12.8, 13.5, col)
	for k in 3:
		_lm_column(map, br, faces, c, 0.5 - 0.15 * float(k), 13.5 + 0.25 * float(k), 13.75 + 0.25 * float(k), col)
	_lm_column(map, br, faces, c, 0.04, 14.25, 14.7, col)
	for corner: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		_lm_column(map, br, faces, c + corner * 0.48, 0.06, 12.8, 14.0, col)


## Beirut's Martyrs' Monument (Marino Mazzacurati, 1960) in Martyrs' Square: on a stone pedestal, a
## woman holding a torch high with her other arm round a young man; below, against the pedestal's
## front, one fallen and one rising. In bronze, facing down the square (south).
static func _martyrs(map: CityMap, st: SurfaceTool, faces: PackedVector3Array, poly: PackedVector2Array) -> void:
	var c := CityMap._centroid(poly)
	var f := Vector2(0.0, 1.0)
	var u := f.orthogonal()
	_lm_box(map, st, faces, c, u, 3.2, 3.2, 0.0, 0.5, _lc(map, 0.9))
	_lm_box(map, st, faces, c, u, 2.6, 2.6, 0.5, 1.0, _lc(map, 0.94))
	_lm_box(map, st, faces, c, u, 1.3, 1.1, 1.0, 4.6, _lc(map, 0.97))
	_lm_box(map, st, faces, c, u, 1.5, 1.3, 4.6, 4.9, _lc(map, 0.92))
	var br := _part_st(map, "Martyrs' Monument", "bronze")
	var col := Color(0.9, 0.9, 0.85)
	_figure(map, br, faces, c + u * 0.35, f, 4.9, 3.4, true, true)
	_figure(map, br, faces, c - u * 0.45 - f * 0.1, f, 4.9, 2.9, false, false)
	# The fallen one, lying along the pedestal's foot, and one rising on a knee.
	var low := c + f * 1.7
	_lm_box(map, br, faces, low - u * 0.4, u, 0.85, 0.28, 1.0, 1.32, col)
	_lm_column(map, br, faces, low + u * 0.6, 0.14, 1.0, 1.42, col)
	_figure(map, br, faces, c + f * 1.5 + u * 1.5, f, 1.0, 1.7, false, false)


## A standing figure in bronze, `h` tall from `y0`, facing `f`: a robe or two legs, the body, the head,
## an arm down and, with `arm_up`, the other raised with a torch in its hand.
static func _figure(map: CityMap, st: SurfaceTool, faces: PackedVector3Array, at: Vector2, f: Vector2, y0: float, h: float,
		robed: bool, arm_up: bool) -> void:
	var col := Color(0.9, 0.9, 0.85)
	var s := f.orthogonal()
	var y := func(k: float) -> float: return y0 + h * k
	if robed:
		_lm_column(map, st, faces, at, 0.27 * h / 3.0, y.call(0.0), y.call(0.5), col)
	else:
		for side: float in [-1.0, 1.0]:
			_lm_column(map, st, faces, at + s * (side * 0.11 * h / 3.0), 0.1 * h / 3.0, y.call(0.0), y.call(0.48), col)
	_lm_column(map, st, faces, at, 0.21 * h / 3.0, y.call(0.46), y.call(0.62), col)
	_lm_column(map, st, faces, at, 0.24 * h / 3.0, y.call(0.62), y.call(0.8), col)
	_lm_column(map, st, faces, at, 0.06 * h / 3.0, y.call(0.8), y.call(0.85), col)
	_lm_column(map, st, faces, at + f * 0.02, 0.1 * h / 3.0, y.call(0.85), y.call(0.97), col)
	_lm_box(map, st, faces, at + s * (0.3 * h / 3.0), s, 0.06 * h / 3.0, 0.07 * h / 3.0, y.call(0.5), y.call(0.79), col)
	if arm_up:
		var hand := at - s * (0.28 * h / 3.0)
		_lm_box(map, st, faces, hand, s, 0.06 * h / 3.0, 0.07 * h / 3.0, y.call(0.74), y.call(1.12), col)
		_lm_column(map, st, faces, hand, 0.05, y.call(1.1), y.call(1.2), col)
		_lm_column(map, st, faces, hand, 0.11, y.call(1.2), y.call(1.27), col)
	else:
		_lm_box(map, st, faces, at - s * (0.3 * h / 3.0), s, 0.06 * h / 3.0, 0.07 * h / 3.0, y.call(0.5), y.call(0.79), col)


# --- The souqs' shops -----------------------------------------------------------------------------

## Damascus's and Amman's shops at the street: the souqs (Souq al-Hamidiyya, Medhat Pasha's, Amman's
## Souq) lined with small shops in the ground floor of the old houses, fewer along the busy streets
## and fewer still in the lanes. Each bay a steel roller shutter painted and worn (down, it is a city
## at war), or rolled up over the shop: a dark room with shelves of goods, sacks of spice, crates of
## fruit or cloth hung out in front of some, a sign over it (the project's own signs, no brands).
## Amman's newer blocks keep their glass shopfronts (CityMap._shopfront): signs over half their bays
## and goods out in front of some. Iron lanterns between the souqs' shops. Drawn only (no collision,
## the same on every machine), shadows off, one mesh a SOUQ_CELL with three surfaces (the painted
## things, the signs, the lanterns' glass).
const SOUQ_WORDS := ["souq", "souk", "سوق"]
## Of the walls facing such a street, this share in a hundred has shops.
const SOUQ_SHARE := 85
const BUSY_SHARE := 35
const LANE_SHARE := 12
const BUSY_KINDS := ["primary", "secondary", "tertiary", "pedestrian", "living_street", "unclassified"]
const LANE_KINDS := ["residential", "service"]
## How far a wall may stand from the street's edge; the bays' measures (metres).
const SOUQ_REACH := 5.0
const SOUQ_BAY_W := 2.8
const SOUQ_BAY_H := 2.5
## (Out from the wall in front of a ground-floor window's frame and shutters.)
const SOUQ_OUT := 0.22
## Of the bays, this share in a hundred is shut.
const SOUQ_SHUT := 55
## Their paint, faded by the sun (the clean colours read as plastic toys from the street).
const SOUQ_PAINT := [Color(0.4, 0.45, 0.41), Color(0.38, 0.42, 0.46), Color(0.5, 0.5, 0.48), Color(0.46, 0.37, 0.31),
	Color(0.58, 0.56, 0.51), Color(0.43, 0.45, 0.37), Color(0.33, 0.35, 0.38)]
const SOUQ_BACK := Color(0.13, 0.11, 0.09)
const SOUQ_WOOD := Color(0.4, 0.28, 0.17)
## The goods on the shelves and in the sacks: spices (sumac red, turmeric, cumin, za'atar green,
## pepper), dried fruit, cloth, tins.
const SOUQ_GOODS := [Color(0.55, 0.12, 0.1), Color(0.85, 0.6, 0.12), Color(0.5, 0.33, 0.16), Color(0.35, 0.4, 0.15),
	Color(0.2, 0.16, 0.13), Color(0.75, 0.45, 0.25), Color(0.25, 0.35, 0.6), Color(0.8, 0.78, 0.7), Color(0.6, 0.2, 0.35)]
const SOUQ_SACK := Color(0.66, 0.57, 0.42)
const SOUQ_CARDBOARD := Color(0.55, 0.42, 0.28)
## The signs: the project's own street signs in one picture (tools/assets/hijazi_sign_atlas.py, which
## prints these places and shapes; Jeddah's shops use it too), all but the one that names Riyadh.
const SIGN_ATLAS := "res://assets/ui/street/hijazi_sign_atlas.jpg"
const SIGN_UV := [
	Rect2(0.0039, 0.0039, 0.4590, 0.1777),
	Rect2(0.5039, 0.0039, 0.4590, 0.1699),
	Rect2(0.5039, 0.1777, 0.4590, 0.1572),
	Rect2(0.0039, 0.1855, 0.4590, 0.1758),
	Rect2(0.5039, 0.3389, 0.4590, 0.2725),
	Rect2(0.0039, 0.3652, 0.4590, 0.2695),
	Rect2(0.5039, 0.6152, 0.4590, 0.2510),
	Rect2(0.0039, 0.6387, 0.4590, 0.1836),
	Rect2(0.0039, 0.8262, 0.2930, 0.1699),
	Rect2(0.5039, 0.8701, 0.4033, 0.1260),
]
const SIGN_ASPECT := [2.586, 2.695, 2.926, 2.612, 1.684, 1.701, 1.829, 2.498, 1.724, 3.2]
const SOUQ_SIGNS := [0, 1, 2, 3, 4, 5, 6, 7, 9]
## The same signs with a plain white patch in the empty corner by the last one (our own: the
## atlas above, the patch painted in), which the painted parts sample at SOUQ_WHITE_UV.
const SOUQ_SHOPS_SHADER := preload("res://scenes/maps/souq_shops.gdshader")
const SOUQ_ATLAS := "res://assets/models/damascene_signs/levant_sign_atlas.jpg"
const SOUQ_WHITE_UV := Vector2(0.4, 0.923)
const SOUQ_CELL := 240.0
const SOUQ_SEEN := [90.0, 120.0, 150.0, 180.0]
## Kept off the middle of a house's door wall and its longest (its door or the town's sign there).
const SOUQ_DOOR_CLEAR := 1.8


## Draws them; {bays, open, signs, goods, lanterns, glass_signs} (the map's meta "souq_shops").
static func souq_shops(map: CityMap) -> Dictionary:
	var counts := {"bays": 0, "open": 0, "signs": 0, "goods": 0, "lanterns": 0, "glass_signs": 0}
	var city := String(map.data.get("city", ""))
	if map.server_only or MapKit.bare or not city in ["Damascus", "Amman", "Beirut"]:
		return counts
	var settings: Node = map.get_tree().root.get_node_or_null("Settings") if map.is_inside_tree() else null
	var level := clampi(int(settings.graphics) if settings else 1, 0, 3)
	var area := Rect2(map.play_centre() - map.play_half(), map.play_half() * 2.0).grow(60.0)
	# The shop streets' pieces, [a, b, reach, share, souq], found by 30 m cells.
	var segs: Array = []
	var grid := {}
	for s: Dictionary in map.data["streets"]:
		var kind := String(s.get("kind", ""))
		var names := (String(s.get("name", "")) + " " + String(s.get("name_ar", ""))).to_lower()
		var souq := SOUQ_WORDS.any(func(w: String) -> bool: return names.contains(w))
		var share := SOUQ_SHARE if souq else (BUSY_SHARE if kind in BUSY_KINDS else (LANE_SHARE if kind in LANE_KINDS else 0))
		if share == 0:
			continue
		var reach := float(s.get("width", 5.0)) * 0.5 + SOUQ_REACH
		var pts: Array = s["pts"]
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			if a.distance_to(b) < 0.3 or not area.grow(reach).has_point((a + b) * 0.5):
				continue
			segs.append([a, b, reach, share, souq])
			var box := Rect2(a, Vector2.ZERO).expand(b).grow(reach)
			for gx in range(floori(box.position.x / 30.0), floori(box.end.x / 30.0) + 1):
				for gz in range(floori(box.position.y / 30.0), floori(box.end.y / 30.0) + 1):
					grid.get_or_add(Vector2i(gx, gz), []).append(segs.size() - 1)
	var cells := {}
	for b: Dictionary in map.data["buildings"]:
		var kind := String(b.get("kind", ""))
		if kind != "house" and kind != "commercial":
			continue
		if closed(b) or String(b.get("name", "")) in LANDMARKS:
			continue
		var h := float(b["height"])
		if h < 4.5:
			continue
		var poly := CityMap._poly(b["poly"])
		if poly.size() < 3 or not area.has_point(CityMap._centroid(poly)):
			continue
		if Geometry2D.is_polygon_clockwise(poly):
			poly.reverse()
		var floors := clampi(int(b["levels"]), 1, 40)
		var floor_h := h / floors
		# (Its shops come down with it when the shelling drops it: _souq_cell tags them.)
		_souq_tag = Color(float(map.fall_of(b) + 1), 0.0, 0.0, 0.0)
		var glass := shops(map, floors, kind, floor_h)
		if not glass and floor_h < SOUQ_BAY_H + 0.4:
			continue
		var n := poly.size()
		var longest := 0
		for i in n:
			if poly[i].distance_to(poly[(i + 1) % n]) > poly[longest].distance_to(poly[(longest + 1) % n]):
				longest = i
		var door := map.door_edge(poly) if b.get("entered", false) else -1
		for i in n:
			var a := poly[i]
			var e := poly[(i + 1) % n] - a
			var length := e.length()
			if length < 2.4:
				continue
			var dir := e / length
			var out := Vector2(dir.y, -dir.x)
			var mid := a + e * 0.5
			if map._in_building(mid + out * 1.2):
				continue
			var street := _shop_street(mid + out * 0.5, segs, grid)
			if glass:
				_glass_shop_signs(map, cells, a, dir, out, length, floor_h, i == longest or i == door, street, counts)
				continue
			if street.is_empty():
				continue
			var wh := posmod(hash(Vector2i(roundi(mid.x * 4.0), roundi(mid.y * 4.0))), 100)
			if wh >= int(street[0]):
				continue
			var spans: Array = [Vector2(0.3, length - 0.3)]
			if i == longest or i == door:
				spans = [Vector2(0.3, length * 0.5 - SOUQ_DOOR_CLEAR), Vector2(length * 0.5 + SOUQ_DOOR_CLEAR, length - 0.3)]
			for span: Vector2 in spans:
				var sl := span.y - span.x
				if sl < 1.8:
					continue
				var count := maxi(1, floori(sl / SOUQ_BAY_W))
				var bw := minf(sl / count - 0.3, 2.6)
				for k in count:
					var at := a + dir * (span.x + (k + 0.5) / count * sl)
					if map._in_building(at + out * 0.8):
						continue
					var cell := _souq_cell(cells, at)
					_souq_bay(cell, at, dir, out, bw, floor_h, bool(street[1]), counts)
					# An iron lantern on the wall between two of the souq's shops, every other gap.
					if bool(street[1]) and k + 1 < count and k % 2 == 0 and h > 4.6:
						var gap := a + dir * (span.x + float(k + 1) / count * sl)
						_lantern(cell[0], cell[2], gap + out * 0.03, out)
						cell[3] = int(cell[3]) + 1
						cell[5] = int(cell[5]) + 1
						counts["lanterns"] = int(counts["lanterns"]) + 1
	if cells.is_empty():
		return counts
	# The painted parts and the signs in one material (the signs' atlas with a white patch the
	# painted parts sample, their vertex colour over it): one batch a cell less.
	# (Drawn as the StandardMaterial3D it was, and brought down with their building:
	# souq_shops.gdshader.)
	var shop_mat := ShaderMaterial.new()
	shop_mat.shader = SOUQ_SHOPS_SHADER
	shop_mat.set_shader_parameter("texture_albedo", OwnWares.signs_picture() if OwnWares.signs_ready() else load(SOUQ_ATLAS))
	if CityMap._lamp_glow == null:
		CityMap._lamp_mesh()
	# (Triangles in all, and in all at the coarsest level: for tests and tools.)
	var lod_counts := [0, 0]
	for key: Vector2i in cells:
		var cell: Array = cells[key]
		var mesh := ArrayMesh.new()
		var mats: Array[Material] = []
		if int(cell[3]) + int(cell[4]) > 0:
			var made := _with_lods(_painted_and_signs(cell[0], int(cell[3]) > 0, cell[1], int(cell[4]) > 0))
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, made[0], [], made[1], CityMap.FALL_FORMAT)
			lod_counts[0] += (made[0][Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
			lod_counts[1] += made[2]
			mats.append(shop_mat)
		if int(cell[5]) > 0:
			(cell[2] as SurfaceTool).commit(mesh)
			mats.append(CityMap._lamp_glow)
		# (The open shops' rooms and goods: one more surface.)
		var goods := cell[6] as OwnWares.Batch
		if goods != null and not goods.empty():
			var made := goods.made()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, made[0], [], made[1], CityMap.FALL_FORMAT)
			lod_counts[0] += (made[0][Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
			lod_counts[1] += made[2]
			mats.append(OwnWares.material(level == 0))
		if mesh.get_surface_count() == 0:
			continue
		for j in mats.size():
			mesh.surface_set_material(j, mats[j])
		var mi := MeshInstance3D.new()
		mi.name = "SouqShops_%d_%d" % [key.x, key.y]
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = float(SOUQ_SEEN[level]) + SOUQ_CELL * 0.71
		map.add_child(mi)
	map.set_meta("souq_shop_tris", lod_counts)
	return counts


## A mesh's arrays indexed (each corner once, not once per triangle) and its levels of detail by
## Godot's mesh simplifier, as an imported model's ({screen size: indices}): a souq cell's shops,
## shutters, goods and signs were 14 to 44 thousand triangles drawn whole to 290 m, the shutters'
## ribs and the goods' boxes a pixel there (Dec 14). The renderer picks the level by the graphics
## tier's mesh_lod_threshold. [arrays, lods, triangles of the coarsest level].
const LOD_FROM := 512
static func _with_lods(arrays: Array) -> Array:
	var st := SurfaceTool.new()
	st.create_from_arrays(arrays)
	st.index()
	var indexed := st.commit_to_arrays()
	var n := (indexed[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	if n < LOD_FROM:
		return [indexed, {}, n]
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, indexed, [], {}, null, "",
		CityMap.FALL_FORMAT if indexed[Mesh.ARRAY_CUSTOM0] != null else 0)
	# (Faces more than 25 degrees apart keep their own normals: the shutters' and counters' edges
	# stay sharp, as the facades' do in city_map.gd.)
	im.generate_lods(25.0, 60.0, [])
	var lods := {}
	var coarsest := n
	for l in im.get_surface_lod_count(0):
		var idx := im.get_surface_lod_indices(0, l)
		if idx.size() >= 3:
			lods[im.get_surface_lod_size(0, l)] = idx
			coarsest = mini(coarsest, idx.size() / 3)
	return [im.get_surface_arrays(0), lods, coarsest]


## The painted parts' triangles (colour, no UV) and the signs' (UV, no colour) as one surface's
## arrays: the painted ones given SOUQ_WHITE_UV, the signs white.
static func _painted_and_signs(painted: SurfaceTool, has_painted: bool, signs: SurfaceTool, has_signs: bool) -> Array:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var uvs := PackedVector2Array()
	# (Each vertex's building for the shelling, as _souq_cell tagged it.)
	var falls := PackedFloat32Array()
	if has_painted:
		var a := painted.commit_to_arrays()
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		verts.append_array(v)
		falls.append_array(a[Mesh.ARRAY_CUSTOM0])
		normals.append_array(a[Mesh.ARRAY_NORMAL])
		colours.append_array(a[Mesh.ARRAY_COLOR])
		var white := PackedVector2Array()
		white.resize(v.size())
		white.fill(OwnWares.SIGN_WHITE if OwnWares.signs_ready() else SOUQ_WHITE_UV)
		uvs.append_array(white)
	if has_signs:
		var a := signs.commit_to_arrays()
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		verts.append_array(v)
		normals.append_array(a[Mesh.ARRAY_NORMAL])
		uvs.append_array(a[Mesh.ARRAY_TEX_UV])
		falls.append_array(a[Mesh.ARRAY_CUSTOM0])
		var white := PackedColorArray()
		white.resize(v.size())
		white.fill(Color.WHITE)
		colours.append_array(white)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_CUSTOM0] = falls
	return arrays


## The shop street a wall's foot at `p` is on: [its share, whether a souq] (the best of those in
## reach), or [].
static func _shop_street(p: Vector2, segs: Array, grid: Dictionary) -> Array:
	var best: Array = []
	for k: int in grid.get(Vector2i(floori(p.x / 30.0), floori(p.y / 30.0)), []):
		var sg: Array = segs[k]
		if Geometry2D.get_closest_point_to_segment(p, sg[0], sg[1]).distance_to(p) < float(sg[2]):
			if best.is_empty() or int(sg[3]) > int(best[0]):
				best = [sg[3], sg[4]]
	return best


## The cell's [painted, signs, glass, painted count, sign count, glass count, our own goods].
static func _souq_cell(cells: Dictionary, at: Vector2) -> Array:
	var key := Vector2i(floori(at.x / SOUQ_CELL), floori(at.y / SOUQ_CELL))
	if not cells.has(key):
		var row: Array = []
		for j in 3:
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			if j < 2:
				st.set_custom_format(0, SurfaceTool.CUSTOM_R_FLOAT)
			row.append(st)
		row.append_array([0, 0, 0, OwnWares.Batch.new() if OwnWares.ready() else null])
		cells[key] = row
	for j in 2:
		(cells[key][j] as SurfaceTool).set_custom(0, _souq_tag)
	return cells[key]


## The building whose shops are being laid out (souq_shops), for the shelling: CUSTOM0.
static var _souq_tag := Color(0, 0, 0, 0)


## One shop `w` wide at `at` on the wall (`dir` along it, `out` from it).
static func _souq_bay(cell: Array, at: Vector2, dir: Vector2, out: Vector2, w: float, floor_h: float, souq: bool, counts: Dictionary) -> void:
	var st: SurfaceTool = cell[0]
	cell[3] = int(cell[3]) + 1
	var hh := posmod(hash(Vector2i(roundi(at.x * 7.0), roundi(at.y * 7.0))), 1000000)
	var shut := hh % 100 < SOUQ_SHUT
	var paint: Color = SOUQ_PAINT[(hh / 100) % SOUQ_PAINT.size()]
	var base := at + out * SOUQ_OUT
	var top := SOUQ_BAY_H
	# Its frame: the cheeks from the wall out to the shutter's line, and the lintel.
	for s: float in [-1.0, 1.0]:
		var c: Vector2 = at + dir * (w * 0.5 * s)
		_strip(st, _v3(c + out * 0.03, 0.0), _v3(c + out * SOUQ_OUT, 0.0), _v3(c + out * SOUQ_OUT, top), _v3(c + out * 0.03, top),
			Vector3(dir.x * s, 0.0, dir.y * s), paint.darkened(0.4))
	_box(st, base + out * 0.04 + dir * 0.0, dir, w * 0.5 + 0.06, 0.12, top, top + 0.22, paint.darkened(0.25))
	if shut:
		# The shutter: its slats a hand high, every other a little darker, dirtier at the foot (on a
		# sheet of the darker one behind them, so no light shows between two slats).
		_face_out(st, base - out * 0.01, dir, out, w, 0.0, top, paint.darkened(0.2))
		var slats := floori(top / 0.16)
		for j in slats:
			var y0 := j * top / slats
			# (Each slat its own wear, a little lighter or darker; the street's dirt up the lowest.)
			var col: Color = paint.darkened(0.1 if j % 2 == 0 else 0.0)
			col = col.lightened(float((hh / (31 + j)) % 7) * 0.02).darkened(float((hh / (37 + j)) % 5) * 0.03)
			if j < 3:
				col = col.lerp(Color(0.3, 0.26, 0.2), 0.45 - 0.13 * j)
			_face_out(st, base, dir, out, w, y0, y0 + top / slats, col)
		# A padlock's hasp at the foot of the middle.
		_box(st, base + out * 0.02, dir, 0.05, 0.02, 0.18, 0.3, Color(0.15, 0.14, 0.12))
		# Some with the street's litter before them: a flattened box, a crate.
		if (hh / 7) % 4 == 0:
			_box(st, base + out * 0.5 + dir * (w * 0.2), dir.rotated(0.3), 0.35, 0.25, 0.0, 0.025, SOUQ_CARDBOARD)
			counts["goods"] = int(counts["goods"]) + 1
	elif cell[6] != null:
		counts["open"] = int(counts["open"]) + 1
		# The shop: one of our own rooms seen through its front, its shutter rolled up under the lintel,
		# and before most of the souq's what it sells.
		var goods: OwnWares.Batch = cell[6]
		var shop := OwnWares.souq_shop(hh)
		var o3 := Vector3(out.x, 0.0, out.y)
		var d3 := Vector3(dir.x, 0.0, dir.y)
		goods.front(shop, _v3(at + out * 0.03, 0.0), d3, o3, w, top - 0.25, _souq_tag.r)
		_strip(st, _v3(at + out * 0.03 - dir * w * 0.5, top - 0.25), _v3(at + out * 0.03 + dir * w * 0.5, top - 0.25),
			_v3(base + dir * w * 0.5, top - 0.25), _v3(base - dir * w * 0.5, top - 0.25), Vector3.DOWN, SOUQ_BACK.lightened(0.1))
		_face_out(st, base, dir, out, w, top - 0.25, top, paint)
		if (hh / 13) % 10 < (7 if souq else 3):
			if OwnWares.set_out(goods, shop, _v3(at, 0.0), d3, o3, w, 0.62, top - 0.28, hh, _souq_tag.r) > 0:
				counts["goods"] = int(counts["goods"]) + 1
	else:
		counts["open"] = int(counts["open"]) + 1
		# The shop: dark behind, its ceiling, the shutter rolled up under the lintel.
		_face_out(st, at + out * 0.03, dir, out, w, 0.0, top - 0.25, SOUQ_BACK)
		_strip(st, _v3(at + out * 0.03 - dir * w * 0.5, top - 0.25), _v3(at + out * 0.03 + dir * w * 0.5, top - 0.25),
			_v3(base + dir * w * 0.5, top - 0.25), _v3(base - dir * w * 0.5, top - 0.25), Vector3.DOWN, SOUQ_BACK.lightened(0.1))
		_face_out(st, base, dir, out, w, top - 0.25, top, paint)
		# Shelves of goods on the back wall.
		for sy: float in [0.75, 1.3, 1.85]:
			_box(st, at + out * 0.12, dir, w * 0.5 - 0.08, 0.09, sy - 0.03, sy, SOUQ_WOOD)
			var x := -w * 0.5 + 0.12
			var g := 0
			while x < w * 0.5 - 0.25:
				var gw := 0.12 + float((hh / (3 + g)) % 5) * 0.04
				var gh := 0.14 + float((hh / (5 + g)) % 4) * 0.06
				_box(st, at + out * 0.12 + dir * (x + gw * 0.5), dir, gw * 0.5 - 0.01, 0.07, sy, minf(sy + gh, sy + 0.5), SOUQ_GOODS[(hh / (11 + g)) % SOUQ_GOODS.size()])
				x += gw + 0.03
				g += 1
		# Out in front of most of the souq's open shops and a few others: the goods.
		var wares := (hh / 13) % 10
		if wares < (7 if souq else 2):
			counts["goods"] = int(counts["goods"]) + 1
			match wares % 3:
				0:
					# Open sacks of spice, in a row.
					var sacks := maxi(2, floori(w / 0.5))
					for j in sacks:
						var c := base + out * 0.25 + dir * (-w * 0.5 + (j + 0.5) * w / sacks)
						_box(st, c, dir, 0.17, 0.17, 0.0, 0.42, SOUQ_SACK)
						_box(st, c, dir, 0.15, 0.15, 0.42, 0.47, SOUQ_GOODS[(hh / (17 + j)) % SOUQ_GOODS.size()])
				1:
					# Crates of fruit, two high at one end.
					var crates := maxi(2, floori(w / 0.6))
					for j in crates:
						var c := base + out * 0.25 + dir * (-w * 0.5 + (j + 0.5) * w / crates)
						var y := 0.0
						for z in 1 + (j + hh) % 2:
							_box(st, c, dir, 0.24, 0.17, y, y + 0.26, SOUQ_WOOD.lightened(0.15))
							_box(st, c, dir, 0.21, 0.14, y + 0.26, y + 0.3, SOUQ_GOODS[(hh / (19 + j + z)) % 6])
							y += 0.3
				_:
					# Cloth and clothes hung out on a rail over the door.
					var rail := base + out * 0.2
					_box(st, rail, dir, w * 0.5 - 0.05, 0.015, top - 0.3, top - 0.27, Color(0.2, 0.2, 0.2))
					var pieces := maxi(3, floori(w / 0.38))
					for j in pieces:
						var c := rail + dir * (-w * 0.5 + (j + 0.5) * w / pieces)
						_face_out(st, c + out * 0.01 * float(j % 2), dir, out, w / pieces - 0.04, top - 1.25 - 0.1 * float((hh / (23 + j)) % 3), top - 0.3,
							SOUQ_GOODS[(hh / (29 + j)) % SOUQ_GOODS.size()])
	# A sign over an open shop and over some shut ones (the shop is still there).
	if not shut or hh % 3 == 0:
		# (What the shop sells, shut or open.)
		var pick: int = OwnWares.sign_of(OwnWares.souq_shop(hh), hh / 37) if OwnWares.signs_ready() else SOUQ_SIGNS[(hh / 37) % SOUQ_SIGNS.size()]
		var room := minf(0.85, floor_h - top - 0.45)
		if room >= 0.35:
			_sign(cell, base + out * 0.08, dir, out, minf(w, 2.6), room, top + 0.26, pick)
			counts["signs"] = int(counts["signs"]) + 1
	counts["bays"] = int(counts["bays"]) + 1


## Signs over half the bays of a newer block's glass shopfront (laid out as CityMap._shopfront lays
## its bays: over each bay's coloured band), and the goods out before some on a shop street.
static func _glass_shop_signs(map: CityMap, cells: Dictionary, a: Vector2, dir: Vector2, out: Vector2, edge: float, floor_h: float,
		door_wall: bool, street: Array, counts: Dictionary) -> void:
	if edge < 2.2:
		return
	var bays := maxi(1, floori((edge - 0.6) / CityMap.SHOP_BAY))
	var glass_top := minf(2.9, floor_h - 0.75)
	for k in bays:
		var t := (k + 0.5) / bays * edge
		if door_wall and absf(t - edge * 0.5) < CityMap.SHOP_BAY * 0.5 + 0.4:
			continue
		var at := a + dir * t
		var width := edge / bays - 0.35
		var hh := posmod(hash(Vector2i(roundi(at.x * 5.0), roundi(at.y * 5.0))), 1000000)
		if map._in_building(at + out * 0.8):
			continue
		var cell := _souq_cell(cells, at)
		if hh % 2 == 0:
			var pick: int = OwnWares.sign_of(OwnWares.room_at(at), hh / 7) if OwnWares.signs_ready() else SOUQ_SIGNS[(hh / 7) % SOUQ_SIGNS.size()]
			_sign(cell, at + out * 0.06, dir, out, width - 0.2, 0.56, glass_top + 0.2, pick)
			counts["glass_signs"] = int(counts["glass_signs"]) + 1
		# Goods out on the pavement before one shop in four on a shop street.
		if not street.is_empty() and (hh / 11) % 4 == 0:
			if cell[6] != null:
				OwnWares.set_out(cell[6], OwnWares.room_at(at), _v3(at + out * 0.1, 0.0), Vector3(dir.x, 0.0, dir.y),
					Vector3(out.x, 0.0, out.y), width, 0.6, glass_top, hh, _souq_tag.r)
				counts["goods"] = int(counts["goods"]) + 1
				continue
			var st: SurfaceTool = cell[0]
			cell[3] = int(cell[3]) + 1
			var c := at + out * 0.45
			var n := maxi(2, floori(width / 0.55))
			for j in n:
				var p := c + dir * (-width * 0.5 + (j + 0.5) * width / n)
				_box(st, p, dir, 0.22, 0.16, 0.0, 0.3, SOUQ_WOOD.lightened(0.15))
				_box(st, p, dir, 0.19, 0.13, 0.3, 0.34, SOUQ_GOODS[(hh / (19 + j)) % 6])
			counts["goods"] = int(counts["goods"]) + 1


## A flat face on the wall's side, `w` wide round `c`, from y0 to y1, facing `out`.
static func _face_out(st: SurfaceTool, c: Vector2, dir: Vector2, out: Vector2, w: float, y0: float, y1: float, col: Color) -> void:
	_strip(st, _v3(c - dir * w * 0.5, y0), _v3(c + dir * w * 0.5, y0), _v3(c + dir * w * 0.5, y1), _v3(c - dir * w * 0.5, y1),
		Vector3(out.x, 0.0, out.y), col)


## Sign `pick` of the picture, at most `w` wide and `hmax` high from `y0`, on the wall at `c`; its
## writing reads left to right from the street.
static func _sign(cell: Array, c: Vector2, dir: Vector2, out: Vector2, w: float, hmax: float, y0: float, pick: int) -> void:
	var st: SurfaceTool = cell[1]
	cell[4] = int(cell[4]) + 1
	var own := OwnWares.signs_ready()
	var uv: Rect2 = OwnWares.sign_uv(pick) if own else SIGN_UV[pick]
	var aspect := OwnWares.SIGN_ASPECT if own else float(SIGN_ASPECT[pick])
	var sh := minf(hmax, w / aspect)
	var sw := sh * aspect
	# (Its writing left to right as seen from the street, looking at the wall: that one's right.)
	var right := Vector2(out.y, -out.x)
	var along := dir if dir.dot(right) >= 0.0 else -dir
	var l := c - along * sw * 0.5
	var r := c + along * sw * 0.5
	var n := Vector3(out.x, 0.0, out.y)
	var vs := [_v3(l, y0), _v3(r, y0), _v3(r, y0 + sh), _v3(l, y0), _v3(r, y0 + sh), _v3(l, y0 + sh)]
	var uvs := [Vector2(uv.position.x, uv.end.y), uv.end, Vector2(uv.end.x, uv.position.y), Vector2(uv.position.x, uv.end.y),
		Vector2(uv.end.x, uv.position.y), uv.position]
	for k in 6:
		st.set_normal(n)
		st.set_uv(uvs[k])
		st.add_vertex(vs[k])


# ---------------------------------------------------------------------------------------------
# Cars parked in the narrower streets

## The kinds of street a car is parked in when narrower than the city's own parked streets (12 m):
## Damascus's ten-metre Straight Street and King Faisal Street, the seven-metre lanes of Saruja and
## Amman's hill streets, all lined with cars in life. None in a souq, a footway or a pedestrian lane.
const LANE_CAR_KINDS := ["primary", "secondary", "tertiary", "residential", "unclassified",
	"primary_link", "secondary_link", "tertiary_link"]
const LANE_CAR_MIN_W := 7.0
## One side of the street only (picked by a hash of the street), a car every LANE_CAR_STEP metres
## where a hash says so (LANE_CAR_SHARE in a hundred): one lane left free to pass.
const LANE_CAR_STEP := 6.5
const LANE_CAR_SHARE := 42
## Kept this far inside the street's edge (its middle): the wheels by the kerb or the wall.
const LANE_CAR_IN := 1.2
## Paints as the Levant's streets have them: many white, silver and beige, a few dark, and the
## yellow taxis (about one car in five).
const LANE_PAINTS := [Color(0.9, 0.9, 0.88), Color(0.9, 0.9, 0.88), Color(0.68, 0.69, 0.7), Color(0.78, 0.73, 0.6),
	Color(0.13, 0.13, 0.14), Color(0.42, 0.44, 0.46), Color(0.45, 0.14, 0.12), Color(0.22, 0.3, 0.42),
	Color(0.36, 0.4, 0.32)]
const TAXI_YELLOW := Color(0.95, 0.76, 0.1)
const TAXI_SHARE := 20
## The real cars drawn in LANE_CAR_CELL squares; their light shapes to LANE_CAR_FAR metres, in
## LANE_CAR_FAR_CELL squares (the lanes are narrow and walled: seen far only down their length).
const LANE_CAR_CELL := 60.0
const LANE_CAR_FAR := 90.0
const LANE_CAR_FAR_CELL := 120.0


## Parks cars along Damascus's and Amman's streets narrower than CityMap's own (it parks only from
## 12 m): on one side, at the kerb, clear of doors, walls, lamps, other cars and the souqs. Solid
## (a box each, on the server too), so built the same everywhere; drawn as CityMap's cars are (the
## real sedan and pickup near, the light shapes far). Returns how many.
static func lane_cars(map: CityMap) -> int:
	var city := String(map.data.get("city", ""))
	if not city in ["Damascus", "Amman", "Beirut"]:
		return 0
	var area := Rect2(map.play_centre() - map.play_half(), map.play_half() * 2.0).grow(40.0)
	var body := StaticBody3D.new()
	body.set_meta("surface", 4)
	map.add_child(body)
	var sedans: Array[Transform3D] = []
	var pickups: Array[Transform3D] = []
	var sedan_cols: Array[Color] = []
	var pickup_cols: Array[Color] = []
	var count := 0
	for s: Dictionary in map.data["streets"]:
		var w := float(s.get("width", 0.0))
		if w < LANE_CAR_MIN_W or w >= 12.0 or not String(s.get("kind", "")) in LANE_CAR_KINDS:
			continue
		var names := (String(s.get("name", "")) + " " + String(s.get("name_ar", ""))).to_lower()
		if SOUQ_WORDS.any(func(word: String) -> bool: return names.contains(word)):
			continue
		var pts: Array = s["pts"]
		if pts.size() < 2:
			continue
		var sh := hash(Vector2i(roundi(float(pts[0][0]) * 2.0), roundi(float(pts[0][1]) * 2.0)))
		var sgn := 1.0 if sh % 2 == 0 else -1.0
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var d := a.distance_to(b)
			if d < 9.0 or not area.has_point((a + b) * 0.5):
				continue
			var dir := (b - a) / d
			var side := Vector2(dir.y, -dir.x) * sgn
			var t := 4.5
			while t < d - 4.5:
				var spot := a + dir * t + side * (w * 0.5 - LANE_CAR_IN)
				t += LANE_CAR_STEP
				var h := hash(Vector2i(roundi(spot.x * 4.0), roundi(spot.y * 4.0)))
				if h % 100 >= LANE_CAR_SHARE or not area.has_point(spot) or map._by_a_door(spot):
					continue
				var pickup := (h / 100) % 5 == 0
				var half := Vector2(2.6 if pickup else 2.3, 0.95)
				var clear := true
				# (No doorway along its length either: in the seven-metre lanes the doors open
				# straight onto the street, and a car 2.4 m on from one still stood before it.)
				for k in range(-2, 3):
					if map._door_distance(spot + dir * (half.x + 0.4) * float(k) * 0.5) < 1.6:
						clear = false
						break
				for q: Vector2 in [spot + dir * (half.x + 0.3), spot - dir * (half.x + 0.3), spot + side * 1.05,
						spot - side * 1.05, spot + side * 1.05 + dir * half.x, spot + side * 1.05 - dir * half.x]:
					if map._in_building(q) or map._in_a_car(q, 0.4):
						clear = false
						break
				if clear:
					for q: Vector2 in map._props_grid.get(Vector2i(floori(spot.x / 4.0), floori(spot.y / 4.0)), []):
						if q.distance_to(spot) < 3.0:
							clear = false
							break
				if not clear:
					continue
				map.cars.append([spot, dir, half.x, half.y])
				var basis := Basis(Vector3.UP, atan2(-dir.x, -dir.y) + (PI if (h / 400) % 3 == 0 else 0.0))
				var xf := Transform3D(basis, Vector3(spot.x, 0.0, spot.y))
				var paint: Color = TAXI_YELLOW if city != "Beirut" and hash(h) % 100 < TAXI_SHARE and not pickup else LANE_PAINTS[(h / 11) % LANE_PAINTS.size()]
				if pickup:
					pickups.append(xf)
					pickup_cols.append(paint)
				else:
					sedans.append(xf)
					sedan_cols.append(paint)
				var col := CollisionShape3D.new()
				var box := BoxShape3D.new()
				box.size = Vector3(1.9, 1.45, half.x * 2.0)
				col.shape = box
				col.transform = Transform3D(basis, Vector3(spot.x, 0.72, spot.y))
				body.add_child(col)
				count += 1
	if map.server_only or count == 0:
		return count
	# (In bigger squares than CityMap's own cars, LANE_CAR_CELL and LANE_CAR_FAR_CELL: with its 20 m
	# squares, cars in lanes behind the houses cost a street view in Amman's souq 30 batches.)
	# (A square's range is measured to its middle, so the real cars are drawn to CAR_DETAIL past its
	# corner, and the light shapes in the same squares from there: real to CAR_DETAIL and light past
	# it in squares of two sizes, a car 5 m off was its light shape, a red box by the kerb (Amman,
	# the tester, Dec 19). Each square is the one or the other.)
	var corner := LANE_CAR_CELL * 0.7072
	for set: Array in CarModel.parked_sets(sedans, sedan_cols, false, int(CarModel.CLASSICS["damascene"])) + CarModel.parked_sets(pickups, pickup_cols, true):
		map._instances(set[0], set[2], CityMap.CAR_DETAIL + corner, true, 0.0, set[3], LANE_CAR_CELL)
		map._instances(set[1], set[2], LANE_CAR_FAR + corner, true, 0.0, set[3], LANE_CAR_CELL, CityMap.CAR_DETAIL + corner)
	return count


# --- Cover along the open streets ----------------------------------------------------------------
# Called from CityMap.build after its clutter (main thread), on the server too: every piece is solid,
# so cover is the same for everyone. tools/maps/levant_cover_audit.gd measures what it fills.

## Streets people walk and fight along (as the audit's).
const COVER_KINDS := ["primary", "secondary", "tertiary", "residential", "unclassified", "living_street",
	"pedestrian", "primary_link", "secondary_link", "tertiary_link"]
## Walked along each street's middle line in COVER_SAMPLE steps; a spot is covered with something
## solid (a car, a cover group, a solid prop, an edge barrier, a piece set here) within
## COVER_REACH metres (or the street's half width and 1.5 m, for a wide street's kerb cars).
const COVER_SAMPLE := 2.0
const COVER_REACH := 5.0
## Once the open run has gone COVER_GAP metres, a piece is set at the next spot that takes one: a
## player is never more than a few seconds' run from something to drop behind.
const COVER_GAP := 24.0
## Kept clear from a piece's front to the wall across (the bots' ways and the players' run).
const COVER_CLEAR_WAY := 2.6
## The pieces: [model, depth back to the wall (to place it), its solid box]. A fruit seller's
## stand (the souqs and the lanes of the old towns of Damascus and Amman: the project's own model,
## assets/models/cairene_fruit_stand, one surface); a pair of concrete road barriers along the
## kerb (every other street, and Beirut's downtown lanes, cordoned as they are). (The souq's stall,
## souq_stall_01, was tried: seven surfaces, 40 to 80 draw calls more in a street view.)
const COVER_FRUIT := ["cairene_fruit_stand", 0.82, Vector3(1.6, 1.0, 0.8)]
const COVER_JERSEY := ["jersey", 0.6, Vector3(3.1, 1.1, 0.6)]
## Drawn this far by graphics level (cover must be seen to be used), in COVER_CELL squares: a
## square is drawn while its middle is within reach, so a square much bigger than the reach hid
## the pieces near a player in a square whose middle was far.
const COVER_FAR := [60.0, 90.0, 120.0, 140.0]
const COVER_CELL := 40.0


static func street_cover(map: CityMap) -> Dictionary:
	var city := String(map.data.get("city", ""))
	if not city in ["Damascus", "Amman", "Beirut"]:
		return {}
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
	body.name = "LevantCover"
	body.set_meta("surface", 2)
	map.add_child(body)
	var area := Rect2(map.play_centre() - map.play_half(), map.play_half() * 2.0)
	var segs := _segment_grid(map)
	var fruits: Array[Transform3D] = []
	var jerseys: Array[Transform3D] = []
	var made := PackedVector2Array()
	for s: Dictionary in map.data["streets"]:
		var kind := String(s.get("kind", ""))
		if not kind in COVER_KINDS:
			continue
		var w := float(s.get("width", 6.0))
		var names := (String(s.get("name", "")) + " " + String(s.get("name_ar", ""))).to_lower()
		var souq := SOUQ_WORDS.any(func(word: String) -> bool: return names.contains(word))
		var stall := city != "Beirut" and (souq or kind in ["pedestrian", "living_street"])
		var reach := maxf(COVER_REACH, w * 0.5 + 1.5)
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
				t += COVER_SAMPLE
				if not area.has_point(p) or map._in_building(p):
					run = 0.0
					continue
				if _covered(grid, p, reach):
					run = 0.0
					continue
				run += COVER_SAMPLE
				if run < COVER_GAP:
					continue
				var h := hash(Vector2i(roundi(p.x * 2.0), roundi(p.y * 2.0)))
				var first := 1.0 if h % 2 == 0 else -1.0
				var tries: Array = []
				for side: float in [first, -first]:
					for piece: Array in ([COVER_FRUIT] if stall else [COVER_JERSEY]):
						tries.append([side, piece])
				for tr: Array in tries:
					var o := Vector2(-dir.y, dir.x) * float(tr[0])
					var piece: Array = tr[1]
					var spot := _cover_spot(map, segs, p, dir, o, w, piece)
					if spot == Vector2.INF:
						continue
					var box: Vector3 = piece[2]
					var basis: Basis
					if piece != COVER_JERSEY:
						# (Its front to the street: local +Z along -o.)
						basis = Basis.looking_at(Vector3(o.x, 0.0, o.y), Vector3.UP)
						fruits.append(Transform3D(basis, Vector3(spot.x, 0.0, spot.y)))
					else:
						# (Two barriers end to end along the kerb, local X along the street.)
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
					break
	map.set_meta("levant_cover", made)
	_open_ground_cover(map, grid, add, body, jerseys)
	var counts := {"fruit_stands": fruits.size(), "barriers": jerseys.size() / 2,
		"open_groups": int(map.get_meta("levant_open_cover", PackedVector2Array()).size())}
	if map.server_only:
		return counts
	var settings: Node = map.get_tree().root.get_node_or_null("Settings") if map.is_inside_tree() else null
	var level := clampi(int(settings.graphics) if settings else 1, 0, 3)
	var no_tints: Array[Color] = []
	if not fruits.is_empty():
		var mesh := OwnWares.street_mesh(String(COVER_FRUIT[0]))
		if mesh == null:
			mesh = MapKit.merged_mesh(String(COVER_FRUIT[0]))
		if mesh:
			map._instances(mesh, fruits, COVER_FAR[level], level >= 1, 0.0, no_tints, COVER_CELL)
	if not jerseys.is_empty():
		map._instances(map._scanned_barrier(), jerseys, COVER_FAR[level], level >= 1, 0.0, no_tints, COVER_CELL)
	return counts


static func _covered(grid: Dictionary, p: Vector2, reach: float) -> bool:
	var k := Vector2i(floori(p.x / 8.0), floori(p.y / 8.0))
	for gx in range(-1, 2):
		for gz in range(-1, 2):
			for q: Vector2 in grid.get(k + Vector2i(gx, gz), []):
				if q.distance_to(p) < reach:
					return true
	return false


## Where a piece stands beside the street point p on side o: against the wall when one is near,
## else a little past the street's edge; Vector2.INF when the way left open is too narrow, or a doorway, a prop, a car,
## another street's line or a closed building is in the way.
static func _cover_spot(map: CityMap, segs: Dictionary, p: Vector2, dir: Vector2, o: Vector2, w: float, piece: Array) -> Vector2:
	var depth: float = piece[1]
	var box: Vector3 = piece[2]
	var wall := -1.0
	var x := 0.5
	while x <= w * 0.5 + 2.0:
		if map._in_building(p + o * x):
			wall = x - 0.25
			break
		x += 0.25
	# (No wall within reach on that side: an open square or a yard; the piece stands a little past
	# the street's edge, out of the way.)
	var back := wall if wall >= 0.0 else w * 0.5 + 1.5
	var front := back - depth - 0.08
	if front < 1.0:
		return Vector2.INF
	# The way left open: from the piece's front to the wall across (or the far kerb).
	var across := -1.0
	x = 0.5
	while x <= w * 0.5 + 2.0:
		if map._in_building(p - o * x):
			across = x - 0.25
			break
		x += 0.25
	if front + (across if across >= 0.0 else w * 0.5) < COVER_CLEAR_WAY:
		return Vector2.INF
	var spot := p + o * (back - depth * 0.5 - 0.08)
	var half := box.x * 0.5
	for q: Vector2 in [spot, spot + dir * half, spot - dir * half, spot + dir * half + o * box.z * 0.5,
			spot - dir * half + o * box.z * 0.5]:
		if map._in_building(q) or map._in_a_car(q, 0.4) or map.in_no_combat(Vector3(q.x, 0.0, q.y)):
			return Vector2.INF
	if map._door_distance(spot) < half + 1.0 or map._by_a_prop(spot, half + 0.6):
		return Vector2.INF
	# Not out across another street's line (at a corner): the bots walk them.
	var k := Vector2i(floori(spot.x / SEG_CELL), floori(spot.y / SEG_CELL))
	for gx in range(-1, 2):
		for gz in range(-1, 2):
			for seg: Array in segs.get(k + Vector2i(gx, gz), []):
				var c := Geometry2D.get_closest_point_to_segment(spot, seg[0], seg[1])
				if c.distance_to(spot) < 1.2 + box.z * 0.5 and c.distance_to(p) > 1.0:
					return Vector2.INF
	return spot


## Every street segment by the SEG_CELL squares it passes (for _cover_spot's look at nearby lines).
const SEG_CELL := 16.0
static func _segment_grid(map: CityMap) -> Dictionary:
	var segs := {}
	for st: Dictionary in map.data["streets"]:
		var pts: Array = st["pts"]
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var n := maxi(ceili(a.distance_to(b) / (SEG_CELL * 0.5)), 1)
			var seen := {}
			for j in n + 1:
				var q := a.lerp(b, float(j) / n)
				var key := Vector2i(floori(q.x / SEG_CELL), floori(q.y / SEG_CELL))
				if seen.has(key):
					continue
				seen[key] = true
				if not segs.has(key):
					segs[key] = []
				(segs[key] as Array).append([a, b])
	return segs


## The Levant's windows, doors, shutters and mashrabiyas (CityMap._facade_reach): drawn to 120 m
## down the street, the walls on to the tier's view distance. At 200 m they were 0.6-1.0 million
## triangles of a street view; past 120 m a window is five or six pixels, and the far walls' own
## painted windows (the proxies) look the same in the shots. 120 m: 8-29% fewer triangles and
## 7-29 fewer draw calls down Damascus's and Beirut's streets (Dec 14, docs reports part 4).
const FACADE_REACH := 120.0
## The Levant's facades (windows, shutters, balconies) in 50 m squares, not the city's 100 m: their
## reach and their shadows' reach are measured to a square's middle, so a 100 m square drew all its
## windows and their shadows from up to 70 m past the reach, or none of them 70 m short of it.
## Emir Bechir's street view 1.04 million triangles to 0.71, Amman's King Ghazi 0.78 to 0.66,
## Midhat 0.68 to 0.51, every view measured 2-32% fewer; draw calls -7 to +29 (docs reports
## part 8, Dec 14).
const FACADE_CHUNK := 50.0
static func facade_reach(d: float) -> float:
	return FACADE_REACH if d <= 0.0 else minf(d, FACADE_REACH)


## The windows' frames, shutters, balconies and mashrabiyas cast their shadows only near: each facade
## chunk's mesh is drawn again for the shadows alone to FACADE_SHADOW_REACH (the distance to its
## 100 m chunk's middle: the chunk you stand in and the ones round it), and the chunk itself casts
## none. Their shadows past that are a few texels of the far cascades, and every cascade drew the
## whole chunk again: 0.4-0.5 million of Beirut's 0.7-1.2 million triangles a street view (Dec 14).
const FACADE_SHADOW_REACH := 90.0
static func near_facade_shadows(map: CityMap) -> int:
	var made := 0
	for mi: GeometryInstance3D in map._near_facades:
		if not mi is MeshInstance3D or mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			continue
		var sh := MeshInstance3D.new()
		sh.mesh = (mi as MeshInstance3D).mesh
		sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		sh.visibility_range_end = FACADE_SHADOW_REACH
		mi.add_child(sh)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		made += 1
	return made



## Cover on the open ground: the squares, lots and wide crossings the city's own square cover
## (CityMap._square_cover, one grid spot in three) leaves bare. Beirut's downtown had patches of
## 13,000-15,000 m2 and Amman's one of 41,000 m2 with nothing solid within 10 m of a player
## (tools/maps/levant_open_ground_audit.gd, Dec 14). Every OPEN_STEP metres in the fighting area,
## where a place is still open (no solid cover within OPEN_REACH, no wall within OPEN_WALL), a pair
## of concrete road barriers is set down, drawn with the street cover's (the city's mixed groups,
## five models, cost up to 45 more draw calls a street view, Dec 14), clear of every street's carriageway and middle line (the cars' lanes and the bots' ways), of
## doorways, props, cars, houses and the fighting-free places. Solid on the server too, the same on
## every machine (by the place's hash). Adds the barriers' transforms to `jerseys`.
const OPEN_STEP := 4.0
const OPEN_REACH := 10.0
const OPEN_WALL := 6.0
## How far a group's pieces reach from its spot, and the room kept past a carriageway's edge.
const OPEN_GROUP_R := 2.2
const OPEN_KERB := 1.0
const OPEN_GROUP := {"pieces": [-0.78, 0.78], "boxes": [[0.0, 0.55, 0.0, 3.1, 1.1, 0.6]]}
static func _open_ground_cover(map: CityMap, grid: Dictionary, add: Callable, body: StaticBody3D, jerseys: Array[Transform3D]) -> void:
	var made := PackedVector2Array()
	var segs := _wide_segment_grid(map)
	var lo := map.play_centre() - map.play_half()
	var n := Vector2i(ceili(map.play_half().x * 2.0 / OPEN_STEP), ceili(map.play_half().y * 2.0 / OPEN_STEP))
	for ix in n.x:
		for iz in n.y:
			var c := lo + Vector2(ix + 0.5, iz + 0.5) * OPEN_STEP
			if _near_cover(grid, c, OPEN_REACH) or not _open_place(map, c):
				continue
			var h := hash(Vector2i(roundi(c.x), roundi(c.y)))
			var spot := c + Vector2(float(h % 200) / 100.0 - 1.0, float((h / 200) % 200) / 100.0 - 1.0)
			var turn := float(posmod(h / 11, 628)) / 100.0
			var group: Dictionary = OPEN_GROUP
			if not _group_fits(map, segs, spot, turn, group):
				continue
			var basis := Basis(Vector3.UP, turn)
			for x: float in group["pieces"]:
				jerseys.append(Transform3D(basis, Vector3(spot.x, 0.0, spot.y) + basis * Vector3(x, 0.0, 0.0)))
			for bx: Array in group["boxes"]:
				var col := CollisionShape3D.new()
				var box := BoxShape3D.new()
				box.size = Vector3(bx[3], bx[4], bx[5])
				col.shape = box
				col.transform = Transform3D(basis, Vector3(spot.x, 0.0, spot.y) + basis * Vector3(bx[0], 0.0, bx[2]) + Vector3(0.0, bx[1], 0.0))
				body.add_child(col)
			map._prop_spots.append(spot)
			map.clutter_spots.append([spot, true])
			map.cover_spots.append(spot)
			var key := Vector2i(floori(spot.x / 4.0), floori(spot.y / 4.0))
			for gx in range(-1, 2):
				for gz in range(-1, 2):
					var k2 := key + Vector2i(gx, gz)
					if not map._props_grid.has(k2):
						map._props_grid[k2] = []
					(map._props_grid[k2] as Array).append(spot)
			add.call(spot)
			made.append(spot)
	map.set_meta("levant_open_cover", made)


## Anything solid within r of p (the cover grid's 8 m squares).
static func _near_cover(grid: Dictionary, p: Vector2, r: float) -> bool:
	var k := Vector2i(floori(p.x / 8.0), floori(p.y / 8.0))
	var span := ceili(r / 8.0)
	for gx in range(-span, span + 1):
		for gz in range(-span, span + 1):
			for q: Vector2 in grid.get(k + Vector2i(gx, gz), []):
				if q.distance_to(p) < r:
					return true
	return false


## Out of the houses and the fighting-free places, no wall within OPEN_WALL (eight ways round).
static func _open_place(map: CityMap, p: Vector2) -> bool:
	if map._in_building(p) or map.in_no_combat(Vector3(p.x, 0.0, p.y)):
		return false
	for i in 8:
		var a := TAU * float(i) / 8.0
		var o := Vector2(cos(a), sin(a))
		if map._in_building(p + o * OPEN_WALL * 0.5) or map._in_building(p + o * OPEN_WALL):
			return false
	return true


## A cover group fits at spot: its corners out of the houses, cars and fighting-free places, off
## every carriageway and middle line by OPEN_KERB, clear of doorways and other props.
static func _group_fits(map: CityMap, segs: Dictionary, spot: Vector2, turn: float, group: Dictionary) -> bool:
	var basis := Basis(Vector3.UP, turn)
	for bx: Array in group["boxes"]:
		var mid := basis * Vector3(bx[0], 0.0, bx[2])
		for sx: float in [-0.5, 0.5]:
			for sz: float in [-0.5, 0.5]:
				var cr3 := Vector3(spot.x, 0.0, spot.y) + mid + basis * Vector3(float(bx[3]) * sx, 0.0, float(bx[5]) * sz)
				var cr := Vector2(cr3.x, cr3.z)
				if map._in_building(cr) or map._in_a_car(cr, 0.6) or map.in_no_combat(cr3):
					return false
	if map._door_distance(spot) < OPEN_GROUP_R + 1.5 or map._by_a_prop(spot, OPEN_GROUP_R + 0.6):
		return false
	var k := Vector2i(floori(spot.x / SEG_CELL), floori(spot.y / SEG_CELL))
	for gx in range(-2, 3):
		for gz in range(-2, 3):
			for seg: Array in segs.get(k + Vector2i(gx, gz), []):
				var q := Geometry2D.get_closest_point_to_segment(spot, seg[0], seg[1])
				if q.distance_to(spot) < float(seg[2]) * 0.5 + OPEN_KERB + OPEN_GROUP_R:
					return false
	return true


## Every street segment with its width, by the SEG_CELL squares it passes.
static func _wide_segment_grid(map: CityMap) -> Dictionary:
	var segs := {}
	for st: Dictionary in map.data["streets"]:
		var pts: Array = st["pts"]
		var w := float(st.get("width", 4.0))
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var n := maxi(ceili(a.distance_to(b) / (SEG_CELL * 0.5)), 1)
			var seen := {}
			for j in n + 1:
				var q := a.lerp(b, float(j) / n)
				var key := Vector2i(floori(q.x / SEG_CELL), floori(q.y / SEG_CELL))
				if seen.has(key):
					continue
				seen[key] = true
				if not segs.has(key):
					segs[key] = []
				(segs[key] as Array).append([a, b, w])
	return segs
