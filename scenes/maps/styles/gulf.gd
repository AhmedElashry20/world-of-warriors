extends RefCounted
## The Gulf districts (data/maps/dubai.json: Al Fahidi and Bastakiya, data/maps/deira.json: Deira's
## souqs) grown into big cities (the owner, Dec 12: "the cities big, not small"): the generated
## land and water round the real district (data/maps_grow/<city>.json, made by
## tools/maps/gulf_grow.py) added when the map is loaded, so everything that builds a district
## (houses, doors, rooms, sidewalks, props, the skyline kept off it) builds the new streets and
## blocks as well. The fighting area stays where the real map had it ("focus").
##
## Dubai Creek comes with it: the importer's outline was cut by the district's box and dropped by
## the map as a flood, so neither district had any water. The grown file's water takes its place.
##
## Every generated building carries "gulf": "coral" (the old coral-stone and gypsum houses, round
## the fighting area's middle), "block" (the 1970s-90s blocks), "shops" (shop rows on the wide
## streets), "tower" (the newer city's towers at the outer edge) or "mosque"; all but the coral
## houses and mosques carry "look", the plaster finish riyadh_city.gd's look() picks.

const GROW := "res://data/maps_grow/%s.json"


## Adds the generated water, streets and buildings to `data` (a district's map, as load_data read
## it), the new size and the fighting area's middle; the real streets the new ones cross get their
## corner there. Nothing when the district has no grown file.
static func grow(city_name: String, data: Dictionary) -> void:
	var f := FileAccess.open(GROW % city_name, FileAccess.READ)
	if f == null or data.is_empty():
		return
	var g: Variant = JSON.parse_string(f.get_as_text())
	if not g is Dictionary:
		return
	var streets: Array = data["streets"]
	var corners: Dictionary = g.get("street_corners", {})
	for k: String in corners:
		var i := int(k)
		if i >= 0 and i < streets.size():
			(streets[i] as Dictionary)["pts"] = corners[k]
	streets.append_array(g["streets"])
	# (The district's own buildings with a shop inside on OpenStreetMap: shops below, gulf_osm.py.)
	var own: Array = data["buildings"]
	for i: Variant in g.get("real_shops", []):
		if int(i) >= 0 and int(i) < own.size():
			(own[int(i)] as Dictionary)["shops"] = 1
	# (Modern districts: the owner's rule, no real business names anywhere. The district's towers,
	# hotels and offices go nameless; mosques, the fort and the heritage houses keep theirs.)
	if String(data.get("style", "")) == "gulf_modern":
		_arch_tower(city_name, own, data)
		for b: Dictionary in own:
			if String(b["kind"]) in ["mosque", "fort", "public", "worship"] or String(b.get("name", "")) == "House of Artisans":
				continue
			b.erase("name")
			b.erase("name_ar")
	own.append_array(g["buildings"])
	data["water"] = g.get("water", [])
	data["size"] = g["size"]
	data["focus"] = g["focus"]
	data["grown"] = true
	data["gulf_grown"] = true
	data["gulf_far"] = g.get("far", [])
	data["modern_landmarks"] = g.get("landmarks", [])


## How far past the grown city the footprints' boxes stand in for the skyline's (gulf_real.RING).
const FAR_RING := 700.0


## The skyline's squares the city round the grown one takes (no block of the importer's grid there).
static func far_rect(map: Node) -> Rect2:
	var size: Array = map.data["size"]
	var half := Vector2(float(size[0]), float(size[1])) * 0.5 + Vector2(FAR_RING, FAR_RING)
	return Rect2(-half, half * 2.0)


## The city round the grown one, out to FAR_RING metres (the owner, Dec 12: from the plane a real
## city, not squares): each Microsoft footprint there as its turned box, its height from the
## importer's grid, in the skyline's own meshes (`put` picks the slice's SurfaceTool). The boxes
## standing in a tall building's square (`taken`) or in the water are left out. Returns how many.
static func far_ring(map: Node, put: Callable, chunks: Dictionary, colours: Array, taken: Dictionary, sky: Dictionary) -> int:
	var cell := float(sky["cell"])
	var origin := Vector2(sky["origin"][0], sky["origin"][1])
	var n := 0
	for f: Array in map.data.get("gulf_far", []):
		var mid := Vector2(float(f[0]), float(f[1]))
		if taken.has(Vector2i(floori((mid.x - origin.x) / cell), floori((mid.y - origin.y) / cell))) or map._in_water(mid):
			continue
		var u := Vector2.from_angle(float(f[4]))
		var v := Vector2(-u.y, u.x)
		var hu := u * float(f[2]) * 0.5
		var hv := v * float(f[3]) * 0.5
		var poly := PackedVector2Array([mid - hu - hv, mid + hu - hv, mid + hu + hv, mid - hu + hv])
		var h := hash(Vector2i(int(mid.x), int(mid.y)))
		var col: Color = map._sky_colour(colours[posmod(h, colours.size())])
		var top := maxf(snappedf(float(f[5]), map.SKY_FLOOR), map.SKY_FLOOR)
		map._sky_prism(put.call(chunks, mid), poly, 0.0, top, col.darkened(float(h & 255) / 255.0 * 0.12))
		n += 1
	return n


