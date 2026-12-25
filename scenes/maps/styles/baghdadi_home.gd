extends RefCounted
## Inside Baghdad's open houses (Dec 14, phase 3). They were furnished as everywhere else: floor
## cushions down every wall and a rug, on a bare dark floor between bare walls (the shots from just
## inside five doors by Al-Rasheed and Mutanabbi). An old Baghdad house's room has its patterned
## cement tiles, the walls painted in oil paint to shoulder height under the whitewash, a ceiling
## fan, a wooden wardrobe, the television on its stand with the receiver by it, a fridge in the
## sitting room, a cabinet of the good glasses and plates; the floor mattresses (doshak) along the
## walls that are left, and a red carpet in the middle.
##
## Laid out the same on every machine from the house's outline, door and stair, and the places the
## bots and the loot use (CityMap._add_house_spots): the wardrobe, stand, fridge and cabinet stand
## against walls, 2 m and more from the doorway (the door swings in), clear of every way in, every
## place and the loot, so nothing is shut off; solid there (boxes on the server too), something to
## hide behind indoors. Everything a client draws of a 20 m square's houses is one mesh of two
## surfaces (the furniture over one small atlas, the tiles), drawn to 34 m, no shadows: from a
## room, its own square and the few round it.

const CELL := 20.0
const REACH := 34.0
## How far the furniture keeps from the doorway's middle, from the bots' and loot places, and from
## the ways between them.
const DOOR_CLEAR := 2.0
const SPOT_CLEAR := 0.7
const WAY_CLEAR := 0.55
## The atlas: a plain white column (ATLAS_PLAIN px) and the carpet beside it.
const ATLAS_PLAIN := 16
const RUG_W := 128
const RUG_H := 192
const TILE_M := 0.6
## The tiles over the ground the room stands on, the carpet over them.
const FLOOR_Y := 0.03

## [width along the wall, depth into the room, height]
const PIECES := {
	"wardrobe": Vector3(1.24, 0.6, 2.3),
	"tv": Vector3(1.4, 0.46, 1.18),
	"fridge": Vector3(0.74, 0.7, 1.76),
	"cabinet": Vector3(1.5, 0.46, 1.84),
	"bed": Vector3(1.66, 2.06, 1.12),
	"dresser": Vector3(1.1, 0.46, 1.7),
}

## How high the solid box of a piece reaches, where it is lower than the piece (the bed's mattress
## under its headboard; the dressing table under its mirror).
const SOLID_H := {"bed": 0.55, "dresser": 0.8}

const FABRICS := [Color(0.3, 0.05, 0.06), Color(0.1, 0.2, 0.14), Color(0.1, 0.13, 0.26), Color(0.42, 0.28, 0.08), Color(0.26, 0.08, 0.14)]
const PAINTS := [Color(0.22, 0.31, 0.27), Color(0.2, 0.26, 0.33), Color(0.37, 0.34, 0.26), Color(0.26, 0.32, 0.31), Color(0.35, 0.26, 0.23)]
## The lime plaster on the walls above the paint (the facade's brick and render stay outside).
const PLASTERS := [Color(0.52, 0.5, 0.45), Color(0.5, 0.5, 0.47), Color(0.54, 0.5, 0.42)]
const FLOORS := [Color(0.8, 0.78, 0.74), Color(0.72, 0.74, 0.76), Color(0.82, 0.76, 0.68), Color(0.7, 0.7, 0.68)]


static func _state(map: Node) -> Dictionary:
	if not map.has_meta("baghdad_home"):
		map.set_meta("baghdad_home", {"cells": {}, "pieces": 0, "houses": 0, "solids": 0, "cushions": 0, "rugs": 0, "fans": 0, "body": null})
	return map.get_meta("baghdad_home")


