extends RefCounted
## Riyadh grown past its real district (the owner, Dec 12: "the cities big, not small"): the
## generated land round Al-Dirah (data/maps_grow/riyadh.json, made by tools/maps/riyadh_grow.py)
## added to the real map when it is loaded, so everything that builds a district (houses, doors,
## rooms, sidewalks, props, the skyline kept off it) builds the new streets and blocks as well.
## The fighting area stays where the real map had it ("focus").

const GROW := "res://data/maps_grow/%s.json"


## Adds the generated streets and buildings to `data` (a district's map, as load_data read it), the
## new size and the fighting area's middle; the real streets the new ones cross get their corner
## there. Nothing when the district has no grown file.
static func grow(city_name: String, data: Dictionary) -> void:
	var f := FileAccess.open(GROW % city_name, FileAccess.READ)
	if f == null:
		return
	var g: Variant = JSON.parse_string(f.get_as_text())
	if not g is Dictionary or data.is_empty():
		return
	var streets: Array = data["streets"]
	var corners: Dictionary = g.get("street_corners", {})
	for k: String in corners:
		var i := int(k)
		if i >= 0 and i < streets.size():
			(streets[i] as Dictionary)["pts"] = corners[k]
	streets.append_array(g["streets"])
	(data["buildings"] as Array).append_array(g["buildings"])
	data["size"] = g["size"]
	data["focus"] = g["focus"]
	data["grown"] = true


## The wall finish of a grown building ("look" in its entry): modern Riyadh's cream plaster on the
## villas, white plaster, and the limestone cladding of its blocks and shop rows (sets already in
## assets/textures, so nothing new on the phone). "mud" or an unknown look keeps `mat`, the
## district's own Najdi mud plaster.
static func look(name: String, mat: Material) -> Material:
	match name:
		"cream":
			return MapKit.building("grey_plaster_03", 2.0, "1k", Color(0.98, 0.9, 0.76))
		"white":
			return MapKit.building("white_rough_plaster", 1.8, "1k", Color(1.0, 0.95, 0.86))
		"stone":
			return MapKit.building("large_sandstone_blocks_01", 1.6, "1k", Color(1.0, 0.93, 0.8))
	return mat


## What a grown roof and wall carry in modern Riyadh: water tanks on steel stands (white with a blue
## lid, or squat blue fibreglass), a satellite dish (every one turned south-west, at the
## satellites), and window air conditioners on the upper floors' walls (props_riyadh.py's models).
## Only on the grown buildings (they stand outside the fighting area: seen, never reached, so drawn
## as instances with no collision), on clients. Returns the counts (the map keeps them in `props`).
const DISH_FACING := 0.75 * PI  # (Godot's +Z turned to the south-west: the dish looks at the sky there.)
## How far each is drawn (m).
const TANKS_FAR := 300.0
const DISHES_FAR := 200.0
const ACS_FAR := 140.0
const WALLS_FAR := 200.0


