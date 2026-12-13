## The grounds round Abu Dhabi's Qasr Al Hosn, where a player lands: not the bare sand round the
## fort but the paved plaza that stands there, light stone with darker bands, and beyond a paved
## apron of APRON metres round the walls, lawn beds between paved walks with date palms on a grid.
## The ground open from the fort's walls to the streets and buildings round it is worked out on a
## CELL-metre grid, no further than REACH from the fort's middle.
## The palms' trunks are solid (on the server too, and kept off by the bots and spawns as the
## street palms are, and drawn with them); the paving and lawns on clients only, a mesh a square.
extends RefCounted

const STREET := preload("res://scenes/maps/styles/gulf_street.gd")
const CELL := 3.0
const REACH := 190.0
const APRON := 18.0
## Lawn beds BED cells a side, between walks a cell wide.
const BED := 6
const PALM_R := 0.28
const TILE := 200.0
const FAR := 900.0

const STONE := [Color(0.88, 0.85, 0.78), Color(0.84, 0.81, 0.74)]
const BAND := Color(0.7, 0.66, 0.58)
const LAWN := [Color(0.19, 0.27, 0.11), Color(0.21, 0.29, 0.12)]
const EDGE := Color(0.78, 0.76, 0.7)


## Lays the plaza round the city's fort, if it has one and is of the modern Gulf; its counts
## {"plaza_m2", "plaza_palms"}.
static func dress(map: Node3D) -> Dictionary:
	var counts := {"plaza_m2": 0, "plaza_palms": 0}
	var fort := PackedVector2Array()
	for b: Dictionary in map.data["buildings"]:
		if String(b["kind"]) == "fort":
			fort = CityMap._poly(b["poly"])
			break
	if fort.is_empty():
		return counts
	map._index_streets()
	var mid := CityMap._centroid(fort)
	var cells := _open(map, fort, mid)
	if cells.is_empty():
		return counts
	counts["plaza_m2"] = roundi(cells.size() * CELL * CELL)
	# The beds: cells of the lawn grid off the apron, a whole bed's worth of them open.
	var lawn := {}
	var palms: Array[Transform3D] = []
	var body := StaticBody3D.new()
	body.name = "PlazaPalms"
	body.set_meta("surface", 2)
	map.add_child(body)
	for c: Vector2i in cells:
		var bi := posmod(c.x, BED + 1)
		var bj := posmod(c.y, BED + 1)
		if bi == 0 or bj == 0:
			continue
		var p := _at(c)
		if _from_fort(fort, p) < APRON:
			continue
		lawn[c] = true
	# Palms: one at each bed's middle and on the walks' crossings, where the ground round is open.
	for c: Vector2i in cells:
		var bi := posmod(c.x, BED + 1)
		var bj := posmod(c.y, BED + 1)
		var centre := bi == (BED + 1) / 2 and bj == (BED + 1) / 2 and lawn.has(c)
		var cross := bi == 0 and bj == 0 and _from_fort(fort, _at(c)) >= APRON + 4.0
		if not (centre or cross):
			continue
		var p := _at(c)
		if not _all_open(cells, c) or map._by_a_door(p) or map._in_a_car(p, 1.0) or map._on_street(p):
			continue
		var h := posmod(hash(c), 1000)
		var size := 0.92 + float(h % 9) * 0.03
		palms.append(Transform3D(Basis(Vector3.UP, float(h) / 1000.0 * TAU).scaled(Vector3.ONE * size), Vector3(p.x, 0.07, p.y)))
		map._prop_spots.append(p)
		map.palm_spots.append(p)
		for gx in range(-1, 2):
			for gz in range(-1, 2):
				var key := Vector2i(floori(p.x / 4.0) + gx, floori(p.y / 4.0) + gz)
				if not map._props_grid.has(key):
					map._props_grid[key] = []
				(map._props_grid[key] as Array).append(p)
		var col := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = PALM_R
		cyl.height = 6.0
		col.shape = cyl
		col.position = Vector3(p.x, 3.0, p.y)
		body.add_child(col)
		counts["plaza_palms"] += 1
	map.set_meta("plaza_cells", cells)
	map.set_meta("walk_spots", _spots(map, cells, fort, mid))
	if map.server_only:
		return counts
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for c: Vector2i in cells:
		var p := _at(c)
		var h := posmod(hash(c), 7)
		var col: Color = STONE[h % 2]
		var y := 0.05
		if lawn.has(c):
			col = LAWN[h % 2]
			y = 0.07
		elif posmod(c.x, 5) == 0 or posmod(c.y, 5) == 0:
			# (The plaza's darker bands, every 15 m both ways.)
			col = BAND
		_quad(st, p, CELL * 0.5 + 0.02, y, col)
		# A stone edge where a bed meets the walk.
		if lawn.has(c):
			for n: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if not lawn.has(c + n):
					var e := p + Vector2(n) * (CELL * 0.5 - 0.1)
					var along := Vector2(absf(n.y), absf(n.x))
					_bar(st, e, along * (CELL * 0.5) + Vector2(n).abs() * 0.1, 0.16, EDGE)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.9
	st.generate_normals()
	STREET._add(map, [[st.commit_to_arrays(), null, Vector2.ZERO]], "Plaza", mat, FAR, TILE)
	# (Drawn with the street palms, after: CityMap._street_props.)
	var more: Array = map.get_meta("more_palms", [])
	more.append_array(palms)
	map.set_meta("more_palms", more)
	return counts