## Furnishes one open house (from CityMap._extrude_open, after its places were added: `spots` are
## this house's). `client`: draw it (the server only gets the solids).
static func furnish(map: CityMap, client: bool, poly: PackedVector2Array, door: int, stair: Dictionary, ceil_y: float, spots: Array, h_top := 0.0, levels := 1) -> void:
	if absf(CityMap._area(poly)) > CityMap.ENTER_LARGEST:
		return
	var inner := Geometry2D.offset_polygon(poly, -0.05)
	if inner.size() != 1:
		return
	var room: PackedVector2Array = inner[0]
	var s := _state(map)
	var h := hash(Vector2i(roundi(poly[0].x * 10.0), roundi(poly[0].y * 10.0)))
	# (The house being built, for the shelling: what is in it comes down with it, CityMap.collapse.)
	var fall_id: int = map._fall_cur
	var n := poly.size()
	var da := poly[door]
	var db := poly[(door + 1) % n]
	var door_mid := (da + db) * 0.5
	var stair_wall := (door + 2) % 4 if not stair.is_empty() else -1
	# What must stay clear: the places and the loot (on the ground floor), the ways between them.
	var points: Array[Vector2] = []
	var ways: Array = []
	for sp: Dictionary in spots:
		var chain: Array[Vector2] = []
		for v: Vector3 in sp.get("via", []):
			if v.y < 1.0:
				chain.append(Vector2(v.x, v.z))
		var to: Vector3 = sp["to"]
		if to.y < 1.0:
			chain.append(Vector2(to.x, to.z))
		for k in chain.size():
			points.append(chain[k])
			if k > 0:
				ways.append([chain[k - 1], chain[k]])
		for l: Vector3 in sp.get("loot", PackedVector3Array()):
			points.append(Vector2(l.x, l.z))
	if not stair.is_empty() and stair.has("hole"):
		for q: Vector2 in stair["hole"]:
			points.append(q)
	# The walls the furniture may stand on, longest first, turned by the house's hash.
	var walls: Array = []
	for i in n:
		if i == stair_wall:
			continue
		var a := poly[i]
		var b := poly[(i + 1) % n]
		if a.distance_to(b) >= 1.6:
			walls.append(i)
	walls.sort_custom(func(x: int, y: int) -> bool: return poly[x].distance_to(poly[(x + 1) % n]) > poly[y].distance_to(poly[(y + 1) % n]))
	var area := absf(CityMap._area(poly))
	var want := 1 if area < 14.0 else (2 if area < 28.0 else (3 if area < 60.0 else 4))
	var kinds: Array[String] = ["wardrobe", "tv", "fridge", "cabinet"]
	var turn := h % kinds.size()
	var order: Array[String] = []
	for k in kinds.size():
		order.append(kinds[(k + turn) % kinds.size()])
	# The television nearly always (it is the room's middle in a Baghdad house).
	if order.has("tv") and order.find("tv") >= want:
		order.erase("tv")
		order.insert(0, "tv")
	var placed: Array = []  # [kind, frame Transform3D, footprint PackedVector2Array, wall, t0, t1]
	# The stair and its landing (the flight up and the 1.2 m before it) kept clear too.
	var blockers: Array = []
	if not stair.is_empty():
		blockers.append(["", null, _stair_area(stair)])
	for kind in order:
		if placed.size() >= want:
			break
		var size: Vector3 = PIECES[kind]
		var done := false
		for w: int in walls:
			if done:
				break
			var a := poly[w]
			var b := poly[(w + 1) % n]
			var edge := a.distance_to(b)
			var dir := (b - a) / edge
			var inward := Vector2(-dir.y, dir.x)
			if not Geometry2D.is_point_in_polygon((a + b) * 0.5 + inward * 0.1, poly):
				inward = -inward
			var cands: Array[float] = [0.12 + size.x * 0.5, edge - 0.12 - size.x * 0.5]
			if edge > size.x + 3.0:
				cands.append(edge * 0.5)
			if (h / 3) % 2 == 1:
				cands.reverse()
			for t in cands:
				if t - size.x * 0.5 < 0.05 or t + size.x * 0.5 > edge - 0.05:
					continue
				var at := a + dir * t + inward * 0.06
				var foot := _footprint(at, dir, inward, size)
				if _fits(foot, room, door_mid, points, ways, placed + blockers):
					var x := Vector2(inward.y, -inward.x)
					var frame := Transform3D(Basis(Vector3(x.x, 0, x.y), Vector3.UP, Vector3(inward.x, 0, inward.y)), Vector3(at.x, 0.0, at.y))
					placed.append([kind, frame, foot, w, t - size.x * 0.5, t + size.x * 0.5])
					done = true
					break
	s["houses"] = int(s["houses"]) + 1
	# Kept for settle(), which makes them solid (where the fighting is: a house with places) and
	# drops any that another house's places or ways run through (overlapping outlines).
	var pending: Array = s.get("pending", [])
	for p: Array in placed:
		pending.append([p[0], p[1], p[2], h, not spots.is_empty(), Vector2i(floori(CityMap._centroid(poly).x / CELL), floori(CityMap._centroid(poly).y / CELL)), fall_id])
	s["pending"] = pending
	# Upstairs (a house with a stair: its upper floor's bedroom).
	var up: Dictionary = {}
	if not stair.is_empty() and h_top > ceil_y + 2.4:
		up = _upstairs(map, poly, door, stair, ceil_y, h_top, levels, spots, h)
		for p: Array in up.get("placed", []):
			pending.append([p[0], p[1], p[2], h, not spots.is_empty(), Vector2i(floori(CityMap._centroid(poly).x / CELL), floori(CityMap._centroid(poly).y / CELL)), fall_id])
		s["upstairs"] = int(s.get("upstairs", 0)) + (up.get("placed", []) as Array).size()
		# A railing round the stair's opening (its open side and its low end; the top end, where the
		# flight comes up, left open), solid on the server too.
		up["rails"] = _rails(stair)
		for r: Array in up["rails"]:
			_rail_solid(map, s, r[0], r[1], ceil_y, fall_id)
		s["rails"] = int(s.get("rails", 0)) + (up["rails"] as Array).size()
	if not client:
		return
	var c := CityMap._centroid(poly)
	var key := Vector2i(floori(c.x / CELL), floori(c.y / CELL))
	var cells: Dictionary = s["cells"]
	if not cells.has(key):
		var main := SurfaceTool.new()
		main.begin(Mesh.PRIMITIVE_TRIANGLES)
		main.set_custom_format(0, SurfaceTool.CUSTOM_R_FLOAT)
		var fl := SurfaceTool.new()
		fl.begin(Mesh.PRIMITIVE_TRIANGLES)
		fl.set_custom_format(0, SurfaceTool.CUSTOM_R_FLOAT)
		cells[key] = [main, fl]
	var st: SurfaceTool = (cells[key] as Array)[0]
	var floor_st: SurfaceTool = (cells[key] as Array)[1]
	st.set_custom(0, Color(float(fall_id + 1), 0.0, 0.0, 0.0))
	floor_st.set_custom(0, Color(float(fall_id + 1), 0.0, 0.0, 0.0))
	# The tiles, over the whole room.
	var tint: Color = FLOORS[(h / 5) % FLOORS.size()]
	var tri := Geometry2D.triangulate_polygon(room)
	for k in range(0, tri.size(), 3):
		var t0: Vector2 = room[tri[k]]
		var t1: Vector2 = room[tri[k + 1]]
		var t2: Vector2 = room[tri[k + 2]]
		# Wound to face up (whichever way the outline runs).
		var faces_up := Vector3(t1.x - t0.x, 0, t1.y - t0.y).cross(Vector3(t2.x - t0.x, 0, t2.y - t0.y)).y > 0.0
		for q: Vector2 in ([t0, t2, t1] if faces_up else [t0, t1, t2]):
			floor_st.set_normal(Vector3.UP)
			floor_st.set_color(tint)
			floor_st.set_uv(q / TILE_M)
			floor_st.add_vertex(Vector3(q.x, FLOOR_Y, q.y))
	# The oil paint up the walls, the doorway left out.
	var paint: Color = PAINTS[(h / 13) % PAINTS.size()]
	for i in n:
		var a := poly[i]
		var b := poly[(i + 1) % n]
		var edge := a.distance_to(b)
		if edge < 0.3:
			continue
		var dir := (b - a) / edge
		var inward := Vector2(-dir.y, dir.x)
		if not Geometry2D.is_point_in_polygon((a + b) * 0.5 + inward * 0.1, poly):
			inward = -inward
		var spans: Array = [[0.0, edge]]
		if i == door:
			spans = [[0.0, edge * 0.5 - 0.6], [edge * 0.5 + 0.6, edge]]
		for sp: Array in spans:
			var p0 := a + dir * float(sp[0]) + inward * 0.012
			var p1 := a + dir * float(sp[1]) + inward * 0.012
			if p0.distance_to(p1) < 0.1:
				continue
			var nrm := Vector3(inward.x, 0, inward.y)
			_wall_quad(st, p0, p1, 0.0, 1.1, nrm, paint)
			_wall_quad(st, p0, p1, 1.1, 1.14, nrm, paint * 0.55)
		var door_hole: Array = [[edge * 0.5 - 0.6, edge * 0.5 + 0.6, 0.0, 2.3]] if i == door else []
		_plaster(st, a + inward * 0.012, dir, edge, 1.14, ceil_y, door_hole, Vector3(inward.x, 0, inward.y), PLASTERS[(h / 7) % PLASTERS.size()])
	# (The furniture itself: drawn in finish(), once settle() has kept it.)
	# The doshak along what is left of the walls (not the doorway's, nor the stair's).
	var fabric: Color = FABRICS[h % FABRICS.size()]
	var feet: Array = []
	for p: Array in placed:
		feet.append(p[2])
	for i in n:
		if i == door or i == stair_wall:
			continue
		var a := poly[i]
		var b := poly[(i + 1) % n]
		var edge := a.distance_to(b)
		if edge < 2.0:
			continue
		var dir := (b - a) / edge
		var inward := Vector2(-dir.y, dir.x)
		if not Geometry2D.is_point_in_polygon((a + b) * 0.5 + inward * 0.1, poly):
			inward = -inward
		var count := int((edge - 1.2) / 1.02)
		var start := (edge - count * 1.02) * 0.5 + 0.51
		for k in count:
			var mid := a + dir * (start + k * 1.02) + inward * 0.08
			var cf := PackedVector2Array([mid - dir * 0.5, mid + dir * 0.5, mid + dir * 0.5 + inward * 0.72, mid - dir * 0.5 + inward * 0.72])
			var ok := true
			for q in cf:
				if not Geometry2D.is_point_in_polygon(q, room) or q.distance_to(door_mid) < 1.2:
					ok = false
					break
			if ok:
				for f: PackedVector2Array in feet:
					if not Geometry2D.intersect_polygons(cf, f).is_empty():
						ok = false
						break
			if not ok:
				continue
			var x := Vector2(inward.y, -inward.x)
			var frame := Transform3D(Basis(Vector3(x.x, 0, x.y), Vector3.UP, Vector3(inward.x, 0, inward.y)), Vector3(mid.x, 0.0, mid.y))
			var fc := fabric.lightened(float((h / 7 + k) % 3) * 0.06)
			_obox(st, frame, Vector3(-0.49, 0.0, 0.0), Vector3(0.49, 0.13, 0.7), fc)
			_obox(st, frame, Vector3(-0.47, 0.13, 0.02), Vector3(0.47, 0.5, 0.2), fc * 0.9)
			s["cushions"] = int(s["cushions"]) + 1
	# The carpet: on the longest wall's line in the room's middle, off the furniture.
	var long := CityMap._longest_edge(poly)
	var along := (poly[(long + 1) % n] - poly[long]).normalized()
	var across := Vector2(-along.y, along.x)
	if Geometry2D.is_point_in_polygon(c, room):
		var half_l := 0.0
		var half_w := 0.0
		for q in poly:
			half_l = maxf(half_l, absf((q - c).dot(along)))
			half_w = maxf(half_w, absf((q - c).dot(across)))
		var size := Vector2(minf(half_l * 0.7, 1.8), minf(half_w * 0.6, 1.25))
		var corners := PackedVector2Array([c - along * size.x - across * size.y, c + along * size.x - across * size.y, c + along * size.x + across * size.y, c - along * size.x + across * size.y])
		var ok := size.x >= 0.7 and size.y >= 0.5
		for q in corners:
			if not Geometry2D.is_point_in_polygon(q, room):
				ok = false
		for f: PackedVector2Array in feet:
			if ok and not Geometry2D.intersect_polygons(corners, f).is_empty():
				ok = false
		if ok:
			_rug(st, corners)
			s["rugs"] = int(s["rugs"]) + 1
		# The ceiling fan over the middle.
		if ceil_y > 2.6:
			_fan(st, Vector3(c.x, ceil_y, c.y), float(h % 120) * PI / 180.0)
			s["fans"] = int(s["fans"]) + 1
	if not up.is_empty():
		_upstairs_draw(map, st, floor_st, poly, room, door, ceil_y, h_top, levels, up, h)
		for r: Array in up.get("rails", []):
			_rail(st, r[0], r[1], ceil_y)


## A stair's flight and the 1.2 m landing before it (as CityMap._stair_for measures its room).
static func _stair_area(st: Dictionary) -> PackedVector2Array:
	var start: Vector2 = st["start"]
	var dir: Vector2 = st["dir"]
	var inward: Vector2 = st["in"]
	var run: float = st["run"]
	var width: float = st["width"]
	return PackedVector2Array([start - dir * 0.3, start + dir * run, start + dir * run + inward * (width + 1.2), start - dir * 0.3 + inward * (width + 1.2)])


