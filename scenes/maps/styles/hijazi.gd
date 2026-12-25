extends RefCounted
## The Hijazi style's own additions to a city district (Jeddah's Al-Balad).
##
## infill(data): the open-data map holds only the houses OpenStreetMap has drawn (254 in Al-Balad, a
## thin scatter on wide sand where the real old town is packed wall to wall). This lines the
## district's streets and lanes with tall coral-stone houses of its own, the way the old town is
## built: narrow fronts on the lane, party walls touching, a passage now and then, a small square
## left open here and there. The houses are ordinary map buildings (kind "house", src "gen"), so
## everything else (walls, roofs, rawasheen bays, doors, rooms, the minimap) treats them as any
## other. Seeded by the district's name: the server and every client build the same town.

const SEED := "hijazi-infill-1"
## Floors of a generated house and their weights (Al-Balad: three to six, mostly four and five).
const FLOORS := [3, 4, 4, 5, 5, 5, 6]
const LEVEL_H := 3.4
## A lot's front along its street, and its depth back from it (metres).
const FRONT := Vector2(7.0, 13.0)
const DEPTHS := [15.0, 12.0, 9.5, 7.5]
## Space kept from a building the map already has (a lane between them).
const KEEP_OFF := 1.6
## Room left beside a street where cars go (half its width plus its pavement, as _sidewalks
## draws it), and beside a lane or footway (half its width and a little).
const CAR_SIDE := 2.4
const LANE_SIDE := 0.5
## Of the lots that fit, this share is left open (a small square, a yard, a ruin's plot).
const LEAVE_OPEN := 0.12
## No more buildings in the district than this, all told (Tripoli's 1,681 builds and plays well).
const MAX_BUILDINGS := 1700
## Kept clear of the district's edge.
const EDGE := 12.0
const CELL := 30.0

const FOOT_KINDS := ["footway", "pedestrian", "path", "steps", "living_street", "track", "cycleway"]


## Adds the generated houses to data["buildings"] (once: a second call does nothing). Called after
## the fighting area's middle is chosen from the map's own houses, so the fight stays round the
## historic ones and not wherever the new houses come thickest.
static func infill(data: Dictionary, centre := Vector2.ZERO) -> int:
	_find_great_houses(data)
	if data.get("infilled", false):
		return 0
	data["infilled"] = true
	var buildings: Array = data["buildings"]
	var size: Array = data["size"]
	var half := Vector2(float(size[0]), float(size[1])) * 0.5 - Vector2(EDGE, EDGE)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(SEED + String(data.get("city", "")) + String(data.get("district", "")))
	# What a lot must stay off: the map's buildings (grown by KEEP_OFF) and the streets.
	var taken := {}
	var polys: Array[PackedVector2Array] = []
	for b: Dictionary in buildings:
		var p := _poly(b["poly"])
		if p.size() < 3:
			continue
		# (Places of worship are never entered and no roof is reached from beside them: the
		# owner, Dec 12. Houses keep further off them, a lane's width all round.)
		var off := SACRED_KEEP_OFF if String(b.get("kind", "")) in SACRED_KINDS else KEEP_OFF
		var grown := Geometry2D.offset_polygon(p, off)
		if grown.is_empty():
			continue
		polys.append(grown[0])
		_index(taken, grown[0], polys.size() - 1)
	var segs: Array = []
	var seg_cells := {}
	for s: Dictionary in data["streets"]:
		var pts: Array = s["pts"]
		var clear := float(s.get("width", 6.0)) * 0.5 + (LANE_SIDE if String(s.get("kind", "")) in FOOT_KINDS else CAR_SIDE)
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			if a.distance_to(b) < 0.5:
				continue
			segs.append([a, b, clear, String(s.get("kind", ""))])
			_index_seg(seg_cells, a, b, clear, segs.size() - 1)
	var water := _water_rings(data)
	# The real outlines first (Microsoft's footprints of the houses OpenStreetMap lacks), so the
	# town keeps its own street fronts, yards and squares; the generated houses only fill what is
	# still empty after them.
	_real_footprints(data, buildings, segs, seg_cells, polys, taken, half, water)
	var added := 0
	var room := MAX_BUILDINGS - buildings.size()
	for k in segs.size():
		if added >= room:
			break
		var seg: Array = segs[k]
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var length := a.distance_to(b)
		if length < FRONT.x:
			continue
		var d := (b - a) / length
		var n := Vector2(-d.y, d.x)
		for side: float in [1.0, -1.0]:
			var t := rng.randf_range(0.0, 3.0)
			while t + FRONT.x <= length and added < room:
				var front := minf(rng.randf_range(FRONT.x, FRONT.y), length - t)
				var lot := _fit(a + d * t, d, n * side, front, float(seg[2]) + 0.05, segs, seg_cells, polys, taken, half, water)
				if lot.is_empty():
					t += 2.0
					continue
				# Kept as taken either way: a lot left open stays a square, not a house's plot later.
				polys.append(lot)
				_index(taken, lot, polys.size() - 1)
				if rng.randf() >= LEAVE_OPEN:
					_add_house(buildings, lot, rng)
					added += 1
				# Party walls: the next house mostly starts at this one's side; sometimes a passage.
				var gap := 0.0
				var r := rng.randf()
				if r > 0.8:
					gap = 2.6
				elif r > 0.7:
					gap = 4.0
				t += front + gap
	added += _fill_blocks(buildings, segs, seg_cells, polys, taken, half, water, rng, room - added, centre)
	_name_places(data, buildings)
	return added


## Al-Balad's real outlines (data/maps_grow/<city, lower case>_footprints.json: jeddah_footprints.json, from Microsoft's Global ML
## Building Footprints by tools/maps/hijazi_footprints.py, ODbL 1.0): each one trimmed off the
## streets (as far as a generated house keeps off them) and off the map's own buildings (touching
## them, wall to wall, as the old town is built; a lane's width off a mosque), then added as a house
## of the old town's height. One trimmed to less than MIN_KEPT of itself, or split in two, is left
## out: it was a street or a yard more than a house. Returns how many were added.
const REAL := "res://data/maps_grow/%s_footprints.json"
const MIN_KEPT := 0.6
const MIN_FOOT := 12.0
## Kept off a building the map already has (touching it, not inside its wall).
const TOUCH := 0.1
## Landmarks the open map lacks, at their real spots (in the district's metres, the importer's frame):
## the footprint holding `at` becomes that house, `levels` high, one of the great houses (tall
## rawasheen). Nassif House (Bayt Nasseef, 21.4839 N 39.1878 E; OpenStreetMap's museum point of 2026-12-12
## falls in the same outline): on Souq Al-Alawi, with its old
## neem tree on the little square at its north side ("the house with the tree"), kept open.
const LANDMARKS := {"jeddah": [{"at": Vector2(83.0, 177.0), "name": "Nassif House", "name_ar": "بيت نصيف",
	"levels": 6, "tree": true}]}
## Named places OpenStreetMap has as a point only (its extract of 2026-12-12), put on the house
## that stands there (holding the point, or with a wall within PLACE_REACH m), whichever it is:
## the map's, a real outline or one of ours. One of the great houses.
const PLACES := {"jeddah": [
	{"at": Vector2(-50.8, -185.7), "name": "Salloum Residence", "name_ar": "بيت سلوم"},
	{"at": Vector2(44.5, 280.8), "name": "Tariq Abdulhakim Center", "name_ar": "مركز طارق عبدالحكيم"}]}
const PLACE_REACH := 8.0
## The tree: how far out from the house's north wall it stands (looked for in that range), the open
## ground kept round it, and how far it keeps off a street's line (past the street's half width).
const TREE_OUT := Vector2(3.5, 9.0)
const TREE_CLEAR := 6.5
const TREE_OFF_STREET := 1.2


static func _real_footprints(data: Dictionary, buildings: Array, segs: Array, seg_cells: Dictionary,
		polys: Array[PackedVector2Array], taken: Dictionary, half: Vector2, water: Array) -> int:
	var f := FileAccess.open(REAL % String(data.get("city", "")).to_lower(), FileAccess.READ)
	if f == null:
		return 0
	var g: Variant = JSON.parse_string(f.get_as_text())
	if not g is Dictionary:
		return 0
	# What the outlines are trimmed against: the map's buildings (a mosque grown by a lane's width).
	var solid: Array[PackedVector2Array] = []
	var solid_cells := {}
	for b: Dictionary in buildings:
		var p := _poly(b["poly"])
		if p.size() < 3:
			continue
		var grown := Geometry2D.offset_polygon(p, SACRED_KEEP_OFF if String(b.get("kind", "")) in SACRED_KINDS else TOUCH)
		if grown.is_empty():
			continue
		solid.append(grown[0])
		_index(solid_cells, grown[0], solid.size() - 1)
	var added := 0
	var marks: Array = LANDMARKS.get(String(data.get("city", "")).to_lower(), [])
	for arr: Array in g.get("buildings", []):
		if buildings.size() >= MAX_BUILDINGS:
			break
		var p := _poly(arr)
		if p.size() < 3 or not _inside(p, half) or _in_water(p, water):
			continue
		var whole := absf(CityMap._area(p))
		var cut := _trim(p, segs, seg_cells, solid, solid_cells)
		if cut.is_empty():
			continue
		var foot := absf(CityMap._area(cut))
		if foot < MIN_FOOT or foot < whole * MIN_KEPT:
			continue
		var c := _centroid(cut)
		var levels: int = FLOORS[posmod(int(c.x * 7.0) * 31 + int(c.y * 13.0), FLOORS.size())]
		if foot > 600.0:
			levels += 1
		var out: Array = []
		for q in cut:
			out.append([snappedf(q.x, 0.01), snappedf(q.y, 0.01)])
		var b := {"poly": out, "levels": levels, "height": levels * LEVEL_H + 0.8,
			"kind": "house", "name": "", "name_ar": "", "src": "ms"}
		for m: Dictionary in marks:
			if Geometry2D.is_point_in_polygon(m["at"], cut):
				b["name"] = m["name"]
				b["name_ar"] = m["name_ar"]
				b["levels"] = m["levels"]
				b["height"] = int(m["levels"]) * LEVEL_H + 0.8
				_great_houses[_house_key(cut)] = true
				if m.get("tree", false):
					var spot := _tree_spot(cut, segs, solid, solid_cells)
					if spot != Vector2.INF:
						data["hijazi_tree"] = [spot.x, spot.y]
						# Its square stays open: no generated house on it.
						var clearing := _circle(spot, TREE_CLEAR)
						polys.append(clearing)
						_index(taken, clearing, polys.size() - 1)
						solid.append(_circle(spot, 1.0))
						_index(solid_cells, solid[solid.size() - 1], solid.size() - 1)
		buildings.append(b)
		added += 1
		# The generated houses keep their lane's width off it, as off any of the map's.
		var grown := Geometry2D.offset_polygon(cut, KEEP_OFF)
		if not grown.is_empty():
			polys.append(grown[0])
			_index(taken, grown[0], polys.size() - 1)
		# And the next outline touches it, not overlaps it.
		var near := Geometry2D.offset_polygon(cut, TOUCH)
		if not near.is_empty():
			solid.append(near[0])
			_index(solid_cells, near[0], solid.size() - 1)
	return added


## Where a landmark's tree stands: on open ground off the house's north wall (the side facing -z),
## TREE_OUT from it, clear of every building and street; Vector2.INF when none is open.
static func _tree_spot(house: PackedVector2Array, segs: Array, solid: Array[PackedVector2Array], solid_cells: Dictionary) -> Vector2:
	var n := house.size()
	var best := -1
	var best_len := 0.0
	var ccw := not Geometry2D.is_polygon_clockwise(house)
	for i in n:
		var a := house[i]
		var b := house[(i + 1) % n]
		var e := b - a
		var out := Vector2(e.y, -e.x).normalized() if ccw else Vector2(-e.y, e.x).normalized()
		# The wall that faces north most, of a fair length.
		if out.y < -0.7 and e.length() > best_len:
			best_len = e.length()
			best = i
	if best < 0:
		return Vector2.INF
	var a := house[best]
	var b := house[(best + 1) % n]
	var e := b - a
	var out := Vector2(e.y, -e.x).normalized() if ccw else Vector2(-e.y, e.x).normalized()
	var along := e.normalized()
	var dist := TREE_OUT.x
	while dist <= TREE_OUT.y:
		for side: float in [0.0, -2.0, 2.0, -4.0, 4.0, -6.0, 6.0]:
			var p := (a + b) * 0.5 + along * side + out * dist
			if Geometry2D.intersect_polygons(_circle(p, 2.0), house).is_empty() and _tree_fits(p, segs, solid, solid_cells):
				return p
		dist += 0.5
	return Vector2.INF


static func _tree_fits(p: Vector2, segs: Array, solid: Array[PackedVector2Array], solid_cells: Dictionary) -> bool:
	var ring := _circle(p, 1.6)
	for key in _cells_of(ring):
		for k: int in solid_cells.get(key, []):
			if not Geometry2D.intersect_polygons(ring, solid[k]).is_empty():
				return false
	for sg: Array in segs:
		var c := Geometry2D.get_closest_point_to_segment(p, sg[0], sg[1])
		# (A lane's clear width is its half width and LANE_SIDE; a car street's has its pavement.)
		if c.distance_to(p) < float(sg[2]) - LANE_SIDE + TREE_OFF_STREET:
			return false
	return true


static func _circle(c: Vector2, r: float, sides := 12) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in sides:
		var a := TAU * i / sides
		out.append(c + Vector2(cos(a), sin(a)) * r)
	return out


## `p` with every street's way (as wide as a generated house keeps clear of it) and every solid
## shape near it cut away; empty when nothing is left or it falls apart in more than one piece.
static func _trim(p: PackedVector2Array, segs: Array, seg_cells: Dictionary, solid: Array[PackedVector2Array],
		solid_cells: Dictionary) -> PackedVector2Array:
	var cutters: Array[PackedVector2Array] = []
	var seen := {}
	for key in _cells_of(p):
		for k: int in seg_cells.get(key, []):
			if seen.has(k):
				continue
			seen[k] = true
			var sg: Array = segs[k]
			var a: Vector2 = sg[0]
			var b: Vector2 = sg[1]
			var r: float = sg[2]
			var d := (b - a).normalized()
			var n := Vector2(-d.y, d.x) * r
			a -= d * r
			b += d * r
			cutters.append(PackedVector2Array([a + n, b + n, b - n, a - n]))
	seen = {}
	for key in _cells_of(p):
		for k: int in solid_cells.get(key, []):
			if not seen.has(k):
				seen[k] = true
				cutters.append(solid[k])
	var cur := p
	for cutter in cutters:
		if Geometry2D.intersect_polygons(cur, cutter).is_empty():
			continue
		var parts := Geometry2D.clip_polygons(cur, cutter)
		if parts.size() != 1:
			return PackedVector2Array()
		cur = parts[0]
	return cur


## The blocks' insides, behind the houses on the streets: rows of houses with a lane between each
## two rows (ALLEY wide, open to the streets round the block), each tile of TILE metres turned to
## the street nearest it, as the old town's lanes follow its streets.
const TILE := 60.0
const PITCH := Vector2(12.0, 12.5)
const ALLEY := 3.4


static func _fill_blocks(buildings: Array, segs: Array, seg_cells: Dictionary, polys: Array[PackedVector2Array],
		taken: Dictionary, half: Vector2, water: Array, rng: RandomNumberGenerator, room: int, centre: Vector2) -> int:
	# Tiles nearest the fight first: if the district runs out of room, it is the far ones left open.
	var tiles: Array = []
	var x := -half.x
	while x < half.x:
		var z := -half.y
		while z < half.y:
			tiles.append(Vector2(x, z) + Vector2(TILE, TILE) * 0.5)
			z += TILE
		x += TILE
	tiles.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_squared_to(centre) < b.distance_squared_to(centre))
	var added := 0
	for mid: Vector2 in tiles:
		if added >= room:
			break
		var d := _street_dir(mid, segs)
		if d == Vector2.ZERO:
			continue
		var n := Vector2(-d.y, d.x)
		# Rows across the tile (a little past it each way, so neighbouring tiles meet).
		var u := -TILE * 0.6
		while u < TILE * 0.6 and added < room:
			var v := -TILE * 0.6
			while v < TILE * 0.6 and added < room:
				var fr := rng.randf_range(8.0, PITCH.x)
				var dp := rng.randf_range(8.0, PITCH.y - ALLEY * 0.5)
				var p0 := mid + d * u + n * v
				var lot := PackedVector2Array([p0, p0 + d * fr, p0 + d * fr + n * dp, p0 + n * dp])
				if _inside(lot, half) and not _in_water(lot, water) and not _near_street(lot, segs, seg_cells) \
						and not _overlaps_grown(lot, polys, taken):
					polys.append(lot)
					_index(taken, lot, polys.size() - 1)
					if rng.randf() >= LEAVE_OPEN:
						_add_house(buildings, lot, rng)
						added += 1
				v += PITCH.y + ALLEY
			u += PITCH.x + (ALLEY if rng.randf() < 0.35 else 0.0)
	return added


## A lot in a block's inside keeps a lane's width off everything already there, so each house has
## open ground at its door.
static func _overlaps_grown(lot: PackedVector2Array, polys: Array[PackedVector2Array], taken: Dictionary) -> bool:
	var grown := Geometry2D.offset_polygon(lot, ALLEY * 0.5)
	return grown.is_empty() or _overlaps(grown[0], polys, taken)


## The way of the street nearest p (within a tile and a half), or none.
static func _street_dir(p: Vector2, segs: Array) -> Vector2:
	var best := TILE * 1.5
	var dir := Vector2.ZERO
	for sg: Array in segs:
		var c := Geometry2D.get_closest_point_to_segment(p, sg[0], sg[1])
		var dd := c.distance_to(p)
		if dd < best:
			best = dd
			dir = ((sg[1] as Vector2) - (sg[0] as Vector2)).normalized()
	return dir


static func _add_house(buildings: Array, lot: PackedVector2Array, rng: RandomNumberGenerator) -> void:
	var levels: int = FLOORS[rng.randi() % FLOORS.size()]
	var arr: Array = []
	for q in lot:
		arr.append([snappedf(q.x, 0.01), snappedf(q.y, 0.01)])
	buildings.append({"poly": arr, "levels": levels, "height": levels * LEVEL_H + 0.8,
		"kind": "house", "name": "", "name_ar": "", "src": "gen"})