static func dress(map: Node3D) -> Dictionary:
	var tanks: Array[Transform3D] = []
	var blue_tanks: Array[Transform3D] = []
	var dishes: Array[Transform3D] = []
	var acs: Array[Transform3D] = []
	var walls: Array[Transform3D] = []
	var gates: Array[Transform3D] = []
	# (Only as far out as they are drawn from the fighting area's edge: nobody goes past it.)
	var play := Rect2(map._play_centre - map.play_half(), map.play_half() * 2.0)
	for b: Dictionary in map.data["buildings"]:
		if not b.has("look") or String(b["kind"]) not in ["house", "commercial"]:
			continue
		var first: Array = (b["poly"] as Array)[0]
		var off := _distance(play, Vector2(first[0], first[1]))
		if off > TANKS_FAR + 20.0:
			continue
		var poly: PackedVector2Array = map._poly(b["poly"])
		if poly.size() < 3:
			continue
		# A building in or at the fighting area keeps its roof and ground clear: these have no
		# collision (and are not built on the server), so nothing stands where bots and players walk.
		var fought := false
		for q in poly:
			fought = fought or play.grow(PLAY_CLEAR).has_point(q)
		var h := float(b.get("height", 3.5))
		var levels := maxi(int(b.get("levels", 1)), 1)
		var c := Vector2.ZERO
		for q in poly:
			c += q
		c /= poly.size()
		var hh := posmod(hash(Vector2i(roundi(c.x * 7.0), roundi(c.y * 7.0))), 1000000)
		var foot := absf(_area(poly))
		var old := String(b["look"]) == "mud"
		# Roofs: one tank on a small one, up to three on a block of flats; a mud house now and then.
		var want := 0 if (fought or (old and hh % 5 < 2)) else clampi(int(foot / 120.0) + 1, 1, 3)
		var reach := sqrt(foot) * 0.4
		var placed: Array[Vector2] = []
		for k in want * 6:
			if placed.size() >= want:
				break
			var at := c + Vector2.from_angle(float(posmod(hh * 7 + k * 131, 360)) * PI / 180.0) * reach * float(posmod(hh / 7 + k * 53, 100)) / 100.0
			if not map._well_inside(at, poly, 1.5):
				continue
			var clear := true
			for p0 in placed:
				clear = clear and p0.distance_to(at) >= 2.2
			if not clear:
				continue
			placed.append(at)
			var xf := Transform3D(Basis(Vector3.UP, float(posmod(hh + k * 37, 628)) / 100.0), Vector3(at.x, h, at.y))
			if posmod(hh / 3 + k, 3) == 0:
				blue_tanks.append(xf)
			else:
				tanks.append(xf)
		# Half the roofs have a dish (a few of the old houses too), in a corner clear of the tanks.
		if not fought and off < DISHES_FAR + 20.0 and hh / 13 % 2 == 0 and not (old and hh % 3 != 0):
			for k in 6:
				var at := c + Vector2.from_angle(float(posmod(hh / 5 + k * 97, 360)) * PI / 180.0) * reach * 0.8
				if not map._well_inside(at, poly, 1.0):
					continue
				var clear := true
				for p0 in placed:
					clear = clear and p0.distance_to(at) >= 1.6
				if clear:
					dishes.append(Transform3D(Basis(Vector3.UP, DISH_FACING + float(posmod(hh, 21) - 10) / 100.0), Vector3(at.x, h, at.y)))
					break
		# A villa (two storeys in plaster or stone, on a lot of its own): a boundary wall round it with
		# a steel gate on the side nearest its door.
		if not fought and String(b["kind"]) == "house" and levels == 2 and not old and foot >= 120.0 and off < WALLS_FAR + 20.0:
			_villa_wall(map, poly, walls, gates)
		# Walls: window units at a window's height (above the shopfronts on a shop row), every few
		# metres along an open wall (not where another building stands against it).
		var low_floor := 1 if String(b["kind"]) == "commercial" or fought else 0
		if levels <= low_floor or off > ACS_FAR + 20.0:
			continue
		var storey := h / levels
		var n := poly.size()
		for i in n:
			var a := poly[i]
			var e := poly[(i + 1) % n] - a
			var length := e.length()
			if length < 3.5:
				continue
			var dir := e / length
			var out := Vector2(dir.y, -dir.x)
			if Geometry2D.is_point_in_polygon(a + dir * length * 0.5 + out * 0.4, poly):
				out = -out
			if map._in_building(a + dir * length * 0.5 + out * 1.5):
				continue
			var face := atan2(out.x, out.y)
			var slots := int((length - 1.5) / 3.0)
			for s in slots:
				var at := a + dir * (1.5 + s * 3.0 + 0.75)
				for f in range(low_floor, levels):
					var r := posmod(hh + i * 131 + s * 17 + f * 7, 100)
					if r >= (18 if old else 30) or (f == 0 and map._by_a_door(at + out * 0.5)):
						continue
					acs.append(Transform3D(Basis(Vector3.UP, face), Vector3(at.x, f * storey + 1.05 + float(r % 3) * 0.15, at.y)))
	map._instances(MapKit.merged_mesh("riyadh_roof_tank_01"), tanks, TANKS_FAR, false)
	map._instances(MapKit.merged_mesh("riyadh_roof_tank_02"), blue_tanks, TANKS_FAR, false)
	map._instances(MapKit.merged_mesh("riyadh_dish_01"), dishes, DISHES_FAR, false)
	map._instances(MapKit.merged_mesh("riyadh_window_ac_01"), acs, ACS_FAR, false)
	map._instances(MapKit.merged_mesh("riyadh_villa_wall_01"), walls, WALLS_FAR, false)
	map._instances(MapKit.merged_mesh("riyadh_villa_gate_01"), gates, WALLS_FAR, false)
	return {"riyadh_tanks": tanks.size() + blue_tanks.size(), "riyadh_dishes": dishes.size(), "riyadh_acs": acs.size(),
		"riyadh_wall_pieces": walls.size(), "riyadh_gates": gates.size()}