## The upper floor's bedroom: a double bed with its head on a wall, a wardrobe, a dressing table
## with its mirror; clear of the opening the stair comes up through, the flight on to the roof,
## the places and ways up there, and (the tall ones) of the windows. Returns {"placed", "holes"}.
static func _upstairs(map: CityMap, poly: PackedVector2Array, door: int, stair: Dictionary, floor_y: float, h_top: float, levels: int, spots: Array, h: int) -> Dictionary:
	var inner := Geometry2D.offset_polygon(poly, -0.05)
	var room: PackedVector2Array = inner[0]
	var n := poly.size()
	var blockers: Array = [["", null, _stair_area(stair)]]
	var holes: Array = [stair["hole"]]
	var to_roof := map._stair_for(poly, h_top, door, door) if h_top - floor_y <= CityMap.ROOF_RISE else {}
	if not to_roof.is_empty():
		blockers.append(["", null, _stair_area(to_roof)])
	var points: Array[Vector2] = []
	var ways: Array = []
	for sp: Dictionary in spots:
		var chain: Array[Vector3] = []
		for v: Vector3 in sp.get("via", []):
			chain.append(v)
		chain.append(sp["to"])
		for k in chain.size():
			var up_here := absf(chain[k].y - floor_y) < 0.8
			if up_here:
				points.append(Vector2(chain[k].x, chain[k].z))
			if k > 0 and (up_here or absf(chain[k - 1].y - floor_y) < 0.8):
				ways.append([Vector2(chain[k - 1].x, chain[k - 1].z), Vector2(chain[k].x, chain[k].z)])
	var kinds: Array[String] = ["bed", "wardrobe", "dresser"]
	var area := absf(CityMap._area(poly))
	var want := 1 if area < 14.0 else (2 if area < 24.0 else 3)
	var walls: Array = []
	for i in n:
		if poly[i].distance_to(poly[(i + 1) % n]) >= 1.6:
			walls.append(i)
	walls.sort_custom(func(x: int, y: int) -> bool: return poly[x].distance_to(poly[(x + 1) % n]) > poly[y].distance_to(poly[(y + 1) % n]))
	var placed: Array = []
	for kind in kinds:
		if placed.size() >= want:
			break
		var size: Vector3 = PIECES[kind]
		var done := false
		for w: int in walls:
			if done:
				break
			var a := poly[w]
			var b := poly[(w + 1) % n]
			var edge := a.distance_to(b)
			var dir := (b - a) / edge
			var inward := Vector2(-dir.y, dir.x)
			if not Geometry2D.is_point_in_polygon((a + b) * 0.5 + inward * 0.1, poly):
				inward = -inward
			var wins: Array = map._upper_windows(poly, w, h_top, levels)
			var cands: Array[float] = [edge * 0.5, 0.12 + size.x * 0.5, edge - 0.12 - size.x * 0.5]
			if kind != "bed":
				cands.reverse()
			for t in cands:
				if t - size.x * 0.5 < 0.05 or t + size.x * 0.5 > edge - 0.05:
					continue
				# Nothing taller than the sill in front of a window.
				var by_window := false
				for wn: Array in wins:
					if absf(float(wn[0]) - t) < (float(wn[3]) + size.x) * 0.5 + 0.1 and floor_y + size.z > float(wn[1]) - 0.05:
						by_window = true
				if by_window:
					continue
				var at := a + dir * t + inward * 0.06
				var foot := _footprint(at, dir, inward, size)
				# (The doorway is downstairs: its rule stands in for nothing here.)
				if _fits(foot, room, Vector2(INF, INF), points, ways, placed + blockers):
					var x := Vector2(inward.y, -inward.x)
					var frame := Transform3D(Basis(Vector3(x.x, 0, x.y), Vector3.UP, Vector3(inward.x, 0, inward.y)), Vector3(at.x, floor_y, at.y))
					placed.append([kind, frame, foot, w, t - size.x * 0.5, t + size.x * 0.5])
					done = true
					break
	# (Only the first stair's opening is in this floor: the flight on up stands on the tiles, its
	# opening is in the roof.)
	return {"placed": placed, "holes": holes}


## The upper floor's tiles (round the stair's opening), its paint (under the sills), its fan.
static func _upstairs_draw(map: CityMap, st: SurfaceTool, floor_st: SurfaceTool, poly: PackedVector2Array, room: PackedVector2Array, door: int, floor_y: float, h_top: float, levels: int, up: Dictionary, h: int) -> void:
	var pieces: Array = [room]
	for hole: PackedVector2Array in up["holes"]:
		var next: Array = []
		for pc: PackedVector2Array in pieces:
			for r: PackedVector2Array in Geometry2D.clip_polygons(pc, Geometry2D.offset_polygon(hole, 0.05)[0] if Geometry2D.offset_polygon(hole, 0.05).size() > 0 else hole):
				if not Geometry2D.is_polygon_clockwise(r):
					next.append(r)
		pieces = next
	var tint: Color = FLOORS[(h / 3) % FLOORS.size()]
	for pc: PackedVector2Array in pieces:
		var tri := Geometry2D.triangulate_polygon(pc)
		for k in range(0, tri.size(), 3):
			var t0: Vector2 = pc[tri[k]]
			var t1: Vector2 = pc[tri[k + 1]]
			var t2: Vector2 = pc[tri[k + 2]]
			var face_up := Vector3(t1.x - t0.x, 0, t1.y - t0.y).cross(Vector3(t2.x - t0.x, 0, t2.y - t0.y)).y > 0.0
			for q: Vector2 in ([t0, t2, t1] if face_up else [t0, t1, t2]):
				floor_st.set_normal(Vector3.UP)
				floor_st.set_color(tint)
				floor_st.set_uv(q / TILE_M + Vector2(0.37, 0.21))
				floor_st.add_vertex(Vector3(q.x, floor_y + FLOOR_Y, q.y))
	var paint: Color = PAINTS[(h / 29) % PAINTS.size()]
	var n := poly.size()
	for i in n:
		var a := poly[i]
		var b := poly[(i + 1) % n]
		var edge := a.distance_to(b)
		if edge < 0.3:
			continue
		var dir := (b - a) / edge
		var inward := Vector2(-dir.y, dir.x)
		if not Geometry2D.is_point_in_polygon((a + b) * 0.5 + inward * 0.1, poly):
			inward = -inward
		var top := 1.1
		var wins: Array = map._upper_windows(poly, i, h_top, levels)
		var holes: Array = []
		for wn: Array in wins:
			top = minf(top, float(wn[1]) - floor_y - 0.04)
			holes.append([float(wn[0]) - float(wn[3]) * 0.5, float(wn[0]) + float(wn[3]) * 0.5, float(wn[1]), float(wn[1]) + float(wn[2])])
		var p0 := a + inward * 0.012
		var p1 := b + inward * 0.012
		var nrm := Vector3(inward.x, 0, inward.y)
		var from := floor_y
		if top >= 0.4:
			_wall_quad(st, p0, p1, floor_y, floor_y + top, nrm, paint)
			_wall_quad(st, p0, p1, floor_y + top, floor_y + top + 0.04, nrm, paint * 0.55)
			from = floor_y + top + 0.04
		_plaster(st, p0, dir, edge, from, h_top, holes, nrm, PLASTERS[(h / 11) % PLASTERS.size()])
	var c := CityMap._centroid(poly)
	var ok := Geometry2D.is_point_in_polygon(c, room)
	for hole: PackedVector2Array in up["holes"]:
		if Geometry2D.is_point_in_polygon(c, hole):
			ok = false
	if ok and h_top - floor_y > 2.6:
		_fan(st, Vector3(c.x, h_top, c.y), float(h % 90) * PI / 180.0)


const RAIL_H := 0.95
const RAIL := Color(0.16, 0.2, 0.22)

## The opening's railing lines: along its side away from the wall, and across its low end.
static func _rails(st: Dictionary) -> Array:
	var start: Vector2 = st["start"]
	var dir: Vector2 = st["dir"]
	var inward: Vector2 = st["in"]
	var run: float = st["run"]
	var width: float = st["width"]
	var h0 := run * 0.35 - 0.04
	var side := inward * (width + 0.14)
	# (The side rail stops 1.2 m short of the top, where the stair is near the floor's level and a
	# body coming up turns off it into the room.)
	return [[start + dir * h0 + side, start + dir * (run - 1.2) + side], [start + dir * h0 - inward * 0.02, start + dir * h0 + side]]