## The streets seen from far off (from the plane, the owner Dec 12): every street of the grown city
## as a plain flat strip, in FLAT_CHUNK squares like the near streets (CityMap._streets), each
## shown from where its near one stops (CityMap.set_view sets their range): the near ones end
## at twice the detail distance and the city was boxes on bare sand past that. One material,
## vertex colours, lifted with the distance as the water is (no flicker on the ground far off).
## Clients only.
static func far_streets(map: Node) -> Array:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://scenes/maps/far_street.gdshader")
	var tools := {}
	var road := Color(0.33, 0.32, 0.31)
	var paved := Color(0.6, 0.55, 0.48)
	for s: Dictionary in map.data["streets"]:
		var kind := String(s["kind"])
		if kind in ["footway", "path", "steps", "track", "cycleway"]:
			continue
		var main := kind.trim_suffix("_link") in ["motorway", "trunk", "primary", "secondary", "tertiary"]
		var col := road if main or kind in ["residential", "service", "unclassified"] else paved
		var pts: Array = s["pts"]
		var hw := float(s["width"]) * 0.5
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			if a.distance_to(b) < 0.5 or map._in_water(a.lerp(b, 0.5)):
				continue
			var key := Vector2i(floori(a.x / map.FLAT_CHUNK), floori(a.y / map.FLAT_CHUNK))
			var st: SurfaceTool = tools.get(key)
			if st == null:
				st = SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				st.set_material(mat)
				tools[key] = st
			var side := (b - a).normalized().orthogonal() * hw
			# (A little longer at each end: the joints between pieces show no gap.)
			var along := (b - a).normalized() * minf(hw, 3.0)
			var q := [a - along - side, b + along - side, b + along + side, a - along + side]
			for k: int in [0, 1, 2, 0, 2, 3]:
				st.set_normal(Vector3.UP)
				st.set_color(col)
				st.add_vertex(Vector3(q[k].x, 0.02, q[k].y))
	var out: Array = []
	for key: Vector2i in tools:
		var mi := MeshInstance3D.new()
		mi.name = "FarStreets_%d_%d" % [key.x, key.y]
		mi.mesh = (tools[key] as SurfaceTool).commit()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		map.add_child(mi)
		var ab := mi.get_aabb()
		out.append([mi, maxf(ab.size.x, ab.size.z) * 0.5])
	return out


## Whether a house of `foot` m² standing at `c` carries a wind tower (barjeel): half the coral
## houses, a third of the real map's houses (the rule the district had), never a block or a tower.
static func wind_tower(b: Dictionary, c: Vector2, foot: float) -> bool:
	if foot <= 50.0 or foot >= 500.0:
		return false
	var kind := String(b.get("gulf", ""))
	if kind == "coral":
		return posmod(int(c.x * 7.0 + c.y * 13.0), 2) == 0
	if kind != "":
		return false
	return posmod(int(c.x * 7.0 + c.y * 13.0), 3) == 0


## The creek's boats (props_gulf.py's models): abras moored bow-on to the bank side by side in
## rows, and trading dhows tied up along it, one or two abreast, as at the Deira and Bur Dubai
## wharves. On the deep water near the fighting area, never under a street (the floating bridge)
## or on another boat. Drawn as instances, presentation only (no collision: they float out in
## the water a swimmer reaches only at the bank), on clients. Returns the counts.
const BOATS := {
	# length, beam, draught (the mesh's keel under its waterline)
	"gulf_abra_01": [10.0, 2.6, 0.62],
	"gulf_dhow_01": [20.0, 5.6, 1.68],
}
## How far out from the fighting area's middle the wharves are lined (m), the spacing of the
## moorings along the bank, and the most of each.
const BOATS_REACH := 520.0
const BOATS_STEP := 34.0
const BOATS_MAX := {"gulf_abra_01": 60, "gulf_dhow_01": 26}
## How far each is drawn (m): big, seen across the creek.
const BOATS_FAR := [220.0, 300.0, 420.0, 520.0]


