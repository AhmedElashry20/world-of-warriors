extends RefCounted
## Riyadh grown past its real district (the owner, Dec 12: "the cities big, not small"): the
## land round Al-Dirah (data/maps_grow/riyadh.json: the real city round it, made by tools/maps/riyadh_real.py)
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
	_modern_walls(data["buildings"])
	(data["buildings"] as Array).append_array(g["buildings"])
	data["size"] = g["size"]
	data["focus"] = g["focus"]
	data["lots"] = g.get("lots", {})
	data["palm_cell"] = PALM_CELL
	# Riyadh's parked cars: white above all, then silver, pearl, beige and black, hardly a bright
	# one; and pickups (the Hilux and its like) one car in three, not one in four.
	data["car_paints"] = CAR_PAINTS
	data["pickup_in"] = 3
	data["grown"] = true


## Old Riyadh's heart, Al-Masmak to the Imam Turki mosque: its houses keep the Najdi mud plaster
## (the Qasr al-Hukm quarter is built so today). Past it, Al-Batha, Imam Turki Street's east end and
## the rest are 1970s and 80s concrete under cream or white paint and limestone cladding, and the
## real map's houses there take those finishes too (the owner, Dec 13, played v14: "the graphics a
## little weak"; the whole fighting area had come out one orange mud, Al-Batha's blocks included).
const OLD_HEART := Vector2(-78.0, -53.0)
const OLD_HEART_R := 330.0
## Their shares, out of 100: cream, white, then stone.
const MODERN_SHARES := [55, 80]


static func _modern_walls(buildings: Array) -> void:
	for b: Dictionary in buildings:
		if b.has("look") or String(b.get("kind", "")) not in ["house", "commercial"]:
			continue
		var c := Vector2.ZERO
		for q: Array in b["poly"]:
			c += Vector2(q[0], q[1])
		c /= (b["poly"] as Array).size()
		if c.distance_to(OLD_HEART) < OLD_HEART_R and int(b.get("levels", 1)) < 4:
			continue
		var r := posmod(hash(Vector2i(roundi(c.x * 3.0), roundi(c.y * 3.0))), 100)
		b["look"] = "cream" if r < MODERN_SHARES[0] else ("white" if r < MODERN_SHARES[1] else "stone")
		b["painted"] = true


## The wall finish of a grown building ("look" in its entry): modern Riyadh's cream plaster on the
## villas, white plaster, and the limestone cladding of its blocks and shop rows (sets already in
## assets/textures, so nothing new on the phone). "mud" or an unknown look keeps `mat`, the
## district's own Najdi mud plaster.
static func look(name: String, mat: Material) -> Material:
	if _looks.has(name):
		return _looks[name]
	var m: Material = null
	match name:
		"cream":
			m = MapKit.building("grey_plaster_03", 2.0, "1k", Color(0.98, 0.9, 0.76))
		"white":
			m = MapKit.building("grey_plaster_03", 2.0, "1k", Color(1.0, 1.0, 0.97))
		"stone":
			m = MapKit.building("large_sandstone_blocks_01", 1.6, "1k", Color(1.0, 0.93, 0.8))
		"painted":
			# (Riyadh's own cream and white blocks under a coat of paint, each its own: HousePaint.)
			m = MapKit.building("grey_plaster_03", 2.0, "1k", Color(0.98, 0.93, 0.84), "", HousePaint.RIYADH_COAT)
	if m == null:
		return mat
	# Forty years of sun and the odd rain on painted concrete: dark runs under every sill and ledge,
	# longer than on the mud, the street's dust higher up the wall and a deeper shadow where it meets
	# the pavement. (A copy of MapKit's material with its own settings: the same shader, nothing more
	# to compile on the phone and no triangle more.)
	m = m.duplicate()
	(m as ShaderMaterial).set_shader_parameter("streaks", 0.3 if name == "stone" else 0.5)
	(m as ShaderMaterial).set_shader_parameter("streak_run", 2.4)
	(m as ShaderMaterial).set_shader_parameter("grime_height", 1.6)
	(m as ShaderMaterial).set_shader_parameter("contact", 0.32)
	(m as ShaderMaterial).set_shader_parameter("ao_strength", 0.7)
	_looks[name] = m
	return m


static var _looks := {}


## What a grown roof and wall carry in modern Riyadh: water tanks on steel stands (white with a blue
## lid, or squat blue fibreglass), a satellite dish (every one turned south-west, at the
## satellites), and window air conditioners on the upper floors' walls (props_riyadh.py's models).
## Only on the grown buildings (they stand outside the fighting area: seen, never reached, so drawn
## as instances with no collision), on clients. Returns the counts (the map keeps them in `props`).
const DISH_FACING := 0.75 * PI  # (Godot's +Z turned to the south-west: the dish looks at the sky there.)
## How far each is drawn (m). (The roofs further out carry their tanks simply, _roof_tops' prisms:
## the models, 704 triangles each, went out 440 m, a third of a phone's frame on Al-Batha
## (2026-12-13, low tier). Now they stop where the prisms take over, and so do the dishes and units.)
const TANKS_FAR := 110.0
## The buildings dressed: as far out as anything of theirs is drawn (the villa walls).
const DRESS_FAR := 200.0
## The tanks, dishes and window units in NEAR_CELL squares, each drawn NEAR_REACH further (a
## corner of the square): their ranges are short, so a square's must be.
const NEAR_CELL := 100.0
const NEAR_REACH := 71.0
## The roof and wall props, the shutters and the signs in PROP_CELL squares (one draw a square for
## each kind: in 100 m ones a long street's view came to five or six of each); a square's range is
## measured to its middle, so each is drawn PROP_REACH further (a corner of the square).
const PROP_CELL := 200.0
## The street palms' squares (CityMap._draw_palms): every avenue of the grown city has them.
## (150 m since Dec 14, was 250: a square's palms take their simpler LODs only when the camera is
## outside the square, and in 250 m ones the date palms round the player all stood at full detail,
## 104k triangles at Al-Batha. Measured at five spots on the low tier: up to 59k fewer, draw calls
## the same within noise; 100 m squares cut no more and added draws.)
const PALM_CELL := 150.0
const CAR_PAINTS := [Color(0.93, 0.93, 0.91), Color(0.93, 0.93, 0.91), Color(0.93, 0.93, 0.91), Color(0.9, 0.89, 0.85),
	Color(0.72, 0.73, 0.74), Color(0.72, 0.73, 0.74), Color(0.82, 0.77, 0.66), Color(0.1, 0.1, 0.11),
	Color(0.42, 0.44, 0.47), Color(0.26, 0.2, 0.15)]
const PROP_REACH := 140.0
const NO_TINTS: Array[Color] = []
const DISHES_FAR := 110.0
const ACS_FAR := 80.0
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
	var tops := _roof_tops(map, play)
	# (The street shops and the street dressing are Riyadh's own: the other grown districts, Al-Olaya,
	# Dubai, Jeddah and the rest, are dressed here for their roofs and walls only.)
	var najdi := String(map.data.get("style", "")) == "najdi"
	tops.merge(_shop_rows(map))
	tops.merge(_lots(map))
	if najdi:
		tops.merge(_open_ground(map, play))
		tops.merge(_streets().dress(map, play))
		tops.merge(_streets().signs(map, play))
	for b: Dictionary in map.data["buildings"]:
		# (The grown buildings only: the real map's, painted modern since Dec 13 (_modern_walls), keep
		# their roofs and walls as they were, the far roofs' simple tanks aside. Their units and tanks
		# put 7% back on Al-Batha's frame.)
		if not b.has("look") or String(b["kind"]) not in ["house", "commercial"] or b.has("painted"):
			continue
		var first: Array = (b["poly"] as Array)[0]
		var off := _distance(play, Vector2(first[0], first[1]))
		if off > DRESS_FAR + 20.0:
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
		# Roofs: the tanks where _tank_spots puts them (the far roofs draw the same ones simply).
		var reach := sqrt(foot) * 0.4
		var placed: Array[Vector2] = []
		if not fought and off < TANKS_FAR + 20.0:
			for sp: Array in _tank_spots(map, poly, c, hh, foot, old):
				var at: Vector2 = sp[0]
				var k: int = sp[2]
				placed.append(at)
				var xf := Transform3D(Basis(Vector3.UP, float(posmod(hh + k * 37, 628)) / 100.0), Vector3(at.x, h, at.y))
				if sp[1]:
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
		var low_floor := 1 if String(b["kind"]) == "commercial" or fought or (najdi and _shop_front(map, poly)) else 0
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
					if r >= (18 if old else 30) or (f == 0 and map._by_a_door(at + out * 0.5)) or not _clear_of_signs(map, at):
						continue
					acs.append(Transform3D(Basis(Vector3.UP, face), Vector3(at.x, f * storey + 1.05 + float(r % 3) * 0.15, at.y)))
	map._instances(_lodded("riyadh_roof_tank_01"), tanks, TANKS_FAR + NEAR_REACH, false, 0.0, NO_TINTS, NEAR_CELL)
	map._instances(_lodded("riyadh_roof_tank_02"), blue_tanks, TANKS_FAR + NEAR_REACH, false, 0.0, NO_TINTS, NEAR_CELL)
	map._instances(_lodded("riyadh_dish_01"), dishes, DISHES_FAR + NEAR_REACH, false, 0.0, NO_TINTS, NEAR_CELL)
	map._instances(_lodded("riyadh_window_ac_01"), acs, ACS_FAR + NEAR_REACH, false, 0.0, NO_TINTS, NEAR_CELL)
	map._instances(MapKit.merged_mesh("riyadh_villa_wall_01"), walls, WALLS_FAR + PROP_REACH, false, 0.0, NO_TINTS, PROP_CELL)
	map._instances(MapKit.merged_mesh("riyadh_villa_gate_01"), gates, WALLS_FAR + PROP_REACH, false, 0.0, NO_TINTS, PROP_CELL)
	return tops.merged({"riyadh_tanks": tanks.size() + blue_tanks.size(), "riyadh_dishes": dishes.size(), "riyadh_acs": acs.size(),
		"riyadh_wall_pieces": walls.size(), "riyadh_gates": gates.size()})


