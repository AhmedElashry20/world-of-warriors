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
		var grown := Geometry2D.offset_polygon(p, KEEP_OFF)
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
	var added := 0
	var room := MAX_BUILDINGS - buildings.size()
	var water := _water_rings(data)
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
	return added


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