static func boats(map: Node3D) -> Dictionary:
	var counts := {"abras": 0, "dhows": 0}
	if map.server_only or not map.data.get("gulf_grown", false):
		return counts
	var centre: Vector2 = map._play_centre
	var picks := {"gulf_abra_01": [] as Array[Transform3D], "gulf_dhow_01": [] as Array[Transform3D]}
	var taken: Array[PackedVector2Array] = []
	var segs := _street_segments(map, centre, BOATS_REACH + 60.0)
	var surface := CityMap.water_level_at(100.0)
	var turn := 0
	for e: Array in map._deep_water:
		var ring: PackedVector2Array = e[1]
		var carry := 0.0
		for i in ring.size():
			var a := ring[i]
			var b := ring[(i + 1) % ring.size()]
			var length := a.distance_to(b)
			if length < 1.0:
				continue
			var d := (b - a) / length
			var t := BOATS_STEP - carry
			while t < length:
				var q := a + d * t
				t += BOATS_STEP
				if q.distance_to(centre) > BOATS_REACH:
					continue
				var n := Vector2(-d.y, d.x)
				if not map._in_water(q + n * 6.0):
					n = -n
				if not map._in_water(q + n * 6.0):
					continue
				turn += 1
				if turn % 3 != 0:
					# A row of abras, bow to the bank.
					var abra_l: float = BOATS["gulf_abra_01"][0]
					for k in 5:
						var at: Vector2 = q + d * (float(k) - 2.0) * 3.1 + n * (abra_l * 0.5 + 1.2)
						_moor(map, picks, taken, segs, "gulf_abra_01", at, -n, surface)
				else:
					# A dhow along the bank, and now and then a second tied up outside it.
					var dhow_b: float = BOATS["gulf_dhow_01"][1]
					var at: Vector2 = q + n * (dhow_b * 0.5 + 1.5)
					if _moor(map, picks, taken, segs, "gulf_dhow_01", at, d, surface) and turn % 2 == 0:
						_moor(map, picks, taken, segs, "gulf_dhow_01", at + n * (dhow_b + 0.6), -d, surface)
			carry = length - (t - BOATS_STEP)
	var settings: Node = map.get_tree().root.get_node_or_null("Settings") if map.is_inside_tree() else null
	var level := clampi(int(settings.graphics) if settings else 1, 0, 3)
	var no_tints: Array[Color] = []
	for m: String in picks:
		var xforms: Array[Transform3D] = picks[m]
		if xforms.is_empty():
			continue
		var mesh := MapKit.merged_mesh(m)
		if mesh == null:
			push_warning("GulfStyle: boat model missing: %s" % m)
			continue
		map._instances(mesh, xforms, BOATS_FAR[level], level >= 2, 0.0, no_tints)
	counts["abras"] = (picks["gulf_abra_01"] as Array).size()
	counts["dhows"] = (picks["gulf_dhow_01"] as Array).size()
	return counts


## A boat of `model` with its middle at `at` and its bow toward `dir`, when the whole hull is on
## deep water, clear of the other boats and of any street over the water. True when moored.
static func _moor(map: Node3D, picks: Dictionary, taken: Array[PackedVector2Array], segs: Array, model: String, at: Vector2, dir: Vector2, surface: float) -> bool:
	var spec: Array = BOATS[model]
	if (picks[model] as Array).size() >= int(BOATS_MAX[model]):
		return false
	var half_l: float = spec[0] * 0.5
	var half_b: float = spec[1] * 0.5
	var side := Vector2(-dir.y, dir.x)
	for p in [at, at + dir * half_l, at - dir * half_l, at + side * half_b + dir * half_l * 0.6, at - side * half_b + dir * half_l * 0.6,
			at + side * half_b - dir * half_l * 0.6, at - side * half_b - dir * half_l * 0.6]:
		if not map._in_water(p):
			return false
	# (Its outline a little inside the hull, so the abras' rows lie side by side.)
	var hl := half_l - 0.1
	var hb := half_b - 0.15
	var hull := PackedVector2Array([at - dir * hl - side * hb, at + dir * hl - side * hb, at + dir * hl + side * hb, at - dir * hl + side * hb])
	for o: PackedVector2Array in taken:
		if o[0].distance_to(at) < 30.0 and not Geometry2D.intersect_polygons(o, hull).is_empty():
			return false
	for s: Array in segs:
		if Geometry2D.get_closest_point_to_segment(at, s[0], s[1]).distance_to(at) < half_l + float(s[2]) * 0.5 + 2.0:
			return false
	taken.append(hull)
	var angle := atan2(-dir.y, dir.x)
	var hash_tilt := float(posmod(int(at.x * 13.0 + at.y * 7.0), 7) - 3) * 0.004
	var basis := Basis(Vector3.UP, angle) * Basis(Vector3.RIGHT, hash_tilt)
	(picks[model] as Array).append(Transform3D(basis, Vector3(at.x, surface - float(spec[2]), at.y)))
	return true


## The streets near the fighting area as [a, b, width] segments (a bridge's deck over the creek).
static func _street_segments(map: Node3D, centre: Vector2, reach: float) -> Array:
	var out: Array = []
	for s: Dictionary in map.data["streets"]:
		var pts: Array = s["pts"]
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			if a.distance_to(centre) > reach and b.distance_to(centre) > reach:
				continue
			out.append([a, b, float(s["width"])])
	return out


## Whether a house is one of the old coral-stone ones: the generated coral houses, and the real
## map's low houses (two floors at most: Bastakiya's and old Deira's).
static func coral(b: Dictionary) -> bool:
	var kind := String(b.get("gulf", ""))
	if kind != "":
		return kind == "coral"
	return int(b.get("levels", 1)) <= 2