## A lot from p along d, out on the side o: the deepest of DEPTHS that clears every street, every
## building and lot already there, the water and the district's edge; none fits: empty.
static func _fit(p: Vector2, d: Vector2, o: Vector2, front: float, off: float, segs: Array, seg_cells: Dictionary,
		polys: Array[PackedVector2Array], taken: Dictionary, half: Vector2, water: Array) -> PackedVector2Array:
	var p0 := p + o * off
	var p1 := p0 + d * front
	for depth: float in DEPTHS:
		var p2 := p1 + o * depth
		var p3 := p0 + o * depth
		var lot := PackedVector2Array([p0, p1, p2, p3])
		if not _inside(lot, half) or _in_water(lot, water):
			continue
		if _near_street(lot, segs, seg_cells):
			continue
		if _overlaps(lot, polys, taken):
			continue
		return lot
	return PackedVector2Array()


static func _inside(lot: PackedVector2Array, half: Vector2) -> bool:
	for q in lot:
		if absf(q.x) > half.x or absf(q.y) > half.y:
			return false
	return true


## Points along the lot's outline (every 2 m) and its middle, each against the streets near it.
static func _near_street(lot: PackedVector2Array, segs: Array, seg_cells: Dictionary) -> bool:
	var pts := PackedVector2Array()
	for i in lot.size():
		var a := lot[i]
		var b := lot[(i + 1) % lot.size()]
		var steps := maxi(1, ceili(a.distance_to(b) / 2.0))
		for s in steps:
			pts.append(a.lerp(b, float(s) / steps))
	pts.append((lot[0] + lot[2]) * 0.5)
	for q in pts:
		var key := Vector2i(floori(q.x / CELL), floori(q.y / CELL))
		for k: int in seg_cells.get(key, []):
			var sg: Array = segs[k]
			var c := Geometry2D.get_closest_point_to_segment(q, sg[0], sg[1])
			if c.distance_to(q) < float(sg[2]) - 0.02:
				return true
	return false


static func _overlaps(lot: PackedVector2Array, polys: Array[PackedVector2Array], taken: Dictionary) -> bool:
	# (Shrunk a little: houses touching wall to wall do not count as overlapping.)
	var inner := Geometry2D.offset_polygon(lot, -0.15)
	if inner.is_empty():
		return true
	var seen := {}
	for key in _cells_of(lot):
		for k: int in taken.get(key, []):
			if seen.has(k):
				continue
			seen[k] = true
			if not Geometry2D.intersect_polygons(inner[0], polys[k]).is_empty():
				return true
	return false


static func _water_rings(data: Dictionary) -> Array:
	var out: Array = []
	for w: Dictionary in data.get("water", []):
		if w.has("poly"):
			out.append(_poly(w["poly"]))
	return out


static func _in_water(lot: PackedVector2Array, water: Array) -> bool:
	for ring: PackedVector2Array in water:
		if ring.size() >= 3 and not Geometry2D.intersect_polygons(lot, ring).is_empty():
			return true
	return false


static func _cells_of(poly: PackedVector2Array) -> Array:
	var lo := poly[0]
	var hi := poly[0]
	for q in poly:
		lo = lo.min(q)
		hi = hi.max(q)
	var out: Array = []
	for x in range(floori(lo.x / CELL), floori(hi.x / CELL) + 1):
		for z in range(floori(lo.y / CELL), floori(hi.y / CELL) + 1):
			out.append(Vector2i(x, z))
	return out


static func _index(cells: Dictionary, poly: PackedVector2Array, k: int) -> void:
	for key in _cells_of(poly):
		if not cells.has(key):
			cells[key] = []
		(cells[key] as Array).append(k)


static func _index_seg(cells: Dictionary, a: Vector2, b: Vector2, r: float, k: int) -> void:
	var box := PackedVector2Array([a.min(b) - Vector2(r, r), a.max(b) + Vector2(r, r)])
	_index(cells, box, k)