## A roof or wall model merged (MapKit.merged_mesh) with its simpler versions made again: the
## merging keeps only the full one, and the window unit's 168 triangles were drawn as such 150 m
## away. With them, the squares away from the camera take the simpler ones (the low tier the
## simplest soonest). Cached.
static func _lodded(model: String) -> Mesh:
	if _lods.has(model):
		return _lods[model]
	var own := OwnWares.street_mesh(model)
	if own != null:
		_lods[model] = own
		return own
	var full := MapKit.merged_mesh(model)
	if full == null:
		return null
	var im := ImporterMesh.new()
	for s in full.get_surface_count():
		im.add_surface(full.surface_get_primitive_type(s), full.surface_get_arrays(s), [], {}, full.surface_get_material(s))
	im.generate_lods(25.0, 60.0, [])
	var out: Mesh = im.get_mesh()
	_lods[model] = out
	return out


static var _lods := {}


## Whether `at` on a wall is clear of the blue street-name plates (riyadh_streets.gd's signs).
static func _clear_of_signs(map: Node3D, at: Vector2) -> bool:
	var grid: Dictionary = map.get_meta("riyadh_sign_spots", {})
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			for q: Vector2 in grid.get(Vector2i(floori(at.x / 4.0) + dx, floori(at.y / 4.0) + dy), PackedVector2Array()):
				if q.distance_to(at) < 2.0:
					return false
	return true


## The shop rows (the shops of the grown streets, and the real commercial centres: Al-Muaiqiliyah,
## Al Thameer, Bin Sulayman, Swaigah) in the fighting area, as Al-Dirah's and Al-Batha's are at
## street level: their ground floor (in front of its windows) a row of bays SHOP_BAY wide, each behind a metal roller
## shutter (Poly Haven's Rollershutter Window 01 and Door, CC0, stretched to the bay), a shop's
## board (the owner's sign pictures) over one bay in two. On the walls that face open ground,
## not over a doorway. Drawn only (no collision, no shadows); one multimesh a model or picture
## by the 100 m chunk.
const SHOP_BAY := 3.6
const SHOP_FAR := 160.0
const SHUTTER_MODELS := ["res://assets/models/rollershutter_window_01/rollershutter_window_01_lite.res",
	"res://assets/models/rollershutter_door/rollershutter_door_lite.res"]
const SHUTTER_SIZES := [Vector2(2.1, 1.85), Vector2(1.08, 2.4)]
## Of a hundred shops, how many have their shutter up, our own rooms full of goods behind (OwnWares.street_shop; 0:
## every shutter down as before), one mesh a FRONT_CELL square.
const OPEN_SHOPS := 66
const FRONT_CELL := 100.0
const SHOP_SIGN_DIR := "res://assets/ui/street/sign_%02d.jpg"
const SHOP_SIGNS := 10


## Whether any of a building's walls has shops (looks onto a main street): its ground floor then
## keeps clear of window units.
static func _shop_front(map: Node3D, poly: PackedVector2Array) -> bool:
	var rs := _streets()
	var n := poly.size()
	for i in n:
		var a := poly[i]
		var e := poly[(i + 1) % n] - a
		if e.length() < SHOP_BAY + 0.6:
			continue
		var out := Vector2(e.y, -e.x).normalized()
		var mid := a + e * 0.5
		if Geometry2D.is_point_in_polygon(mid + out * 0.3, poly):
			out = -out
		if rs.faces_main(map, mid, out):
			return true
	return false


static func _is_shop_row(b: Dictionary) -> bool:
	if String(b["kind"]) == "commercial":
		return String(b.get("src", "")) == "gen"
	if String(b["kind"]) != "house":
		return false
	return String(b.get("name", "")).contains("Commercial") or String(b.get("name_ar", "")).contains("التجاري")


static func _streets() -> GDScript:
	return load("res://scenes/maps/styles/riyadh_streets.gd")


## Shops on the ground floor: all round a shop row (as before), and on any house or block's walls
## that look onto a main street (Al-Batha, Imam Turki, the avenues), out to SHOP_REACH past the
## fighting area (flat against the wall: nothing to walk into).
const SHOP_REACH := 220.0


## Every wall with a row of shops: [its corner, along it, out of it, its length, whether it is its house's longest,
## a floor's height, whether only its street side has them]. Worked out once, before the odds and ends hang on
## the walls and the windows are drawn (both keep clear of the shops: shop_wall).
static func shop_walls(map: Node3D) -> Array:
	if map.has_meta("riyadh_shop_walls"):
		return map.get_meta("riyadh_shop_walls")
	var street_shops := String(map.data.get("style", "")) == "najdi"
	var play := Rect2(map._play_centre - map.play_half(), map.play_half() * 2.0)
	var area := play.grow(SHOP_REACH)
	var rs := _streets()
	var walls := []
	var keys := {}
	for b: Dictionary in map.data["buildings"]:
		var whole := _is_shop_row(b)
		if not whole and (not street_shops or String(b["kind"]) not in ["house", "commercial"]):
			continue
		# (A landmark dressed as itself has no shops along it: OwnLandmarks.)
		if OwnLandmarks.which(b) != "":
			continue
		var poly: PackedVector2Array = map._poly(b["poly"])
		if poly.size() < 3:
			continue
		var levels := maxi(int(b.get("levels", 1)), 1)
		var storey := float(b.get("height", 3.5)) / levels
		if storey < 3.0:
			continue
		if Geometry2D.is_polygon_clockwise(poly):
			poly.reverse()
		var n := poly.size()
		var longest := 0
		var longest_len := 0.0
		for i in n:
			var len_i := poly[i].distance_to(poly[(i + 1) % n])
			if len_i > longest_len:
				longest_len = len_i
				longest = i
		for i in n:
			var a := poly[i]
			var edge := poly[(i + 1) % n].distance_to(a)
			if edge < SHOP_BAY + 0.6:
				continue
			var dir := (poly[(i + 1) % n] - a) / edge
			var out := Vector2(dir.y, -dir.x)
			var mid := a + dir * edge * 0.5
			if Geometry2D.is_point_in_polygon(mid + out * 0.3, poly):
				out = -out
			if not area.has_point(mid) or map._in_building(mid + out * 1.2) or map._in_building(mid + out * 3.0):
				continue
			# (Past the fighting area a shop row has them on the main streets alone, as any house.)
			var all_round := whole and play.has_point(mid)
			if not all_round and (not street_shops or not rs.faces_main(map, mid, out)):
				continue
			walls.append([a, dir, out, edge, i == longest, storey, not all_round])
			keys[_wall_key(mid)] = true
	map.set_meta("riyadh_shop_walls", walls)
	map.shop_wall_keys = keys
	return walls


static func _wall_key(mid: Vector2) -> Vector2i:
	return Vector2i(roundi(mid.x * 5.0), roundi(mid.y * 5.0))


## Whether the wall from `a` to `b` has our own shops along its foot (shop_walls, once worked out).
static func shop_wall(map: Node3D, a: Vector2, b: Vector2) -> bool:
	return OPEN_SHOPS > 0 and map.shop_wall_keys.has(_wall_key((a + b) * 0.5))