## Their walls: sand-coloured gypsum plaster fallen off in patches over the coral stone under it
## (the sets Jeddah's Al-Balad already uses, so nothing new on the phone), warmer than Jeddah's
## whitewash.
## (Smooth sand plaster now, the coral stone showing in a few worn places: the rough white set's
## dark flakes all over read as a ruin, where Bastakiya's restored houses are a clean sand colour.)
## Qasr Al Hosn's walls: limed white over the coral stone, a little warm (CityMap._walled_fort).
const FORT_LIME := Color(0.95, 0.93, 0.89)


## Its wall: the white lime over coral stone, the stone showing through in patches (coral_wall's
## set, limed: that one alone came out a brown mud fort).
static func fort_lime() -> Material:
	return MapKit.building("grey_plaster_03", 2.0, "1k", Color(0.9, 0.88, 0.83), "plaster_stone_wall_02", 0.55, 0.18, Color(0.93, 0.88, 0.78))


static func coral_wall() -> Material:
	return MapKit.building("grey_plaster_03", 2.0, "1k", Color(0.97, 0.86, 0.68), "plaster_stone_wall_02", 0.0, 0.18, Color(0.9, 0.84, 0.72))


## A grown building's wall finish ("look"): the towers' blue-grey glass curtain walls ("glass"),
## else riyadh_city.gd's plasters (the same sets: nothing new on the phone).
static func look(name: String, mat: Material) -> Material:
	# (Smooth, the newer towers' glass and cladding: the rough white set came out a grey rock.)
	if name == "glass":
		return MapKit.building("grey_plaster_03", 3.0, "1k", Color(0.74, 0.84, 0.9))
	# (White paint, limed in the shader as Tripoli's: riyadh_city's rough white came out a grey,
	# flaked rock across Deira.)
	if name == "white":
		return MapKit.building("grey_plaster_03", 2.0, "1k", Color(1.0, 0.98, 0.94), "", 0.7)
	return load("res://scenes/maps/styles/riyadh_city.gd").look(name, mat)


## Shops on the ground floor (CityMap._shopfront, _shopfront_signs: glass bays under a coloured
## band, signs over about half, roller shutters over some), as Deira's streets and Bur Dubai's souq
## have them nearly door to door (the owner, Dec 12: "when you land in a city, as if you were really
## there"): every house or commercial building of two floors or more, but the old coral houses (the
## generated ones, and Bastakiya's own, HERITAGE in Dubai's frame: lanes of courtyard houses and
## museums, no shops).
const HERITAGE := {"dubai": Rect2(20.0, -200.0, 300.0, 270.0)}


static func shop_building(map: Node, b: Dictionary) -> bool:
	if String(b.get("kind", "")) not in ["house", "commercial"] or int(b.get("levels", 1)) < 2:
		return false
	var kind := String(b.get("gulf", ""))
	# (A shop inside it on OpenStreetMap: shops below, even an old house's.)
	if kind == "coral" and not b.has("shops"):
		return false
	if kind == "":
		var r: Rect2 = HERITAGE.get(String(map.city), Rect2())
		if r.has_area() and r.has_point(_mid(b["poly"])):
			return false
	return true


## The same from what CityMap._facade has (its outline, in either order): the buildings that
## shop_building keeps, found by their outline's middle (kept on the map at the first ask).
static func shops(map: Node, poly: PackedVector2Array, floors: int, kind: String, floor_h: float) -> bool:
	if floors < 2 or floor_h < 2.9 or kind not in ["house", "commercial"]:
		return false
	# (In the map's data, not its meta: the facades are drawn on other threads, which may not
	# touch the node itself. CityMap.build keeps them before.)
	var data: Dictionary = map.data
	if not data.has("gulf_shop_keys"):
		var keys := {}
		for b: Dictionary in data["buildings"]:
			if shop_building(map, b):
				keys[_key(_mid(b["poly"]))] = true
		data["gulf_shop_keys"] = keys
	var s := Vector2.ZERO
	for q in poly:
		s += q
	return (data["gulf_shop_keys"] as Dictionary).has(_key(s / poly.size()))


## The modern districts' shops (Abu Dhabi, Al-Olaya, Al-Hamra): the real district's blocks of three
## floors or more all have them (CityMap._facade); a grown one only where gulf_modern_grow.py marked
## it ("shops": a shop inside it on OpenStreetMap, or a block on a main road), not every tower and
## villa block in the city.
static func modern_shops(b: Dictionary) -> bool:
	return String(b.get("src", "")) != "gen" or b.has("shops")


## The same from the facade's outline: the grown buildings without shops, by their middle (kept in
## the map's data at the first ask, before the facades are drawn on other threads).
static func modern_shops_at(map: Node, poly: PackedVector2Array) -> bool:
	var data: Dictionary = map.data
	if not data.has("modern_no_shop_keys"):
		var keys := {}
		for b: Dictionary in data["buildings"]:
			if not modern_shops(b):
				keys[_key(_mid(b["poly"]))] = true
		data["modern_no_shop_keys"] = keys
	if poly.is_empty():
		return false
	var s := Vector2.ZERO
	for q in poly:
		s += q
	return not (data["modern_no_shop_keys"] as Dictionary).has(_key(s / poly.size()))


