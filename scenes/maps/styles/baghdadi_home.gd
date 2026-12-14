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
}

const FABRICS := [Color(0.3, 0.05, 0.06), Color(0.1, 0.2, 0.14), Color(0.1, 0.13, 0.26), Color(0.42, 0.28, 0.08), Color(0.26, 0.08, 0.14)]
const PAINTS := [Color(0.22, 0.31, 0.27), Color(0.2, 0.26, 0.33), Color(0.37, 0.34, 0.26), Color(0.26, 0.32, 0.31), Color(0.35, 0.26, 0.23)]
const FLOORS := [Color(0.8, 0.78, 0.74), Color(0.72, 0.74, 0.76), Color(0.82, 0.76, 0.68), Color(0.7, 0.7, 0.68)]


static func _state(map: Node) -> Dictionary:
	if not map.has_meta("baghdad_home"):
		map.set_meta("baghdad_home", {"cells": {}, "pieces": 0, "houses": 0, "solids": 0, "cushions": 0, "rugs": 0, "fans": 0, "body": null})
	return map.get_meta("baghdad_home")


## Furnishes one open house (from CityMap._extrude_open, after its places were added: `spots` are
## this house's). `client`: draw it (the server only gets the solids).
static func furnish(map: CityMap, client: bool, poly: PackedVector2Array, door: int, stair: Dictionary, ceil_y: float, spots: Array) -> void:
	if absf(CityMap._area(poly)) > CityMap.ENTER_LARGEST:
		return
	var inner := Geometry2D.offset_polygon(poly, -0.05)
	if inner.size() != 1:
		return
	var room: PackedVector2Array = inner[0]
	var s := _state(map)
	var h := hash(Vector2i(roundi(poly[0].x * 10.0), roundi(poly[0].y * 10.0)))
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
				if _fits(foot, room, door_mid, points, ways, placed):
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
		pending.append([p[0], p[1], p[2], h, not spots.is_empty(), Vector2i(floori(CityMap._centroid(poly).x / CELL), floori(CityMap._centroid(poly).y / CELL))])
	s["pending"] = pending
	if not client:
		return
	var c := CityMap._centroid(poly)
	var key := Vector2i(floori(c.x / CELL), floori(c.y / CELL))
	var cells: Dictionary = s["cells"]
	if not cells.has(key):
		var main := SurfaceTool.new()
		main.begin(Mesh.PRIMITIVE_TRIANGLES)
		var fl := SurfaceTool.new()
		fl.begin(Mesh.PRIMITIVE_TRIANGLES)
		cells[key] = [main, fl]
	var st: SurfaceTool = (cells[key] as Array)[0]
	var floor_st: SurfaceTool = (cells[key] as Array)[1]
	# The tiles, over the whole room.
	var tint: Color = FLOORS[(h / 5) % FLOORS.size()]
	var tri := Geometry2D.triangulate_polygon(room)
	for k in range(0, tri.size(), 3):
		var t0: Vector2 = room[tri[k]]
		var t1: Vector2 = room[tri[k + 1]]
		var t2: Vector2 = room[tri[k + 2]]
		# Wound to face up (whichever way the outline runs).
		var up := Vector3(t1.x - t0.x, 0, t1.y - t0.y).cross(Vector3(t2.x - t0.x, 0, t2.y - t0.y)).y > 0.0
		for q: Vector2 in ([t0, t2, t1] if up else [t0, t1, t2]):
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
		var chain: Array[Vector2] = []
		for v: Vector3 in hs.get("via", []):
			if v.y < 1.0:
				chain.append(Vector2(v.x, v.z))
		var to: Vector3 = hs["to"]
		if to.y < 1.0:
			chain.append(Vector2(to.x, to.z))
		var pts: Array[Vector2] = []
		for k in chain.size():
			pts.append(chain[k])
			if k > 0:
				var steps := maxi(1, ceili(chain[k - 1].distance_to(chain[k]) / 0.25))
				for t in steps:
					pts.append(chain[k - 1].lerp(chain[k], float(t) / steps))
		for l: Vector3 in hs.get("loot", PackedVector3Array()):
			pts.append(Vector2(l.x, l.z))
		for q in pts:
			var gk := Vector2i(floori(q.x / 4.0), floori(q.y / 4.0))
			var cell: PackedVector2Array = grid.get(gk, PackedVector2Array())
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
				for q: Vector2 in grid.get(gk + Vector2i(dx, dy), PackedVector2Array()):
					if _to_poly(q, foot) < WAY_CLEAR:
						clear = false
						break
				if not clear:
					break
			if not clear:
				break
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
		var frame: Transform3D = p[1]
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(size.x, size.z, size.y)
		col.shape = box
		col.transform = Transform3D(frame.basis, frame.origin + frame.basis.z * size.y * 0.5 + Vector3.UP * size.z * 0.5)
		body.add_child(col)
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
			_piece((cells[p[5]] as Array)[0], String(p[0]), p[1], int(p[3]))
	for key: Vector2i in cells:
		var pair: Array = cells[key]
		var main: SurfaceTool = pair[0]
		var fl: SurfaceTool = pair[1]
		main.set_material(mat)
		fl.set_material(floor_mat)
		var mesh := main.commit()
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