static func _poly(arr: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Array in arr:
		out.append(Vector2(p[0], p[1]))
	return out


static func _centroid(poly: PackedVector2Array) -> Vector2:
	var c := Vector2.ZERO
	for p in poly:
		c += p
	return c / poly.size()


# --- Facades ------------------------------------------------------------------
# Called from CityMap._facade (on its worker threads: only the map's data and its drawing helpers
# are used, no scene calls) for the hijazi style.

## A roshan's paint, by house: dark teak, Jeddah green, turquoise, blue, and the white-washed ones.
## (Alpha: the openings shader's part: wood grain or flat paint.)
const ROSHAN_PAINT := [Color(0.34, 0.22, 0.13, 0.75), Color(0.3, 0.2, 0.12, 0.75), Color(0.18, 0.32, 0.23, 0.5),
	Color(0.15, 0.35, 0.37, 0.5), Color(0.19, 0.27, 0.42, 0.5), Color(0.86, 0.84, 0.78, 0.5)]
const LATTICE_BACK := Color(0.07, 0.05, 0.04)
## The rawasheen's work (roshan's _roshan_work) in meshes of their own, per DETAIL_CELL square, drawn to
## DETAIL_FAR (by the graphics tier) from the square's edge, with no shadow; past it the roshan's shape
## alone, its body in the lattice's mean shade (wood toward LATTICE_BACK by ROSHAN_FAR_SHADE).
## (40 m squares, the low tiers' reach shorter, since 2026-12-14: in 80 m squares to 90 m the low tier
## drew a quarter of a kilometre of lattices round a player, 254 thousand of Qabil Street's 700 thousand
## triangles.)
const DETAIL_CELL := 40.0
const DETAIL_FAR := [55.0, 85.0, 130.0, 180.0]
const ROSHAN_FAR_SHADE := 0.55
## The walls' material (CityMap._style_materials) toned for Al-Balad (the lead's look, 2026-12-13: the
## coral stone through the plaster read as a pink camouflage print, big hard blotches, and the flat
## roofs burned out to pure white in the sun): the patches where the plaster is off smaller
## (wear_metres, building.gdshader's 11 m), fewer, and the stone under them lifted toward the plaster's
## cream (brick_tint over the shader's grey 0.88), so they read as a soft coral-limestone mottling; the
## faces looking up a warm grey (ROOF, roof_tint; the proxies' far roofs the same, CityMap._sky_roof).
const PATCH_METRES := 4.2
const PATCH_SHIFT := 0.07
## How far a patch goes to the stone (building.gdshader's `worn`, 1: all the way): the rest is the
## plaster's, so a patch's edge is a soft shift of shade, not a hard line.
const PATCH_DEPTH := 0.28
const CORAL := Vector3(1.18, 1.22, 1.26)
## The plaster's own tint, a cream (it was Color(0.96, 0.94, 0.9), which with the house tones read pink;
## and Color(0.97, 0.94, 0.84) on the lime-washed plaster still read a cold lilac grey under the
## sky, 2026-12-13).
const CREAM := Color(1.12, 1.0, 0.76)
const ROOF := Vector3(0.8, 0.78, 0.74)
static var _walled := {}
## The walls' plaster (Ahmed on his phone, v14, Dec 13: graphics 4/10; the walls a grey-and-white
## camouflage print): the smooth plaster (grey_plaster_03) lime-washed part way (building.gdshader's
## `whitewash`, its relief kept) to the warm cream of Al-Balad's lime, not the rough white set, whose
## scan is flaked with dark patches all over. 1k, as the lead's rule (the 2k sets were twice the
## memory and upload on the phone for no difference at street level).
const LIME := 0.3


## Jeddah's walls, stone and ground (CityMap._style_materials).
static func materials() -> Dictionary:
	return {"wall": walled(MapKit.building("grey_plaster_03", 2.0, "1k", CREAM, "plaster_stone_wall_02", LIME), true),
		"stone": walled(MapKit.building("plaster_stone_wall_02", 2.1, "1k", Color(0.95, 0.92, 0.86)), false),
		"ground": "cobblestone_square"}
## Al-Balad's ground (the owner, Dec 14: "ground/wall look"): its lanes and squares are laid with
## stone slabs, not the small dark cobbles every old city shares (CityMap._streets' own, heavy with
## dark stains: the lanes read as wet mud from the street, and the open squares, cleaner cobbles,
## stood apart from them at a hard edge). One material for both (no seam, no new shader variant, no
## new texture): the old slab set already shipped for Riyadh (riyadh_old_paving, 1k) cooled from
## its orange to the grey-beige of Jeddah's coral limestone, a little sand in the joints, few and
## light stains, none of the shared shader's extra wear (its own per-stone shading and missing
## stones broke the slabs into blotches). (ambientCG PavingStones128 was tried: its veined grey
## slabs without joints read as a parquet floor at the phone tier.)
const PAVE_SET := "riyadh_old_paving"
const PAVE_METRES := 2.6
const PAVE_TINT := Color(0.8, 0.88, 1.0)
const PAVE_SAND := 0.3
const PAVE_STAINS := 0.15
const PAVE_STAIN := Color(0.46, 0.41, 0.35)
const PAVE_WEAR := 0.0
static func paving() -> Material:
	return MapKit.ground(PAVE_SET, PAVE_METRES, "1k", PAVE_TINT, PAVE_SAND, PAVE_STAINS, PAVE_STAIN, PAVE_WEAR)


## Al-Balad's far blocks (CityMap._proxies, past the detail distance): their colour is the plaster's
## mean times the house's tone, with none of the building shader's grime, contact shade or warm
## light, so from the plane (Dec 14) they read near-white and grey round the warm tan houses near
## (sRGB, sunlit faces: near 199,180,152 against far 219,213,201). Taken down by that, in sRGB.
const FAR_WARM := Color(0.91, 0.85, 0.76)
static func far_colour(mean: Color) -> Color:
	var col := mean.linear_to_srgb()
	return Color(col.r * FAR_WARM.r, col.g * FAR_WARM.g, col.b * FAR_WARM.b).srgb_to_linear()


## The walls the shops were put on (by _wall_key of the wall's middle): no footing, pipe or
## litter in front of their bays.
static var _shop_walls := {}
static func walled(m: Material, plastered: bool) -> Material:
	if not m is ShaderMaterial or MapKit.bare:
		return m
	# (Its own copy, made once: MapKit keeps one material for every user of the same set, and the
	# buildings' meshes are one per chunk and material.)
	if _walled.has(m):
		return _walled[m]
	var own := (m as ShaderMaterial).duplicate() as ShaderMaterial
	_walled[m] = own
	own.set_shader_parameter("roof_tint", ROOF)
	if plastered:
		own.set_shader_parameter("tint", CREAM)
		own.set_shader_parameter("wear_metres", PATCH_METRES)
		own.set_shader_parameter("patch_shift", PATCH_SHIFT)
		own.set_shader_parameter("brick_tint", CORAL)
		own.set_shader_parameter("worn", PATCH_DEPTH)
	return own


const BEAM := Color(0.27, 0.19, 0.12, 0.75)
const COPING := Color(0.93, 0.91, 0.86)
## Of the window slots off a house's main wall, one in this many gets a roshan.
const SIDE_ROSHAN := 3
## Mosques and churches: closed, solid, no way in or up (the owner, Dec 12). Nothing of this
## style's is drawn on them, built against them or set against their walls.
const SACRED_KINDS := ["mosque", "worship"]
## How far a new house keeps off one.
const SACRED_KEEP_OFF := 4.0
## How far the landmark tree is drawn (it is seen over the roofs from the plane).
const TREE_FAR := 700.0
## How far a souq piece keeps off one.
const SACRED_CLEAR := 2.5
## The great houses' bare teak.
const GREAT_WOOD := Color(0.29, 0.19, 0.11, 0.75)
## Besides the named ones, one tall old house (four floors and more, from the map) in GREAT_SHARE.
const GREAT_SHARE := 6
## The great houses, by _house_key (filled before the facades are drawn; read from their threads).
static var _great_houses := {}


## The houses that get the tall rawasheen: the map's named houses and some of its other tall ones.
static func _find_great_houses(data: Dictionary) -> void:
	for b: Dictionary in data["buildings"]:
		if String(b.get("kind", "")) != "house" or String(b.get("src", "")) == "gen":
			continue
		var named := String(b.get("name", "")) != "" or String(b.get("name_ar", "")) != ""
		var poly := _poly(b["poly"])
		var key := _house_key(poly)
		if named or (int(b.get("levels", 1)) >= 4 and posmod(hash(key), GREAT_SHARE) == 0):
			_great_houses[key] = true


## A footprint's key whatever its winding, its first corner or a closing corner: its box's middle.
static func _house_key(poly: PackedVector2Array) -> Vector2i:
	var lo := poly[0]
	var hi := poly[0]
	for p in poly:
		lo = lo.min(p)
		hi = hi.max(p)
	return Vector2i(roundi((lo.x + hi.x)), roundi((lo.y + hi.y)))


## One window slot of a hijazi house, floor f (1 up), at `at` on the wall: true when this draws it
## (a roshan two floors high on an odd floor) or when the roshan below covers it (the next floor up);
## false leaves the slot to an ordinary window. The main wall (the door's) has a roshan in every
## other slot as before; the other walls fewer, and a roshan on each is the real thing worked: a
## lattice of the mangour over the dark inside, a slatted apron on carved brackets, a crown on top.
static func bay(map: Node, st: SurfaceTool, main_wall: bool, f: int, k: int, at: Vector2, dir: Vector2, out: Vector2,
		y0: float, floor_h: float, h: float, poly: PackedVector2Array) -> bool:
	if k % 2 != 0:
		return false
	# Over the main door the carved doorway's fanlight rises into the first floor: a plain window there.
	if main_wall and f == 1 and at.distance_to(_door_mid(poly)) < DOOR_W * 0.5 + 1.3:
		return false
	# A great house (Nasseef's, Matbouli's, Baeshen's...): one tall roshan from the first floor to
	# under the roof on every second slot of every wall, in bare dark teak.
	if _great_houses.has(_house_key(poly)):
		if f == 1:
			roshan(map, st, at, dir, out, y0 - 0.4, h - y0 - 0.2, GREAT_WOOD, 2.4 if main_wall else 2.0)
		return true
	var slot := hash(Vector2i(roundi(at.x * 2.0), roundi(at.y * 2.0)))
	if not main_wall and posmod(slot, SIDE_ROSHAN) != 0:
		return false
	if f % 2 == 0:
		# The floor above a roshan: its upper half.
		return f >= 2
	var paint: Color = ROSHAN_PAINT[posmod(hash(Vector2i(roundi(poly[0].x), roundi(poly[0].y))), ROSHAN_PAINT.size())]
	roshan(map, st, at, dir, out, y0 - 0.4, minf(floor_h * 2.0 - 0.5, h - y0 - 0.2), paint, 2.0 if main_wall else 1.6)
	return true


static func roshan(map: Node, st: SurfaceTool, at: Vector2, dir: Vector2, out: Vector2, y0: float, height: float,
		wood: Color, width: float) -> void:
	var depth := 0.55
	map._bays_lock.lock()
	map.bays.append([at, out])
	map._bays_lock.unlock()
	var dark := wood.darkened(0.35)
	var front := at + out * depth
	var apron := 0.75
	var crown := 0.38
	var body0 := y0 + apron
	var body_h := height - apron - crown
	# Its shape, in the house's own facade mesh (drawn far, with a shadow): the body in the lattice's
	# mean shade, the apron, the crown and its cornice, the sides and the caps, 14 triangles.
	map._opening(st, front, dir, out, width, body0, body_h, wood.lerp(LATTICE_BACK, ROSHAN_FAR_SHADE))
	map._opening(st, front, dir, out, width, y0, apron, wood)
	map._opening(st, front, dir, out, width, body0 + body_h, crown, wood)
	map._opening(st, front + out * 0.08, dir, out, width + 0.2, y0 + height - 0.12, 0.12, wood.lightened(0.1))
	for side: float in [-1.0, 1.0]:
		var side_edge := at + dir * side * width * 0.5
		var side_facing := dir * side
		map._opening(st, side_edge + out * depth * 0.5, Vector2(-side_facing.y, side_facing.x), side_facing, depth, y0, height, wood)
	for y: float in [y0, y0 + height]:
		_flat_cap(st, at, dir, out, width, depth, y, 1.0 if y > y0 else -1.0, wood)
	# Its work (about 130 triangles: the lattice's bars, the apron's slats, the brackets, the crest)
	# in a mesh of its own per DETAIL_CELL, near only and no shadow (Jeddah's roofs view drew 1.7
	# million triangles, a third of them the rawasheen's bars across the town).
	var work := work_tool(map, at, st)
	_roshan_work(map, work, at, dir, out, y0, height, wood, dark, width, depth, front, apron, body0, body_h)


## The near-only work's SurfaceTool (the rawasheen's work, the copings' teeth, the windows' frames) for
## the DETAIL_CELL square holding `at`: one of the facade chunk being drawn (its tool `st` carries them,
## "work": CityMap._facades_for), or `st` itself where there is none. (They were one set for the whole
## town behind a lock, kept loose, a hundred-odd bytes a corner, until the last house was drawn:
## Jeddah's loading held 3 GB at its worst, and the worker threads waited for each other, Dec 24.)
static func work_tool(_map: Node, at: Vector2, st: SurfaceTool) -> SurfaceTool:
	if st == null or not st.has_meta("work"):
		return st
	var tools: Dictionary = st.get_meta("work")
	var key := Vector2i(floori(at.x / DETAIL_CELL), floori(at.y / DETAIL_CELL))
	if not tools.has(key):
		var made := SurfaceTool.new()
		made.begin(Mesh.PRIMITIVE_TRIANGLES)
		# (Its building's number for the shelling, as the facade it is drawn on carries it: the
		# rawasheen and the windows' frames come down with their house, CityMap.collapse.)
		made.set_custom_format(0, SurfaceTool.CUSTOM_R_FLOAT)
		tools[key] = made
	var work: SurfaceTool = tools[key]
	work.set_custom(0, st.get_meta("fall_tag", Color(0, 0, 0, 0)))
	return work


## Worker thread: a chunk's near-only work, its corners joined: {square: mesh arrays}.
static func work_arrays(tools: Dictionary) -> Dictionary:
	var out := {}
	for key: Vector2i in tools:
		var st: SurfaceTool = tools[key]
		st.index()
		var arrays := st.commit_to_arrays()
		if arrays.size() > Mesh.ARRAY_INDEX and arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array and not (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty():
			out[key] = arrays
	return out


## Several mesh arrays of the same kind as one (a square over two chunks or four).
static func joined(parts: Array) -> Array:
	var out: Array = (parts[0] as Array).duplicate()
	for p in range(1, parts.size()):
		var part: Array = parts[p]
		var base := (out[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		for k in Mesh.ARRAY_MAX:
			if out[k] == null or part[k] == null:
				continue
			if k != Mesh.ARRAY_INDEX:
				var all: Variant = out[k]
				all.append_array(part[k])
				out[k] = all
				continue
			var idx: PackedInt32Array = out[k]
			var more: PackedInt32Array = part[k]
			for i in more.size():
				more[i] += base
			idx.append_array(more)
			out[k] = idx
	return out


static func _roshan_work(map: Node, st: SurfaceTool, at: Vector2, dir: Vector2, out: Vector2, y0: float, height: float,
		wood: Color, dark: Color, width: float, depth: float, front: Vector2, apron: float, body0: float, body_h: float) -> void:
	# The body: dark behind, the lattice's bars over it (upright and across), a sash rail at the
	# middle where the lower lights open.
	map._opening(st, front + out * 0.006, dir, out, width, body0, body_h, LATTICE_BACK)
	var uprights := maxi(3, roundi(width / 0.32))
	for u in uprights + 1:
		var x := -width * 0.5 + width * float(u) / uprights
		map._opening(st, front + out * 0.015 + dir * x, dir, out, 0.045 if u % uprights != 0 else 0.1, body0, body_h, wood)
	var rails := maxi(4, roundi(body_h / 0.28))
	for r in rails + 1:
		map._opening(st, front + out * 0.02, dir, out, width, body0 + body_h * float(r) / rails - 0.02, 0.04 if r % rails != 0 else 0.09, wood)
	map._opening(st, front + out * 0.03, dir, out, width + 0.04, body0 + body_h * 0.48, 0.09, dark)
	# The apron's slats on its panel, a moulding over it.
	for s in 4:
		map._opening(st, front + out * 0.015, dir, out, width - 0.24, y0 + 0.12 + s * 0.13, 0.06, dark)
	map._opening(st, front + out * 0.05, dir, out, width + 0.1, body0 - 0.08, 0.1, wood.lightened(0.12))
	# The crown's crest over its cornice.
	_crest(st, front + out * 0.08, dir, out, width + 0.1, y0 + height, wood.lightened(0.1))
	# The sides: lattice too (dark with two bars), the same height.
	for side: float in [-1.0, 1.0]:
		var edge := at + dir * side * width * 0.5
		var facing := dir * side
		var along := Vector2(-facing.y, facing.x)
		map._opening(st, edge + out * depth * 0.5 + facing * 0.01, along, facing, depth - 0.12, body0, body_h, LATTICE_BACK)
		for r in 3:
			map._opening(st, edge + out * depth * 0.5 + facing * 0.02, along, facing, depth - 0.1, body0 + body_h * (r + 1) / 4.0, 0.04, wood)
	# Three brackets carrying it, each a stepped corbel out from the wall.
	for x: float in [-0.38, 0.0, 0.38]:
		var foot := at + dir * x * width
		for step in 3:
			var d := depth * (0.9 - step * 0.25)
			var c := foot + out * d * 0.5
			for face: float in [-1.0, 1.0]:
				var fb := dir * face
				map._opening(st, c + fb * 0.05, Vector2(-fb.y, fb.x), fb, d, y0 - 0.14 * (step + 1), 0.14, dark)
			map._opening(st, foot + out * d, dir, out, 0.1, y0 - 0.14 * (step + 1), 0.14, dark)


## A row of small pointed teeth along the top of a roshan's cornice.
static func _crest(st: SurfaceTool, at: Vector2, dir: Vector2, out: Vector2, width: float, y: float, col: Color) -> void:
	if dir.y * out.x - dir.x * out.y < 0.0:
		dir = -dir
	var teeth := maxi(4, roundi(width / 0.3))
	var w := width / teeth
	var n3 := Vector3(out.x, 0.0, out.y)
	for t in teeth:
		var l := at + dir * (-width * 0.5 + w * t)
		var r := l + dir * w
		var m := (l + r) * 0.5
		for v: Vector3 in [Vector3(l.x, y, l.y), Vector3(m.x, y + w * 0.9, m.y), Vector3(r.x, y, r.y)]:
			st.set_color(col)
			st.set_normal(n3)
			st.add_vertex(v)


static func _flat_cap(st: SurfaceTool, at: Vector2, dir: Vector2, out: Vector2, width: float, depth: float, y: float, up: float, col: Color) -> void:
	var l := at - dir * width * 0.5
	var r := at + dir * width * 0.5
	var lf := l + out * depth
	var rf := r + out * depth
	var verts := [Vector3(l.x, y, l.y), Vector3(rf.x, y, rf.y), Vector3(r.x, y, r.y), Vector3(l.x, y, l.y), Vector3(lf.x, y, lf.y), Vector3(rf.x, y, rf.y)]
	if ((verts[2] as Vector3) - verts[0]).cross((verts[1] as Vector3) - verts[0]).y * up < 0.0:
		verts.reverse()
	for v: Vector3 in verts:
		st.set_color(col)
		st.set_normal(Vector3(0, up, 0))
		st.add_vertex(v)


## A hijazi wall's own dressing, once per wall: the teak beams laid in the coral-stone courses at
## each floor (the taqaleel, showing through the plaster), and the white crenellated coping along
## the roof's edge (the shurafat). None where the house next door stands against the wall.
static func wall(map: Node, st: SurfaceTool, a: Vector2, dir: Vector2, out: Vector2, edge: float, h: float,
		floors: int, floor_h: float, kind: String) -> void:
	if kind in SACRED_KINDS or edge < 2.2:
		return
	# The wall in pieces of about 3 m, each drawn where nothing stands against it.
	var pieces := maxi(1, roundi(edge / 3.0))
	var piece := edge / pieces
	for p in pieces:
		var mid := a + dir * (piece * (p + 0.5))
		var against: float = map.beside_height(mid, out)
		for f in range(1, floors):
			var y := f * floor_h - 0.12
			if against > y - 0.2:
				continue
			map._opening(st, mid - out * 0.012, dir, out, piece + 0.02, y, 0.16, BEAM)
		if against > h - 0.5:
			continue
		# The coping: a band, then its teeth (stepped, two to a metre).
		map._opening(st, mid - out * 0.01, dir, out, piece + 0.02, h - 0.22, 0.22, COPING)
		# (Its teeth near only, with the rawasheen's work: from afar the band alone.)
		var work := work_tool(map, mid, st)
		_crenels(work, mid + out * 0.02, dir, out, piece, h, COPING)


static func _crenels(st: SurfaceTool, at: Vector2, dir: Vector2, out: Vector2, width: float, y: float, col: Color) -> void:
	if dir.y * out.x - dir.x * out.y < 0.0:
		dir = -dir
	var teeth := maxi(1, roundi(width / 0.5))
	var w := width / teeth
	var n3 := Vector3(out.x, 0.0, out.y)
	for t in teeth:
		var l := at + dir * (-width * 0.5 + w * t + w * 0.15)
		var r := at + dir * (-width * 0.5 + w * (t + 1) - w * 0.15)
		var lo := y
		var hi := y + 0.32
		var mid_y := y + 0.2
		var lm := l.lerp(r, 0.25)
		var rm := l.lerp(r, 0.75)
		# A stepped tooth: a broad base and a narrow top, as two quads.
		for q: Array in [[l, r, lo, mid_y], [lm, rm, mid_y, hi]]:
			var p0: Vector2 = q[0]
			var p1: Vector2 = q[1]
			var y0: float = q[2]
			var y1: float = q[3]
			for v: Vector3 in [Vector3(p0.x, y0, p0.y), Vector3(p1.x, y1, p1.y), Vector3(p1.x, y0, p1.y),
					Vector3(p0.x, y0, p0.y), Vector3(p0.x, y1, p0.y), Vector3(p1.x, y1, p1.y)]:
				st.set_color(col)
				st.set_normal(n3)
				st.add_vertex(v)


# --- The souq -----------------------------------------------------------------
# Called from CityMap.build after its clutter (main thread), on the server too: the stalls, benches
# and water stands are solid (cover is the same for everyone); the shades overhead are not.

## Streets that are souqs by name (Souq Al-Alawi, the Jami' souq, Qabil Street's shops).
const SOUQ_WORDS := ["souk", "souq", "سوق", "qabil", "قابل"]
## Other lanes of the old town get benches and water stands, fewer.
const LANE_KINDS := ["pedestrian", "footway", "living_street", "residential"]
const SOUQ_STEP := 4.5
const LANE_STEP := 16.0
const SHADE_STEP := 6.0
const SHADE_Y := 4.4
## Each piece: its model, its depth back to the wall, its collision box (size), drawn how far.
const PIECES := {
	"souq_stall_01": [1.95, Vector3(2.6, 0.9, 1.2)],
	"souq_stall_02": [1.95, Vector3(2.6, 0.9, 1.2)],
	"hijazi_kursi_01": [0.7, Vector3(1.6, 0.66, 0.62)],
	"hijazi_zeer_01": [0.55, Vector3(1.5, 1.0, 0.5)],
	"spice_sacks_01": [0.55, Vector3.ZERO],
	"coffee_table_01": [0.8, Vector3.ZERO],
}
## Kept clear between a piece's front and the wall across (the bots' ways and the players' run).
const CLEAR_WAY := 2.6
## In a lane, never more than this many metres without something to crouch behind (a water stand or
## a bench against the wall, the sides taken in turn): the long straight lanes (Qabil Street's 233 m,
## the lane east of Al-Balad's 223 m) were open shooting galleries, nothing between a player and the
## far end (the owner's brief, phase 3: cover and sightlines, 2026-12-14).
const LANE_COVER_GAP := 26.0

const SOUQ_FAR := [30.0, 40.0, 55.0, 70.0]


static func souq(map: Node) -> Dictionary:
	var data: Dictionary = map.data
	var body := StaticBody3D.new()
	body.name = "HijaziSouq"
	body.set_meta("surface", 2)
	map.add_child(body)
	var picks := {}
	var shades: Array[Transform3D] = []
	var sacred: Array[PackedVector2Array] = []
	for b: Dictionary in data["buildings"]:
		if String(b.get("kind", "")) in SACRED_KINDS:
			var grown := Geometry2D.offset_polygon(_poly(b["poly"]), SACRED_CLEAR)
			if not grown.is_empty():
				sacred.append(grown[0])
	# Where people go: the fighting area and a margin (nothing is seen further off from it).
	var area := Rect2(map.play_centre() - map.play_half(), map.play_half() * 2.0).grow(80.0)
	var counts := {"stalls": 0, "benches": 0, "water": 0, "goods": 0, "shades": 0}
	for s: Dictionary in data["streets"]:
		var names := (String(s.get("name", "")) + " " + String(s.get("name_ar", ""))).to_lower()
		var is_souq := SOUQ_WORDS.any(func(w: String) -> bool: return names.contains(w))
		var kind := String(s.get("kind", ""))
		if not is_souq and not kind in LANE_KINDS:
			continue
		var width := float(s.get("width", 5.0))
		var pts: Array = s["pts"]
		var step := SOUQ_STEP if is_souq else LANE_STEP
		var carry := 0.0
		var flip := 1.0
		var done := 0.0
		var last_shade := -INF
		var since := 0.0
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var length := a.distance_to(b)
			if length < 0.5:
				continue
			var d := (b - a) / length
			var n := Vector2(-d.y, d.x)
			var t := carry
			while t < length:
				var p := a + d * t
				var walked := done + t
				t += step
				since += step
				if not area.has_point(p):
					continue
				flip = -flip
				var h := hash(Vector2i(roundi(p.x * 2.0), roundi(p.y * 2.0)))
				# A souq has its shops on both sides; another lane a piece now and then on one, and
				# one for cover where it has gone LANE_COVER_GAP without (tried on both sides).
				var owed := not is_souq and since >= LANE_COVER_GAP
				for side in ([1.0, -1.0] if is_souq or owed else [flip]):
					var hs := h if side > 0.0 else hash(h)
					var model := _pick(is_souq, hs)
					if model == "" and owed:
						model = "hijazi_zeer_01" if posmod(hs / 13, 3) != 0 else "hijazi_kursi_01"
					if model != "" and _place(map, body, picks, model, p, n * side, width, sacred):
						counts[_count_key(model)] += 1
						since = 0.0
						if owed:
							counts["cover"] = int(counts.get("cover", 0)) + 1
							break
				# A shade across the souq every few metres, from wall to wall.
				if is_souq and walked - last_shade >= SHADE_STEP:
					var x := _shade(map, p, n, width, sacred)
					if x != Transform3D():
						shades.append(x)
						counts["shades"] += 1
						last_shade = walked
			carry = t - length
			done += length
	# A landmark's tree (Nassif House's neem): its trunk solid, its crown drawn.
	var tree_at := Transform3D()
	if data.has("hijazi_tree"):
		var tp: Array = data["hijazi_tree"]
		var y: float = map._height_at(Vector2(tp[0], tp[1])) if map.has_method("_height_at") else 0.0
		tree_at = Transform3D(Basis(Vector3.UP, 0.6), Vector3(float(tp[0]), y, float(tp[1])))
		var trunk := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.65
		cyl.height = 4.6
		trunk.shape = cyl
		trunk.position = tree_at.origin + Vector3(0.0, 2.3, 0.0)
		body.add_child(trunk)
		counts["trees"] = 1
	if map.server_only:
		return counts
	var settings: Node = map.get_tree().root.get_node_or_null("Settings") if map.is_inside_tree() else null
	var level := clampi(int(settings.graphics) if settings else 1, 0, 3)
	var no_tints: Array[Color] = []
	var shops := _shopfronts(map, level)
	counts["shop_bays"] = shops[0]
	counts["shop_signs"] = shops[1]
	var walls := _facades(map, level)
	counts["wall_acs"] = walls[0]
	counts["lanterns"] = walls[1]
	counts["street_things"] = walls[2]
	if counts.has("trees"):
		var tree_mesh: Mesh = OwnWares.tree("neem")
		if tree_mesh == null:
			tree_mesh = MapKit.merged_mesh("hijazi_neem_01")
		if tree_mesh:
			var one: Array[Transform3D] = [tree_at]
			map._instances(tree_mesh, one, TREE_FAR, true, 0.0, no_tints, map.GRASS_CELL)
	for m: String in picks:
		var mesh := OwnWares.street_mesh(m)
		if mesh == null:
			mesh = MapKit.merged_mesh(m)
		if mesh == null:
			push_warning("HijaziStyle: souq model missing: %s" % m)
			continue
		var xforms: Array[Transform3D] = []
		xforms.assign(picks[m])
		map._instances(mesh, xforms, SOUQ_FAR[level], level >= 2, 0.0, no_tints, map.GRASS_CELL)
	if not shades.is_empty():
		var shade_mesh := MapKit.merged_mesh("hijazi_shade_01")
		if shade_mesh:
			map._instances(shade_mesh, shades, SOUQ_FAR[level] + 20.0, level >= 1, 0.0, no_tints, map.GRASS_CELL)
	return counts


static func _count_key(model: String) -> String:
	if model.begins_with("souq_stall"):
		return "stalls"
	if model == "hijazi_kursi_01":
		return "benches"
	if model == "hijazi_zeer_01":
		return "water"
	return "goods"


## What stands at a spot (by its hash): in a souq mostly stalls, goods and a coffee table between
## them; in another lane now and then a bench or a water stand; "" for nothing.
static func _pick(is_souq: bool, h: int) -> String:
	var r := posmod(h, 100)
	if is_souq:
		if r < 50:
			return "souq_stall_01" if posmod(h / 100, 2) == 0 else "souq_stall_02"
		if r < 62:
			return "spice_sacks_01"
		if r < 72:
			return "hijazi_kursi_01"
		if r < 77:
			return "coffee_table_01"
		if r < 81:
			return "hijazi_zeer_01"
		return ""
	if r < 22:
		return "hijazi_kursi_01"
	if r < 32:
		return "hijazi_zeer_01"
	return ""


## Sets `model` against the wall on side `o` of the street point p (its front to the street), when
## the wall is near enough, the middle of the lane stays clear, and no doorway, prop or other
## street is in the way. Its box goes on the shared body; true when placed.
static func _place(map: Node, body: StaticBody3D, picks: Dictionary, model: String, p: Vector2, o: Vector2, width: float,
		sacred: Array[PackedVector2Array]) -> bool:
	var piece: Array = PIECES[model]
	var depth: float = piece[0]
	var reach_out := width * 0.5 + 3.0
	var wall := _wall_distance(map, p, o, reach_out)
	if wall < 0.0:
		return false
	# The way left open: from the piece's front to the wall across (or the far kerb when none).
	var across := _wall_distance(map, p, -o, reach_out)
	var far_side := across if across >= 0.0 else width * 0.5
	var front := wall - depth - 0.08
	if front + far_side < CLEAR_WAY:
		return false
	var spot := p + o * (wall - depth * 0.5 - 0.08)
	if map._in_building(spot) or _in_any(spot, sacred) or _in_any(p + o * (wall + 0.3), sacred):
		return false
	var box: Vector3 = piece[1]
	var reach := maxf(box.x, 1.0) * 0.5 + 0.4
	if map._before_a_door(spot) or map._door_distance(spot) < reach + 0.5:
		return false
	if map._by_a_prop(spot, reach + 0.3):
		return false
	# Not out across another street's line (at a corner).
	if _near_other_line(map, spot, p, 1.2):
		return false
	# Its front to the street: local +Z along -o.
	var f := Vector3(-o.x, 0.0, -o.y)
	var basis := Basis.looking_at(-f, Vector3.UP)
	var at := Vector3(spot.x, 0.0, spot.y)
	if not picks.has(model):
		picks[model] = []
	(picks[model] as Array).append(Transform3D(basis, at))
	if box != Vector3.ZERO:
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = box
		col.shape = shape
		col.transform = Transform3D(basis, at + Vector3(0.0, box.y * 0.5, 0.0))
		body.add_child(col)
	map._prop_spots.append(spot)
	map.clutter_spots.append([spot, box != Vector3.ZERO])
	var key := Vector2i(floori(spot.x / 4.0), floori(spot.y / 4.0))
	for gx in range(-1, 2):
		for gz in range(-1, 2):
			var k2 := key + Vector2i(gx, gz)
			if not map._props_grid.has(k2):
				map._props_grid[k2] = []
			(map._props_grid[k2] as Array).append(spot)
	return true


## How far from p along o the first building's wall is (to `most` metres), or -1.
static func _wall_distance(map: Node, p: Vector2, o: Vector2, most: float) -> float:
	var x := 0.5
	while x <= most:
		if map._in_building(p + o * x):
			return x - 0.25
		x += 0.25
	return -1.0


static func _near_other_line(map: Node, spot: Vector2, own: Vector2, r: float) -> bool:
	for st: Dictionary in map.data["streets"]:
		var pts: Array = st["pts"]
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			if absf(a.x - spot.x) > 60.0 and absf(b.x - spot.x) > 60.0:
				continue
			var c := Geometry2D.get_closest_point_to_segment(spot, a, b)
			if c.distance_to(spot) < r and c.distance_to(own) > 1.0:
				return true
	return false


## A shade across the lane at p, from wall to wall (both within reach and both walls higher than
## it), its cloth SHADE_Y up; none: the identity.
static func _shade(map: Node, p: Vector2, n: Vector2, width: float, sacred: Array[PackedVector2Array]) -> Transform3D:
	var reach := width * 0.5 + 2.0
	var l := _wall_distance(map, p, n, reach)
	var r := _wall_distance(map, p, -n, reach)
	if l < 0.0 or r < 0.0:
		return Transform3D()
	var wl := p + n * (l + 0.3)
	var wr := p - n * (r + 0.3)
	if _in_any(wl, sacred) or _in_any(wr, sacred):
		return Transform3D()
	if map._height_at(wl) < SHADE_Y + 0.6 or map._height_at(wr) < SHADE_Y + 0.6:
		return Transform3D()
	var mid := (p + n * l + p - n * r) * 0.5
	var span := l + r
	# The model's cloth runs along its X (1 m) and is 1 m along its Z: X across the lane, scaled.
	var across := Vector3(n.x, 0.0, n.y)
	var along := Vector3.UP.cross(across).normalized()
	var basis := Basis(across * span, Vector3.UP, along * 2.6)
	return Transform3D(basis, Vector3(mid.x, SHADE_Y, mid.y))


static func _in_any(p: Vector2, polys: Array[PackedVector2Array]) -> bool:
	for q in polys:
		if Geometry2D.is_point_in_polygon(p, q):
			return true
	return false


# --- Doors --------------------------------------------------------------------
# Al-Balad's doorways: a tall double door of carved teak, its leaves in raised panels, under a
# lattice fanlight in a shallow arch, the whole set in a white plaster frame with a cornice.
# Drawn only (the house's wall stays solid as before; an open door is the shared one).

const DOOR_W := 1.6
const DOOR_H := 2.45
const FAN_H := 0.5
const SURROUND := 0.24
const PLASTER := Color(0.95, 0.94, 0.9)
const DOOR_PAINT := [Color(0.33, 0.21, 0.12, 0.75), Color(0.27, 0.17, 0.1, 0.75), Color(0.17, 0.31, 0.22, 0.5),
	Color(0.16, 0.33, 0.36, 0.5), Color(0.35, 0.25, 0.16, 0.75)]


## The middle of the footprint's longest wall (where CityMap puts a house's door).
static func _door_mid(poly: PackedVector2Array) -> Vector2:
	var best := -1.0
	var mid := poly[0]
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var l := a.distance_squared_to(b)
		if l > best:
			best = l
			mid = (a + b) * 0.5
	return mid


## A house's closed front door at `mid`; true when drawn (CityMap then draws no door of its own).
static func door(map: Node, st: SurfaceTool, mid: Vector2, dir: Vector2, out: Vector2, edge: float, h: float, kind: String) -> bool:
	if kind != "house" or edge < DOOR_W + 2.0 * SURROUND + 0.8 or h < 4.5:
		return false
	var h_door := minf(DOOR_H, h - FAN_H - 1.2)
	var wood: Color = DOOR_PAINT[posmod(hash(Vector2i(roundi(mid.x * 2.0), roundi(mid.y * 2.0))), DOOR_PAINT.size())]
	var dark := wood.darkened(0.4)
	var light := wood.lightened(0.14)
	var half := DOOR_W * 0.5
	var top := h_door + FAN_H
	# The plaster frame: two jambs, a header and a cornice over it, standing out from the wall.
	for side: float in [-1.0, 1.0]:
		map._opening(st, mid + dir * side * (half + SURROUND * 0.5) + out * 0.05, dir, out, SURROUND, 0.0, top + 0.22, PLASTER)
	map._opening(st, mid + out * 0.05, dir, out, DOOR_W + SURROUND * 2.0, top, 0.22, PLASTER)
	map._opening(st, mid + out * 0.08, dir, out, DOOR_W + SURROUND * 2.0 + 0.16, top + 0.22, 0.1, dark)
	# The spandrels round the fanlight's arch, plaster too.
	map._opening(st, mid + out * 0.02, dir, out, DOOR_W, h_door, FAN_H, PLASTER)
	# The fanlight: a segmental arch of lattice over a dark inside, in bands narrowing to its crown.
	var bands := 5
	for b in bands:
		var y := h_door + FAN_H * float(b) / bands
		var t := (float(b) + 0.5) / bands
		var w := DOOR_W * sqrt(maxf(0.0, 1.0 - t * t * 0.85))
		map._opening(st, mid + out * 0.03, dir, out, w, y, FAN_H / bands + 0.005, LATTICE_BACK)
	for bar in 7:
		var x := -half + DOOR_W * (bar + 1) / 8.0
		var t := absf(x) / half
		var bar_h := FAN_H * sqrt(maxf(0.0, 1.0 - t * t)) * 0.95
		map._opening(st, mid + out * 0.04 + dir * x, dir, out, 0.04, h_door, bar_h, wood)
	map._opening(st, mid + out * 0.04, dir, out, DOOR_W, h_door + FAN_H * 0.45, 0.04, wood)
	map._opening(st, mid + out * 0.045, dir, out, DOOR_W + 0.04, h_door - 0.06, 0.12, light)
	# The two leaves: a ground of the wood, raised panels on it in three tiers, a stile between.
	map._opening(st, mid + out * 0.02, dir, out, DOOR_W, 0.0, h_door, wood)
	var tiers := [[0.18, 0.62], [0.95, 0.75], [1.85, h_door - 1.85 - 0.18]]
	for side: float in [-1.0, 1.0]:
		var c := mid + dir * side * half * 0.5
		for tier: Array in tiers:
			var y0: float = tier[0]
			var th: float = tier[1]
			if th < 0.2:
				continue
			map._opening(st, c + out * 0.035, dir, out, half - 0.22, y0, th, dark)
			map._opening(st, c + out * 0.045, dir, out, half - 0.34, y0 + 0.06, th - 0.12, light)
		# The knocker, an iron ring by the meeting stiles.
		map._opening(st, mid + dir * side * 0.16 + out * 0.06, dir, out, 0.08, 1.15, 0.08, Color(0.12, 0.11, 0.1))
	map._opening(st, mid + out * 0.05, dir, out, 0.07, 0.0, h_door, dark)
	return true


# --- The roofs ----------------------------------------------------------------
# Called from CityMap.build after the souq (main thread), on the server too. Al-Balad from the plane
# (the owner, 2026-12-12: from the plane the city looked like boxes): each flat roof its own finish
# (lime-washed, grey cement, sun-bleached stone, a dark patch of tar here and there), and on it what
# the old houses' roofs carry today: water tanks, the stair's room, split air-conditioners' outdoor
# units, a dish, and on some a wooden lattice screen round a corner of the roof terrace, where the
# family sat out of sight (the shared roof props leave Hijazi roofs bare: CityMap._roof_props).
# Tanks, rooms and screens are solid (one collision body); the rest is drawn only. Drawn as one mesh
# per ROOF_CELL square for the finish and one for the rest (two draw calls), no shadows, to ROOF_FAR.
const ROOF_CELL := 240.0
## The roofs' grain: the smooth grey plaster already in assets/textures (CC0: CREDITS.md), one
## picture to 1 / ROOF_GRAIN_SCALE metres, its warm brown mean (CityMap.WALL_MEANS) lifted to a
## light neutral grey by ROOF_LIFT, so each roof's own tone shows.
const ROOF_GRAIN := "res://assets/textures/grey_plaster_03/grey_plaster_03_diff_1k.jpg"
const ROOF_GRAIN_SCALE := 0.2
const ROOF_LIFT := Color(1.08, 1.2, 1.42)
const ROOF_PROPS_SHADER := preload("res://scenes/maps/roof_props.gdshader")
const ROOF_SKIN_SHADER := preload("res://scenes/maps/roof_skin.gdshader")
const SHUTTERS_SHADER := preload("res://scenes/maps/shop_shutters.gdshader")
const ROOF_FAR := 700.0
## The tanks, rooms, units and dishes on the roofs drawn to here only (by the graphics tier, from the
## edge of their own ROOF_PROPS_CELL square): past it they are a pixel or two (Jeddah's roofs view drew
## 260 thousand of their triangles), and from the street the walls hide them. (One 240 m square to
## 420 m drew them all round a player in the lanes: 128 thousand triangles of Qabil Street's 700
## thousand on the low tier, the lead's audit, 2026-12-14.)
const ROOF_PROPS_CELL := 120.0
const ROOF_PROPS_FAR := [140.0, 200.0, 280.0, 380.0]
const ROOF_REACH := 120.0
## Each roof's finish (sRGB): lime-wash, cement grey, bleached coral stone, old grey, warm plaster.
const ROOF_TONES := [Color(0.95, 0.92, 0.86), Color(0.72, 0.69, 0.63), Color(0.88, 0.8, 0.68), Color(0.6, 0.58, 0.54),
	Color(0.92, 0.84, 0.72), Color(0.82, 0.8, 0.75), Color(0.78, 0.68, 0.57), Color(0.86, 0.86, 0.84)]
const TAR := Color(0.27, 0.27, 0.28)
## The roof finish stands this far in from the walls (inside the parapet) and this far over the roof.
const SKIN_IN := 0.3
const SKIN_UP := 0.03
## The darker band along the parapet's foot.
const EDGE_BAND := 0.45
const AC_SIZE := Vector3(0.86, 0.62, 0.36)
const AC_BODY := Color(0.88, 0.88, 0.86)
const SCREEN_H := 2.1
const SCREEN_THICK := 0.1
const SCREEN_SHARE := 3


static func roofs(map: Node) -> Dictionary:
	var counts := {"roofs": 0, "tanks": 0, "rooms": 0, "ac": 0, "dishes": 0, "screens": 0, "cells": 0}
	map._tint = Color.WHITE
	var area := Rect2(map.play_centre() - map.play_half(), map.play_half() * 2.0).grow(ROOF_REACH)
	var tools := {}
	var mat: ShaderMaterial = null
	var skin_mat: ShaderMaterial = null
	if not map.server_only:
		# (Both drawn as the plain StandardMaterial3Ds they were, and brought down with the building
		# they stand on when the shelling drops it: roof_props / roof_skin.gdshader.)
		mat = ShaderMaterial.new()
		mat.shader = ROOF_PROPS_SHADER
		mat.set_shader_parameter("roughness", 0.85)
		# The roofs' finish: the plaster's grain and stains laid from above (no UVs needed), its
		# darkness lifted back so the roof keeps its own tone (ROOF_LIFT).
		skin_mat = ShaderMaterial.new()
		skin_mat.shader = ROOF_SKIN_SHADER
		skin_mat.set_shader_parameter("texture_albedo", load(ROOF_GRAIN))
		skin_mat.set_shader_parameter("albedo", ROOF_LIFT)
		skin_mat.set_shader_parameter("uv1_scale", Vector3.ONE * ROOF_GRAIN_SCALE)
		skin_mat.set_shader_parameter("roughness", 1.0)
		skin_mat.set_shader_parameter("specular", 0.25)
	# Kept clear: a roof stair's head and the places and ways the bots use on roofs (as the shared
	# roof props keep them).
	var heads: Array[Vector2] = []
	var holes: Array[PackedVector2Array] = []
	for rs: Dictionary in map.roof_stairs:
		heads.append((rs["start"] as Vector2) + (rs["dir"] as Vector2) * float(rs["run"]))
		holes.append(rs["hole"])
	for hs: Dictionary in map.house_spots:
		if not hs.get("roof", false):
			continue
		for q: Vector3 in [hs["to"]] + Array(hs["via"]):
			if q.y > 1.0:
				heads.append(Vector2(q.x, q.z))
	var faces := PackedVector3Array()
	# (Each building's share of the roofs' collision, [its number, from, to]: what it carries on its
	# roof goes with it when the shelling brings it down, CityMap.add_carried.)
	var shares: Array = []
	for b: Dictionary in map.data["buildings"]:
		if not shares.is_empty() and int(shares[shares.size() - 1][2]) < 0:
			shares[shares.size() - 1][2] = faces.size()
		if String(b["kind"]) not in ["house", "commercial"] or b.get("tiled", false):
			continue
		var h: float = b["height"]
		if h < 4.0:
			continue
		var poly := _poly(b["poly"])
		if poly.size() < 3:
			continue
		var c := _centroid(poly)
		if not area.has_point(c) or map._under_another(c, b):
			continue
		var foot := absf(map._area(poly))
		if foot < 20.0:
			continue
		var hh := posmod(hash(Vector2i(roundi(c.x * 7.0), roundi(c.y * 7.0))), 100000)
		var st: SurfaceTool = null
		if mat:
			# (The finish per ROOF_CELL, the props per ROOF_PROPS_CELL: keys 0 and 1.)
			var keys := [Vector3i(floori(c.x / ROOF_CELL), floori(c.y / ROOF_CELL), 0),
				Vector3i(floori(c.x / ROOF_PROPS_CELL), floori(c.y / ROOF_PROPS_CELL), 1)]
			for key: Vector3i in keys:
				if not tools.has(key):
					var t := SurfaceTool.new()
					t.begin(Mesh.PRIMITIVE_TRIANGLES)
					# (Each building's number for the shelling: its roof comes down with it.)
					t.set_custom_format(0, SurfaceTool.CUSTOM_R_FLOAT)
					t.set_material(skin_mat if key.z == 0 else mat)
					tools[key] = t
				(tools[key] as SurfaceTool).set_custom(0, Color(float(int(map.call("fall_of", b)) + 1), 0.0, 0.0, 0.0))
			st = tools[keys[1]]
			_skin(tools[keys[0]], poly, h, hh, holes)
		counts["roofs"] += 1
		shares.append([int(map.call("fall_of", b)), faces.size(), -1])
		var placed: Array[Vector2] = []
		var reach := sqrt(foot) * 0.45
		# The stair's room: on two roofs in three of three floors or more.
		if int(b["levels"]) >= 3 and foot >= 60.0 and hh % 3 != 0:
			var room: Array = map._stair_room_spot(poly, heads, b)
			if not room.is_empty():
				map._stair_room(st, faces, room[0], room[1], h)
				counts["rooms"] += 1
				var al: Vector2 = room[1]
				placed.append(room[0])
				placed.append((room[0] as Vector2) + al * 1.2)
				placed.append((room[0] as Vector2) - al * 1.2)
				placed.append((room[0] as Vector2) + Vector2(-al.y, al.x) * (CityMap.STAIR_ROOM.z * 0.5 + 0.9))
		# Water tanks: one to three (bigger roofs more), on a few roofs none.
		var want := 0 if hh % 6 == 0 else clampi(int(foot / 120.0) + 1, 1, 3)
		var start := placed.size()
		for k in want * 6:
			if placed.size() - start >= want:
				break
			var at := c + Vector2.from_angle(float(posmod(hh * 7 + k * 131, 360)) * PI / 180.0) * reach * float(posmod(hh / 7 + k * 53, 100)) / 100.0
			if not _clear(map, at, poly, b, 1.4, placed, 2.0, heads, 3.0):
				continue
			placed.append(at)
			var u := float(posmod(hh + k * 17, 100)) / 100.0
			map._water_tank(st, faces, at, h, 0.5 + 0.3 * u, 1.0 + 0.5 * u, CityMap.TANK_COLOURS[posmod(hh / 3 + k, CityMap.TANK_COLOURS.size())])
			counts["tanks"] += 1
		# The longest wall's way: the units and the screen square to the house.
		var along := Vector2.RIGHT
		var best := 0.0
		for i in poly.size():
			var e := poly[(i + 1) % poly.size()] - poly[i]
			if e.length() > best:
				best = e.length()
				along = e / best
		# Split air-conditioners' outdoor units: one to four, drawn only.
		var units := 1 + posmod(hh / 13, 3) + (1 if foot > 150.0 else 0)
		var done := 0
		for k in units * 5:
			if done >= units:
				break
			var at := c + Vector2.from_angle(float(posmod(hh * 3 + k * 97, 360)) * PI / 180.0) * reach * (0.35 + 0.65 * float(posmod(hh / 3 + k * 41, 100)) / 100.0)
			if not _clear(map, at, poly, b, 0.8, placed, 1.3, heads, 2.2):
				continue
			placed.append(at)
			done += 1
			if st:
				_ac_unit(st, at, h, along if posmod(hh + k, 2) == 0 else Vector2(-along.y, along.x))
			counts["ac"] += 1
		# A dish on one roof in three.
		if posmod(hh / 11, 3) == 0:
			var dish_at := c + Vector2.from_angle(float(posmod(hh, 360)) * PI / 180.0) * reach * 0.6
			if _clear(map, dish_at, poly, b, 1.0, placed, 1.4, heads, 2.2):
				placed.append(dish_at)
				if st:
					map._dish(st, dish_at, h)
				counts["dishes"] += 1
		# The terrace screen: on one roof in SCREEN_SHARE of three floors or more, along a wall
		# other than the longest (the stair's room stands by that one).
		if int(b["levels"]) >= 3 and posmod(hh / 17, SCREEN_SHARE) == 0:
			if _screen(map, st, faces, poly, h, hh, placed, heads, b):
				counts["screens"] += 1
	if not shares.is_empty() and int(shares[shares.size() - 1][2]) < 0:
		shares[shares.size() - 1][2] = faces.size()
	if not faces.is_empty():
		var body := StaticBody3D.new()
		body.name = "HijaziRoofs"
		body.set_meta("surface", 1)
		map.add_child(body)
		var shape := CollisionShape3D.new()
		var trimesh := ConcavePolygonShape3D.new()
		trimesh.set_faces(faces)
		trimesh.backface_collision = true
		shape.shape = trimesh
		body.add_child(shape)
		map.call("add_carried", shape, faces, shares)
	var settings: Node = map.get_tree().root.get_node_or_null("Settings") if map.is_inside_tree() else null
	var level := clampi(int(settings.graphics) if settings else 1, 0, 3)
	for key: Vector3i in tools:
		var mi := MeshInstance3D.new()
		mi.name = "HijaziRoofs_%s_%d_%d" % [["skin", "props"][key.z], key.x, key.y]
		mi.mesh = (tools[key] as SurfaceTool).commit(null, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = ROOF_FAR if key.z == 0 else float(ROOF_PROPS_FAR[level]) + ROOF_PROPS_CELL * 0.71
		map.add_child(mi)
	counts["cells"] = tools.size()
	# (The rawasheen's work, drawn with the facades on worker threads, put in once they are done.)
	if not map.server_only:
		map.facades_done.connect(func() -> void: _roshan_meshes(map), CONNECT_ONE_SHOT)
	return counts


## The rawasheen's work's meshes, one per DETAIL_CELL square (after the facades, main thread).
static func _roshan_meshes(map: Node) -> void:
	var parts: Dictionary = map.work_parts
	map.work_parts = {}
	var settings: Node = map.get_tree().root.get_node_or_null("Settings") if map.is_inside_tree() else null
	var level := clampi(int(settings.graphics) if settings else 1, 0, 3)
	var made := 0
	var reach := float(DETAIL_FAR[level]) + DETAIL_CELL * 0.71
	var area := Rect2(map.play_centre() - map.play_half(), map.play_half() * 2.0)
	for key: Vector2i in parts:
		# (Not the squares nobody in the fighting area comes near enough to see: CityMap.square_off.)
		if not map.seen_from_air and CityMap.square_off((Vector2(key) + Vector2(0.5, 0.5)) * DETAIL_CELL, area) > reach + DETAIL_CELL * 0.5:
			continue
		var arrays := joined(parts[key])
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, (CityMap.FALL_FORMAT if CityMap._has_fall_tags(arrays) else 0) | Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
		mesh.surface_set_material(0, map._openings_material())
		var mi := MeshInstance3D.new()
		mi.name = "HijaziRoshanWork_%d_%d" % [key.x, key.y]
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = reach
		map.add_child(mi)
		made += 1
	map.set_meta("hijazi_roshan_cells", made)


## Whether `at` is on this roof, `margin` from its walls, not under another building, and clear of
## what is already placed and of the bots' ways.
static func _clear(map: Node, at: Vector2, poly: PackedVector2Array, own: Dictionary, margin: float,
		placed: Array[Vector2], apart: float, heads: Array[Vector2], head_apart: float) -> bool:
	if not map._well_inside(at, poly, margin) or map._under_another(at, own):
		return false
	for p in placed:
		if p.distance_to(at) < apart:
			return false
	for q in heads:
		if q.distance_to(at) < head_apart:
			return false
	return true


## The roof's finish: the footprint SKIN_IN in from the walls, SKIN_UP over the roof, round any
## opening of a flight up to it; a dark patch of tar on one roof in three.
static func _skin(st: SurfaceTool, poly: PackedVector2Array, h: float, hh: int, holes: Array[PackedVector2Array]) -> void:
	var tone: Color = ROOF_TONES[posmod(hh / 5, ROOF_TONES.size())]
	tone = tone.darkened(float(posmod(hh / 37, 10)) * 0.012)
	var pieces: Array = Geometry2D.offset_polygon(poly, -SKIN_IN)
	var inner: Array = Geometry2D.offset_polygon(poly, -SKIN_IN - EDGE_BAND)
	var mine: Array[PackedVector2Array] = []
	var box := Rect2(poly[0], Vector2.ZERO)
	for q in poly:
		box = box.expand(q)
	for hole in holes:
		if box.has_point(hole[0]) and Geometry2D.is_point_in_polygon(_centroid(hole), poly):
			mine.append(hole)
	# The band along the parapet (where the dust and the rain's dirt lie), the roof inside it.
	for layer: Array in [[pieces, tone.darkened(0.14), 0.0], [inner, tone, 0.008]]:
		for piece: PackedVector2Array in layer[0]:
			var parts: Array = [piece]
			for hole in mine:
				var next: Array = []
				for p: PackedVector2Array in parts:
					next.append_array(_minus(p, hole, 2))
				parts = next
			for p: PackedVector2Array in parts:
				if p.size() >= 3:
					_flat(st, p, h + SKIN_UP + float(layer[2]), layer[1])
	if posmod(hh / 23, 3) == 0 and not pieces.is_empty():
		var c := _centroid(poly)
		var d := Vector2.from_angle(float(posmod(hh, 180)) * PI / 180.0)
		var w := 1.2 + float(posmod(hh / 7, 20)) * 0.1
		var patch := PackedVector2Array([c - d * w - d.orthogonal() * 0.8, c + d * w - d.orthogonal() * 0.8, c + d * w + d.orthogonal() * 0.8, c - d * w + d.orthogonal() * 0.8])
		for hole in mine:
			if not Geometry2D.intersect_polygons(patch, hole).is_empty():
				return
		var inside: Array = Geometry2D.intersect_polygons(patch, pieces[0])
		for p: PackedVector2Array in inside:
			_flat(st, p, h + SKIN_UP + 0.016, tone.lerp(TAR, 0.45))


## `p` with `hole` cut out of it, as outlines with no holes of their own (Geometry2D's clipping
## gives a hole wholly inside as a separate, clockwise outline): such a `p` is cut in two across the
## hole first.
static func _minus(p: PackedVector2Array, hole: PackedVector2Array, depth: int) -> Array:
	var res: Array = Geometry2D.clip_polygons(p, hole)
	var inner := false
	for r: PackedVector2Array in res:
		for r2: PackedVector2Array in res:
			if r != r2 and Geometry2D.is_point_in_polygon(r[0], r2) and Geometry2D.is_point_in_polygon(_centroid(r), r2):
				inner = true
	if not inner:
		return res
	if depth <= 0:
		return []
	var c := _centroid(hole)
	var far := 1000.0
	var out: Array = []
	for half: PackedVector2Array in [PackedVector2Array([c + Vector2(-far, -far), c + Vector2(0, -far), c + Vector2(0, far), c + Vector2(-far, far)]),
			PackedVector2Array([c + Vector2(0, -far), c + Vector2(far, -far), c + Vector2(far, far), c + Vector2(0, far)])]:
		for q: PackedVector2Array in Geometry2D.intersect_polygons(p, half):
			out.append_array(_minus(q, hole, depth - 1))
	return out


## A flat polygon facing up at `y`.
static func _flat(st: SurfaceTool, p: PackedVector2Array, y: float, col: Color) -> void:
	var idx := Geometry2D.triangulate_polygon(p)
	if idx.is_empty():
		p = p.duplicate()
		p.reverse()
		idx = Geometry2D.triangulate_polygon(p)
	for i in range(0, idx.size(), 3):
		var a := Vector3(p[idx[i]].x, y, p[idx[i]].y)
		var b := Vector3(p[idx[i + 1]].x, y, p[idx[i + 1]].y)
		var c := Vector3(p[idx[i + 2]].x, y, p[idx[i + 2]].y)
		# Wound to face up (Godot's front face: (c - a) x (b - a) its way).
		if (c - a).cross(b - a).y < 0.0:
			var t := b
			b = c
			c = t
		for v: Vector3 in [a, b, c]:
			st.set_color(col)
			st.set_normal(Vector3.UP)
			st.add_vertex(v)


## A split air-conditioner's outdoor unit on a roof at `y`, its fan's face along `face`: a pale box
## on two dark feet, the round grille dark on its face.
static func _ac_unit(st: SurfaceTool, at: Vector2, y: float, face: Vector2) -> void:
	var side := Vector2(face.y, -face.x)
	var hx := AC_SIZE.x * 0.5
	var hz := AC_SIZE.z * 0.5
	var y0 := y + 0.12
	var y1 := y0 + AC_SIZE.y
	_box(st, at, side, face, hx, hz, y0, y1, AC_BODY)
	for s: float in [-1.0, 1.0]:
		_box(st, at + side * s * (hx - 0.1), side, face, 0.05, hz + 0.03, y, y0, Color(0.25, 0.25, 0.26))
	# The grille: an octagon of dark on the face, a little out, and the hub.
	var n3 := Vector3(face.x, 0.0, face.y)
	var ctr := Vector3(at.x + face.x * (hz + 0.006) - side.x * 0.12, (y0 + y1) * 0.5, at.y + face.y * (hz + 0.006) - side.y * 0.12)
	var s3 := Vector3(side.x, 0.0, side.y)
	for k in 8:
		var a0 := TAU * k / 8.0
		var a1 := TAU * (k + 1) / 8.0
		for v: Vector3 in [ctr, ctr + (s3 * cos(a1) + Vector3.UP * sin(a1)) * 0.24, ctr + (s3 * cos(a0) + Vector3.UP * sin(a0)) * 0.24]:
			st.set_color(Color(0.18, 0.18, 0.19))
			st.set_normal(n3)
			st.add_vertex(v)


## A box from `y0` to `y1`, `hx` along `side`, `hz` along `face`: its four sides and its top.
static func _box(st: SurfaceTool, at: Vector2, side: Vector2, face: Vector2, hx: float, hz: float, y0: float, y1: float, col: Color) -> void:
	var q := [at - side * hx - face * hz, at + side * hx - face * hz, at + side * hx + face * hz, at - side * hx + face * hz]
	for i in 4:
		var a: Vector2 = q[i]
		var b: Vector2 = q[(i + 1) % 4]
		var n := (b - a).orthogonal().normalized()
		if n.dot((a + b) * 0.5 - at) < 0.0:
			n = -n
		var shade := col.darkened(0.06 * (i % 2))
		for v: Vector3 in [Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(b.x, y1, b.y), Vector3(a.x, y0, a.y), Vector3(b.x, y1, b.y), Vector3(a.x, y1, a.y)]:
			st.set_color(shade)
			st.set_normal(Vector3(n.x, 0.0, n.y))
			st.add_vertex(v)
	for v: Vector2 in [q[0], q[1], q[2], q[0], q[2], q[3]]:
		st.set_color(col.lightened(0.04))
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(v.x, y1, v.y))


## The terrace screen: a wooden lattice SCREEN_H high standing just inside the parapet along the
## longest wall but one, as long as fits clear of the bots' ways and what stands on the roof (up to
## 5 m); a thin solid box into `faces`. Whether one went up.
static func _screen(map: Node, st: SurfaceTool, faces: PackedVector3Array, poly: PackedVector2Array, h: float, hh: int,
		placed: Array[Vector2], heads: Array[Vector2], own: Dictionary) -> bool:
	var n := poly.size()
	var order: Array = range(n)
	order.sort_custom(func(i: int, j: int) -> bool: return poly[i].distance_to(poly[(i + 1) % n]) > poly[j].distance_to(poly[(j + 1) % n]))
	if n < 3:
		return false
	var i: int = order[1]
	var a := poly[i]
	var e := poly[(i + 1) % n] - a
	var length := e.length()
	if length < 3.6:
		return false
	var dir := e / length
	var inward := Vector2(-dir.y, dir.x)
	if not Geometry2D.is_point_in_polygon(a + dir * length * 0.5 + inward * 1.0, poly):
		inward = -inward
	var run := minf(length - 1.6, 5.0)
	var mid := a + dir * length * (0.3 + 0.4 * float(posmod(hh / 29, 100)) / 100.0) + inward * (SKIN_IN + SCREEN_THICK * 0.5 + 0.05)
	# Every metre of it on this roof, clear of the rest.
	var steps := ceili(run)
	for k in steps + 1:
		var p := mid + dir * (-run * 0.5 + run * float(k) / steps)
		if not map._well_inside(p, poly, SKIN_IN) or map._under_another(p, own):
			return false
		for q in placed:
			if q.distance_to(p) < 1.6:
				return false
		for q in heads:
			if q.distance_to(p) < 3.0:
				return false
	for k in steps + 1:
		placed.append(mid + dir * (-run * 0.5 + run * float(k) / steps))
	var y1 := h + SCREEN_H
	var half := run * 0.5
	var t := SCREEN_THICK * 0.5
	var q4 := [mid - dir * half - inward * t, mid + dir * half - inward * t, mid + dir * half + inward * t, mid - dir * half + inward * t]
	for j in 4:
		var p0: Vector2 = q4[j]
		var p1: Vector2 = q4[(j + 1) % 4]
		faces.append_array(PackedVector3Array([Vector3(p0.x, h, p0.y), Vector3(p1.x, h, p1.y), Vector3(p1.x, y1, p1.y), Vector3(p0.x, h, p0.y), Vector3(p1.x, y1, p1.y), Vector3(p0.x, y1, p0.y)]))
	faces.append_array(PackedVector3Array([Vector3(q4[0].x, y1, q4[0].y), Vector3(q4[1].x, y1, q4[1].y), Vector3(q4[2].x, y1, q4[2].y),
		Vector3(q4[0].x, y1, q4[0].y), Vector3(q4[2].x, y1, q4[2].y), Vector3(q4[3].x, y1, q4[3].y)]))
	if st == null:
		return true
	var wood: Color = ROSHAN_PAINT[posmod(hh / 3, ROSHAN_PAINT.size())]
	wood.a = 1.0
	# The lattice: dark behind, the slats over it on both faces, a frame and a capping rail.
	_box(st, mid, dir, inward, half, t * 0.6, h, y1, LATTICE_BACK)
	for s: float in [-1.0, 1.0]:
		var face := inward * s
		var slats := maxi(2, roundi(run / 0.28))
		for k in slats + 1:
			var x := -half + run * float(k) / slats
			_slat(st, mid + dir * x + face * t * 0.62, dir, face, 0.035, h + 0.1, y1 - 0.12, wood)
		for y in range(1, 7):
			_slat_across(st, mid + face * t * 0.66, dir, face, half, h + 0.1 + (SCREEN_H - 0.22) * y / 7.0, 0.03, wood)
	for s: float in [-1.0, 1.0]:
		_box(st, mid + dir * s * (half - 0.05), dir, inward, 0.06, t + 0.02, h, y1, wood.darkened(0.15))
	_box(st, mid, dir, inward, half + 0.04, t + 0.03, y1 - 0.08, y1 + 0.04, wood.darkened(0.1))
	return true


## An upright slat `w` wide facing `face` from `y0` to `y1`.
static func _slat(st: SurfaceTool, at: Vector2, dir: Vector2, face: Vector2, w: float, y0: float, y1: float, col: Color) -> void:
	var l := at - dir * w * 0.5
	var r := at + dir * w * 0.5
	var n3 := Vector3(face.x, 0.0, face.y)
	for v: Vector3 in [Vector3(l.x, y0, l.y), Vector3(r.x, y0, r.y), Vector3(r.x, y1, r.y), Vector3(l.x, y0, l.y), Vector3(r.x, y1, r.y), Vector3(l.x, y1, l.y)]:
		st.set_color(col)
		st.set_normal(n3)
		st.add_vertex(v)


## A level rail `half` either way of `at`, `w` high at `y`, facing `face`.
static func _slat_across(st: SurfaceTool, at: Vector2, dir: Vector2, face: Vector2, half: float, y: float, w: float, col: Color) -> void:
	var l := at - dir * half
	var r := at + dir * half
	var n3 := Vector3(face.x, 0.0, face.y)
	for v: Vector3 in [Vector3(l.x, y, l.y), Vector3(r.x, y, r.y), Vector3(r.x, y + w, r.y), Vector3(l.x, y, l.y), Vector3(r.x, y + w, r.y), Vector3(l.x, y + w, l.y)]:
		st.set_color(col)
		st.set_normal(n3)
		st.add_vertex(v)



# --- The shops ------------------------------------------------------------------------------------

## Al-Balad's streets are lined with shops on the ground floor: a row of bays in the coral wall,
## each closed by a painted steel roller shutter (green, blue, grey, rust) or rolled up over a dark
## shop with its sign above. On every house wall facing a souq (Souq Al-Alawi, Qabil Street) or a
## street a car or a crowd goes along, in the fighting area and a margin; walls of the mosques, the
## fort and the great houses' doorways are left as they are. Drawn only (flat on the wall, no
## collision, the same on every machine), shadows off, one mesh per SHOP_CELL for the shutters and
## one for the signs (every sign is in one picture, SIGN_ATLAS).
const SHOP_KINDS := ["primary", "secondary", "tertiary", "residential", "pedestrian", "living_street", "unclassified"]
## How far a wall may stand from a shop street's edge, and the bays' measures (metres).
const SHOP_REACH := 6.0
const BAY_W := 3.0
const BAY_H := 2.55
## (Out from the wall far enough to stand in front of a ground-floor window's frame and shutters.)
const BAY_OUT := 0.32
## Of the shop walls, this share in a hundred has shops (the rest stay plain houses).
const SHOP_WALLS := 70
## Of the bays, this share in a hundred is shut (it is a city at war).
const SHUT := 60
const SHUTTER_TEX := "res://assets/textures/corrugated_iron/corrugated_iron_diff_1k.jpg"
const SHUTTER_COLOURS := [Color(0.36, 0.52, 0.42), Color(0.3, 0.45, 0.58), Color(0.62, 0.62, 0.6),
	Color(0.55, 0.36, 0.24), Color(0.75, 0.72, 0.62), Color(0.42, 0.5, 0.3)]
const SHOP_DARK := Color(0.34, 0.29, 0.24)
const SHUTTER_NORMAL := "res://assets/textures/corrugated_iron/corrugated_iron_nor_gl_1k.jpg"
## The signs Jeddah's shops pick from (the atlas's ninth names Riyadh: not hung here).
const SIGN_PICKS := [0, 1, 2, 3, 4, 5, 6, 7, 9]
const COUNTER := Color(0.36, 0.25, 0.16)
const SIGN_ATLAS := "res://assets/ui/street/hijazi_sign_atlas.jpg"
## Each sign's place in SIGN_ATLAS and its width over its height (tools/assets/hijazi_sign_atlas.py).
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
## How far off the shops are drawn, by the graphics setting (they are a street's detail).
const SHOP_FAR := [90.0, 120.0, 150.0, 180.0]
## The shops' meshes, one each for the shutters and the signs per cell this wide (metres).
const SHOP_CELL := 120.0
## Kept off the middle of a house's longest wall (the town's own sign over its door hangs there).
const DOOR_SIGN_CLEAR := 1.8


## Returns [bays, signs].
static func _shopfronts(map: Node, level: int) -> Array:
	var data: Dictionary = map.data
	var area := Rect2(map.play_centre() - map.play_half(), map.play_half() * 2.0).grow(60.0)
	var segs: Array = []
	var cells := {}
	for st: Dictionary in data["streets"]:
		var names := (String(st.get("name", "")) + " " + String(st.get("name_ar", ""))).to_lower()
		var is_souq := SOUQ_WORDS.any(func(w: String) -> bool: return names.contains(w))
		if not is_souq and not String(st.get("kind", "")) in SHOP_KINDS:
			continue
		var reach := float(st.get("width", 5.0)) * 0.5 + SHOP_REACH
		var pts: Array = st["pts"]
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			if a.distance_to(b) < 0.5:
				continue
			segs.append([a, b, reach])
			_index_seg(cells, a, b, reach, segs.size() - 1)
	var tools := {}
	var bays := 0
	var signs := 0
	_shop_walls.clear()
	for b: Dictionary in data["buildings"]:
		var kind := String(b.get("kind", ""))
		if kind != "house" and kind != "commercial":
			continue
		if float(b["height"]) < 6.0:
			continue
		var poly := _poly(b["poly"])
		if poly.size() < 3 or not area.has_point(_centroid(poly)):
			continue
		if Geometry2D.is_polygon_clockwise(poly):
			poly.reverse()
		var n := poly.size()
		var longest := 0
		var longest_len := 0.0
		for i in n:
			var li := poly[i].distance_to(poly[(i + 1) % n])
			if li > longest_len:
				longest_len = li
				longest = i
		var door: int = map.door_edge(poly)
		var great := _great_houses.has(_house_key(poly))
		# (Its shops come down with it when the shelling drops it: CityMap.collapse.)
		var fall_tag := Color(float(int(map.call("fall_of", b)) + 1), 0.0, 0.0, 0.0)
		for i in n:
			var a := poly[i]
			var e := poly[(i + 1) % n] - a
			var length := e.length()
			if length < 2.4:
				continue
			var dir := e / length
			var out := Vector2(dir.y, -dir.x)
			var mid := a + e * 0.5
			if map._in_building(mid + out * 1.2) or not _on_shop_street(mid + out * 0.5, segs, cells):
				continue
			var wh := posmod(hash(Vector2i(roundi(mid.x * 4.0), roundi(mid.y * 4.0))), 100)
			if wh >= SHOP_WALLS:
				continue
			_shop_walls[_wall_key(mid)] = true
			# The bays fill the wall, but on the doorway's wall and the longest (the town's own sign
			# hangs over its middle) they keep to either side of the middle.
			var spans: Array = [Vector2(0.3, length - 0.3)]
			if i == door or i == longest:
				var clear := DOOR_SIGN_CLEAR if not great else 2.6
				spans = [Vector2(0.3, length * 0.5 - clear), Vector2(length * 0.5 + clear, length - 0.3)]
			var places: Array = []
			for span: Vector2 in spans:
				var sl := span.y - span.x
				if sl < 1.8:
					continue
				var count := maxi(1, floori(sl / BAY_W))
				var bw := minf(sl / count - 0.3, 2.7)
				for k in count:
					places.append(Vector2(span.x + (k + 0.5) / count * sl, bw))
			for place: Vector2 in places:
				var t := place.x
				var w := place.y
				var at := a + dir * t
				if map._in_building(at + out * 0.8):
					continue
				var key := Vector2i(floori(at.x / SHOP_CELL), floori(at.y / SHOP_CELL))
				if not tools.has(key):
					var t1 := SurfaceTool.new()
					t1.begin(Mesh.PRIMITIVE_TRIANGLES)
					t1.set_custom_format(0, SurfaceTool.CUSTOM_R_FLOAT)
					var t2 := SurfaceTool.new()
					t2.begin(Mesh.PRIMITIVE_TRIANGLES)
					t2.set_custom_format(0, SurfaceTool.CUSTOM_R_FLOAT)
					tools[key] = [t1, t2, OwnWares.Batch.new() if OwnWares.ready() else null]
				var st_shut: SurfaceTool = tools[key][0]
				var st_sign: SurfaceTool = tools[key][1]
				st_shut.set_custom(0, fall_tag)
				st_sign.set_custom(0, fall_tag)
				var h := posmod(hash(Vector2i(roundi(at.x * 7.0), roundi(at.y * 7.0))), 1000)
				var shut := h % 100 < SHUT
				var col: Color = SHUTTER_COLOURS[(h / 100) % SHUTTER_COLOURS.size()]
				var base := Vector3(at.x, 0.0, at.y) + Vector3(out.x, 0.0, out.y) * BAY_OUT
				var d3 := Vector3(dir.x, 0.0, dir.y)
				var o3 := Vector3(out.x, 0.0, out.y)
				# Its frame's two cheeks, from the wall out to the shutter.
				var wall0 := Vector3(at.x, 0.0, at.y)
				_flat_quad(st_shut, [wall0 - d3 * w * 0.5, base - d3 * w * 0.5, base - d3 * w * 0.5 + Vector3(0, BAY_H, 0), wall0 - d3 * w * 0.5 + Vector3(0, BAY_H, 0)], -d3, col.darkened(0.35))
				_flat_quad(st_shut, [wall0 + d3 * w * 0.5, base + d3 * w * 0.5, base + d3 * w * 0.5 + Vector3(0, BAY_H, 0), wall0 + d3 * w * 0.5 + Vector3(0, BAY_H, 0)], d3, col.darkened(0.35))
				if shut:
					# The shutter: its slats across (the sheet's ridges turned level), darker and
					# dirtier low down where feet and the street reach it.
					_wall_quad(st_shut, base - d3 * w * 0.5, base + d3 * w * 0.5, GRIME_H, BAY_H, o3, col,
						Vector2(GRIME_H * 0.8, 0.0), Vector2((BAY_H - GRIME_H) * 0.8, w * 0.8), true)
					_wall_quad(st_shut, base - d3 * w * 0.5, base + d3 * w * 0.5, 0.0, GRIME_H, o3, col.darkened(0.28),
						Vector2(0.0, 0.0), Vector2(GRIME_H * 0.8, w * 0.8), true)
					_shutter_fittings(st_shut, base, d3, o3, w, h)
				else:
					# Rolled up: the dark shop behind, the shutter's lowest slats showing at the top.
					_wall_quad(st_shut, base - d3 * w * 0.5, base + d3 * w * 0.5, 0.0, BAY_H - 0.35, o3, SHOP_DARK.darkened(0.25),
						Vector2(0.01, 0.01), Vector2.ZERO, false)
					# A counter across the front, as the shops of the souq set their goods on.
					var goods: OwnWares.Batch = tools[key][2]
					if goods != null:
						# (One of our own rooms seen through the front, and what it sells before most.)
						var hh := posmod(hash(Vector2i(roundi(at.x * 7.0) + 3, roundi(at.y * 7.0))), 1000000)
						var shop := OwnWares.souq_shop(hh)
						goods.front(shop, base + o3 * 0.005, d3, o3, w, BAY_H - 0.35, fall_tag.r)
						if hh % 10 < 7:
							OwnWares.set_out(goods, shop, base, d3, o3, w, 0.6, BAY_H - 0.36, hh, fall_tag.r)
					else:
						_box_on_wall(st_shut, base, d3, o3, w - 0.2, 0.4, 0.85, COUNTER, true)
						_shop_inside(st_shut, base, d3, o3, w, h)
					_wall_quad(st_shut, base - d3 * w * 0.5, base + d3 * w * 0.5, BAY_H - 0.35, BAY_H, o3, col,
						Vector2(0.0, 0.0), Vector2(0.3, w * 0.8), true)
				# The roll's box over the bay.
				_box_on_wall(st_shut, base + Vector3(0.0, BAY_H, 0.0), d3, o3, w + 0.1, 0.24, 0.2, col.darkened(0.25))
				bays += 1
				# A sign over an open shop, and over some shut ones (the shop is still there).
				if not shut or h % 3 == 0:
					var own := OwnWares.signs_ready()
					var pick: int = SIGN_PICKS[(h / 7) % SIGN_PICKS.size()]
					var aspect := float(SIGN_ASPECT[pick])
					if own:
						# (What the shop sells, shut or open: its room above.)
						pick = OwnWares.sign_of(OwnWares.souq_shop(posmod(hash(Vector2i(roundi(at.x * 7.0) + 3, roundi(at.y * 7.0))), 1000000)), h / 7)
						aspect = OwnWares.SIGN_ASPECT
					var sw := minf(w, 2.6)
					var sh := minf(sw / aspect, 0.9)
					sw = sh * aspect
					var top := BAY_H + 0.3 + sh
					if top > float(b["height"]) / maxf(1.0, float(b["levels"])) + 0.2:
						continue
					var sb := base + o3 * 0.12
					var uv: Rect2 = OwnWares.sign_uv(pick) if own else SIGN_UV[pick]
					# (Its writing left to right as seen from the street: along the wall the other way
					# round, a sign read backwards.)
					var right := (-o3).cross(Vector3.UP)
					var along := d3 if d3.dot(right) >= 0.0 else -d3
					_wall_quad(st_sign, sb - along * sw * 0.5, sb + along * sw * 0.5, BAY_H + 0.28, BAY_H + 0.28 + sh, o3, Color.WHITE,
						uv.position, uv.size, false, true)
					signs += 1
	if tools.is_empty():
		return [bays, signs]
	# (Drawn as the StandardMaterial3Ds they were, and brought down with their building:
	# shop_shutters / shop_signs.gdshader.)
	var shut_mat := ShaderMaterial.new()
	shut_mat.shader = SHUTTERS_SHADER
	shut_mat.set_shader_parameter("texture_albedo", load(SHUTTER_TEX))
	shut_mat.set_shader_parameter("texture_normal", load(SHUTTER_NORMAL))
	shut_mat.set_shader_parameter("normal_scale", 1.4)
	shut_mat.set_shader_parameter("roughness", 0.7)
	shut_mat.set_shader_parameter("metallic", 0.3)
	var sign_mat := ShaderMaterial.new()
	sign_mat.shader = CityMap.SIGNS_SHADER
	sign_mat.set_shader_parameter("texture_albedo", OwnWares.signs_picture() if OwnWares.signs_ready() else load(SIGN_ATLAS))
	for key: Vector2i in tools:
		for j in 2:
			var st: SurfaceTool = tools[key][j]
			st.generate_normals()
			if j == 0:
				st.generate_tangents()
			var mi := MeshInstance3D.new()
			mi.name = "HijaziShops_%s_%d_%d" % [["shutters", "signs"][j], key.x, key.y]
			mi.mesh = st.commit()
			if mi.mesh.get_surface_count() == 0:
				mi.free()
				continue
			mi.material_override = shut_mat if j == 0 else sign_mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# (The range is measured from the middle of the mesh's box, a cell's middle: plus half
			# the cell's diagonal, so a shop SHOP_FAR off is still drawn.)
			mi.visibility_range_end = SHOP_FAR[level] + SHOP_CELL * 0.71
			map.add_child(mi)
		var goods: OwnWares.Batch = tools[key][2]
		if goods != null and not goods.empty():
			var made := goods.made()
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, made[0], [], made[1], CityMap.FALL_FORMAT)
			var mi := MeshInstance3D.new()
			mi.name = "HijaziShops_goods_%d_%d" % [key.x, key.y]
			mi.mesh = mesh
			mi.material_override = OwnWares.material(level == 0)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = SHOP_FAR[level] + SHOP_CELL * 0.71
			map.add_child(mi)
	return [bays, signs]


static func _on_shop_street(p: Vector2, segs: Array, cells: Dictionary) -> bool:
	var key := Vector2i(floori(p.x / CELL), floori(p.y / CELL))
	for k: int in cells.get(key, []):
		var sg: Array = segs[k]
		if Geometry2D.get_closest_point_to_segment(p, sg[0], sg[1]).distance_to(p) < float(sg[2]):
			return true
	return false


## A quad standing on a wall from `a` to `b` (on the ground), `y0` to `y1` high, facing `o`. Its
## picture: from `uv0` over `uv_size`; `turned` lays the picture's x up the quad (the shutter's
## ridges level), `flip_v` reads the picture top down (a sign).
static func _wall_quad(st: SurfaceTool, a: Vector3, b: Vector3, y0: float, y1: float, o: Vector3, col: Color,
		uv0: Vector2, uv_size: Vector2, turned: bool, flip_v := false) -> void:
	var p := [a + Vector3(0, y0, 0), b + Vector3(0, y0, 0), b + Vector3(0, y1, 0), a + Vector3(0, y1, 0)]
	var uv: Array[Vector2] = []
	if turned:
		uv = [uv0, uv0 + Vector2(0.0, uv_size.y), uv0 + uv_size, uv0 + Vector2(uv_size.x, 0.0)]
	elif flip_v:
		uv = [uv0 + Vector2(0.0, uv_size.y), uv0 + uv_size, uv0 + Vector2(uv_size.x, 0.0), uv0]
	else:
		uv = [uv0, uv0 + Vector2(uv_size.x, 0.0), uv0 + uv_size, uv0 + Vector2(0.0, uv_size.y)]
	# Wound so the face looks out along `o` (Godot's front of a, b, c: (c - a) x (b - a)).
	var good := ((p[1] - p[0]) as Vector3).cross((p[2] - p[0]) as Vector3).dot(o) > 0.0
	var order := [0, 2, 1, 0, 3, 2] if good else [0, 1, 2, 0, 2, 3]
	for idx: int in order:
		st.set_color(col)
		st.set_uv(uv[idx])
		st.add_vertex(p[idx])


## A small box against a wall: centred along it at `c` (its bottom), `w` long, `deep` out, `tall` high.
static func _box_on_wall(st: SurfaceTool, c: Vector3, d: Vector3, o: Vector3, w: float, deep: float, tall: float, col: Color,
		plain := false) -> void:
	var a := c - d * w * 0.5
	var b := c + d * w * 0.5
	var f := o * deep
	# Front, top, two ends (its back is the wall). (`plain`: no grain of the mesh's texture on its
	# front, one texel of it all over, as a wooden counter in the shutters' mesh.)
	if plain:
		_wall_quad(st, a + f, b + f, 0.0, tall, o, col, Vector2(0.01, 0.01), Vector2.ZERO, false)
	else:
		_wall_quad(st, a + f, b + f, 0.0, tall, o, col, Vector2.ZERO, Vector2(0.3, w * 0.8), true)
	_flat_quad(st, [a + Vector3(0, tall, 0), b + Vector3(0, tall, 0), b + f + Vector3(0, tall, 0), a + f + Vector3(0, tall, 0)], Vector3.UP, col.lightened(0.1))
	_flat_quad(st, [a, a + f, a + f + Vector3(0, tall, 0), a + Vector3(0, tall, 0)], -d, col)
	_flat_quad(st, [b, b + f, b + f + Vector3(0, tall, 0), b + Vector3(0, tall, 0)], d, col)


static func _flat_quad(st: SurfaceTool, p: Array, n: Vector3, col: Color) -> void:
	var good := ((p[1] - p[0]) as Vector3).cross((p[2] - p[0]) as Vector3).dot(n) > 0.0
	var order := [0, 2, 1, 0, 3, 2] if good else [0, 1, 2, 0, 2, 3]
	for idx: int in order:
		st.set_color(col)
		st.set_uv(Vector2(0.01, 0.01))
		st.add_vertex(p[idx])


# --- The ways to the doors ------------------------------------------------------------------
# A bot walks from the nearest street corner straight to a house's doorway; on Jeddah's wide
# roads a pile of sandbags on the corner stood on that leg and stopped it. So no car and no cover
# is put across a straight line from a doorway to the street corners a route joins it from.

const DOOR_WAY_REACH := 40.0
const DOOR_WAY_CORNERS := 2
const DOOR_WAY_TRIES := 8
## Half a car's width, a body's radius and a little room.
const DOOR_WAY_CLEAR := 1.7


static func on_a_door_way(map: Node, spot: Vector2, dir: Vector2) -> bool:
	if not map.has_meta("hijazi_door_ways"):
		map.set_meta("hijazi_door_ways", _door_ways(map))
	var a := spot - dir * 2.6
	var b := spot + dir * 2.6
	for leg: Array in map.get_meta("hijazi_door_ways"):
		var p: Vector2 = leg[0]
		var q: Vector2 = leg[1]
		if minf(p.x, q.x) > spot.x + 5.0 or maxf(p.x, q.x) < spot.x - 5.0 \
				or minf(p.y, q.y) > spot.y + 5.0 or maxf(p.y, q.y) < spot.y - 5.0:
			continue
		if _segment_gap(a, b, p, q) < DOOR_WAY_CLEAR:
			return true
	return false


static func _door_ways(map: Node) -> Array:
	var corners := PackedVector2Array()
	var seen := {}
	for st: Dictionary in map.data["streets"]:
		for pt: Array in st["pts"]:
			var key := Vector2i(roundi(pt[0]), roundi(pt[1]))
			if not seen.has(key):
				seen[key] = true
				corners.append(Vector2(pt[0], pt[1]))
	var legs: Array = []
	var doors := {}
	for hs: Dictionary in map.house_spots:
		var via: Array = hs.get("via", [])
		if via.is_empty():
			continue
		var d := Vector2((via[0] as Vector3).x, (via[0] as Vector3).z)
		var key := Vector2i(roundi(d.x * 2.0), roundi(d.y * 2.0))
		if doors.has(key):
			continue
		doors[key] = true
		var near: Array = []
		for c: Vector2 in corners:
			var dist := c.distance_to(d)
			if dist < DOOR_WAY_REACH:
				near.append([dist, c])
		near.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
		# (As the route joins the streets: the nearest corners walked to without a wall between.)
		var found := 0
		for i in mini(DOOR_WAY_TRIES, near.size()):
			var c: Vector2 = near[i][1]
			if map.clear_walk(Vector3(d.x, 0.1, d.y), Vector3(c.x, 0.1, c.y)):
				legs.append([d, c])
				found += 1
				if found >= DOOR_WAY_CORNERS:
					break
	return legs


static func _segment_gap(a: Vector2, b: Vector2, p: Vector2, q: Vector2) -> float:
	if Geometry2D.segment_intersects_segment(a, b, p, q) != null:
		return 0.0
	return minf(minf(a.distance_to(Geometry2D.get_closest_point_to_segment(a, p, q)),
		b.distance_to(Geometry2D.get_closest_point_to_segment(b, p, q))),
		minf(p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)),
		q.distance_to(Geometry2D.get_closest_point_to_segment(q, a, b))))


# --- The houses' colours --------------------------------------------------------------------
# Al-Balad is not one white: lime renewed on some houses, others cream or sand, the grey coral
# stone of the ones left bare, a faded ochre or pink here and there (each house's own, by its
# place; the plaster's texture keeps its patches over all of them).
const HOUSE_TONES := [
	[Color(1.0, 0.99, 0.97), 5], # fresh lime
	[Color(0.98, 0.94, 0.85), 5], # cream
	[Color(0.95, 0.88, 0.75), 4], # sand
	[Color(0.84, 0.82, 0.78), 3], # grey coral stone
	[Color(0.93, 0.83, 0.66), 2], # ochre
	[Color(0.97, 0.87, 0.81), 1], # faded pink
]


static func house_tint(h: int) -> Color:
	var total := 0
	for t: Array in HOUSE_TONES:
		total += int(t[1])
	var pick := posmod(h, total)
	var tone: Color = HOUSE_TONES[0][0]
	for t: Array in HOUSE_TONES:
		if pick < int(t[1]):
			tone = t[0]
			break
		pick -= int(t[1])
	# A little lighter or darker each, and never the full white (in the sun it burnt out).
	var v := float(posmod(h / 97, 1000)) / 1000.0
	return tone.darkened(0.04 + 0.14 * v)


# --- The walls' own things ------------------------------------------------------------------
# What hangs on Al-Balad's walls today: a window air conditioner under one window in a few (its
# drip down the plaster), and a lantern on its bracket either side of a house's door in some.
# Seen only, merged by FACADE_CELL with no shadows, drawn as near as the shops.

const AC_SHARE := 5           # one window in AC_SHARE
const AC_W := 0.66
const AC_H := 0.44
const AC_D := 0.5
const AC_COL := Color(0.84, 0.83, 0.79)
const AC_GRILLE := Color(0.36, 0.36, 0.34)
const DRIP := Color(0.42, 0.37, 0.3)
const LAMP_SHARE := 3         # lanterns at one door in LAMP_SHARE
const LAMP_Y := 2.55
const LAMP_IRON := Color(0.12, 0.11, 0.1)
const LAMP_GLASS := Color(1.0, 0.86, 0.58)
const FACADE_CELL := 120.0


static func _facades(map: Node, level: int) -> Array:
	var data: Dictionary = map.data
	var area := Rect2(map.play_centre() - map.play_half(), map.play_half() * 2.0).grow(60.0)
	var bay_at := {}
	for bay: Array in map.bays:
		var p: Vector2 = bay[0]
		bay_at[Vector2i(floori(p.x / 2.0), floori(p.y / 2.0))] = true
	var tools := {}
	var acs := 0
	var lamps := 0
	var street := 0
	for b: Dictionary in data["buildings"]:
		var kind := String(b.get("kind", ""))
		if kind != "house" and kind != "commercial":
			continue
		var h := float(b["height"])
		var levels := int(b.get("levels", 1))
		if h < 6.0:
			continue
		var poly := _poly(b["poly"])
		if poly.size() < 3 or not area.has_point(_centroid(poly)):
			continue
		var great := _great_houses.has(_house_key(poly))
		var n := poly.size()
		var door_mid := _door_mid(poly)
		var hk := hash(Vector2i(roundi(poly[0].x * 3.0), roundi(poly[0].y * 3.0)))
		# (What hangs on its walls comes down with it when the shelling drops it: CityMap.collapse.)
		var fall_tag := Color(float(int(map.call("fall_of", b)) + 1), 0.0, 0.0, 0.0)
		for i in n:
			var a := poly[i]
			var e := poly[(i + 1) % n] - a
			var length := e.length()
			if length < 2.4:
				continue
			var dir := e / length
			var out := Vector2(dir.y, -dir.x)
			var mid := a + e * 0.5
			if Geometry2D.is_point_in_polygon(mid + out * 0.3, poly):
				out = -out
			if map._in_building(mid + out * 1.2):
				continue
			var d3 := Vector3(dir.x, 0.0, dir.y)
			var o3 := Vector3(out.x, 0.0, out.y)
			var key := Vector2i(floori(mid.x / FACADE_CELL), floori(mid.y / FACADE_CELL))
			# Window units: not on a great house, not where a roshan hangs.
			if not great:
				for wn: Array in map._upper_windows(poly, i, h, levels):
					var t := float(wn[0])
					var at := a + dir * t
					var wh := hash(Vector2i(roundi(at.x * 4.0), roundi(at.y * 4.0)))
					if posmod(wh, AC_SHARE) != 0:
						continue
					if _near_bay(bay_at, map.bays, at):
						continue
					var y := float(wn[1]) - AC_H - 0.06
					if y < 3.0:
						continue
					var st := _facade_tool(tools, key, fall_tag)
					var base := Vector3(at.x, y, at.y) + o3 * 0.02
					_box_on_wall(st, base, d3, o3, AC_W, AC_D, AC_H, AC_COL.darkened(float(posmod(wh / 7, 20)) / 100.0))
					# The grille on its front, and its drip down the wall under it.
					var g := base + o3 * (AC_D + 0.01)
					_wall_quad(st, g - d3 * AC_W * 0.4, g + d3 * AC_W * 0.4, 0.06, AC_H - 0.1, o3, AC_GRILLE,
						Vector2(0.01, 0.01), Vector2.ZERO, false)
					var drip_x := base + d3 * AC_W * 0.3 + o3 * 0.015
					var drip_len := minf(1.6 + float(posmod(wh / 31, 12)) / 10.0, y - 0.4)
					_wall_quad(st, drip_x - d3 * 0.05, drip_x + d3 * 0.05, -drip_len, 0.0, o3, DRIP,
						Vector2(0.01, 0.01), Vector2.ZERO, false)
					acs += 1
			# The street's own things at eye height: a stone footing, lamps on arms with their
			# cables across the lane, drain pipes, meter boxes, ground-floor coolers and what is
			# left out by the door.
			var on_door := Geometry2D.get_closest_point_to_segment(door_mid, a, poly[(i + 1) % n]).distance_to(door_mid) <= 0.05
			var t_door := (door_mid - a).dot(dir) if on_door else -100.0
			var shop := _shop_walls.has(_wall_key(mid))
			var wk := posmod(hash(Vector2i(roundi(mid.x * 5.0), roundi(mid.y * 5.0))), 1000)
			var st3 := _facade_tool(tools, key, fall_tag)
			street += _street_things(map, st3, a, dir, out, length, h, t_door, shop, wk, bay_at, great)
			# Lanterns either side of the door (on the door's wall).
			if Geometry2D.get_closest_point_to_segment(door_mid, a, poly[(i + 1) % n]).distance_to(door_mid) > 0.05:
				continue
			if posmod(hk, LAMP_SHARE) != 0 and not great:
				continue
			var t0 := (door_mid - a).dot(dir)
			var off := DOOR_W * 0.5 + SURROUND + 0.4
			if t0 - off < 0.4 or t0 + off > length - 0.4:
				continue
			var st2 := _facade_tool(tools, key, fall_tag)
			for s: float in [-1.0, 1.0]:
				var at2 := a + dir * (t0 + off * s)
				_lantern(st2, Vector3(at2.x, LAMP_Y, at2.y) + o3 * 0.02, d3, o3)
				lamps += 1
	if tools.is_empty():
		return [acs, lamps, street]
	# (Both faces drawn, as the roof props' material: the same shader then, one compile fewer on the
	# phone, where each new one is a hitch the first time it comes into view; 2026-12-13. It brings
	# them down with their building too.)
	var mat := ShaderMaterial.new()
	mat.shader = ROOF_PROPS_SHADER
	mat.set_shader_parameter("roughness", 0.8)
	for key: Vector2i in tools:
		var st: SurfaceTool = tools[key]
		st.generate_normals()
		var mi := MeshInstance3D.new()
		mi.name = "HijaziFacades_%d_%d" % [key.x, key.y]
		mi.mesh = st.commit(null, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
		if mi.mesh.get_surface_count() == 0:
			mi.free()
			continue
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = SHOP_FAR[level] + FACADE_CELL * 0.71
		map.add_child(mi)
	return [acs, lamps, street]


static func _facade_tool(tools: Dictionary, key: Vector2i, fall_tag: Color) -> SurfaceTool:
	if not tools.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_custom_format(0, SurfaceTool.CUSTOM_R_FLOAT)
		tools[key] = st
	(tools[key] as SurfaceTool).set_custom(0, fall_tag)
	return tools[key]


static func _near_bay(bay_at: Dictionary, bays: Array, p: Vector2) -> bool:
	var c := Vector2i(floori(p.x / 2.0), floori(p.y / 2.0))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			if bay_at.has(c + Vector2i(dx, dz)):
				for bay: Array in bays:
					if (bay[0] as Vector2).distance_to(p) < 1.6:
						return true
	return false


## A wall lantern: an iron arm out from the wall, the lamp hanging from it (a glass box, an iron cap).
static func _lantern(st: SurfaceTool, at: Vector3, d: Vector3, o: Vector3) -> void:
	# The arm.
	_box_on_wall(st, at + Vector3(0, 0.34, 0), d, o, 0.05, 0.36, 0.04, LAMP_IRON)
	_box_on_wall(st, at + Vector3(0, 0.1, 0), d, o, 0.06, 0.05, 0.3, LAMP_IRON)
	var c := at + o * 0.3
	# The glass, its cap and its foot.
	_box_on_wall(st, c - o * 0.09, d, o, 0.18, 0.18, 0.26, LAMP_GLASS)
	_box_on_wall(st, c - o * 0.11 + Vector3(0, 0.26, 0), d, o, 0.22, 0.22, 0.06, LAMP_IRON)
	_box_on_wall(st, c - o * 0.1 + Vector3(0, -0.03, 0), d, o, 0.2, 0.2, 0.03, LAMP_IRON)


static func _name_places(data: Dictionary, buildings: Array) -> void:
	for m: Dictionary in PLACES.get(String(data.get("city", "")).to_lower(), []):
		var at: Vector2 = m["at"]
		var best := {}
		var best_d := PLACE_REACH
		for b: Dictionary in buildings:
			if String(b.get("kind", "")) != "house":
				continue
			var poly := _poly(b["poly"])
			if poly.size() < 3:
				continue
			var d := 0.0
			if not Geometry2D.is_point_in_polygon(at, poly):
				d = INF
				for i in poly.size():
					d = minf(d, Geometry2D.get_closest_point_to_segment(at, poly[i], poly[(i + 1) % poly.size()]).distance_to(at))
			if d < best_d:
				best_d = d
				best = b
		if best.is_empty() or String(best.get("name", "")) != "" or String(best.get("name_ar", "")) != "":
			continue
		best["name"] = m["name"]
		best["name_ar"] = m["name_ar"]
		_great_houses[_house_key(_poly(best["poly"]))] = true


# --- The lanes at eye height -----------------------------------------------------------------
# What a player who lands in Al Balad sees at arm's length: the houses stand on a stone footing,
# lamps hang from iron arms between the ground floor and the first, black cables run across the
# lane from them, drain pipes come down from the roofs, every door has its electricity meter and
# its gas bottle or crates by it, and some ground floors have a cooler with its drip. All of it
# in the walls' own merged meshes (no draw call of its own), no shadow, our own shapes.

const FOOT_H := 0.32
const FOOT_DEEP := 0.07
const FOOT_COL := Color(0.46, 0.43, 0.38)
const STREET_LAMP_Y := 3.05
const STREET_LAMP_SHARE := 3          # a lamp on one wall in STREET_LAMP_SHARE (not a door's wall)
const STREET_LAMP_MIN := 6.0
const CABLE := Color(0.06, 0.06, 0.06)
const CABLE_REACH := 11.0
const CABLE_SEGS := 8
const PIPE_SHARE := 3
const PIPE_COLS := [Color(0.55, 0.54, 0.5), Color(0.26, 0.25, 0.23), Color(0.55, 0.5, 0.42)]
const METER_COL := Color(0.72, 0.72, 0.68)
const COOLER_SHARE := 5
const LITTER_SHARE := 2               # by one door in LITTER_SHARE
const GAS_COLS := [Color(0.62, 0.13, 0.1), Color(0.18, 0.3, 0.55), Color(0.6, 0.6, 0.58)]
const CRATE_COLS := [Color(0.15, 0.35, 0.6), Color(0.62, 0.18, 0.14), Color(0.2, 0.45, 0.28), Color(0.85, 0.85, 0.82)]
const CARTON := Color(0.6, 0.46, 0.3)


static func _wall_key(mid: Vector2) -> Vector2i:
	return Vector2i(roundi(mid.x * 4.0), roundi(mid.y * 4.0))


## One wall's street things; returns how many were put on it.
static func _street_things(map: Node, st: SurfaceTool, a: Vector2, dir: Vector2, out: Vector2, length: float,
		h: float, t_door: float, shop: bool, wk: int, bay_at: Dictionary, great: bool) -> int:
	var d3 := Vector3(dir.x, 0.0, dir.y)
	var o3 := Vector3(out.x, 0.0, out.y)
	var a3 := Vector3(a.x, 0.0, a.y)
	var put := 0
	var door_half := DOOR_W * 0.5 + SURROUND + 0.05
	# The footing, along the wall but not across the door or a shop's bays.
	if not shop:
		var spans: Array = [Vector2(0.0, length)]
		if t_door > -50.0:
			spans = [Vector2(0.0, t_door - door_half), Vector2(t_door + door_half, length)]
		var tall := FOOT_H + float(wk % 7) * 0.02
		for sp: Vector2 in spans:
			if sp.y - sp.x < 0.3:
				continue
			var c := a3 + d3 * (sp.x + sp.y) * 0.5
			_box_on_wall(st, c, d3, o3, sp.y - sp.x, FOOT_DEEP, tall, FOOT_COL.darkened(float(wk % 5) * 0.03))
		put += 1
	# A lamp on an arm, and its cable across the lane to the house over the way.
	if t_door < -50.0 and length >= STREET_LAMP_MIN and wk % STREET_LAMP_SHARE == 0:
		for share: float in [0.5, 0.3, 0.7]:
			var t := length * share
			var at := a + dir * t
			if _near_bay(bay_at, map.bays, at):
				continue
			var base := Vector3(at.x, STREET_LAMP_Y, at.y) + o3 * 0.02
			_street_lamp(st, base, d3, o3)
			put += 1
			_cable_across(map, st, at, out, d3, STREET_LAMP_Y + 0.55, wk)
			break
	elif length >= 4.0 and wk % 2 == 1 and not great:
		# A bare cable over the lane from a wall without a lamp.
		var at2 := a + dir * length * (0.25 + float(wk % 50) / 100.0)
		if not _near_bay(bay_at, map.bays, at2):
			_cable_across(map, st, at2, out, d3, 4.5 + float(wk % 9) * 0.1, wk)
			put += 1
	# A drain pipe down from the roof by one corner.
	if length >= 4.0 and (wk / 3) % PIPE_SHARE == 0:
		var tp := 0.3 if (wk / 9) % 2 == 0 else length - 0.3
		var atp := a + dir * tp
		if not _near_bay(bay_at, map.bays, atp) and not shop:
			var col: Color = PIPE_COLS[(wk / 17) % PIPE_COLS.size()]
			var pb := Vector3(atp.x, 0.0, atp.y) + o3 * 0.03
			_box_on_wall(st, pb + Vector3(0, 0.3, 0), d3, o3, 0.1, 0.1, h - 0.4, col)
			# Its foot turned out over the ground, and the dark stain where it runs out.
			_box_on_wall(st, pb + Vector3(0, 0.12, 0), d3, o3, 0.1, 0.32, 0.18, col.darkened(0.1))
			_ground_stain(st, Vector3(atp.x, 0.012, atp.y) + o3 * 0.6, d3, o3, 0.35, 0.55)
			put += 1
	# By the door: the meter box with its pipe up the wall, and a gas bottle, crates or a carton.
	if t_door > -50.0:
		var side := 1.0 if wk % 2 == 0 else -1.0
		var tm := t_door + side * (door_half + 0.75)
		if tm > 0.3 and tm < length - 0.3:
			var mb := a3 + d3 * tm + o3 * 0.02
			_box_on_wall(st, mb + Vector3(0, 1.25, 0), d3, o3, 0.36, 0.15, 0.5, METER_COL)
			_wall_quad(st, mb - d3 * 0.12 + o3 * 0.155 + Vector3(0, 0, 0), mb + d3 * 0.12 + o3 * 0.155, 1.4, 1.62, o3,
				Color(0.2, 0.22, 0.24), Vector2(0.01, 0.01), Vector2.ZERO, false)
			_box_on_wall(st, mb + Vector3(0, 1.75, 0), d3, o3, 0.05, 0.05, maxf(h - 2.2, 0.5), METER_COL.darkened(0.45))
			put += 1
		if not shop and (wk / 5) % LITTER_SHARE == 0:
			var tl := t_door - side * (door_half + 0.8)
			if tl > 0.5 and tl < length - 0.5:
				put += _litter(st, a3 + d3 * tl + o3 * 0.03, d3, o3, wk)
	# A cooler on a ground floor, its drip down the wall and on the ground.
	elif not shop and length >= 4.5 and (wk / 7) % COOLER_SHARE == 0:
		var tc := length * 0.4
		var cb := a3 + d3 * tc + o3 * 0.02
		var y := 2.1
		_box_on_wall(st, cb + Vector3(0, y, 0), d3, o3, 0.82, 0.34, 0.58, AC_COL.darkened(float(wk % 15) / 100.0))
		var g := cb + o3 * 0.355
		_wall_quad(st, g - d3 * 0.3, g + d3 * 0.12, y + 0.08, y + 0.5, o3, AC_GRILLE, Vector2(0.01, 0.01), Vector2.ZERO, false)
		_box_on_wall(st, cb + Vector3(0, y - 0.08, 0), d3, o3, 0.9, 0.4, 0.04, LAMP_IRON)
		var dx := cb + d3 * 0.3 + o3 * 0.01
		_wall_quad(st, dx - d3 * 0.06, dx + d3 * 0.06, 0.0, y - 0.1, o3, DRIP, Vector2(0.01, 0.01), Vector2.ZERO, false)
		_ground_stain(st, Vector3(dx.x, 0.012, dx.z) + o3 * 0.35, d3, o3, 0.4, 0.5)
		put += 1
	return put


## An iron arm with a brace, out from the wall, and the lamp hanging from its end.
static func _street_lamp(st: SurfaceTool, at: Vector3, d: Vector3, o: Vector3) -> void:
	_box_on_wall(st, at + Vector3(0, 0.5, 0), d, o, 0.05, 0.85, 0.05, LAMP_IRON)
	_box_on_wall(st, at - Vector3(0, 0.05, 0), d, o, 0.12, 0.04, 0.65, LAMP_IRON)
	# The brace, a slant from low on the wall to the arm's middle (a thin strip each side).
	for s: float in [-0.022, 0.022]:
		var p0 := at + d * s + Vector3(0, 0.05, 0)
		var p1 := at + d * s + o * 0.5 + Vector3(0, 0.5, 0)
		_flat_quad(st, [p0, p0 + Vector3(0, 0.05, 0), p1 + Vector3(0, 0.05, 0), p1], d * signf(s), LAMP_IRON)
	var c := at + o * 0.78
	_box_on_wall(st, c + Vector3(0, 0.38, 0) - o * 0.015, d, o, 0.03, 0.03, 0.12, LAMP_IRON)
	_box_on_wall(st, c + Vector3(0, 0.3, 0) - o * 0.15, d, o, 0.3, 0.3, 0.08, LAMP_IRON)
	_box_on_wall(st, c - o * 0.12, d, o, 0.24, 0.24, 0.3, LAMP_GLASS)
	_box_on_wall(st, c - o * 0.13 + Vector3(0, -0.04, 0), d, o, 0.26, 0.26, 0.04, LAMP_IRON)


## A sagging black cable from the wall at `at` straight across to the first house over the way
## (none if the lane is wider than CABLE_REACH: the roads have none).
static func _cable_across(map: Node, st: SurfaceTool, at: Vector2, out: Vector2, d: Vector3, y: float, wk: int) -> void:
	var far := -1.0
	var s := 1.5
	while s <= CABLE_REACH:
		if map._in_building(at + out * s):
			far = s - 0.1
			break
		s += 0.4
	if far < 2.0:
		return
	var y2 := y - 0.25 + float(wk % 5) * 0.1
	var sag := 0.25 + far * 0.04
	var slant := d * (float(wk % 11) - 5.0) * 0.15
	var p0 := Vector3(at.x, y, at.y)
	var p1 := Vector3(at.x + out.x * far, y2, at.y + out.y * far) + slant
	var prev := p0
	for k in range(1, CABLE_SEGS + 1):
		var f := float(k) / CABLE_SEGS
		var p := p0.lerp(p1, f) - Vector3(0, sag * 4.0 * f * (1.0 - f), 0)
		var side := (p - prev).cross(Vector3.UP).normalized() * 0.018
		_flat_quad(st, [prev - side, p - side, p + side, prev + side], Vector3.DOWN, CABLE)
		_flat_quad(st, [prev - Vector3(0, 0.018, 0), p - Vector3(0, 0.018, 0), p + Vector3(0, 0.018, 0), prev + Vector3(0, 0.018, 0)], side.normalized(), CABLE)
		prev = p


## A dark damp patch on the ground (a flat quad just over it).
static func _ground_stain(st: SurfaceTool, c: Vector3, d: Vector3, o: Vector3, w: float, deep: float) -> void:
	var col := Color(0.28, 0.25, 0.21, 1.0)
	var hw := d * w * 0.5
	var hd := o * deep * 0.5
	_flat_quad(st, [c - hw - hd, c + hw - hd, c + hw * 0.7 + hd, c - hw * 0.7 + hd], Vector3.UP, col)


## What waits by a door: a gas bottle, a stack of plastic crates or a carton or two.
static func _litter(st: SurfaceTool, at: Vector3, d: Vector3, o: Vector3, wk: int) -> int:
	match (wk / 11) % 3:
		0:
			var col: Color = GAS_COLS[(wk / 13) % GAS_COLS.size()]
			_cylinder(st, at + o * 0.18, 0.15, 0.58, 8, col)
			_cylinder(st, at + o * 0.18 + Vector3(0, 0.58, 0), 0.06, 0.1, 6, Color(0.5, 0.48, 0.42))
			if wk % 3 == 0:
				_cylinder(st, at + o * 0.18 + d * 0.36, 0.15, 0.58, 8, col.darkened(0.15))
		1:
			var n := 1 + wk % 3
			for k in n:
				var col2: Color = CRATE_COLS[(wk / 7 + k) % CRATE_COLS.size()]
				_box_on_wall(st, at + Vector3(0, k * 0.29, 0) + d * (0.03 * (k % 2)), d, o, 0.52, 0.36, 0.28, col2)
		_:
			_box_on_wall(st, at, d, o, 0.46, 0.4, 0.36, CARTON)
			if wk % 2 == 0:
				_box_on_wall(st, at + d * 0.5, d, o, 0.36, 0.32, 0.26, CARTON.darkened(0.12))
	return 1


## A standing cylinder (its side and top; the bottom is on the ground).
static func _cylinder(st: SurfaceTool, c: Vector3, r: float, tall: float, sides: int, col: Color) -> void:
	for k in sides:
		var a0 := TAU * k / sides
		var a1 := TAU * (k + 1) / sides
		var p0 := c + Vector3(cos(a0) * r, 0, sin(a0) * r)
		var p1 := c + Vector3(cos(a1) * r, 0, sin(a1) * r)
		var n := Vector3(cos((a0 + a1) * 0.5), 0, sin((a0 + a1) * 0.5))
		var shade := col.darkened(0.12 * absf(sin(a0)))
		_flat_quad(st, [p0, p1, p1 + Vector3(0, tall, 0), p0 + Vector3(0, tall, 0)], n, shade)
		var tri: Array[Vector3] = [c + Vector3(0, tall, 0), p1 + Vector3(0, tall, 0), p0 + Vector3(0, tall, 0)]
		if (tri[1] - tri[0]).cross(tri[2] - tri[0]).dot(Vector3.UP) > 0.0:
			tri = [tri[0], tri[2], tri[1]]
		for v: Vector3 in tri:
			st.set_color(col.lightened(0.08))
			st.set_uv(Vector2(0.01, 0.01))
			st.add_vertex(v)


## Parked cars in Al Balad's own lanes too (the town parks one side of a 7 m lane, the other
## side kept for passing), not only on the wide roads.
const PARK_KINDS := ["residential", "unclassified", "tertiary", "living_street"]
const PARK_MIN_W := 7.0


static func parks_on(street: Dictionary) -> bool:
	return String(street.get("kind", "")) in PARK_KINDS and float(street.get("width", 0.0)) >= PARK_MIN_W


# --- Shops at arm's length ---------------------------------------------------------------------
# A shut shop: its shutter's ridges (the sheet's normal map), the guide rails it runs in, the
# bottom bar and two padlocks, grime low down. An open one: its strip light, two shelves of
# goods behind the counter, goods on the counter and, at some, things hung from the roll box.
# All in the shutters' own mesh (no draw call of its own).

const GRIME_H := 0.45
const RAIL := Color(0.3, 0.3, 0.29)
const LOCK := Color(0.62, 0.52, 0.28)
const SHOP_LIGHT := Color(1.0, 0.97, 0.88)
const SHELF := Color(0.46, 0.4, 0.33)
const GOODS := [Color(0.85, 0.2, 0.15), Color(0.95, 0.75, 0.2), Color(0.2, 0.45, 0.75), Color(0.9, 0.9, 0.86),
	Color(0.3, 0.6, 0.3), Color(0.75, 0.45, 0.2), Color(0.55, 0.3, 0.55), Color(0.95, 0.55, 0.6), Color(0.4, 0.3, 0.22)]
const HANG_SHARE := 3


static func _shutter_fittings(st: SurfaceTool, base: Vector3, d: Vector3, o: Vector3, w: float, h: int) -> void:
	# The rails up each side.
	for s: float in [-1.0, 1.0]:
		_box_on_wall(st, base + d * s * (w * 0.5 - 0.03) - o * 0.02, d, o, 0.06, 0.06, BAY_H, RAIL)
	# The bottom bar, and the two padlocks through it into the ground's hasps.
	_box_on_wall(st, base, d, o, w - 0.08, 0.035, 0.07, RAIL.darkened(0.2))
	for s2: float in [-1.0, 1.0]:
		var at := base + d * s2 * (w * 0.5 - 0.35) + o * 0.035
		_box_on_wall(st, at, d, o, 0.09, 0.04, 0.1, LOCK.darkened(float(h % 3) * 0.15))
		_box_on_wall(st, at + Vector3(0, 0.1, 0) + o * 0.01, d, o, 0.05, 0.015, 0.04, Color(0.55, 0.55, 0.55))
	# A handle across the middle low down, to pull it down by.
	_box_on_wall(st, base + Vector3(0, 0.95, 0), d, o, 0.3, 0.04, 0.03, RAIL)


static func _shop_inside(st: SurfaceTool, base: Vector3, d: Vector3, o: Vector3, w: float, h: int) -> void:
	# The strip light under the roll box.
	_wall_quad(st, base - d * w * 0.4 + o * 0.01, base + d * w * 0.4 + o * 0.01, BAY_H - 0.5, BAY_H - 0.44, o, SHOP_LIGHT,
		Vector2(0.01, 0.01), Vector2.ZERO, false)
	# Two shelves, each with a row of goods standing on it.
	var count := maxi(3, floori((w - 0.3) / 0.24))
	for row in 2:
		var y := 1.12 + row * 0.55
		_box_on_wall(st, base + Vector3(0, y - 0.035, 0), d, o, w - 0.12, 0.2, 0.035, SHELF, true)
		for k in count:
			var gh := posmod(h / (k + 3) + row * 7 + k * 13, 97)
			if gh % 6 == 0:
				continue
			var col: Color = GOODS[gh % GOODS.size()]
			var gw := (w - 0.3) / count * 0.82
			var tall := 0.16 + float(gh % 5) * 0.05
			var c := base + d * (-(w - 0.3) * 0.5 + (k + 0.5) * (w - 0.3) / count) + Vector3(0, y, 0) + o * 0.02
			_wall_quad(st, c - d * gw * 0.5 + o * 0.14, c + d * gw * 0.5 + o * 0.14, 0.0, tall, o, col,
				Vector2(0.01, 0.01), Vector2.ZERO, false)
			_flat_quad(st, [c - d * gw * 0.5 + Vector3(0, tall, 0), c + d * gw * 0.5 + Vector3(0, tall, 0),
				c + d * gw * 0.5 + o * 0.14 + Vector3(0, tall, 0), c - d * gw * 0.5 + o * 0.14 + Vector3(0, tall, 0)], Vector3.UP, col.lightened(0.1))
	# On the counter: crates or piles of what the shop sells.
	var crates := clampi(floori(w / 0.7), 1, 3)
	for k2 in crates:
		var gh2 := posmod(h / (k2 + 11), 89)
		var col2: Color = GOODS[gh2 % GOODS.size()]
		var c2 := base + d * (-(w - 0.6) * 0.5 + (k2 + 0.5) * (w - 0.6) / crates) + Vector3(0, 0.85, 0) + o * 0.06
		_box_on_wall(st, c2, d, o, 0.5, 0.3, 0.12, Color(0.5, 0.38, 0.24), true)
		_box_on_wall(st, c2 + Vector3(0, 0.12, 0) + o * 0.02, d, o, 0.44, 0.26, 0.06, col2, true)
	# At some, a row of things hung from the roll box: bags, clothes, pots.
	if h % HANG_SHARE == 0:
		var hangs := maxi(2, floori(w / 0.42))
		for k3 in hangs:
			var gh3 := posmod(h / (k3 + 5) + k3 * 31, 83)
			var col3: Color = GOODS[gh3 % GOODS.size()]
			var c3 := base + d * (-(w - 0.4) * 0.5 + (k3 + 0.5) * (w - 0.4) / hangs) + o * 0.32
			var tall3 := 0.35 + float(gh3 % 4) * 0.08
			_wall_quad(st, c3 - d * 0.14, c3 + d * 0.14, BAY_H - 0.08 - tall3, BAY_H - 0.08, o, col3,
				Vector2(0.01, 0.01), Vector2.ZERO, false)
			_wall_quad(st, c3 - d * 0.14, c3 + d * 0.14, BAY_H - 0.08 - tall3, BAY_H - 0.08, -o, col3.darkened(0.2),
				Vector2(0.01, 0.01), Vector2.ZERO, false)



## Cover on Al-Balad's open ground: the bare lots, the wide crossings and the ground by the
## district's edges, where a player was over 8 m from anything to hide behind (5.7% of the open
## ground, the worst 17 m; tools/cover_exposure.gd, 2026-12-14). The spots were picked once from
## that measure (the most exposed first, each covering 7 m about it) and are checked again here
## as the map is built: city_map sets a cover group on each that still fits (cover_fits) and
## leaves it where it would stand across a doorway's way (on_a_door_way).
const OPEN_SPOTS := {"jeddah": [
	Vector2(-4, 328), Vector2(-172, -60), Vector2(204, -236), Vector2(-144, -20), Vector2(-208, -196),
	Vector2(-164, 180), Vector2(-56, 196), Vector2(-200, -212), Vector2(-200, -156),
	Vector2(288, 184), Vector2(-152, 116), Vector2(80, 292), Vector2(288, 128), Vector2(308, 184),
	Vector2(-124, -164), Vector2(-80, 136), Vector2(260, 252), Vector2(288, 148), Vector2(312, 0),
	Vector2(-128, -28), Vector2(-80, -132), Vector2(-36, 232), Vector2(276, 96), Vector2(-148, -4),
	Vector2(-52, 80), Vector2(68, -152), Vector2(-196, -244), Vector2(-180, 20), Vector2(-48, 104),
	Vector2(-44, 212), Vector2(-16, 200), Vector2(20, 308), Vector2(308, 308), Vector2(-236, 296),
	Vector2(-212, -216), Vector2(-120, 48), Vector2(-96, 108), Vector2(-16, 304), Vector2(256, -204),
	Vector2(-196, -188), Vector2(-72, 292), Vector2(-60, -200), Vector2(96, -236), Vector2(112, -92),
	Vector2(196, -152), Vector2(212, -228), Vector2(280, 168), Vector2(280, 208), Vector2(280, 228),
	Vector2(308, 268), Vector2(320, -24), Vector2(-176, -72), Vector2(-168, 316), Vector2(-164, -64),
	Vector2(-156, 176), Vector2(-24, 272), Vector2(-16, 328), Vector2(48, 104), Vector2(192, -216),
	Vector2(208, 220), Vector2(240, 88)]}


static func open_ground(map: Node) -> Array[Vector2]:
	var spots: Array[Vector2] = []
	for p: Vector2 in OPEN_SPOTS.get(String(map.get("city")), []):
		if cover_fits(map, p):
			spots.append(p)
	return spots


## A cover group fits at `p`: in the fighting area and out of the no-combat buildings, 2.5 m clear
## of walls and water, off the bots' street lines, doorways and parked cars.
static func cover_fits(map: Node, p: Vector2) -> bool:
	if map.in_no_combat(Vector3(p.x, 0.0, p.y)) or map._near_street_line(p, 3.0) or map._by_a_door(p) or map._in_a_car(p, 3.0):
		return false
	var half: Vector2 = map.play_half()
	var c: Vector2 = map._play_centre
	if absf(p.x - c.x) > half.x - 2.0 or absf(p.y - c.y) > half.y - 2.0:
		return false
	for k in 8:
		var q := p + Vector2.from_angle(k * TAU / 8.0) * 2.5
		if map._in_building(q) or map._in_water(q):
			return false
	return not (map._in_building(p) or map._in_water(p))


## Where and how a cover group at open-ground spot `p` stands clear of a doorway's way: [spot,
## turn] (the spot, or one 4 m off it that still fits; the turn `turn`, or that a quarter at a time
## more), or [] where none is. An open lot in Al-Balad is crossed by its houses' ways to the street.
static func open_cover_place(map: Node, p: Vector2, turn: float) -> Array:
	for off: Vector2 in [Vector2.ZERO, Vector2(4, 0), Vector2(-4, 0), Vector2(0, 4), Vector2(0, -4)]:
		var at := p + off
		if off != Vector2.ZERO and not cover_fits(map, at):
			continue
		for k in 4:
			var t := turn + k * PI * 0.5
			if not on_a_door_way(map, at, Vector2(cos(t), -sin(t))):
				return [at, t]
	return []