static func _mid(pts: Array) -> Vector2:
	var s := Vector2.ZERO
	for q: Array in pts:
		s += Vector2(float(q[0]), float(q[1]))
	return s / maxf(1.0, pts.size())


static func _key(p: Vector2) -> String:
	return "%d_%d" % [roundi(p.x * 4.0), roundi(p.y * 4.0)]


## Deira's Gold Souk as it stands: its lanes ("Gold Souk" in the map) under a roof of dark timber
## beams and pale panels on posts, a little over the shops' bands (GOLD_ROOF_Y), and a gateway at
## each end of the main lane with its name over it in gold, سوق الذهب. Its roof is solid (a
## parachute lands on it). Drawn on clients; the roof's collision everywhere. Returns the lanes' metres.
const GOLD_ROOF_Y := 5.4
const GOLD_SPAN := 7.0
const GOLD_BEAM := 1.8
static func gold_souk(map: Node3D) -> float:
	var lanes: Array = []
	for s: Dictionary in map.data["streets"]:
		if String(s.get("name", "")) == "Gold Souk":
			lanes.append(s["pts"])
	if lanes.is_empty():
		return 0.0
	var body := StaticBody3D.new()
	body.name = "GoldSoukRoof"
	body.set_meta("surface", 2)
	map.add_child(body)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var timber := Color(0.27, 0.17, 0.1)
	var panel := Color(0.86, 0.8, 0.68)
	var total := 0.0
	var longest: Array = []
	for pts: Array in lanes:
		if pts.size() > longest.size():
			longest = pts
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var run := a.distance_to(b)
			if run < 0.5:
				continue
			total += run
			var d := (b - a) / run
			var n := Vector2(-d.y, d.x)
			var mid := (a + b) * 0.5
			var yaw := atan2(d.x, d.y)
			# The panels: a shallow ridge along the lane, a little longer than the run (no gaps at bends).
			var half := GOLD_SPAN * 0.5
			var a0 := a - d * 0.6
			var b0 := b + d * 0.6
			var ridge := GOLD_ROOF_Y + 0.7
			_quad(st, _v(a0 + n * half, GOLD_ROOF_Y), _v(b0 + n * half, GOLD_ROOF_Y), _v(b0, ridge), _v(a0, ridge), panel)
			_quad(st, _v(a0, ridge), _v(b0, ridge), _v(b0 - n * half, GOLD_ROOF_Y), _v(a0 - n * half, GOLD_ROOF_Y), panel)
			# The beams across it and the posts under every other one.
			var k := 0
			var t := 0.0
			while t <= run:
				var p := a + d * t
				_box(st, _v(p, ridge - 0.08), Vector3(GOLD_SPAN + 0.3, 0.22, 0.2), yaw, timber)
				if k % 2 == 0:
					for side: float in [-1.0, 1.0]:
						var q := p + n * side * (half - 0.25)
						if not map._in_building(q):
							_box(st, _v(q, GOLD_ROOF_Y * 0.5), Vector3(0.22, GOLD_ROOF_Y, 0.22), yaw, timber)
				k += 1
				t += GOLD_BEAM
			var shape := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(GOLD_SPAN, 0.3, run + 1.2)
			shape.shape = box
			shape.transform = Transform3D(Basis(Vector3.UP, yaw), _v(mid, GOLD_ROOF_Y + 0.4))
			body.add_child(shape)
	if map.server_only:
		return total
	# The gateways at the main lane's two ends.
	for end in 2:
		var p0 := Vector2(longest[0][0], longest[0][1]) if end == 0 else Vector2(longest[-1][0], longest[-1][1])
		var p1 := Vector2(longest[1][0], longest[1][1]) if end == 0 else Vector2(longest[-2][0], longest[-2][1])
		var d := (p1 - p0).normalized()
		var n := Vector2(-d.y, d.x)
		var yaw := atan2(d.x, d.y)
		var gold := Color(0.78, 0.6, 0.24)
		for side: float in [-1.0, 1.0]:
			_box(st, _v(p0 + n * side * (GOLD_SPAN * 0.5), GOLD_ROOF_Y * 0.5 + 0.4), Vector3(0.7, GOLD_ROOF_Y + 0.8, 0.7), yaw, panel)
		_box(st, _v(p0, GOLD_ROOF_Y + 1.1), Vector3(GOLD_SPAN + 1.2, 1.4, 0.6), yaw, timber)
		_box(st, _v(p0 - d * 0.31, GOLD_ROOF_Y + 1.1), Vector3(GOLD_SPAN - 0.6, 1.05, 0.04), yaw, gold.darkened(0.55))
		var label := Label3D.new()
		label.text = "سوق الذهب"
		label.font = load("res://assets/fonts/IBMPlexSansArabic-Bold.ttf")
		label.font_size = 96
		label.pixel_size = 0.0075
		label.modulate = gold.lightened(0.2)
		label.outline_size = 0
		label.shaded = true
		label.double_sided = false
		# Facing out of the lane, just in front of the board.
		label.transform = Transform3D(Basis(Vector3.UP, yaw + PI), _v(p0 - d * 0.36, GOLD_ROOF_Y + 1.1))
		label.name = "GoldSoukGate_%d" % end
		map.add_child(label)
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.8
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(m)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "GoldSoukRoofMesh"
	mi.mesh = st.commit()
	map.add_child(mi)
	return total