## The night's lit words (NightShops.fronts' rows) hung over the shops' own boards, not across them.
static func lift_neon(map: Node3D, rows: Array) -> Array:
	if OPEN_SHOPS <= 0:
		return rows
	for row: Array in rows:
		for wall: Array in shop_walls(map):
			var a: Vector2 = wall[0]
			if Geometry2D.get_closest_point_to_segment(row[0], a, a + (wall[1] as Vector2) * float(wall[3])).distance_to(row[0]) < 0.3:
				row.append(minf(2.62, float(wall[5]) - 0.95) + 1.45)
				break
	return rows


static func _shop_rows(map: Node3D) -> Dictionary:
	var shutters: Array = [[] as Array[Transform3D], [] as Array[Transform3D]]
	var signs := {}
	var bays := 0
	var street_bays := 0
	var open := 0
	var fronts := {}
	var aprons := {}
	var paved: Dictionary = map.get_meta("paved_tiles", {})
	var own: bool = OPEN_SHOPS > 0 and OwnWares.signs_ready() and not map.server_only
	for wall: Array in shop_walls(map):
		var a: Vector2 = wall[0]
		var dir: Vector2 = wall[1]
		var out: Vector2 = wall[2]
		var edge: float = wall[3]
		var storey: float = wall[5]
		var shut_top := minf(2.3, storey - 0.9)
		street_bays += int(wall[6])
		if own:
			_apron(map, aprons, paved, a, dir, out, edge)
		var last := -1
		var count := floori((edge - 0.6) / SHOP_BAY)
		var bay := (edge - 0.6) / count
		var face := atan2(out.x, out.y)
		for k in count:
			var t := 0.3 + (k + 0.5) * bay
			# (The facade's door, in the middle of the longest wall, and its sign stay clear.)
			if wall[4] and absf(t - edge * 0.5) < bay * 0.5 + 0.9:
				continue
			var at := a + dir * t
			if map._by_a_door(at + out * 0.6):
				continue
			var hh := posmod(hash(Vector2i(roundi(at.x * 5.0), roundi(at.y * 5.0))), 1000)
			var top := shut_top
			# (Our own shops, two in three open for the day, between plastered piers under a band each: OwnWares.)
			if own:
				top = minf(2.62, storey - 0.95)
				var key := Vector2i(floori(at.x / FRONT_CELL), floori(at.y / FRONT_CELL))
				if not fronts.has(key):
					fronts[key] = OwnWares.Batch.new()
				var a3 := Vector3(at.x, 0.03, at.y)
				var d3 := Vector3(dir.x, 0.0, dir.y)
				var o3 := Vector3(out.x, 0.0, out.y)
				var fall := float(map.fall_at(at - out * 0.4) + 1)
				# (No two next door the same.)
				var room := OwnWares.room_at(at)
				if room == last:
					room = (room + 5) % 16
				last = room
				var band_top := minf(top + 0.92, storey + 0.1)
				var says := OwnWares.sign_of(room, hh / 2) + 1
				var sh := minf(0.78, band_top - top - 0.12)
				var sw := minf(sh * OwnWares.SIGN_ASPECT, bay - 0.5)
				sh = sw / OwnWares.SIGN_ASPECT
				(signs.get_or_add(says, [] as Array[Transform3D]) as Array[Transform3D]).append(Transform3D(Basis(Vector3.UP, face) * Basis.from_scale(Vector3(sw, sh, 1.0)),
					Vector3(at.x + out.x * 0.205, (top + band_top) * 0.5, at.y + out.y * 0.205)))
				if posmod(hash(Vector2i(roundi(at.x * 7.0), roundi(at.y * 7.0))), 100) < OPEN_SHOPS:
					OwnWares.street_shop(fronts[key], room, a3, d3, o3, bay, 0.22, top, band_top, posmod(hash(Vector2i(roundi(at.x * 3.0), roundi(at.y * 3.0))), 100000), fall)
					bays += 1
					open += 1
					continue
				OwnWares.street_band(fronts[key], room, a3, d3, o3, bay, 0.22, top, band_top, fall)
			var model := hh % 3 / 2
			var size: Vector2 = SHUTTER_SIZES[model]
			var sb := Basis(Vector3.UP, face) * Basis.from_scale(Vector3((bay - 0.4) / size.x, (top - 0.05) / size.y, 1.0))
			(shutters[model] as Array[Transform3D]).append(Transform3D(sb, Vector3(at.x + out.x * 0.2, 0.05, at.y + out.y * 0.2)))
			bays += 1
			if own or hh / 3 % 2 != 0:
				continue
			var pick := hh / 6 % SHOP_SIGNS + 1
			var aspect := OwnWares.SIGN_ASPECT
			if OwnWares.signs_ready():
				pick = hh / 6 % OwnWares.SIGN_COUNT + 1
			else:
				var tex: Texture2D = load(SHOP_SIGN_DIR % pick)
				aspect = float(tex.get_width()) / tex.get_height()
			var height := minf(0.85, storey - shut_top - 0.35)
			var width := minf(height * aspect, bay - 0.3)
			height = width / aspect
			var sat := Vector3(at.x + out.x * 0.22, shut_top + 0.2 + height * 0.5, at.y + out.y * 0.22)
			var xf := Transform3D(Basis(Vector3.UP, face) * Basis.from_scale(Vector3(width, height, 1.0)), sat)
			(signs.get_or_add(pick, [] as Array[Transform3D]) as Array[Transform3D]).append(xf)
	for model in SHUTTER_MODELS.size():
		if not (shutters[model] as Array).is_empty() and ResourceLoader.exists(SHUTTER_MODELS[model]):
			map._instances(load(SHUTTER_MODELS[model]), shutters[model], SHOP_FAR + PROP_REACH, false, 0.0, NO_TINTS, PROP_CELL)
	if not aprons.is_empty():
		map.set_meta("paved_tiles", paved)
		var slabs: Material = MapKit.ground(map.paving_set(), 1.2 * float(CityMap.PAVING_SCALE[map.paving_set()]), "1k", Color(0.93, 0.9, 0.84), 0.3, 0.2, Color(0.32, 0.29, 0.26), 1.0)
		for key: Vector2i in aprons:
			var mi := MeshInstance3D.new()
			mi.name = "RiyadhAprons_%d_%d" % [key.x, key.y]
			mi.mesh = (aprons[key] as SurfaceTool).commit()
			mi.material_override = slabs
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = SHOP_FAR + PROP_REACH
			map.add_child(mi)
	for key: Vector2i in fronts:
		var mi := MeshInstance3D.new()
		mi.name = "RiyadhShops_%d_%d" % [key.x, key.y]
		mi.mesh = (fronts[key] as OwnWares.Batch).commit()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = SHOP_FAR + PROP_REACH
		map.add_child(mi)
	var hung := 0
	for pick: int in signs:
		hung += (signs[pick] as Array).size()
	# (All in one picture: one draw call a cell, not one for each of the ten pictures.)
	map._atlas_signs(signs, SHOP_FAR + PROP_REACH, PROP_CELL, "RiyadhShopSigns")
	return {"riyadh_shop_bays": bays, "riyadh_shop_signs": hung, "riyadh_street_shop_walls": street_bays, "riyadh_open_shops": open}


## The paving before a row of shops, from the wall to APRON m out (less where a street is nearer), a few
## centimetres over the sand and drawn only; no tufts grow on it (CityMap._unpaved).
const APRON := 2.8
const APRON_Y := 0.05
const APRON_PIECE := 4.0


static func _apron(map: Node3D, aprons: Dictionary, paved: Dictionary, a: Vector2, dir: Vector2, out: Vector2, edge: float) -> void:
	var n := maxi(1, roundi(edge / APRON_PIECE))
	for k in n:
		var p := a + dir * edge * k / n
		var q := a + dir * edge * (k + 1) / n
		var mid := (p + q) * 0.5
		var deep := APRON
		while deep > 0.8 and (map._on_street(mid + out * deep, -1) or map._in_building(mid + out * deep)):
			deep -= 0.5
		if deep <= 0.8:
			continue
		var key := Vector2i(floori(mid.x / FRONT_CELL), floori(mid.y / FRONT_CELL))
		if not aprons.has(key):
			var made := SurfaceTool.new()
			made.begin(Mesh.PRIMITIVE_TRIANGLES)
			aprons[key] = made
		var st: SurfaceTool = aprons[key]
		var c: Array[Vector2] = [p, q, q + out * deep, p + out * deep]
		# (Wound to face up whichever way the wall runs.)
		var turned := (c[1] - c[0]).cross(c[2] - c[0]) < 0.0
		for i: int in ([0, 2, 1, 0, 3, 2] if turned else [0, 1, 2, 0, 2, 3]):
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(c[i].x, APRON_Y, c[i].y))
		var along := 0.4
		while along < p.distance_to(q) + 0.4:
			var into := 0.3
			while into < deep + 0.5:
				var at := p + dir * along + out * into
				paved[Vector2i(floori(at.x / CityMap.GulfStyle.PAVE_STEP), floori(at.y / CityMap.GulfStyle.PAVE_STEP))] = true
				into += 0.5
			along += 0.5