static func _rail_solid(map: CityMap, s: Dictionary, p0: Vector2, p1: Vector2, y: float, fall_id := -1) -> void:
	var body: StaticBody3D = s["body"]
	if body == null:
		body = StaticBody3D.new()
		body.name = "BaghdadHomes"
		map.add_child(body)
		s["body"] = body
	var d := p1 - p0
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(d.length(), RAIL_H, 0.06)
	col.shape = box
	var x := d.normalized()
	var mid := (p0 + p1) * 0.5
	col.transform = Transform3D(Basis(Vector3(x.x, 0, x.y), Vector3.UP, Vector3(-x.y, 0, x.x)), Vector3(mid.x, y + RAIL_H * 0.5, mid.y))
	body.add_child(col)
	map.carry_shape(col, fall_id)


## Painted iron: a top rail, a middle one, posts about every 0.9 m.
static func _rail(st: SurfaceTool, p0: Vector2, p1: Vector2, y: float) -> void:
	var d := p1 - p0
	var len := d.length()
	var x := d / len
	var f := Transform3D(Basis(Vector3(x.x, 0, x.y), Vector3.UP, Vector3(-x.y, 0, x.x)), Vector3(p0.x, y, p0.y))
	_obox(st, f, Vector3(0.0, RAIL_H - 0.05, -0.025), Vector3(len, RAIL_H, 0.025), RAIL)
	_obox(st, f, Vector3(0.0, 0.45, -0.012), Vector3(len, 0.48, 0.012), RAIL)
	var posts := maxi(1, ceili(len / 0.9))
	for k in posts + 1:
		var t := len * k / posts
		_obox(st, f, Vector3(t - 0.02, 0.0, -0.02), Vector3(t + 0.02, RAIL_H, 0.02), RAIL)


## A wall's plaster from `y0` to `y1`, along `dir` from `a` for `edge`, round `holes` ([from, to
## along the wall, bottom, top]: a doorway, the windows): cut into strips at the holes' sides.
static func _plaster(st: SurfaceTool, a: Vector2, dir: Vector2, edge: float, y0: float, y1: float, holes: Array, nrm: Vector3, col: Color) -> void:
	if y1 - y0 < 0.05:
		return
	var xs: Array[float] = [0.0, edge]
	for hl: Array in holes:
		xs.append(clampf(float(hl[0]), 0.0, edge))
		xs.append(clampf(float(hl[1]), 0.0, edge))
	xs.sort()
	for k in xs.size() - 1:
		var x0 := xs[k]
		var x1 := xs[k + 1]
		if x1 - x0 < 0.02:
			continue
		var cuts: Array = []
		for hl: Array in holes:
			if float(hl[0]) <= x0 + 0.001 and float(hl[1]) >= x1 - 0.001:
				cuts.append([maxf(float(hl[2]), y0), minf(float(hl[3]), y1)])
		cuts.sort_custom(func(p: Array, q: Array) -> bool: return float(p[0]) < float(q[0]))
		var y := y0
		for cut: Array in cuts:
			if float(cut[0]) > y + 0.02:
				_wall_quad(st, a + dir * x0, a + dir * x1, y, float(cut[0]), nrm, col)
			y = maxf(y, float(cut[1]))
		if y1 > y + 0.02:
			_wall_quad(st, a + dir * x0, a + dir * x1, y, y1, nrm, col)


## The four corners of a piece standing with its back on the wall at `at`.
static func _footprint(at: Vector2, dir: Vector2, inward: Vector2, size: Vector3) -> PackedVector2Array:
	var hw := size.x * 0.5
	return PackedVector2Array([at - dir * hw, at + dir * hw, at + dir * hw + inward * size.y, at - dir * hw + inward * size.y])


static func _fits(foot: PackedVector2Array, room: PackedVector2Array, door_mid: Vector2, points: Array[Vector2], ways: Array, placed: Array) -> bool:
	for q in foot:
		if not Geometry2D.is_point_in_polygon(q, room) or q.distance_to(door_mid) < DOOR_CLEAR:
			return false
	for p in points:
		if _to_poly(p, foot) < SPOT_CLEAR:
			return false
	for w: Array in ways:
		var a: Vector2 = w[0]
		var b: Vector2 = w[1]
		var steps := maxi(1, ceili(a.distance_to(b) / 0.25))
		for k in steps + 1:
			if _to_poly(a.lerp(b, float(k) / steps), foot) < WAY_CLEAR:
				return false
	for p: Array in placed:
		if not Geometry2D.intersect_polygons(Geometry2D.offset_polygon(foot, 0.05)[0], p[2]).is_empty():
			return false
	return true


static func _to_poly(p: Vector2, poly: PackedVector2Array) -> float:
	if Geometry2D.is_point_in_polygon(p, poly):
		return 0.0
	var best := INF
	for i in poly.size():
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % poly.size()])))
	return best