## Al-Olaya's tallest tower, its top open like a bottle opener (the owner, Dec 12: a city must look
## like the real one from the plane; its name, a business's, is never shown). The map's outline is
## the tower's lens-shaped plan; the body stands to ARCH_FROM metres and arch_top() draws the rest:
## two horns rising to ARCH_TOP, the opening between them narrow at the bottom and widest under
## the bridge across their tips. Picked by the tallest block in the district (the map gives 205 m).
const ARCH_CITY := "riyadh_olaya"
const ARCH_FROM := 54
const ARCH_TOP := 302.0
const ARCH_SLABS := 24


static func _arch_tower(city_name: String, own: Array, data: Dictionary) -> void:
	if city_name != ARCH_CITY:
		return
	var best := -1
	for i in own.size():
		var b: Dictionary = own[i]
		if float(b.get("height", 0.0)) > 200.0 and (best < 0 or float(b["height"]) > float(own[best]["height"])):
			best = i
	if best < 0:
		return
	var b: Dictionary = own[best]
	b["levels"] = ARCH_FROM
	b["height"] = snappedf(0.9 + 3.3 * ARCH_FROM, 0.1)
	b["look"] = "glass"
	data["arch_tower"] = best


## The arch tower's top (see _arch_tower): its mesh and a convex collision for each horn's slab.
## Returns its height, 0 with none.
static func arch_top(map: Node3D) -> float:
	if not map.data.has("arch_tower"):
		return 0.0
	var b: Dictionary = map.data["buildings"][int(map.data["arch_tower"])]
	var pts := PackedVector2Array()
	for q: Array in b["poly"]:
		pts.append(Vector2(q[0], q[1]))
	# The plan's long axis (the farthest two corners) and its middle.
	var a0 := pts[0]
	var a1 := pts[1]
	for i in pts.size():
		for j in range(i + 1, pts.size()):
			if pts[i].distance_squared_to(pts[j]) > a0.distance_squared_to(a1):
				a0 = pts[i]
				a1 = pts[j]
	var mid := (a0 + a1) * 0.5
	var u := (a1 - a0).normalized()
	var v := u.orthogonal()
	var half_len := a0.distance_to(a1) * 0.5
	var depth := 0.0
	for q in pts:
		depth = maxf(depth, absf((q - mid).dot(v)))
	var base := float(b["height"])
	var top := ARCH_TOP - 4.0
	var steps := 8
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := StaticBody3D.new()
	body.name = "ArchTowerTop"
	map.add_child(body)
	# (Dark silver glass, as the body's windows read from afar.)
	var col := Color(0.46, 0.49, 0.53)
	# Each horn's ring at a slab's level: from the opening's edge out to the tower's end and back,
	# the lens's half depth at each point along it.
	var ring := func(t: float, side: float) -> PackedVector3Array:
		var y := lerpf(base, top, t)
		var outer := half_len * (1.0 - 0.42 * t * t)
		var inner := (half_len * 0.58 - 3.5) * sqrt(t)
		var out := PackedVector3Array()
		for k in steps + 1:
			var s := lerpf(inner, outer, float(k) / steps)
			var d := depth * sqrt(maxf(0.0, 1.0 - pow(s / half_len, 2.0))) * (1.0 - 0.25 * t)
			out.append(_v(mid + u * s * side + v * d, y))
		for k in range(steps, -1, -1):
			var s := lerpf(inner, outer, float(k) / steps)
			var d := depth * sqrt(maxf(0.0, 1.0 - pow(s / half_len, 2.0))) * (1.0 - 0.25 * t)
			out.append(_v(mid + u * s * side - v * d, y))
		return out
	for side: float in [-1.0, 1.0]:
		var prev: PackedVector3Array = ring.call(0.0, side)
		for k in range(1, ARCH_SLABS + 1):
			var cur: PackedVector3Array = ring.call(float(k) / ARCH_SLABS, side)
			for i in prev.size():
				var j := (i + 1) % prev.size()
				_quad(st, prev[i], prev[j], cur[j], cur[i], col)
			var hull := ConvexPolygonShape3D.new()
			var all := PackedVector3Array(prev)
			all.append_array(cur)
			hull.points = all
			var cs := CollisionShape3D.new()
			cs.shape = hull
			body.add_child(cs)
			prev = cur
		# The horn's flat tip.
		for i in range(1, prev.size() - 1):
			_quad(st, prev[0], prev[i], prev[i + 1], prev[i + 1], col)
	# The bridge across the tips, under them.
	var span := (half_len * 0.58 - 3.5) * 2.0 + 6.0
	var yaw := atan2(u.x, u.y)
	_box(st, _v(mid, top - 3.0), Vector3(depth * 0.9, 4.0, span), yaw, col.darkened(0.15))
	var bridge := CollisionShape3D.new()
	var bb := BoxShape3D.new()
	bb.size = Vector3(depth * 0.9, 4.0, span)
	bridge.shape = bb
	bridge.transform = Transform3D(Basis(Vector3.UP, yaw), _v(mid, top - 3.0))
	body.add_child(bridge)
	if map.server_only:
		return ARCH_TOP
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.metallic = 0.15
	m.roughness = 0.3
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(m)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "ArchTowerTopMesh"
	mi.mesh = st.commit()
	map.add_child(mi)
	return ARCH_TOP