## The open lots (data "lots", tools/maps/riyadh_lots.py) as Riyadh's vacant lots are: patches of
## packed stony ground (dry_ground_rocks) and tyre tracks (dirt) on the sand, heaps of broken block
## and concrete; past the fighting area a low block wall round a lot and a pickup or two parked on
## it. One mesh for the ground, one for the tracks, one for the block and concrete, the pickups by
## the 400 m chunk; drawn only, no shadows (in the fighting area all of it lies flat).
const LOT_PATCH_Y := 0.05
const LOT_TRACK_Y := 0.07
const LOT_TRACK := 0.62
const LOT_TRACK_GAP := 1.75
const LOT_WALL := Vector2(0.2, 1.1)
const LOT_FAR := 900.0
const PICKUP_PAINTS := [Color(0.93, 0.93, 0.9), Color(0.28, 0.29, 0.3), Color(0.5, 0.12, 0.1), Color(0.14, 0.2, 0.34), Color(0.62, 0.6, 0.56), Color(0.72, 0.64, 0.5)]
const RUBBLE_SHADES := [Color(0.5, 0.47, 0.43), Color(0.56, 0.52, 0.46), Color(0.44, 0.4, 0.36), Color(0.6, 0.57, 0.52)]
const BLOCK_WALL := Color(0.62, 0.58, 0.52)


## A stony patch as the sand itself a little greyer and darker, fading out to the ground round
## its rim: the ring from the data smoothed to PATCH_SIDES points, each nudged in or out (the same
## on every machine), then a solid middle, a half-faded band and a rim at nothing.
const PATCH_SIDES := 28
const PATCH_RINGS := [[0.0, 0.85], [0.55, 0.75], [0.85, 0.38], [1.2, 0.0]]
const PATCH_TINT := Color(0.74, 0.72, 0.7)


static func _soft_patch(st: SurfaceTool, ring: Array) -> void:
	var pts: Array[Vector2] = []
	for q: Array in ring:
		pts.append(Vector2(q[0], q[1]))
	var n := pts.size()
	if n < 3:
		return
	var centre := Vector2.ZERO
	for p in pts:
		centre += p
	centre /= n
	var seed := absi(hash(Vector2i(roundi(centre.x), roundi(centre.y))))
	var edge: Array[Vector2] = []
	for i in PATCH_SIDES:
		var f := float(i) / PATCH_SIDES * n
		var k := int(f)
		var p := pts[k % n].cubic_interpolate(pts[(k + 1) % n], pts[(k - 1 + n) % n], pts[(k + 2) % n], f - k)
		var wobble := 0.82 + 0.3 * float((seed / (i + 1) + i * 7919) % 100) / 100.0
		edge.append(centre + (p - centre) * wobble)
	var rings: Array = []
	for r: Array in PATCH_RINGS:
		var line: Array[Vector3] = []
		for e in edge:
			var v := centre + (e - centre) * float(r[0])
			line.append(Vector3(v.x, LOT_PATCH_Y, v.y))
		rings.append([line, Color(1.0, 1.0, 1.0, float(r[1]))])
	for j in rings.size() - 1:
		var inner: Array = rings[j]
		var outer: Array = rings[j + 1]
		for i in PATCH_SIDES:
			var i2 := (i + 1) % PATCH_SIDES
			var a: Vector3 = inner[0][i]
			var b: Vector3 = inner[0][i2]
			var c: Vector3 = outer[0][i2]
			var d: Vector3 = outer[0][i]
			var quad := [[a, inner[1]], [b, inner[1]], [c, outer[1]], [d, outer[1]]]
			var order := [0, 2, 1, 0, 3, 2]
			# Wound as the track strips are (seen from above), whichever way the ring runs.
			var flat_a := Vector2(a.x, a.z)
			if (Vector2(c.x, c.z) - flat_a).cross(Vector2(b.x, b.z) - flat_a) < 0.0:
				order = [0, 1, 2, 0, 2, 3]
			for o: int in order:
				st.set_color(quad[o][1])
				st.set_normal(Vector3.UP)
				st.add_vertex(quad[o][0])


static func _patch_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(MobileRes.pick("res://assets/textures/gravelly_sand/gravelly_sand_diff_1k.jpg"))
	m.albedo_color = PATCH_TINT
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# (Part of the ground: under the prints left on it, TrailView.)
	m.render_priority = -4
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / 3.0
	m.roughness = 1.0
	return m


static func _lots(map: Node3D) -> Dictionary:
	var lots: Dictionary = map.data.get("lots", {})
	if lots.is_empty():
		return {}
	var ground := SurfaceTool.new()
	ground.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring: Array in lots.get("patches", []):
		_soft_patch(ground, ring)
	var ruts := SurfaceTool.new()
	ruts.begin(Mesh.PRIMITIVE_TRIANGLES)
	for way: Array in lots.get("tracks", []):
		for side: float in [-0.5, 0.5]:
			for i in way.size() - 1:
				var a := Vector2(way[i][0], way[i][1])
				var b := Vector2(way[i + 1][0], way[i + 1][1])
				if a.distance_to(b) < 0.05:
					continue
				var across := (b - a).normalized().orthogonal()
				var mid := across * side * LOT_TRACK_GAP
				var h := across * LOT_TRACK * 0.5
				var quad := [a + mid - h, b + mid - h, b + mid + h, a + mid + h]
				for k in [0, 2, 1, 0, 3, 2]:
					var v: Vector2 = quad[k]
					ruts.set_normal(Vector3.UP)
					ruts.add_vertex(Vector3(v.x, LOT_TRACK_Y, v.y))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r: Array in lots.get("rubble", []):
		_box(st, Vector3(r[0], 0.0, r[1]), Vector3(r[2], r[3], r[4]), r[5], RUBBLE_SHADES[int(r[6]) % RUBBLE_SHADES.size()], true)
	for w: Array in lots.get("walls", []):
		var a := Vector2(w[0], w[1])
		var b := Vector2(w[2], w[3])
		var mid := (a + b) * 0.5
		var yaw := -(b - a).angle()
		_box(st, Vector3(mid.x, 0.0, mid.y), Vector3(a.distance_to(b) + LOT_WALL.x, LOT_WALL.y, LOT_WALL.x), yaw, BLOCK_WALL, true)
	var parts := [[ground, _patch_material()],
		[ruts, MapKit.ground("dirt", 2.0, "1k", Color(0.8, 0.7, 0.57), 0.45)], [st, null]]
	for part: Array in parts:
		var tool: SurfaceTool = part[0]
		var mesh := tool.commit()
		if mesh.get_surface_count() == 0:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if part[1] != null:
			mi.material_override = part[1]
		else:
			var m := StandardMaterial3D.new()
			m.vertex_color_use_as_albedo = true
			m.roughness = 0.95
			mi.material_override = m
		map.add_child(mi)
	var pickups: Array[Transform3D] = []
	var paints: Array[Color] = []
	for p: Array in lots.get("pickups", []):
		pickups.append(Transform3D(Basis(Vector3.UP, p[2]), Vector3(p[0], 0.0, p[1])))
		paints.append(PICKUP_PAINTS[absi(hash(Vector2i(roundi(p[0]), roundi(p[1])))) % PICKUP_PAINTS.size()])
	if not pickups.is_empty():
		map._instances(CarModel.parked_sets(pickups, paints, true)[0][1], pickups, LOT_FAR, true, 0.0, paints, ROOF_CHUNK)
	return {"riyadh_lot_patches": (lots.get("patches", []) as Array).size(), "riyadh_lot_tracks": (lots.get("tracks", []) as Array).size(),
		"riyadh_lot_rubble": (lots.get("rubble", []) as Array).size(), "riyadh_lot_walls": (lots.get("walls", []) as Array).size(),
		"riyadh_lot_pickups": pickups.size()}