## A villa's boundary wall VILLA_YARD out from `poly`, in pieces of the 2 m model (stretched a little
## to fit each side), none where another building stands; the gate (VILLA_GATE wide with its
## pillars) in the middle of the side nearest a doorway, or of the longest side.
const VILLA_YARD := 1.2
const VILLA_GATE := 4.3
## How far round the fighting area its buildings are left undressed below the upper floors (m).
const PLAY_CLEAR := 4.0
const WALL_PIECE := 2.0


static func _villa_wall(map: Node3D, poly: PackedVector2Array, walls: Array[Transform3D], gates: Array[Transform3D]) -> void:
	var rings := Geometry2D.offset_polygon(poly, VILLA_YARD, Geometry2D.JOIN_MITER)
	if rings.is_empty():
		return
	var ring: PackedVector2Array = rings[0]
	var n := ring.size()
	var gate_side := -1
	var best := INF
	for i in n:
		var a := ring[i]
		var b := ring[(i + 1) % n]
		if a.distance_to(b) < VILLA_GATE + 1.0:
			continue
		var mid := (a + b) * 0.5
		var score: float = minf(map._door_distance(mid), 60.0) * 100.0 - a.distance_to(b)
		if score < best and not map._in_building(mid):
			best = score
			gate_side = i
	for i in n:
		var a := ring[i]
		var b := ring[(i + 1) % n]
		var length := a.distance_to(b)
		if length < 0.3:
			continue
		var dir := (b - a) / length
		var turn := Basis(Vector3.UP, atan2(-dir.y, dir.x))
		if i == gate_side:
			var mid := (a + b) * 0.5
			gates.append(Transform3D(turn, Vector3(mid.x, 0.0, mid.y)))
			_wall_run(map, a, dir, length * 0.5 - VILLA_GATE * 0.5, turn, walls)
			_wall_run(map, mid + dir * VILLA_GATE * 0.5, dir, length * 0.5 - VILLA_GATE * 0.5, turn, walls)
		else:
			_wall_run(map, a, dir, length, turn, walls)


static func _wall_run(map: Node3D, from: Vector2, dir: Vector2, length: float, turn: Basis, walls: Array[Transform3D]) -> void:
	if length < 0.3:
		return
	var pieces := maxi(ceili(length / WALL_PIECE - 0.2), 1)
	var each := length / pieces
	var basis := turn * Basis.from_scale(Vector3(each / WALL_PIECE, 1.0, 1.0))
	for k in pieces:
		var at := from + dir * each * (k + 0.5)
		if map._in_building(at):
			continue
		walls.append(Transform3D(basis, Vector3(at.x, 0.0, at.y)))


## A polygon's signed area (positive when its corners run anticlockwise).
static func _area(poly: PackedVector2Array) -> float:
	var s := 0.0
	for i in poly.size():
		var p := poly[i]
		var q := poly[(i + 1) % poly.size()]
		s += p.x * q.y - q.x * p.y
	return s * 0.5


## How far `p` is outside `r` (0 inside).
static func _distance(r: Rect2, p: Vector2) -> float:
	var d := Vector2(maxf(maxf(r.position.x - p.x, p.x - r.end.x), 0.0), maxf(maxf(r.position.y - p.y, p.y - r.end.y), 0.0))
	return d.length()