## The grown file's landmarks past the district (gulf_modern_grow.py LANDMARKS), clients only:
## "jet", a sea fountain's jet (Jeddah's, off the corniche, the owner's "from the plane a real
## city"): a white column of water rising `height` metres out of the sea, its crown breaking into
## spray and the spray falling away down-wind as a wide veil. Two meshes, no collision (water).
## Returns how many.
const JET_WIND := Vector2(0.8, 0.6)
static func landmarks(map: Node3D) -> int:
	if map.server_only:
		return 0
	var n := 0
	for l: Dictionary in map.data.get("modern_landmarks", []):
		if String(l.get("kind", "")) != "jet":
			continue
		var at := Vector2(float(l["at"][0]), float(l["at"][1]))
		var h := float(l["height"])
		var jet := SurfaceTool.new()
		jet.begin(Mesh.PRIMITIVE_TRIANGLES)
		# The column: thin and dense, widening a little as it rises (radius by height share).
		_lathe(jet, at, [[0.0, 2.2], [0.25, 2.6], [0.6, 3.6], [0.85, 6.0], [0.95, 11.0], [1.0, 6.0]], h, Vector2.ZERO)
		var veil := SurfaceTool.new()
		veil.begin(Mesh.PRIMITIVE_TRIANGLES)
		# The spray: from the crown down to the sea, ever wider, carried down-wind as it falls.
		_lathe(veil, at, [[0.0, 46.0], [0.3, 38.0], [0.6, 28.0], [0.82, 20.0], [0.95, 14.0], [1.0, 4.0]], h * 0.98, JET_WIND * h * 0.18)
		for k in 2:
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.97, 0.98, 1.0, 0.9 if k == 0 else 0.32)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = 0.6
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.emission_enabled = true
			m.emission = Color(0.35, 0.37, 0.4)
			var st: SurfaceTool = jet if k == 0 else veil
			st.set_material(m)
			st.generate_normals()
			var mi := MeshInstance3D.new()
			mi.name = "SeaJet_%d_%d" % [n, k]
			mi.mesh = st.commit()
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			map.add_child(mi)
		n += 1
	return n


## A surface of revolution round `at`: `profile` [height share, radius] from the bottom up, `h`
## metres tall, each ring moved by `lean` times (1 - its height share) (spray carried down-wind).
static func _lathe(st: SurfaceTool, at: Vector2, profile: Array, h: float, lean: Vector2) -> void:
	var segs := 14
	var rings: Array = []
	for p: Array in profile:
		var t := float(p[0])
		var off := lean * (1.0 - t)
		var ring := PackedVector3Array()
		for j in segs:
			var a := TAU * j / segs
			ring.append(Vector3(at.x + off.x + cos(a) * float(p[1]), t * h, at.y + off.y + sin(a) * float(p[1])))
		rings.append(ring)
	for i in rings.size() - 1:
		var r0: PackedVector3Array = rings[i]
		var r1: PackedVector3Array = rings[i + 1]
		for j in segs:
			var k := (j + 1) % segs
			_quad(st, r0[j], r0[k], r1[k], r1[j], Color.WHITE)