## The open sand in and round the fighting area broken up (phase 3, the owner's brief: "ground
## detail"; his first look at Riyadh's squares, Dec 14: one flat colour): soft patches of trodden
## ground, a few metres across, on the open ground between the houses (never on a street, they would
## lie over its asphalt). Three kinds by their tint over one stony texture: trodden brown mud,
## stony ground, grey grit. One mesh, one draw, flat (drawn only, client only).
const OPEN_STEP := 16.0
const OPEN_REACH := 30.0
const OPEN_Y := 0.045
const OPEN_SIDES := 10
const OPEN_TINTS := [Color(0.62, 0.52, 0.42, 0.8), Color(0.78, 0.72, 0.64, 0.75), Color(0.7, 0.7, 0.68, 0.7)]


static func _open_ground(map: Node3D, play: Rect2) -> Dictionary:
	var area := play.grow(OPEN_REACH)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 0
	var x := area.position.x + OPEN_STEP * 0.5
	while x < area.end.x:
		var z := area.position.y + OPEN_STEP * 0.5
		while z < area.end.y:
			var h := posmod(hash(Vector2i(roundi(x), roundi(z)) * 3 + Vector2i(11, 5)), 100000)
			z += OPEN_STEP
			if h % 100 >= 40:
				continue
			# Off the grid a little, as people and cars wander.
			var at := Vector2(x + float(h / 100 % 9) - 4.0, z - OPEN_STEP + float(h / 900 % 9) - 4.0)
			var rx := 3.0 + float(h / 8100 % 5)
			var rz := rx * (0.55 + float(h / 40500 % 5) / 10.0)
			var turn := float(h % 628) / 100.0
			# Shrunk till its faded rim keeps off the streets; none where it can't.
			var fits := false
			for tries in 3:
				fits = not map._in_building(at) and not map._on_street(at, -1)
				for k in 8:
					var q := at + Vector2(cos(k * PI / 4.0) * rx * 1.3, sin(k * PI / 4.0) * rz * 1.3).rotated(turn)
					fits = fits and not map._on_street(q, -1)
				if fits:
					break
				rx *= 0.65
				rz *= 0.65
			if not fits or rx < 1.5:
				continue
			_ground_patch(st, at, rx, rz, turn, OPEN_TINTS[h / 3 % OPEN_TINTS.size()], h)
			n += 1
		x += OPEN_STEP
	if n == 0:
		return {}
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(MobileRes.pick("res://assets/textures/dry_ground_rocks/dry_ground_rocks_diff_1k.jpg"))
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# (Part of the ground: under the prints left on it, TrailView.)
	m.render_priority = -4
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / 2.5
	m.roughness = 1.0
	mi.material_override = m
	mi.name = "RiyadhOpenGround"
	map.add_child(mi)
	return {"riyadh_open_ground": n}


## One soft patch: an irregular solid middle (OPEN_SIDES points, each nudged in or out) fading to
## nothing a third further out.
static func _ground_patch(st: SurfaceTool, at: Vector2, rx: float, rz: float, turn: float, col: Color, h: int) -> void:
	var core: Array[Vector3] = []
	var rim: Array[Vector3] = []
	for i in OPEN_SIDES:
		var ang := TAU * i / OPEN_SIDES
		var r := 0.8 + 0.35 * float(posmod(h / (i + 3) + i * 7919, 100)) / 100.0
		var e := at + Vector2(cos(ang) * rx * r, sin(ang) * rz * r).rotated(turn)
		var o := at + (e - at) * 1.35
		core.append(Vector3(e.x, OPEN_Y, e.y))
		rim.append(Vector3(o.x, OPEN_Y, o.y))
	var c := Vector3(at.x, OPEN_Y, at.y)
	var clear := Color(col, 0.0)
	for i in OPEN_SIDES:
		var j := (i + 1) % OPEN_SIDES
		_up_tri(st, [c, col], [core[i], col], [core[j], col])
		_up_tri(st, [core[i], col], [rim[i], clear], [rim[j], clear])
		_up_tri(st, [core[i], col], [rim[j], clear], [core[j], col])


## A flat triangle of coloured points wound to face up (Godot's front faces, as _tri).
static func _up_tri(st: SurfaceTool, a: Array, b: Array, c: Array) -> void:
	var pa: Vector3 = a[0]
	var pb: Vector3 = b[0]
	var pc: Vector3 = c[0]
	var pts := [a, b, c] if (pb - pa).cross(pc - pa).y < 0.0 else [a, c, b]
	for p: Array in pts:
		st.set_color(p[1])
		st.set_normal(Vector3.UP)
		st.add_vertex(p[0])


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


## The district's roofs as the plane sees them (the owner, Dec 12: "from the plane realistic, not
## boxes"): a sun-bleached roof coat over each flat roof, its colour by the building's finish and
## varied house to house (the walls' plaster seen from 260 m up read as dark brown boxes), an old
## house's courtyard, and on the grown roofs outside the fighting area a stair head, air conditioning
## units and the water tanks drawn simply (the near tanks, props_riyadh.py's, stand round them).
## One mesh per GULF_ROOF_CHUNK square for all of it (one draw each, no shadows): drawn as far as the
## camera sees. Left open where the stairs come up through an open house's roof; not on the mosques,
## the fort or a canopy; nothing standing on a roof in or at the fighting area (no collision).
const ROOF_CHUNK := 400.0
const GULF_ROOF_CHUNK := 1000.0
## (Phase 3, Dec 14: what stands on the roofs (tanks, stair heads, air conditioning units) in its
## own meshes, a DRESS_CHUNK square each, drawn to DRESS_SEEN from the square's middle: the low
## tier's camera stops at 260 m, and a 400 m square drew all its tanks for any corner of it in view.
## The coats stay in ROOF_CHUNK squares, seen to the horizon. Not in Bur Dubai and Deira.)
const DRESS_CHUNK := 200.0
const DRESS_SEEN := 400.0
const ROOF_UP := 0.05
## Roof coats by finish ("look"; "" for the real district's), each varied a little house to house.
const ROOF_COATS := {
	"mud": Color(0.82, 0.7, 0.55), "cream": Color(0.9, 0.84, 0.74), "white": Color(0.94, 0.93, 0.9),
	"stone": Color(0.86, 0.8, 0.7), "": Color(0.84, 0.74, 0.6)}
const CONCRETE := Color(0.76, 0.76, 0.74)
const YARD := Color(0.6, 0.5, 0.39)
const TANK_WHITE := Color(0.85, 0.85, 0.83)
const TANK_BLUE := Color(0.16, 0.34, 0.64)
const AC_GREY := Color(0.8, 0.8, 0.79)