## A piece of furniture in its frame (the wall along local x, the room towards +z), as boxes.
static func _piece(st: SurfaceTool, kind: String, f: Transform3D, h: int) -> void:
	var wood := Color(0.36, 0.22, 0.13).lerp(Color(0.5, 0.33, 0.2), float((h / 17) % 5) / 4.0)
	var panel := wood.lightened(0.12)
	var metal := Color(0.78, 0.72, 0.6)
	var black := Color(0.05, 0.05, 0.06)
	match kind:
		"wardrobe":
			_obox(st, f, Vector3(-0.62, 0.0, 0.0), Vector3(0.62, 0.08, 0.6), wood * 0.7)
			_obox(st, f, Vector3(-0.6, 0.08, 0.0), Vector3(0.6, 1.98, 0.58), wood)
			_obox(st, f, Vector3(-0.63, 1.98, 0.0), Vector3(0.63, 2.06, 0.61), wood * 0.85)
			_obox(st, f, Vector3(-0.56, 0.14, 0.58), Vector3(-0.03, 1.92, 0.59), panel)
			_obox(st, f, Vector3(0.03, 0.14, 0.58), Vector3(0.56, 1.92, 0.59), panel)
			# A mirror on one door, the handles, a suitcase on top.
			_obox(st, f, Vector3(0.1, 0.62, 0.59), Vector3(0.48, 1.72, 0.595), Color(0.62, 0.7, 0.76))
			_obox(st, f, Vector3(-0.09, 0.92, 0.59), Vector3(-0.06, 1.16, 0.61), metal)
			_obox(st, f, Vector3(0.06, 0.92, 0.59), Vector3(0.09, 1.16, 0.61), metal)
			_obox(st, f, Vector3(-0.42, 2.06, 0.06), Vector3(0.3, 2.3, 0.5), Color(0.24, 0.27, 0.36))
		"tv":
			_obox(st, f, Vector3(-0.7, 0.0, 0.02), Vector3(0.7, 0.52, 0.46), wood)
			_obox(st, f, Vector3(-0.66, 0.06, 0.46), Vector3(-0.02, 0.24, 0.47), panel)
			_obox(st, f, Vector3(0.02, 0.06, 0.46), Vector3(0.66, 0.24, 0.47), panel)
			_obox(st, f, Vector3(-0.7, 0.52, 0.0), Vector3(0.7, 0.55, 0.47), wood * 0.85)
			# The set on its foot, the receiver by it, a lace cloth under them.
			_obox(st, f, Vector3(-0.5, 0.55, 0.06), Vector3(0.5, 0.56, 0.42), Color(0.92, 0.9, 0.84))
			_obox(st, f, Vector3(-0.14, 0.56, 0.16), Vector3(0.14, 0.59, 0.3), black)
			_obox(st, f, Vector3(-0.03, 0.59, 0.2), Vector3(0.03, 0.66, 0.24), black)
			_obox(st, f, Vector3(-0.52, 0.64, 0.18), Vector3(0.52, 1.18, 0.24), black)
			_obox(st, f, Vector3(-0.49, 0.67, 0.24), Vector3(0.49, 1.15, 0.245), Color(0.1, 0.14, 0.2))
			_obox(st, f, Vector3(0.36, 0.56, 0.26), Vector3(0.64, 0.61, 0.44), Color(0.12, 0.12, 0.14))
		"fridge":
			_obox(st, f, Vector3(-0.35, 0.0, 0.04), Vector3(0.35, 0.03, 0.66), black)
			_obox(st, f, Vector3(-0.37, 0.03, 0.02), Vector3(0.37, 1.76, 0.7), Color(0.9, 0.9, 0.87))
			_obox(st, f, Vector3(-0.37, 1.17, 0.7), Vector3(0.37, 1.19, 0.705), Color(0.55, 0.55, 0.55))
			_obox(st, f, Vector3(0.27, 1.24, 0.7), Vector3(0.31, 1.5, 0.74), Color(0.7, 0.7, 0.7))
			_obox(st, f, Vector3(0.27, 0.72, 0.7), Vector3(0.31, 1.1, 0.74), Color(0.7, 0.7, 0.7))
			# A cloth and a vase on top.
			_obox(st, f, Vector3(-0.3, 1.76, 0.1), Vector3(0.3, 1.765, 0.62), Color(0.86, 0.84, 0.78))
			_obox(st, f, Vector3(-0.06, 1.765, 0.3), Vector3(0.06, 1.95, 0.42), Color(0.2, 0.42, 0.6))
		"bed":
			var sheet := [Color(0.78, 0.74, 0.62), Color(0.5, 0.18, 0.2), Color(0.3, 0.36, 0.5), Color(0.62, 0.5, 0.3)][(h / 23) % 4] as Color
			_obox(st, f, Vector3(-0.83, 0.0, 0.0), Vector3(0.83, 1.12, 0.08), wood)
			_obox(st, f, Vector3(-0.8, 0.9, 0.0), Vector3(0.8, 1.1, 0.1), panel)
			_obox(st, f, Vector3(-0.8, 0.0, 0.08), Vector3(0.8, 0.32, 2.02), wood * 0.8)
			_obox(st, f, Vector3(-0.78, 0.32, 0.08), Vector3(0.78, 0.5, 2.0), Color(0.86, 0.84, 0.8))
			# The blanket over the foot of it, two pillows at the head.
			_obox(st, f, Vector3(-0.8, 0.5, 0.75), Vector3(0.8, 0.55, 2.04), sheet)
			_obox(st, f, Vector3(-0.8, 0.3, 2.03), Vector3(0.8, 0.55, 2.05), sheet * 0.85)
			_obox(st, f, Vector3(-0.7, 0.5, 0.14), Vector3(-0.06, 0.62, 0.5), Color(0.92, 0.9, 0.86))
			_obox(st, f, Vector3(0.06, 0.5, 0.14), Vector3(0.7, 0.62, 0.5), Color(0.92, 0.9, 0.86))
			_obox(st, f, Vector3(-0.8, 0.0, 1.96), Vector3(0.8, 0.42, 2.06), wood)
		"dresser":
			_obox(st, f, Vector3(-0.55, 0.0, 0.0), Vector3(0.55, 0.78, 0.46), wood)
			for k in 3:
				_obox(st, f, Vector3(-0.5, 0.06 + k * 0.24, 0.46), Vector3(0.5, 0.26 + k * 0.24, 0.47), panel)
				_obox(st, f, Vector3(-0.08, 0.15 + k * 0.24, 0.47), Vector3(0.08, 0.18 + k * 0.24, 0.49), metal)
			_obox(st, f, Vector3(-0.42, 0.78, 0.02), Vector3(0.42, 1.7, 0.06), wood * 0.85)
			_obox(st, f, Vector3(-0.38, 0.84, 0.06), Vector3(0.38, 1.64, 0.065), Color(0.62, 0.7, 0.76))
			# Bottles and a box of tissues on top.
			_obox(st, f, Vector3(0.2, 0.78, 0.2), Vector3(0.26, 0.92, 0.26), Color(0.6, 0.2, 0.3))
			_obox(st, f, Vector3(0.3, 0.78, 0.22), Vector3(0.35, 0.88, 0.27), Color(0.2, 0.5, 0.6))
			_obox(st, f, Vector3(-0.4, 0.78, 0.18), Vector3(-0.18, 0.86, 0.32), Color(0.9, 0.9, 0.9))
		_:
			# The cabinet: a cupboard below, shelves of glasses and plates behind a framed front.
			_obox(st, f, Vector3(-0.75, 0.0, 0.0), Vector3(0.75, 0.8, 0.46), wood)
			_obox(st, f, Vector3(-0.7, 0.08, 0.46), Vector3(-0.02, 0.72, 0.47), panel)
			_obox(st, f, Vector3(0.02, 0.08, 0.46), Vector3(0.7, 0.72, 0.47), panel)
			_obox(st, f, Vector3(-0.73, 0.8, 0.02), Vector3(0.73, 1.78, 0.05), panel * 0.9)
			_obox(st, f, Vector3(-0.75, 0.8, 0.02), Vector3(-0.7, 1.84, 0.42), wood)
			_obox(st, f, Vector3(0.7, 0.8, 0.02), Vector3(0.75, 1.84, 0.42), wood)
			_obox(st, f, Vector3(-0.76, 1.78, 0.0), Vector3(0.76, 1.86, 0.44), wood * 0.85)
			_obox(st, f, Vector3(-0.015, 0.8, 0.4), Vector3(0.015, 1.78, 0.42), wood)
			for y: float in [1.12, 1.44]:
				_obox(st, f, Vector3(-0.7, y - 0.02, 0.05), Vector3(0.7, y, 0.4), panel)
			for row: float in [0.8, 1.12, 1.44]:
				for k in 5:
					var x := -0.6 + k * 0.3
					if (k + int(row * 10.0)) % 2 == 0:
						# A plate standing up.
						_obox(st, f, Vector3(x - 0.1, row, 0.08), Vector3(x + 0.1, row + 0.2, 0.1), Color(0.95, 0.94, 0.9))
					else:
						# Tea glasses.
						for g in 2:
							var gx := x - 0.06 + g * 0.1
							_obox(st, f, Vector3(gx - 0.025, row, 0.2), Vector3(gx + 0.025, row + 0.09, 0.25), Color(0.7, 0.78, 0.8))


## A ceiling fan hung from `top`: rod, motor, three blades.
static func _fan(st: SurfaceTool, top: Vector3, yaw: float) -> void:
	var f := Transform3D(Basis(Vector3.UP, yaw), top)
	var white := Color(0.88, 0.86, 0.8)
	_obox(st, f, Vector3(-0.02, -0.42, -0.02), Vector3(0.02, 0.0, 0.02), white)
	_obox(st, f, Vector3(-0.1, -0.55, -0.1), Vector3(0.1, -0.42, 0.1), white)
	for k in 3:
		var b := Transform3D(Basis(Vector3.UP, yaw + k * TAU / 3.0), top)
		_obox(st, b, Vector3(0.08, -0.51, -0.065), Vector3(0.72, -0.49, 0.065), Color(0.62, 0.5, 0.36))


## The carpet over `corners` (counter-clockwise or not), just above the tiles.
static func _rug(st: SurfaceTool, corners: PackedVector2Array) -> void:
	var u0 := float(ATLAS_PLAIN) / (ATLAS_PLAIN + RUG_W)
	var uvs := [Vector2(u0, 0), Vector2(u0, 1), Vector2(1, 1), Vector2(1, 0)]
	var lift := FLOOR_Y + 0.012
	var order := [0, 1, 2, 0, 2, 3] if not Geometry2D.is_polygon_clockwise(corners) else [0, 2, 1, 0, 3, 2]
	for i: int in order:
		st.set_normal(Vector3.UP)
		st.set_color(Color.WHITE)
		st.set_uv(uvs[i])
		st.add_vertex(Vector3(corners[i].x, lift, corners[i].y))


## A wall's painted band from p0 to p1 between y0 and y1, facing `nrm` (into the room).
static func _wall_quad(st: SurfaceTool, p0: Vector2, p1: Vector2, y0: float, y1: float, nrm: Vector3, col: Color) -> void:
	var v := [Vector3(p0.x, y0, p0.y), Vector3(p1.x, y0, p1.y), Vector3(p1.x, y1, p1.y), Vector3(p0.x, y1, p0.y)]
	# Seen from the room: wound so its front faces `nrm`.
	var e1: Vector3 = v[1] - v[0]
	var e2: Vector3 = v[2] - v[0]
	var order := [0, 1, 2, 0, 2, 3] if e1.cross(e2).dot(nrm) < 0.0 else [0, 2, 1, 0, 3, 2]
	for i: int in order:
		st.set_normal(nrm)
		st.set_color(col)
		st.set_uv(Vector2(0.5 * ATLAS_PLAIN / float(ATLAS_PLAIN + RUG_W), 0.5))
		st.add_vertex(v[i])