static func _at(c: Vector2i) -> Vector2:
	return (Vector2(c) + Vector2(0.5, 0.5)) * CELL


## The cells of open ground reached from round the fort: off every street (paths and footways
## are the plaza's own walks), building and water, within REACH.
static func _open(map: Node3D, fort: PackedVector2Array, mid: Vector2) -> Dictionary:
	var open := {}
	var todo: Array[Vector2i] = []
	var box := Rect2(fort[0], Vector2.ZERO)
	for q in fort:
		box = box.expand(q)
	box = box.grow(CELL * 2.0)
	for x in range(floori(box.position.x / CELL), ceili(box.end.x / CELL)):
		for y in range(floori(box.position.y / CELL), ceili(box.end.y / CELL)):
			var c := Vector2i(x, y)
			var d := _from_fort(fort, _at(c))
			if d > 0.0 and d < CELL * 1.5 and _ground(map, fort, mid, c):
				open[c] = true
				todo.append(c)
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		for n: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var k := c + n
			if open.has(k) or not _ground(map, fort, mid, k):
				continue
			open[k] = true
			todo.append(k)
	return open


static func _ground(map: Node3D, fort: PackedVector2Array, mid: Vector2, c: Vector2i) -> bool:
	var p := _at(c)
	if p.distance_to(mid) > REACH or Geometry2D.is_point_in_polygon(p, fort):
		return false
	for o: Vector2 in [Vector2.ZERO, Vector2(1.2, 1.2), Vector2(-1.2, 1.2), Vector2(1.2, -1.2), Vector2(-1.2, -1.2)]:
		var q := p + o
		if map._in_building(q) or map._in_water(q) or _on_road(map, q):
			return false
	return true


## On a street the plaza does not take in (its paths and footways it does).
static func _on_road(map: Node3D, p: Vector2) -> bool:
	for k: int in map._street_grid.get(Vector2i(floori(p.x / CityMap.GRID), floori(p.y / CityMap.GRID)), []):
		var e: Array = map._street_segs[k]
		var kind := String((map.data["streets"][int(e[3])] as Dictionary).get("kind", ""))
		if kind in ["footway", "path", "pedestrian", "steps", "cycleway"]:
			continue
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, e[0], e[1])) < float(e[2]) + 2.2:
			return true
	return false


## How far `p` is outside the fort's outline (negative inside).
static func _from_fort(fort: PackedVector2Array, p: Vector2) -> float:
	var d := INF
	for i in fort.size():
		d = minf(d, p.distance_to(Geometry2D.get_closest_point_to_segment(p, fort[i], fort[(i + 1) % fort.size()])))
	return -d if Geometry2D.is_point_in_polygon(p, fort) else d


static func _all_open(cells: Dictionary, c: Vector2i) -> bool:
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			if not cells.has(c + Vector2i(dx, dy)):
				return false
	return true


static func _quad(st: SurfaceTool, p: Vector2, r: float, y: float, col: Color) -> void:
	var q := [Vector3(p.x - r, y, p.y - r), Vector3(p.x + r, y, p.y - r), Vector3(p.x + r, y, p.y + r), Vector3(p.x - r, y, p.y + r)]
	for k: int in [0, 1, 2, 0, 2, 3]:
		st.set_color(col)
		st.add_vertex(q[k])


## A low kerb: half sizes `h` (x, z), `top` high.
static func _bar(st: SurfaceTool, c: Vector2, h: Vector2, top: float, col: Color) -> void:
	STREET._box(st, Vector3(c.x, top * 0.5, c.y), Vector3(h.x, top * 0.5, h.y), Vector2.RIGHT, col)


## Where the showcase looks from: the walk spots noted so far, with the plaza's [a cell by the
## fort, the way to the fort, across].
static func _spots(map: Node3D, cells: Dictionary, fort: PackedVector2Array, mid: Vector2) -> Dictionary:
	var spots: Dictionary = map.get_meta("walk_spots", {})
	var list: Array = []
	var keys := cells.keys()
	keys.sort()
	for c: Vector2i in keys:
		var p := _at(c)
		var d := _from_fort(fort, p)
		if d > 30.0 and d < 36.0 and _all_open(cells, c):
			var to := (mid - p).normalized()
			list.append([p, to, to.orthogonal()])
	spots["plaza"] = list
	return spots