static func _roof_tops(map: Node3D, play: Rect2) -> Dictionary:
	# (The openings the stairs up to the roof come through, left open in the coat.)
	var holes: Array[PackedVector2Array] = []
	for rs: Dictionary in map.roof_stairs:
		if rs.has("hole"):
			holes.append(rs["hole"])
	var tools := {}
	var dress_tools := {}
	var mat: Material = MapKit.building("grey_plaster_03", 2.0, "1k")
	var counts := {"riyadh_roof_coats": 0, "riyadh_stair_heads": 0, "riyadh_roof_acs": 0, "riyadh_far_tanks": 0}
	# (Bur Dubai and Deira: old town all the way round the creek, a roof chunk in every 400 m square
	# of it, 12 of them in a Deira lane's view, each a draw call. In GULF_ROOF_CHUNK squares, 3 or 4.)
	var gulf := String(map.data.get("style", "")) == "gulf"
	# (Riyadh too, Dec 16: Batha saw 19 of the 400 m squares, 19 draws for 7,000 triangles of roof.)
	var chunk := GULF_ROOF_CHUNK
	var gulf_style: Script = load("res://scenes/maps/styles/gulf.gd") if gulf else null
	# (Their coats, not the sand over them, from the plane: GulfStyle.ROOF_SAND_SETTLE.)
	# (And a neutral white plaster under the coats: grey_plaster_03 is beige, and every whitewashed
	# and concrete roof came out the walls' cream, Dec 21.)
	if gulf:
		mat = MapKit.building(gulf_style.ROOF_PLASTER, 2.0, "1k")
		if mat is ShaderMaterial:
			mat = mat.duplicate()
			(mat as ShaderMaterial).set_shader_parameter("sand_settle", gulf_style.ROOF_SAND_SETTLE)
	for b: Dictionary in map.data["buildings"]:
		var kind := String(b["kind"])
		if kind in ["mosque", "fort", "roof", "worship"]:
			continue
		var poly: PackedVector2Array = map._poly(b["poly"])
		if poly.size() < 3:
			continue
		if Geometry2D.is_polygon_clockwise(poly):
			poly.reverse()
		var fought := false
		for q in poly:
			fought = fought or play.grow(PLAY_CLEAR).has_point(q)
		var inner := Geometry2D.offset_polygon(poly, -0.25)
		if inner.size() != 1 or inner[0].size() < 3:
			continue
		var tops: Array = [inner[0]]
		var bounds := Rect2(poly[0], Vector2.ZERO)
		for q in poly:
			bounds = bounds.expand(q)
		var cut := true
		for hole in holes:
			if not bounds.has_point(hole[0]):
				continue
			var next: Array = []
			for t: PackedVector2Array in tops:
				for piece: PackedVector2Array in Geometry2D.clip_polygons(t, Geometry2D.offset_polygon(hole, 0.1)[0]):
					# (A hole wholly inside comes back as a hole: not drawn round, the coat left off.)
					if Geometry2D.is_polygon_clockwise(piece):
						cut = false
					else:
						next.append(piece)
			tops = next
		if not cut:
			continue
		var h := float(b.get("height", 3.5))
		var levels := maxi(int(b.get("levels", 1)), 1)
		var c := Vector2.ZERO
		for q in poly:
			c += q
		c /= poly.size()
		var hh := posmod(hash(Vector2i(roundi(c.x * 7.0), roundi(c.y * 7.0))), 1000000)
		var foot := absf(_area(poly))
		var finish := String(b.get("look", ""))
		var old := finish == "mud" or finish == ""
		var key := Vector2i(floori(c.x / chunk), floori(c.y / chunk))
		var st: SurfaceTool = tools.get(key)
		if st == null:
			st = SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			# (Each building's number for the shelling: its roof comes down with it, CityMap.collapse.)
			st.set_custom_format(0, SurfaceTool.CUSTOM_R_FLOAT)
			st.set_material(mat)
			tools[key] = st
		var fall_tag := Color(float(int(map.call("fall_of", b)) + 1), 0.0, 0.0, 0.0)
		st.set_custom(0, fall_tag)
		# The coat: the finish's colour, lighter or darker by up to 8%; a bare concrete roof now and
		# then on a new building.
		var coat: Color = ROOF_COATS.get(finish, ROOF_COATS[""])
		if not old and hh % 7 == 0:
			coat = CONCRETE
		# (Bur Dubai's and Deira's roofs: whitewash, concrete and bitumen sheet, styles/gulf.gd.)
		if gulf:
			coat = gulf_style.roof_coat(hh, old)
		coat = coat * (0.92 + float(hh / 11 % 17) / 100.0)
		coat.a = 1.0
		var y := h + ROOF_UP
		# (Bur Dubai's and Deira's courtyards: open wells cut into the roof, styles/gulf.gd.)
		var well := float(b.get("court", 0.0)) if gulf else 0.0
		var well_c := c
		if well > 0.0:
			well_c = Vector2(b["court_c"][0], b["court_c"][1])
			tops = gulf_style.cut_well(tops, well_c, well)
			counts["gulf_court_wells"] = int(counts.get("gulf_court_wells", 0)) + 1
		for top: PackedVector2Array in tops:
			var tris := Geometry2D.triangulate_polygon(top)
			for t in range(0, tris.size(), 3):
				_tri(st, Vector3(top[tris[t]].x, y, top[tris[t]].y), Vector3(top[tris[t + 1]].x, y, top[tris[t + 1]].y), Vector3(top[tris[t + 2]].x, y, top[tris[t + 2]].y), Vector3.UP, coat)
		counts["riyadh_roof_coats"] += 1
		# An old house round a courtyard: its yard open to the sky, the ground's colour seen down
		# in it (from the plane), in the middle of a big enough roof.
		var side := sqrt(foot)
		if well > 0.0:
			gulf_style.court_walls(st, well_c, well, y, h, coat)
		elif old and not fought and not gulf and foot >= 140.0 and hh % 3 != 0:
			var r := side * 0.17
			var sq := PackedVector2Array([c + Vector2(-r, -r), c + Vector2(r, -r), c + Vector2(r, r), c + Vector2(-r, r)])
			var all_in := true
			for q in sq:
				all_in = all_in and map._well_inside(q, poly, 2.0)
			if all_in:
				_box(st, Vector3(c.x, y, c.y), Vector3(r, 0.01, r), 0.0, YARD, false)
		if fought:
			continue
		if not gulf:
			var dkey := Vector2i(floori(c.x / DRESS_CHUNK), floori(c.y / DRESS_CHUNK))
			st = dress_tools.get(dkey)
			if st == null:
				st = SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				st.set_custom_format(0, SurfaceTool.CUSTOM_R_FLOAT)
				st.set_material(mat)
				dress_tools[dkey] = st
			st.set_custom(0, fall_tag)
		# The tanks, simply: the near ones (dress) stand round these, as far as they are drawn.
		var spots: Array = []
		if b.has("look") and kind in ["house", "commercial"]:
			spots = _tank_spots(map, poly, c, hh, foot, String(b["look"]) == "mud")
		for sp: Array in spots:
			var at: Vector2 = sp[0]
			if sp[1]:
				_prism(st, Vector3(at.x, h + 0.5, at.y), 0.76, 0.95, TANK_BLUE)
			else:
				_prism(st, Vector3(at.x, h + 0.62, at.y), 0.6, 1.3, TANK_WHITE)
			counts["riyadh_far_tanks"] += 1
		# A stair head on a roof of two storeys or more (the roof is reached from inside), on a
		# corner of the roof; air conditioning units in a row on a newer one.
		var turn := float(posmod(hh, 4)) * PI * 0.5 + _edge_angle(poly)
		var across := Vector2.from_angle(turn)
		var along := across.orthogonal()
		if levels >= 2 and hh % 5 < 3 and side > 7.0:
			var at := c + across * (side * 0.3) + along * (side * 0.22)
			if map._well_inside(at, poly, 1.8) and _clear_of(at, spots, 2.6) and not (well > 0.0 and gulf_style.in_court(b, at, 0.8)):
				var wall := coat * Color(0.93, 0.91, 0.9)
				_box(st, Vector3(at.x, h, at.y), Vector3(1.3, 2.4, 1.1), -turn, wall, true)
				counts["riyadh_stair_heads"] += 1
		if not old and side > 6.0:
			var n := clampi(int(foot / 90.0), 1, 4)
			for k in n:
				var at := c - across * (side * 0.28) + along * (float(k) - (n - 1) * 0.5) * 1.3
				if map._well_inside(at, poly, 0.9) and _clear_of(at, spots, 1.6) and not (well > 0.0 and gulf_style.in_court(b, at, 0.8)):
					_box(st, Vector3(at.x, h, at.y), Vector3(0.45, 0.65, 0.35), -turn, AC_GREY * (0.95 + float((hh + k) % 9) / 100.0), true)
					counts["riyadh_roof_acs"] += 1
	for key: Vector2i in tools:
		var mi := MeshInstance3D.new()
		mi.name = "RiyadhRoofs_%d_%d" % [key.x, key.y]
		mi.mesh = (tools[key] as SurfaceTool).commit(null, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		map.add_child(mi)
	for key: Vector2i in dress_tools:
		var centre := Vector3((float(key.x) + 0.5) * DRESS_CHUNK, 0.0, (float(key.y) + 0.5) * DRESS_CHUNK)
		var mesh := (dress_tools[key] as SurfaceTool).commit()
		if mesh.get_surface_count() == 0:
			continue
		# (Moved to the square's middle: a mesh's visible range is measured to where it stands.)
		var arrays := mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in verts.size():
			verts[i] -= centre
		arrays[Mesh.ARRAY_VERTEX] = verts
		var moved := ArrayMesh.new()
		# (With its buildings' numbers for the shelling, CityMap.FALL_FORMAT.)
		moved.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, CityMap.FALL_FORMAT)
		moved.surface_set_material(0, mat)
		var mi := MeshInstance3D.new()
		mi.name = "RiyadhRoofDress_%d_%d" % [key.x, key.y]
		mi.mesh = moved
		mi.position = centre
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = DRESS_SEEN
		map.add_child(mi)
	counts["riyadh_roof_meshes"] = tools.size()
	counts["riyadh_roof_dress_meshes"] = dress_tools.size()
	return counts


## Where a grown roof's water tanks stand: [spot, blue, k] each. One on a small roof, up to three on
## a block of flats, now and then none on an old mud house (dress and the far roofs both).
static func _tank_spots(map: Node3D, poly: PackedVector2Array, c: Vector2, hh: int, foot: float, old: bool) -> Array:
	var want := 0 if (old and hh % 5 < 2) else clampi(int(foot / 120.0) + 1, 1, 3)
	var reach := sqrt(foot) * 0.4
	var out: Array = []
	for k in want * 6:
		if out.size() >= want:
			break
		var at := c + Vector2.from_angle(float(posmod(hh * 7 + k * 131, 360)) * PI / 180.0) * reach * float(posmod(hh / 7 + k * 53, 100)) / 100.0
		if not map._well_inside(at, poly, 1.5):
			continue
		var clear := true
		for o: Array in out:
			clear = clear and (o[0] as Vector2).distance_to(at) >= 2.2
		if clear:
			out.append([at, posmod(hh / 3 + k, 3) == 0, k])
	return out