static func _v(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	for v: Vector3 in [a, b, c, a, c, d]:
		st.set_color(col)
		st.add_vertex(v)


## A box (its middle, its size across, up and along, turned `yaw` about the vertical).
static func _box(st: SurfaceTool, at: Vector3, size: Vector3, yaw: float, col: Color) -> void:
	var b := Basis(Vector3.UP, yaw)
	var h := size * 0.5
	var c: Array[Vector3] = []
	for k in 8:
		var o := Vector3(h.x if k & 1 else -h.x, h.y if k & 2 else -h.y, h.z if k & 4 else -h.z)
		c.append(at + b * o)
	for f: Array in [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]:
		_quad(st, c[f[0]], c[f[1]], c[f[2]], c[f[3]], col)


## Dubai Creek's wharves where the boats are (BOATS_REACH of the fighting area): the bank faced
## with a concrete quay wall down into the water, a paved strip along its top, black bollards and
## tyre fenders, and the dhows' cargo stacked on the quay by them (cartons, sacks, crates; solid,
## cover to fight from), as the Deira wharf is loaded every day. Not where a street meets the bank
## (a bridge's foot) nor in a building. Clients draw it; the cargo's collision everywhere.
## Returns the counts.
const QUAY_STEP := 9.0
const QUAY_TOP := 2.2
const CARGO_SHARE := 3
static func quays(map: Node3D) -> Dictionary:
	var counts := {"quay_m": 0.0, "bollards": 0, "cargo": 0}
	if not map.data.get("gulf_grown", false):
		return counts
	var centre: Vector2 = map._play_centre
	var segs := _street_segments(map, centre, BOATS_REACH + 60.0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := StaticBody3D.new()
	body.name = "CreekCargo"
	body.set_meta("surface", 2)
	map.add_child(body)
	var concrete := Color(0.5, 0.48, 0.45)
	var paving := Color(0.47, 0.45, 0.42)
	var black := Color(0.1, 0.1, 0.1)
	var cargo_cols := [Color(0.72, 0.58, 0.4), Color(0.85, 0.82, 0.74), Color(0.3, 0.42, 0.6), Color(0.62, 0.3, 0.2), Color(0.46, 0.5, 0.36)]
	var k := 0
	for e: Array in map._deep_water:
		var ring: PackedVector2Array = e[1]
		for i in ring.size():
			var a := ring[i]
			var b := ring[(i + 1) % ring.size()]
			var length := a.distance_to(b)
			if length < 1.0 or (a.distance_to(centre) > BOATS_REACH and b.distance_to(centre) > BOATS_REACH):
				continue
			var d := (b - a) / length
			var n := Vector2(-d.y, d.x)
			# (n toward the land.)
			if map._in_water((a + b) * 0.5 + n * 4.0):
				n = -n
			var t := 0.0
			while t < length - 0.5:
				var t1 := minf(t + QUAY_STEP, length)
				var p0 := a + d * t
				var p1 := a + d * t1
				var mid := (p0 + p1) * 0.5
				t = t1
				if _near_street(segs, mid, 3.0) or map._in_building(mid + n * 1.5) or map._in_water(mid + n * 3.0):
					continue
				k += 1
				counts["quay_m"] += p0.distance_to(p1)
				# The wall's face down into the water, and its coping.
				var w0 := p0 - n * 0.25
				var w1 := p1 - n * 0.25
				_quad(st, _v(w0, -1.6), _v(w1, -1.6), _v(w1, 0.08), _v(w0, 0.08), concrete.darkened(0.25))
				_quad(st, _v(w0, 0.08), _v(w1, 0.08), _v(p1 + n * 0.3, 0.08), _v(p0 + n * 0.3, 0.08), concrete)
				_quad(st, _v(p0 + n * 0.3, 0.05), _v(p1 + n * 0.3, 0.05), _v(p1 + n * QUAY_TOP, 0.05), _v(p0 + n * QUAY_TOP, 0.05), paving)
				# A bollard each step and a tyre on the face below it.
				var yaw := atan2(d.x, d.y)
				_box(st, _v(p0 + n * 0.55, 0.38), Vector3(0.34, 0.6, 0.34), yaw, black)
				_box(st, _v(p0 + n * 0.55, 0.7), Vector3(0.48, 0.08, 0.48), yaw, black)
				_box(st, _v(p0 - n * 0.36, -0.35), Vector3(0.75, 0.75, 0.22), yaw, black.lightened(0.05))
				counts["bollards"] += 1
				# Cargo now and then, a few steps up the quay.
				if k % CARGO_SHARE != 0:
					continue
				var c0 := mid + n * (QUAY_TOP + 1.6)
				if map._in_building(c0) or _near_street(segs, c0, 1.5) or map._in_water(c0):
					continue
				var hh := posmod(hash(Vector2i(roundi(c0.x), roundi(c0.y))), 997)
				var rows := 2 + hh % 2
				for r in rows:
					var cc: Color = cargo_cols[(hh / 7 + r) % cargo_cols.size()]
					var size := Vector3(1.3, 0.9, 1.1) if (hh + r) % 2 == 0 else Vector3(1.1, 0.7, 1.4)
					var at := c0 + d * (float(r) - (rows - 1) * 0.5) * 1.45
					var stack := 1 + (hh / 3 + r) % 3
					for s in stack:
						_box(st, _v(at, size.y * (s + 0.5)), size * Vector3(1.0 - s * 0.06, 1.0, 1.0 - s * 0.06), yaw + (s % 2) * 0.12, cc.darkened(s * 0.06))
					var shape := CollisionShape3D.new()
					var box := BoxShape3D.new()
					box.size = Vector3(size.x, size.y * stack, size.z)
					shape.shape = box
					shape.transform = Transform3D(Basis(Vector3.UP, yaw), _v(at, size.y * stack * 0.5))
					body.add_child(shape)
					counts["cargo"] += 1
	if map.server_only or k == 0:
		return counts
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.9
	st.set_material(m)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "CreekQuays"
	mi.mesh = st.commit()
	map.add_child(mi)
	return counts


static func _near_street(segs: Array, p: Vector2, margin: float) -> bool:
	for s: Array in segs:
		var q := Geometry2D.get_closest_point_to_segment(p, s[0], s[1])
		if p.distance_to(q) < float(s[2]) * 0.5 + margin:
			return true
	return false
