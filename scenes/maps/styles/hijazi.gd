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


# --- Facades ------------------------------------------------------------------
# Called from CityMap._facade (on its worker threads: only the map's data and its drawing helpers
# are used, no scene calls) for the hijazi style.

## A roshan's paint, by house: dark teak, Jeddah green, turquoise, blue, and the white-washed ones.
## (Alpha: the openings shader's part: wood grain or flat paint.)
const ROSHAN_PAINT := [Color(0.34, 0.22, 0.13, 0.75), Color(0.3, 0.2, 0.12, 0.75), Color(0.18, 0.32, 0.23, 0.5),
	Color(0.15, 0.35, 0.37, 0.5), Color(0.19, 0.27, 0.42, 0.5), Color(0.86, 0.84, 0.78, 0.5)]
const LATTICE_BACK := Color(0.07, 0.05, 0.04)
const BEAM := Color(0.27, 0.19, 0.12, 0.75)
const COPING := Color(0.93, 0.91, 0.86)
## Of the window slots off a house's main wall, one in this many gets a roshan.
const SIDE_ROSHAN := 3
## Mosques and churches: closed, solid, no way in or up (the owner, Dec 12). Nothing of this
## style's is drawn on them, built against them or set against their walls.
const SACRED_KINDS := ["mosque", "worship"]
## How far a new house keeps off one.
const SACRED_KEEP_OFF := 4.0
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
	# The body: dark behind, the lattice's bars over it (upright and across), a sash rail at the
	# middle where the lower lights open.
	map._opening(st, front, dir, out, width, body0, body_h, LATTICE_BACK)
	var uprights := maxi(3, roundi(width / 0.32))
	for u in uprights + 1:
		var x := -width * 0.5 + width * float(u) / uprights
		map._opening(st, front + out * 0.015 + dir * x, dir, out, 0.045 if u % uprights != 0 else 0.1, body0, body_h, wood)
	var rails := maxi(4, roundi(body_h / 0.28))
	for r in rails + 1:
		map._opening(st, front + out * 0.02, dir, out, width, body0 + body_h * float(r) / rails - 0.02, 0.04 if r % rails != 0 else 0.09, wood)
	map._opening(st, front + out * 0.03, dir, out, width + 0.04, body0 + body_h * 0.48, 0.09, dark)
	# The apron: slats on a panel, a moulding over it.
	map._opening(st, front, dir, out, width, y0, apron, wood)
	for s in 4:
		map._opening(st, front + out * 0.015, dir, out, width - 0.24, y0 + 0.12 + s * 0.13, 0.06, dark)
	map._opening(st, front + out * 0.05, dir, out, width + 0.1, body0 - 0.08, 0.1, wood.lightened(0.12))
	# The crown: a deep fascia, a cornice standing proud over it, and its crest.
	map._opening(st, front, dir, out, width, body0 + body_h, crown, wood)
	map._opening(st, front + out * 0.08, dir, out, width + 0.2, y0 + height - 0.12, 0.12, wood.lightened(0.1))
	_crest(st, front + out * 0.08, dir, out, width + 0.1, y0 + height, wood.lightened(0.1))
	# The sides: lattice too (dark with two bars), the same height.
	for side: float in [-1.0, 1.0]:
		var edge := at + dir * side * width * 0.5
		var facing := dir * side
		var along := Vector2(-facing.y, facing.x)
		map._opening(st, edge + out * depth * 0.5, along, facing, depth, y0, height, wood)
		map._opening(st, edge + out * depth * 0.5 + facing * 0.01, along, facing, depth - 0.12, body0, body_h, LATTICE_BACK)
		for r in 3:
			map._opening(st, edge + out * depth * 0.5 + facing * 0.02, along, facing, depth - 0.1, body0 + body_h * (r + 1) / 4.0, 0.04, wood)
	# Top and bottom.
	for y: float in [y0, y0 + height]:
		_flat_cap(st, at, dir, out, width, depth, y, 1.0 if y > y0 else -1.0, wood)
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
		_crenels(st, mid + out * 0.02, dir, out, piece, h, COPING)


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
				if not area.has_point(p):
					continue
				flip = -flip
				var h := hash(Vector2i(roundi(p.x * 2.0), roundi(p.y * 2.0)))
				# A souq has its shops on both sides; another lane a piece now and then on one.
				for side in ([1.0, -1.0] if is_souq else [flip]):
					var hs := h if side > 0.0 else hash(h)
					var model := _pick(is_souq, hs)
					if model != "" and _place(map, body, picks, model, p, n * side, width, sacred):
						counts[_count_key(model)] += 1
				# A shade across the souq every few metres, from wall to wall.
				if is_souq and walked - last_shade >= SHADE_STEP:
					var x := _shade(map, p, n, width, sacred)
					if x != Transform3D():
						shades.append(x)
						counts["shades"] += 1
						last_shade = walked
			carry = t - length
			done += length
	if map.server_only:
		return counts
	var settings: Node = map.get_tree().root.get_node_or_null("Settings") if map.is_inside_tree() else null
	var level := clampi(int(settings.graphics) if settings else 1, 0, 3)
	var no_tints: Array[Color] = []
	for m: String in picks:
		var mesh := MapKit.merged_mesh(m)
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