## True when `at` is `d` or more from every tank spot in `spots`.
static func _clear_of(at: Vector2, spots: Array, d: float) -> bool:
	for sp: Array in spots:
		if (sp[0] as Vector2).distance_to(at) < d:
			return false
	return true


## The direction of a footprint's longest wall (radians, from +x towards +z).
static func _edge_angle(poly: PackedVector2Array) -> float:
	var best := 0.0
	var angle := 0.0
	for i in poly.size():
		var e := poly[(i + 1) % poly.size()] - poly[i]
		if e.length() > best:
			best = e.length()
			angle = e.angle()
	return angle


## One triangle facing `n` (wound for it: Godot's front faces).
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, col: Color) -> void:
	if (b - a).cross(c - a).dot(n) > 0.0:
		var t := b
		b = c
		c = t
	for v: Vector3 in [a, b, c]:
		st.set_color(col)
		st.set_normal(n)
		st.add_vertex(v)


## A box standing on `base` (half its width and depth in x and z, its full height in y), turned by
## `yaw`; its four sides only with `sides` (else a flat patch, its top).
static func _box(st: SurfaceTool, base: Vector3, size: Vector3, yaw: float, col: Color, sides: bool) -> void:
	var bs := Basis(Vector3.UP, yaw)
	var x := bs * Vector3(size.x, 0.0, 0.0)
	var z := bs * Vector3(0.0, 0.0, size.z)
	var up := Vector3(0.0, size.y, 0.0)
	var corners: Array[Vector3] = [base - x - z, base + x - z, base + x + z, base - x + z]
	_tri(st, corners[0] + up, corners[1] + up, corners[2] + up, Vector3.UP, col)
	_tri(st, corners[0] + up, corners[2] + up, corners[3] + up, Vector3.UP, col)
	if not sides:
		return
	var shade := col * Color(0.9, 0.9, 0.9)
	for i in 4:
		var a := corners[i]
		var b := corners[(i + 1) % 4]
		var n := ((a + b) * 0.5 - base)
		n.y = 0.0
		n = n.normalized()
		_tri(st, a, b, b + up, n, shade)
		_tri(st, a, b + up, a + up, n, shade)


## A six-sided drum standing on `base`, radius `r` and `tall` high (a far tank).
static func _prism(st: SurfaceTool, base: Vector3, r: float, tall: float, col: Color) -> void:
	var up := Vector3(0.0, tall, 0.0)
	var side := col * Color(0.9, 0.9, 0.9)
	var ring: Array[Vector3] = []
	for i in 6:
		var a := TAU * i / 6.0
		ring.append(base + Vector3(cos(a), 0.0, sin(a)) * r)
	for i in 6:
		var a := ring[i]
		var b := ring[(i + 1) % 6]
		var n := ((a + b) * 0.5 - base).normalized()
		_tri(st, a, b, b + up, n, side)
		_tri(st, a, b + up, a + up, n, side)
		_tri(st, base + up, a + up, b + up, Vector3.UP, col)


## Riyadh's own cover in the fighting area's open squares (phase 3, Dec 14: the owner's brief asks
## for cover and tactical positions true to each place; city_map's groups are a military sandbag
## wall, concrete barriers and crates, the same in every city). city_map's _square_cover asks here
## for each group it sets down, on every machine (the server too): the same spot, the same group.
## In the old heart round Al-Masmak: a stub of a fallen mud wall, battered as the Najdi walls are,
## its top broken, a lump of it on the ground; a heap of gravel. Outside it: a half-built wall of
## cement blocks with its blocks stacked by it, the heap, and one time in two city_map's own.
## {} for city_map's own. Pieces and boxes as in city_map's COVER_GROUPS.
const COVER_MUD := {"pieces": [["riyadh_cover_mud_wall", 0.0, 0.0, 0.0, 0.0], ["riyadh_cover_mud_lump", 1.95, 0.0, 0.35, 0.6]],
	"boxes": [[-0.25, 0.53, 0.0, 2.5, 1.06, 0.52], [1.22, 0.37, 0.0, 0.48, 0.74, 0.5], [1.95, 0.17, 0.35, 0.6, 0.34, 0.5]]}
const COVER_BLOCKS := {"pieces": [["riyadh_cover_block_wall", 0.0, 0.0, 0.0, 0.0]],
	"boxes": [[0.0, 0.6, 0.0, 2.45, 1.2, 0.22], [1.8, 0.3, 0.3, 0.84, 0.6, 0.42]]}
const COVER_HEAP := {"pieces": [["riyadh_cover_heap", 0.0, 0.0, 0.0, 0.0]],
	"boxes": [[0.0, 0.35, 0.0, 2.6, 0.7, 1.7], [0.0, 0.8, 0.0, 1.3, 0.5, 0.9]]}
static func cover_group(spot: Vector2, h: int) -> Dictionary:
	var r := posmod(h / 13, 6)
	if spot.distance_to(OLD_HEART) < OLD_HEART_R * 0.55:
		return COVER_MUD if r < 4 else COVER_HEAP
	if r < 2:
		return COVER_BLOCKS
	if r == 2:
		return COVER_HEAP
	return {}


static var _cover_meshes := {}
## The meshes of Riyadh's cover, by the names in the groups above; null for another name.
static func cover_mesh(name: String) -> Mesh:
	if _cover_meshes.has(name):
		return _cover_meshes[name]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mat: Material
	match name:
		"riyadh_cover_mud_wall":
			# One run of wall, wider at the foot than at the top, its top worn uneven: lumps of it
			# still standing along the top, the far end fallen lower.
			_frustum(st, Vector3(-0.25, 0.0, 0.0), Vector2(1.25, 0.28), Vector2(1.22, 0.21), 0.98, Color.WHITE)
			_frustum(st, Vector3(1.22, 0.0, 0.0), Vector2(0.24, 0.27), Vector2(0.16, 0.2), 0.74, Color.WHITE)
			for bump: Array in [[-1.05, 0.38, 0.14], [-0.35, 0.3, 0.08], [0.4, 0.42, 0.17]]:
				_frustum(st, Vector3(bump[0], 0.96, 0.0), Vector2(bump[1], 0.2), Vector2(float(bump[1]) * 0.7, 0.15), bump[2], Color.WHITE)
			mat = MapKit.pbr("najdi_mud_plaster", 2.2, "1k", Color(0.95, 0.9, 0.84))
		"riyadh_cover_mud_lump":
			_frustum(st, Vector3.ZERO, Vector2(0.3, 0.25), Vector2(0.22, 0.17), 0.34, Color.WHITE)
			mat = MapKit.pbr("najdi_mud_plaster", 2.2, "1k", Color(0.9, 0.84, 0.78))
		"riyadh_cover_block_wall":
			# Cement blocks 40 x 20 cm a little apart, six courses, the top one half laid, every other
			# course set off by half a block; and a stack of them by it.
			for row in 6:
				var shift := 0.2 if row % 2 == 1 else 0.0
				var count := 3 if row == 5 else 6
				for k in count:
					var x := -1.2 + 0.2 + k * 0.4 + shift
					if x > 1.21:
						continue
					_box(st, Vector3(x, row * 0.2, 0.0), Vector3(0.195, 0.195, 0.1), 0.0, Color.WHITE, true)
			for row in 3:
				for k in 2:
					for j in 2:
						_box(st, Vector3(1.6 + k * 0.41, row * 0.2, 0.2 + j * 0.205), Vector3(0.2, 0.195, 0.1), 0.0, Color.WHITE, true)
			mat = MapKit.pbr("concrete_wall_008", 1.0, "1k", Color(0.78, 0.77, 0.74))
		"riyadh_cover_heap":
			# A ring at the foot, one part way up and a small one at the top, each a little uneven.
			var rings := [[0.0, 1.0], [0.5, 0.72], [0.86, 0.36]]
			var pts: Array = []
			for ring: Array in rings:
				var row: Array[Vector3] = []
				for k in 10:
					var a := TAU * k / 10.0
					var j := 1.0 + 0.08 * sin(a * 3.0 + float(ring[0]) * 5.0)
					row.append(Vector3(cos(a) * 1.55 * float(ring[1]) * j, float(ring[0]) * (1.0 + 0.05 * cos(a * 2.0)), sin(a) * 1.05 * float(ring[1]) * j))
				pts.append(row)
			for i in 2:
				var lo: Array[Vector3] = pts[i]
				var hi: Array[Vector3] = pts[i + 1]
				for k in 10:
					var m := (k + 1) % 10
					var n := (lo[k] + lo[m]) * 0.5
					n.y = 0.7 if i == 0 else 1.6
					n = n.normalized()
					_tri(st, lo[k], lo[m], hi[m], n, Color.WHITE)
					_tri(st, lo[k], hi[m], hi[k], n, Color.WHITE)
			var top: Array[Vector3] = pts[2]
			var peak := Vector3(0.0, 0.96, 0.0)
			for k in 10:
				_tri(st, top[k], top[(k + 1) % 10], peak, Vector3.UP, Color.WHITE)
			mat = MapKit.pbr("dry_ground_rocks", 1.4, "1k", Color(0.78, 0.7, 0.6))
		_:
			_cover_meshes[name] = null
			return null
	st.generate_normals()
	var mesh := st.commit()
	mesh.surface_set_material(0, mat)
	_cover_meshes[name] = mesh
	return mesh