## A box from `lo` to `hi` in frame `f`, its sides shaded a little (no bottom), on the atlas' plain.
static func _obox(st: SurfaceTool, f: Transform3D, lo: Vector3, hi: Vector3, col: Color) -> void:
	var faces := [
		[Vector3.UP, [Vector3(lo.x, hi.y, lo.z), Vector3(hi.x, hi.y, lo.z), Vector3(hi.x, hi.y, hi.z), Vector3(lo.x, hi.y, hi.z)]],
		[Vector3.BACK, [Vector3(lo.x, lo.y, hi.z), Vector3(lo.x, hi.y, hi.z), Vector3(hi.x, hi.y, hi.z), Vector3(hi.x, lo.y, hi.z)]],
		[Vector3.FORWARD, [Vector3(hi.x, lo.y, lo.z), Vector3(hi.x, hi.y, lo.z), Vector3(lo.x, hi.y, lo.z), Vector3(lo.x, lo.y, lo.z)]],
		[Vector3.RIGHT, [Vector3(hi.x, lo.y, hi.z), Vector3(hi.x, hi.y, hi.z), Vector3(hi.x, hi.y, lo.z), Vector3(hi.x, lo.y, lo.z)]],
		[Vector3.LEFT, [Vector3(lo.x, lo.y, lo.z), Vector3(lo.x, hi.y, lo.z), Vector3(lo.x, hi.y, hi.z), Vector3(lo.x, lo.y, hi.z)]],
	]
	var uv := Vector2(0.5 * ATLAS_PLAIN / float(ATLAS_PLAIN + RUG_W), 0.5)
	for fc: Array in faces:
		var nrm: Vector3 = f.basis * (fc[0] as Vector3)
		var v: Array = fc[1]
		var shade := 1.0 if fc[0] == Vector3.UP else (0.88 if fc[0] == Vector3.BACK else 0.76)
		for idx: int in [0, 1, 2, 0, 2, 3]:
			st.set_normal(nrm)
			st.set_color(Color(col.r * shade, col.g * shade, col.b * shade))
			st.set_uv(uv)
			st.add_vertex(f * (v[idx] as Vector3))


## After all the houses (server and clients the same): drops a piece that any house's places, loot
## or ways in run through, a player's width round it (an outline over its neighbour's put one
## house's wardrobe on the next one's way in), and makes the rest solid where the fighting is.
static func settle(map: CityMap) -> void:
	if not map.has_meta("baghdad_home"):
		return
	var s := _state(map)
	# Every place and every point along the ways in, by 4 m cell.
	var grid := {}
	for hs: Dictionary in map.house_spots:
		var chain: Array[Vector3] = []
		for v: Vector3 in hs.get("via", []):
			chain.append(v)
		chain.append(hs["to"])
		var pts: Array[Vector3] = []
		for k in chain.size():
			pts.append(chain[k])
			if k > 0:
				var steps := maxi(1, ceili(Vector2(chain[k - 1].x, chain[k - 1].z).distance_to(Vector2(chain[k].x, chain[k].z)) / 0.25))
				for t in steps:
					pts.append(chain[k - 1].lerp(chain[k], float(t) / steps))
		# The loot, and the straight walk to each from the place it is reached from (a bot goes
		# for a pickup in a line: a television beside that line pinned them).
		var to: Vector3 = hs["to"]
		for l: Vector3 in hs.get("loot", PackedVector3Array()):
			pts.append(l)
			var steps := maxi(1, ceili(Vector2(to.x, to.z).distance_to(Vector2(l.x, l.z)) / 0.25))
			for t in steps:
				pts.append(to.lerp(l, float(t) / steps))
		for q in pts:
			var gk := Vector2i(floori(q.x / 4.0), floori(q.z / 4.0))
			var cell: PackedVector3Array = grid.get(gk, PackedVector3Array())
			cell.append(q)
			grid[gk] = cell
	var kept: Array = []
	var dropped := 0
	for p: Array in s.get("pending", []):
		var foot: PackedVector2Array = p[2]
		var c := (foot[0] + foot[2]) * 0.5
		var gk := Vector2i(floori(c.x / 4.0), floori(c.y / 4.0))
		var clear := true
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				for q: Vector3 in grid.get(gk + Vector2i(dx, dy), PackedVector3Array()):
					# (Only the places on its own floor: the way along the room below an upstairs
					# bed is no matter.)
					if absf(q.y - 0.1 - (p[1] as Transform3D).origin.y) < 1.4 and _to_poly(Vector2(q.x, q.z), foot) < WAY_CLEAR:
						clear = false
						break
				if not clear:
					break
			if not clear:
				break
		# (And none with a corner outside every building: two outlines overlapping can leave a
		# room with a wall missing, the piece then standing in a lane.)
		for q: Vector2 in foot:
			if clear and not map._in_building(q):
				clear = false
		if not clear:
			dropped += 1
			continue
		kept.append(p)
		if not bool(p[4]):
			continue
		var body: StaticBody3D = s["body"]
		if body == null:
			body = StaticBody3D.new()
			body.name = "BaghdadHomes"
			map.add_child(body)
			s["body"] = body
		var size: Vector3 = PIECES[p[0]]
		var tall: float = SOLID_H.get(p[0], size.z)
		var frame: Transform3D = p[1]
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(size.x, tall, size.y)
		col.shape = box
		col.transform = Transform3D(frame.basis, frame.origin + frame.basis.z * size.y * 0.5 + Vector3.UP * tall * 0.5)
		body.add_child(col)
		map.carry_shape(col, int(p[6]) if p.size() > 6 else -1)
		s["solids"] = int(s["solids"]) + 1
	s["pending"] = kept
	s["dropped"] = dropped
	s["pieces"] = kept.size()