## A block on `base`, `lo` half its width and depth at the foot, `hi` at the top, `tall` high.
static func _frustum(st: SurfaceTool, base: Vector3, lo: Vector2, hi: Vector2, tall: float, col: Color) -> void:
	var foot: Array[Vector3] = [base + Vector3(-lo.x, 0.0, -lo.y), base + Vector3(lo.x, 0.0, -lo.y), base + Vector3(lo.x, 0.0, lo.y), base + Vector3(-lo.x, 0.0, lo.y)]
	var head: Array[Vector3] = [base + Vector3(-hi.x, tall, -hi.y), base + Vector3(hi.x, tall, -hi.y), base + Vector3(hi.x, tall, hi.y), base + Vector3(-hi.x, tall, hi.y)]
	_tri(st, head[0], head[1], head[2], Vector3.UP, col)
	_tri(st, head[0], head[2], head[3], Vector3.UP, col)
	for i in 4:
		var j := (i + 1) % 4
		var n := (foot[i] + foot[j]) * 0.5 - base
		n.y = 0.0
		n = n.normalized()
		_tri(st, foot[i], foot[j], head[j], n, col)
		_tri(st, foot[i], head[j], head[i], n, col)


## More of Riyadh's cover where the fighting area's open ground had none (phase 3, Dec 14): after
## city_map's grid (_square_cover), a 6 m sweep of the fighting area finds ground that is more than
## FILL_EXPOSED metres from every cover group and every building (13% of its open ground: patches of
## 600 to 1,200 m2, most near its edges), and sets one of the groups above down there, where
## city_map's own rule for open ground allows it (_open_square: clear of streets' lines, doors, cars,
## props and water). Run on every machine, the server too, in the same order: the same cover for
## everyone. Returns how many groups.
const FILL_STEP := 6.0
const FILL_EXPOSED := 16.0
static func fill_cover(map: Node3D, picks: Dictionary, body: StaticBody3D) -> int:
	var made := 0
	var half: Vector2 = map.play_half()
	var pc: Vector2 = map._play_centre
	var x := pc.x - half.x + FILL_STEP * 0.5
	while x < pc.x + half.x:
		var z := pc.y - half.y + FILL_STEP * 0.5
		while z < pc.y + half.y:
			var spot := Vector2(x, z)
			z += FILL_STEP
			if not _exposed(map, spot) or _streetside(map, spot) or not map._open_square(spot) or map.in_no_combat(Vector3(spot.x, 0.0, spot.y)):
				continue
			var h := hash(Vector2i(roundi(spot.x), roundi(spot.y)))
			var group: Dictionary = cover_group(spot, h)
			if group.is_empty():
				group = COVER_BLOCKS if posmod(h / 7, 2) == 0 else COVER_HEAP
			var turn := float(posmod(h / 11, 628)) / 100.0
			var basis := Basis(Vector3.UP, turn)
			for piece: Array in group["pieces"]:
				var at := Vector3(spot.x, 0.0, spot.y) + basis * Vector3(piece[1], 0.0, piece[3])
				map._add_pick(picks, piece[0], Transform3D(Basis(Vector3.UP, turn + float(piece[4])), at + Vector3(0.0, piece[2], 0.0)), true)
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
			made += 1
		x += FILL_STEP
	return made


## More than FILL_EXPOSED metres from every cover group and from every building (eight ways round).
static func _exposed(map: Node3D, p: Vector2) -> bool:
	for sp: Vector2 in map.cover_spots:
		if sp.distance_squared_to(p) < FILL_EXPOSED * FILL_EXPOSED:
			return false
	var r := 2.0
	while r < FILL_EXPOSED:
		for k in 8:
			if map._in_building(p + Vector2.from_angle(k * PI / 4.0) * r):
				return false
		r += 2.0
	return true


## On a footway or a median: a street's surface within FILL_KERB metres, or streets close on two
## opposite sides (a gravel heap on Al-Batha's median read wrong; the squares and yards are the
## open ground this is for).
const FILL_KERB := 4.0
const FILL_MEDIAN := 14.0
static func _streetside(map: Node3D, p: Vector2) -> bool:
	for k in 8:
		if map._on_street(p + Vector2.from_angle(k * PI / 4.0) * FILL_KERB):
			return true
	for k in 4:
		var d := Vector2.from_angle(k * PI / 4.0)
		var one := false
		var two := false
		var r := FILL_KERB + 2.0
		while r <= FILL_MEDIAN:
			one = one or map._on_street(p + d * r)
			two = two or map._on_street(p - d * r)
			r += 2.0
		if one and two:
			return true
	return false


## White gypsum on about half the houses, as Najd's builders finished them: the teeth of the parapet tipped with
## it, a band round each window with three small triangles over it, a zigzag line under the top floor.
const GYPSUM := Color(0.80, 0.77, 0.69)
const GYPSUM_SHARE := 52
static func gypsum(poly: PackedVector2Array) -> bool:
	return HousePaint.OWN and posmod(hash(Vector2i(roundi(poly[0].x * 2.0), roundi(poly[0].y * 2.0))), 100) < GYPSUM_SHARE


static func gypsum_wall(map: CityMap, st: SurfaceTool, a: Vector2, dir: Vector2, out: Vector2, edge: float, h: float, floors: int, floor_h: float, w: Array, count: int, door_wall: bool, shops: bool, painted: Array, open_upper: bool) -> void:
	var o3 := Vector3(out.x, 0.0, out.y)
	var d3 := Vector3(dir.x, 0.0, dir.y)
	var top := h + CityMap.PARAPET
	var teeth := floori(edge / 0.9)
	for k in teeth:
		var c := a + dir * ((k + 0.5) / teeth * edge)
		var m := Vector3(c.x, top, c.y) + o3 * 0.015
		_white(st, m - d3 * 0.153 + Vector3.UP * 0.25, m + d3 * 0.153 + Vector3.UP * 0.25, m + Vector3.UP * 0.552, o3)
	for f in mini(floors, 3):
		var y0: float = f * floor_h + float(w[2])
		if y0 + float(w[1]) > h - 0.3 or (f == 0 and shops) or (f == 1 and open_upper and not door_wall):
			continue
		for k in count:
			var t := (k + 0.5) / count * edge
			if f == 0 and ((door_wall and absf(t - edge * 0.5) < 1.6) or (not painted.is_empty() and t > float(painted[0]) - 0.6 and t < float(painted[1]) + 0.6)):
				continue
			var c := a + dir * t
			if map.beside_height(c, out) > y0 - 0.3:
				continue
			var hw := float(w[0]) * 0.5 + 0.13
			var m := Vector3(c.x, y0 + float(w[1]) * 0.5, c.y) + o3 * 0.018
			var hh := float(w[1]) * 0.5 + 0.13
			for side: float in [-1.0, 1.0]:
				map._face(st, m + d3 * side * (hw + 0.05), o3, Vector3.UP, 0.05, hh + 0.10, GYPSUM)
				map._face(st, m + Vector3.UP * side * (hh + 0.05), o3, Vector3.UP, hw, 0.05, GYPSUM)
			for j: float in [-1.0, 0.0, 1.0]:
				var b := m + d3 * j * hw * 0.68 + Vector3.UP * (hh + 0.15)
				_white(st, b - d3 * hw * 0.26, b + d3 * hw * 0.26, b + Vector3.UP * 0.24, o3)


static func _white(st: SurfaceTool, l: Vector3, r: Vector3, tip: Vector3, n: Vector3) -> void:
	for v: Vector3 in ([l, r, tip] if (r - l).cross(tip - l).dot(n) < 0.0 else [r, l, tip]):
		st.set_color(GYPSUM)
		st.set_normal(n)
		st.add_vertex(v)