## Draws every square's furniture (clients), once the houses are built.
static func finish(map: CityMap) -> void:
	if not map.has_meta("baghdad_home"):
		return
	var s := _state(map)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://scenes/maps/furniture.gdshader")
	mat.set_shader_parameter("weave", _atlas())
	var floor_mat := ShaderMaterial.new()
	floor_mat.shader = load("res://scenes/maps/baghdadi_floor.gdshader")
	floor_mat.set_shader_parameter("tiles", _tiles())
	var cells: Dictionary = s["cells"]
	for p: Array in s.get("pending", []):
		if cells.has(p[5]):
			var st: SurfaceTool = (cells[p[5]] as Array)[0]
			st.set_custom(0, Color(float(int(p[6]) + 1) if p.size() > 6 else 0.0, 0.0, 0.0, 0.0))
			_piece(st, String(p[0]), p[1], int(p[3]))
	for key: Vector2i in cells:
		var pair: Array = cells[key]
		var main: SurfaceTool = pair[0]
		var fl: SurfaceTool = pair[1]
		main.set_material(mat)
		fl.set_material(floor_mat)
		# (Packed, as the facades: 2.7 million vertices of cushions, beds and shelves were 94 MB.)
		var mesh := main.commit(null, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
		mesh = fl.commit(mesh)
		var mi := MeshInstance3D.new()
		mi.name = "BaghdadHome_%d_%d" % [key.x, key.y]
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = REACH
		map.add_child(mi)
	s["meshes"] = cells.size()
	cells.clear()


## The plain white column and the carpet: a red field with a navy border of ivory ticks, a
## medallion in the middle and its quarters in the corners (our own drawing, in the Persian manner
## of the carpets on Baghdad's floors).
static func _atlas() -> ImageTexture:
	var img := Image.create(ATLAS_PLAIN + RUG_W, RUG_H, false, Image.FORMAT_RGBA8)
	var red := Color(0.58, 0.1, 0.1)
	var navy := Color(0.1, 0.12, 0.28)
	var ivory := Color(0.88, 0.82, 0.68)
	var gold := Color(0.78, 0.56, 0.22)
	for y in RUG_H:
		for x in ATLAS_PLAIN:
			img.set_pixel(x, y, Color.WHITE)
		for x in RUG_W:
			var bx := mini(x, RUG_W - 1 - x)
			var by := mini(y, RUG_H - 1 - y)
			var b := mini(bx, by)
			var col := red
			if b < 3:
				col = navy
			elif b < 14:
				col = navy
				# Ivory ticks round the border.
				var along := y if bx < by else x
				if b > 5 and b < 11 and (along / 5) % 2 == 0:
					col = ivory if (along / 10) % 2 == 0 else gold
			elif b < 16:
				col = ivory
			else:
				var dx := absf(float(x) - RUG_W * 0.5)
				var dy := absf(float(y) - RUG_H * 0.5)
				var d := dx / 34.0 + dy / 54.0
				var cx := minf(float(x - 16), float(RUG_W - 17 - x))
				var cy := minf(float(y - 16), float(RUG_H - 17 - y))
				var corner := cx / 26.0 + cy / 34.0
				if d < 1.0:
					col = navy if d > 0.82 else (ivory if d > 0.7 else (gold if d < 0.25 else red.darkened(0.15)))
				elif corner < 1.0:
					col = navy if corner > 0.7 else ivory.darkened(0.1)
				elif (x + y) % 12 == 0 or (x - y + 200) % 12 == 0:
					col = red.darkened(0.25)
			var j := float(hash(Vector2i(x, y)) % 100) / 100.0 * 0.07
			img.set_pixel(ATLAS_PLAIN + x, y, Color(col.r * (1.0 - j), col.g * (1.0 - j), col.b * (1.0 - j)))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## One repeat of the cement tiles: four 20 cm tiles whose quarter circles meet in a ring at their
## shared corner, grey-blue ring and terracotta round a cream ground, thin grout lines.
static func _tiles() -> ImageTexture:
	var w := 64
	var img := Image.create(w, w, false, Image.FORMAT_RGBA8)
	var cream := Color(0.72, 0.68, 0.6)
	var terra := Color(0.5, 0.32, 0.24)
	var blue := Color(0.4, 0.44, 0.48)
	var grout := Color(0.5, 0.47, 0.42)
	for y in w:
		for x in w:
			var tx := x % 32
			var ty := y % 32
			var col := cream
			if tx == 0 or ty == 0:
				col = grout
			else:
				# Distance to the repeat's middle (the shared corner of the four) and its corners.
				var d := Vector2(x, y).distance_to(Vector2(32, 32))
				var dc := minf(minf(Vector2(x, y).length(), Vector2(64 - x, y).length()), minf(Vector2(x, 64 - y).length(), Vector2(64 - x, 64 - y).length()))
				if d < 9.0:
					col = terra
				elif d < 13.0:
					col = blue
				elif d < 15.0:
					col = cream.darkened(0.1)
				elif dc < 6.0:
					col = cream.darkened(0.12)
				elif absf(float(tx) - float(ty)) < 1.2 or absf(float(tx) + float(ty) - 32.0) < 1.2:
					col = cream.darkened(0.06)
			var j := float(hash(Vector2i(x, y)) % 100) / 100.0 * 0.05
			img.set_pixel(x, y, Color(col.r * (1.0 - j), col.g * (1.0 - j), col.b * (1.0 - j)))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Baghdad's roofs, where the city lives in summer: washing on a line between two poles, the air
## cooler (the box of wet straw pads a fan blows through, on nearly every house), and here and there
## a bed to sleep out on. On the roofs the tanks and dishes (city_map._roof_props) already stand
## on; clear of them, of the stairs' heads and openings, and of the bots' roof places and ways.
## The coolers are solid (server and clients the same); the rest is not (a line of washing hides a
## body, it stops nothing). One mesh per CHUNK cell, no shadows.
const ROOF_FAR := [200.0, 260.0, 340.0, 420.0]
const LINE_H := 1.8
const COOLER := Vector3(0.86, 0.72, 1.05)
const CLOTHES := [Color(0.82, 0.8, 0.74), Color(0.62, 0.16, 0.18), Color(0.2, 0.3, 0.52), Color(0.86, 0.66, 0.2),
	Color(0.3, 0.46, 0.3), Color(0.9, 0.9, 0.88), Color(0.46, 0.3, 0.5), Color(0.18, 0.18, 0.2), Color(0.7, 0.42, 0.34)]

static func roofs(map: CityMap) -> void:
	var area := Rect2(map._play_centre - map.play_half(), map.play_half() * 2.0).grow(CityMap.ROOF_PROPS_REACH)
	# What is already up there, and what must stay clear, by 4 m cell.
	var busy := {}
	var mark := func(p: Vector2, r: float) -> void:
		var k := Vector2i(floori(p.x / 4.0), floori(p.y / 4.0))
		var cell: Array = busy.get(k, [])
		cell.append([p, r])
		busy[k] = cell
	for t: Array in map.roof_tanks:
		mark.call(Vector2((t[0] as Vector3).x, (t[0] as Vector3).z), float(t[1]) + 0.5)
	for sr: Array in map.stair_rooms:
		mark.call(Vector2((sr[0] as Vector3).x, (sr[0] as Vector3).z), 2.4)
	var holes: Array = []
	for rs: Dictionary in map.roof_stairs:
		mark.call((rs["start"] as Vector2) + (rs["dir"] as Vector2) * float(rs["run"]), 2.0)
		if rs.has("hole"):
			holes.append(rs["hole"])
	for hs: Dictionary in map.house_spots:
		if not hs.get("roof", false):
			continue
		var chain: Array = [hs["to"]] + Array(hs["via"])
		for k in chain.size():
			var q: Vector3 = chain[k]
			if q.y > 1.0:
				mark.call(Vector2(q.x, q.z), 1.0)
				if k > 0 and (chain[k - 1] as Vector3).y > 1.0:
					var q0: Vector3 = chain[k - 1]
					var steps := ceili(Vector2(q0.x, q0.z).distance_to(Vector2(q.x, q.z)) / 0.5)
					for t in steps:
						var m := q0.lerp(q, float(t) / maxi(steps, 1))
						mark.call(Vector2(m.x, m.z), 0.8)
	var clear := func(p: Vector2, r: float) -> bool:
		var k := Vector2i(floori(p.x / 4.0), floori(p.y / 4.0))
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				for e: Array in busy.get(k + Vector2i(dx, dy), []):
					if (e[0] as Vector2).distance_to(p) < float(e[1]) + r:
						return false
		for hole: PackedVector2Array in holes:
			if Geometry2D.is_point_in_polygon(p, hole) or _to_poly(p, hole) < r + 0.4:
				return false
		return true
	var tools := {}
	var solids: Array = []
	var counts := {"lines": 0, "clothes": 0, "coolers": 0, "beds": 0}
	for b: Dictionary in map.data["buildings"]:
		if String(b["kind"]) not in ["house", "commercial"] or b.get("tiled", false):
			continue
		var h: float = b["height"]
		if h < 4.0:
			continue
		var poly := CityMap._poly(b["poly"])
		if poly.size() < 3:
			continue
		var c := CityMap._centroid(poly)
		if not area.has_point(c) or map._under_another(c, b):
			continue
		var foot := absf(CityMap._area(poly))
		if foot < 24.0:
			continue
		var hh := posmod(hash(Vector2i(roundi(c.x * 11.0), roundi(c.y * 11.0))), 100000)
		var cell := Vector2i(floori(c.x / CityMap.CHUNK), floori(c.y / CityMap.CHUNK))
		var st: SurfaceTool = null
		if not map.server_only:
			if not tools.has(cell):
				var t := SurfaceTool.new()
				t.begin(Mesh.PRIMITIVE_TRIANGLES)
				t.set_custom_format(0, SurfaceTool.CUSTOM_R_FLOAT)
				tools[cell] = t
			st = tools[cell]
			# (Its building's number for the shelling: what is on its roof comes down with it.)
			st.set_custom(0, Color(float(map.fall_of(b) + 1), 0.0, 0.0, 0.0))
		var n := poly.size()
		var order: Array = range(n)
		order.sort_custom(func(x: int, y: int) -> bool: return poly[x].distance_to(poly[(x + 1) % n]) > poly[y].distance_to(poly[(y + 1) % n]))
		# The washing: along one of the longest walls, a stride in from it.
		var line_wall := -1
		if hh % 3 != 0:
			for w: int in order.slice(0, 2):
				var a := poly[w]
				var bb := poly[(w + 1) % n]
				var edge := a.distance_to(bb)
				var dir := (bb - a) / edge
				var inward := Vector2(-dir.y, dir.x)
				if not Geometry2D.is_point_in_polygon((a + bb) * 0.5 + inward * 0.1, poly):
					inward = -inward
				var span := minf(edge - 1.4, 5.5)
				if span < 2.2:
					continue
				var mid := (a + bb) * 0.5 + inward * (1.0 + 0.5 * float(hh % 3) / 2.0)
				var p0 := mid - dir * span * 0.5
				var p1 := mid + dir * span * 0.5
				var ok: bool = map._well_inside(p0, poly, 0.4) and map._well_inside(p1, poly, 0.4) and not map._under_another(mid, b)
				var k2 := 0.0
				while ok and k2 <= 1.0:
					ok = clear.call(p0.lerp(p1, k2), 0.3)
					k2 += 0.125
				if not ok:
					continue
				line_wall = w
				counts["lines"] += 1
				for k3 in 9:
					mark.call(p0.lerp(p1, k3 / 8.0), 0.35)
				if st:
					counts["clothes"] += _washing(st, p0, p1, h, hh)
				break
		# The cooler: against a wall (it blows in through a duct), most houses.
		if hh % 5 != 0:
			for w: int in order.slice(0, 4):
				if w == line_wall:
					continue
				var a := poly[w]
				var bb := poly[(w + 1) % n]
				var edge := a.distance_to(bb)
				if edge < 2.0:
					continue
				var dir := (bb - a) / edge
				var inward := Vector2(-dir.y, dir.x)
				if not Geometry2D.is_point_in_polygon((a + bb) * 0.5 + inward * 0.1, poly):
					inward = -inward
				var at := a + dir * edge * (0.25 + 0.5 * float(hh % 7) / 7.0) + inward * (0.32 + COOLER.y * 0.5)
				if not map._well_inside(at, poly, 0.3) or map._under_another(at, b) or not clear.call(at, 1.2):
					continue
				var x := Vector2(inward.y, -inward.x)
				var f := Transform3D(Basis(Vector3(x.x, 0, x.y), Vector3.UP, Vector3(inward.x, 0, inward.y)), Vector3(at.x, h, at.y))
				solids.append([f, map.fall_of(b)])
				mark.call(at, 0.9)
				counts["coolers"] += 1
				if st:
					_cooler(st, f, hh)
				break
		# A bed to sleep out on (a metal frame and a thin mattress), now and then.
		if hh % 7 == 3 and foot >= 50.0:
			for k in 6:
				var ang := float(posmod(hh * 3 + k * 97, 360)) * PI / 180.0
				var at := c + Vector2.from_angle(ang) * sqrt(foot) * 0.22 * float(k % 3)
				var dir := Vector2.from_angle(ang + PI * 0.5)
				if not map._well_inside(at, poly, 1.3) or map._under_another(at, b) or not clear.call(at, 1.2):
					continue
				mark.call(at, 1.1)
				counts["beds"] += 1
				if st:
					_roof_bed(st, at, dir, h, hh)
				break
	if not solids.is_empty():
		var body := StaticBody3D.new()
		body.name = "BaghdadRoofs"
		body.set_meta("surface", 1)
		map.add_child(body)
		for sf: Array in solids:
			var f: Transform3D = sf[0]
			var col := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(COOLER.x, COOLER.z, COOLER.y)
			col.shape = box
			col.transform = Transform3D(f.basis, f.origin + Vector3.UP * COOLER.z * 0.5)
			body.add_child(col)
			map.carry_shape(col, int(sf[1]))
	counts["meshes"] = tools.size()
	map.set_meta("baghdad_roofs", counts)
	if tools.is_empty():
		return
	# (Drawn as the StandardMaterial3D it was, roughness 0.85, both sides; brought down with its
	# building: roof_props.gdshader.)
	var m := ShaderMaterial.new()
	m.shader = load("res://scenes/maps/roof_props.gdshader")
	m.set_shader_parameter("roughness", 0.85)
	var settings: Node = map.get_tree().root.get_node_or_null("Settings") if map.is_inside_tree() else null
	var level := clampi(int(settings.graphics) if settings else 1, 0, 3)
	for cell: Vector2i in tools:
		var mesh: ArrayMesh = (tools[cell] as SurfaceTool).commit(null, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
		if mesh.get_surface_count() == 0:
			continue
		mesh.surface_set_material(0, m)
		var mi := MeshInstance3D.new()
		mi.name = "BaghdadRoof_%d_%d" % [cell.x, cell.y]
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = ROOF_FAR[level]
		mi.visibility_range_end_margin = 10.0
		map.add_child(mi)


## The air cooler: a pale metal box, louvred pads on three sides, the fan's round top, a duct off its back
## down into the roof.
static func _cooler(st: SurfaceTool, f: Transform3D, hh: int) -> void:
	var body := [Color(0.46, 0.46, 0.44), Color(0.4, 0.43, 0.42), Color(0.5, 0.46, 0.38)][hh % 3] as Color
	var hx := COOLER.x * 0.5
	var hz := COOLER.y * 0.5
	_obox(st, f, Vector3(-hx, 0.0, -hz), Vector3(hx, 0.1, hz), body * 0.6)
	_obox(st, f, Vector3(-hx, 0.1, -hz), Vector3(hx, COOLER.z, hz), body)
	for k in 5:
		var y := 0.22 + k * 0.16
		_obox(st, f, Vector3(-hx + 0.06, y, hz), Vector3(hx - 0.06, y + 0.07, hz + 0.015), body * 0.55)
		_obox(st, f, Vector3(hx, y, -hz + 0.06), Vector3(hx + 0.015, y + 0.07, hz - 0.06), body * 0.55)
		_obox(st, f, Vector3(-hx - 0.015, y, -hz + 0.06), Vector3(-hx, y + 0.07, hz - 0.06), body * 0.55)
	_obox(st, f, Vector3(-0.28, COOLER.z, -0.2), Vector3(0.28, COOLER.z + 0.06, 0.24), body * 0.8)
	_obox(st, f, Vector3(-0.2, 0.3, -hz - 0.32), Vector3(0.2, 0.62, -hz), Color(0.55, 0.56, 0.56))


## A line between two poles, and the washing pegged on it (shirts, a dishdasha, sheets): returns
## how many.
static func _washing(st: SurfaceTool, p0: Vector2, p1: Vector2, y: float, hh: int) -> int:
	var dir := (p1 - p0).normalized()
	var side := Vector2(-dir.y, dir.x)
	var pole := Color(0.36, 0.36, 0.38)
	for p: Vector2 in [p0, p1]:
		_obox(st, Transform3D(Basis(Vector3(dir.x, 0, dir.y), Vector3.UP, Vector3(side.x, 0, side.y)), Vector3(p.x, y, p.y)), Vector3(-0.025, 0.0, -0.025), Vector3(0.025, LINE_H + 0.1, 0.025), pole)
	var along := Basis(Vector3(dir.x, 0, dir.y), Vector3.UP, Vector3(side.x, 0, side.y))
	var len := p0.distance_to(p1)
	var mid := (p0 + p1) * 0.5
	_obox(st, Transform3D(along, Vector3(mid.x, y, mid.y)), Vector3(-len * 0.5, LINE_H - 0.008, -0.006), Vector3(len * 0.5, LINE_H + 0.008, 0.006), Color(0.8, 0.8, 0.78))
	var t := 0.15
	var k := 0
	var count := 0
	while t < len - 0.15:
		var u := posmod(hh / 3 + k * 37, 100) / 100.0
		var w := 0.3 + 0.45 * u
		if t + w > len - 0.1:
			break
		var drop := 0.45 + 0.6 * float(posmod(hh + k * 13, 10)) / 10.0
		if posmod(hh + k, 6) == 0:
			drop = 1.1
		var col: Color = CLOTHES[posmod(hh / 7 + k * 5, CLOTHES.size())]
		var a := p0 + dir * t
		var b := p0 + dir * (t + w)
		# (The line sags a little in the middle.)
		var sag_a := 0.08 * sin(PI * t / len)
		var sag_b := 0.08 * sin(PI * (t + w) / len)
		var top_a := y + LINE_H - sag_a
		var top_b := y + LINE_H - sag_b
		var nrm := Vector3(side.x, 0, side.y)
		var quad := [Vector3(a.x, top_a, a.y), Vector3(b.x, top_b, b.y), Vector3(b.x, top_b - drop, b.y), Vector3(a.x, top_a - drop, a.y)]
		for idx: int in [0, 1, 2, 0, 2, 3]:
			st.set_normal(nrm)
			st.set_color(col)
			st.add_vertex(quad[idx])
		t += w + 0.08 + 0.12 * u
		k += 1
		count += 1
	return count


## A bed out on the roof: a metal frame on four legs, a thin mattress, a pillow.
static func _roof_bed(st: SurfaceTool, at: Vector2, dir: Vector2, y: float, hh: int) -> void:
	var side := Vector2(-dir.y, dir.x)
	var f := Transform3D(Basis(Vector3(dir.x, 0, dir.y), Vector3.UP, Vector3(side.x, 0, side.y)), Vector3(at.x, y, at.y))
	var metal := Color(0.24, 0.3, 0.34)
	for sx: float in [-0.95, 0.95]:
		for sz: float in [-0.42, 0.42]:
			_obox(st, f, Vector3(sx - 0.02, 0.0, sz - 0.02), Vector3(sx + 0.02, 0.45, sz + 0.02), metal)
	_obox(st, f, Vector3(-0.97, 0.38, -0.44), Vector3(0.97, 0.42, 0.44), metal)
	_obox(st, f, Vector3(-0.94, 0.42, -0.4), Vector3(0.94, 0.5, 0.4), [Color(0.8, 0.76, 0.66), Color(0.56, 0.24, 0.24), Color(0.36, 0.44, 0.56)][hh % 3] as Color)
	_obox(st, f, Vector3(0.62, 0.5, -0.3), Vector3(0.88, 0.58, 0.3), Color(0.9, 0.88, 0.84))
