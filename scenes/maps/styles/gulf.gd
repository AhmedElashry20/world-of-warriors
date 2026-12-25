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
		for b: Dictionary in own:
			if String(b["kind"]) in ["mosque", "fort", "public", "worship"] or String(b.get("name", "")) == "House of Artisans":
				continue
			b.erase("name")
			b.erase("name_ar")
	own.append_array(g["buildings"])
	# (Deira's Municipality Museum as it is: whitewashed, no shops under it; municipality().)
	for b: Dictionary in own:
		if String(b.get("name", "")) == MUSEUM:
			b["look"] = "white"
			b["gulf"] = "museum"
			b.erase("shops")
			b["name_ar"] = "متحف بلدية دبي"
	# (The towers of eight storeys and up, Dec 13: half of them stood in the old town's sand and
	# brown plasters, dark from across the creek, nothing like Dubai's white concrete and glass.
	# Three in five of the sandy ones now white, one in four glass, the rest as they were; the
	# district's own (no finish) white or glass. Chosen by place.)
	if String(data.get("style", "")) == "gulf":
		for b: Dictionary in own:
			if int(b.get("levels", 1)) < TOWER_LEVELS or String(b.get("gulf", "")) in ["museum", "coral"] or String(b["kind"]) not in ["house", "commercial"]:
				continue
			var look := String(b.get("look", ""))
			if look not in ["", "cream", "stone"]:
				continue
			var first: Array = (b["poly"] as Array)[0]
			var pick := posmod(hash(Vector2i(roundi(float(first[0]) * 3.0), roundi(float(first[1]) * 3.0))), 20)
			if pick < 12:
				b["look"] = "white"
			elif pick < 17 or look == "":
				b["look"] = "glass"
	# (The modern districts' towers and blocks, Dec 14: nearly every one stood in the same sandstone
	# or cream plaster, one beige city, where Abu Dhabi's and Al-Olaya's are white, bare grey concrete
	# and silver metal cladding as much as sand-coloured stone. Of the sandstone towers two in five
	# now silver cladding and three in ten grey concrete; of the cream blocks three in ten concrete.
	# Chosen by place, as above.)
	if String(data.get("style", "")) == "gulf_modern":
		for b: Dictionary in own:
			var was := String(b.get("look", ""))
			if was not in ["stone", "cream"] or not String(b.get("name", "")).is_empty() or String(b["kind"]) not in ["house", "commercial"]:
				continue
			b["look"] = modern_look(was, int(b.get("levels", 1)), b["poly"][0])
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
## The towers round the creek (Deira's and Bur Dubai's skyline, Dec 13: the far ones stood dark
## sand-brown, nothing like Dubai's): white and pale grey concrete, silver and blue-green glass,
## now and then a beige stone; chosen by place. A far block FAR_TOWER_H or taller is a tower.
const TOWER_COLOURS := [Color(0.9, 0.89, 0.86), Color(0.9, 0.89, 0.86), Color(0.78, 0.79, 0.8),
	Color(0.64, 0.7, 0.74), Color(0.64, 0.7, 0.74), Color(0.42, 0.56, 0.62), Color(0.34, 0.45, 0.56),
	Color(0.86, 0.8, 0.7)]
const FAR_TOWER_H := 28.0
const TOWER_LEVELS := 8


static func tower_colour(at: Vector2) -> Color:
	return TOWER_COLOURS[posmod(hash(Vector2i(roundi(at.x), roundi(at.y))), TOWER_COLOURS.size())]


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
		if top >= FAR_TOWER_H:
			col = map._sky_colour(tower_colour(mid))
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
	# (Not over an abra station's pontoon: abra_stations, built first.)
	for deck: PackedVector2Array in map.get_meta("abra_decks", []):
		if deck[0].distance_to(at) < 40.0 and not Geometry2D.intersect_polygons(deck, hull).is_empty():
			return false
	taken.append(hull)
	var angle := atan2(-dir.y, dir.x)
	var hash_tilt := float(posmod(int(at.x * 13.0 + at.y * 7.0), 7) - 3) * 0.004
	var basis := Basis(Vector3.UP, angle) * Basis(Vector3.RIGHT, hash_tilt)
	(picks[model] as Array).append(Transform3D(basis, Vector3(at.x, surface - float(spec[2]), at.y)))
	return true


## The streets near the fighting area as [a, b, width] segments (a bridge's deck over the creek).
## The lanes between the houses where a player lands (sikkas): paved as Deira's and Bur Dubai's
## are, not the bare sand the ground showed between the walls (and grass in it, Dec 13). Every open
## PAVE_STEP square within SIKKA_REACH of the fighting area, off the streets (their edges run under
## them), the buildings and the water, in the streets' own paving (one material, one draw); laid
## in runs along each row. No tufts on them (paved_tiles, with the Fahidi square's). Clients only.
const SIKKA_REACH := 30.0
const SIKKA_Y := 0.012


static func sikkas(map: Node3D) -> int:
	if map.server_only or not map.data.get("gulf_grown", false):
		return 0
	map._index_streets()
	var paved: Dictionary = map.get_meta("paved_tiles", {})
	var area := Rect2(map._play_centre - map.play_half(), map.play_half() * 2.0).grow(SIKKA_REACH)
	var lo := Vector2i(floori(area.position.x / PAVE_STEP), floori(area.position.y / PAVE_STEP))
	var hi := Vector2i(ceili(area.end.x / PAVE_STEP), ceili(area.end.y / PAVE_STEP))
	var v := PackedVector3Array()
	var ix := PackedInt32Array()
	var laid := 0
	for z in range(lo.y, hi.y):
		# (A run's first cell, or none: the cells' numbers go negative west of the origin.)
		var none := lo.x - 1
		var run_from := none
		for x in range(lo.x, hi.x + 1):
			var key := Vector2i(x, z)
			var open := x < hi.x and not paved.has(key) and _sikka_cell(map, key)
			if open:
				paved[key] = true
				laid += 1
				if run_from == none:
					run_from = x
				continue
			if run_from != none:
				var x0 := float(run_from) * PAVE_STEP
				var x1 := float(x) * PAVE_STEP
				var z0 := float(z) * PAVE_STEP
				var z1 := z0 + PAVE_STEP
				var i := v.size()
				v.append_array([Vector3(x0, SIKKA_Y, z0), Vector3(x1, SIKKA_Y, z0), Vector3(x1, SIKKA_Y, z1), Vector3(x0, SIKKA_Y, z1)])
				# (Clockwise from above: Godot's front.)
				ix.append_array([i, i + 1, i + 2, i, i + 2, i + 3])
				run_from = none
	map.set_meta("paved_tiles", paved)
	if v.is_empty():
		return 0
	var n := PackedVector3Array()
	n.resize(v.size())
	n.fill(Vector3.UP)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_INDEX] = ix
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	# (The streets' paving, the same material: CityMap._streets.)
	var set_name: String = map.paving_set()
	mesh.surface_set_material(0, MapKit.ground(set_name, 2.0 * float(CityMap.PAVING_SCALE[set_name]), "1k", Color(0.85, 0.8, 0.72), 0.55, 0.35, Color(0.32, 0.29, 0.26), 1.0))
	var mi := MeshInstance3D.new()
	mi.name = "Sikkas"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	map.add_child(mi)
	return roundi(laid * PAVE_STEP * PAVE_STEP)


## A cell to pave: its middle open, or (a cell over a wall's foot) any corner of it, so no sand and
## tufts are left along the walls (the paving runs on under the wall, out of sight).
static func _sikka_cell(map: Node3D, key: Vector2i) -> bool:
	var at := Vector2(key) * PAVE_STEP
	var mid := at + Vector2(0.5, 0.5) * PAVE_STEP
	if _sikka_open(map, mid):
		return true
	if not map._in_building(mid):
		return false
	for c: Vector2 in [Vector2(0.05, 0.05), Vector2(0.95, 0.05), Vector2(0.05, 0.95), Vector2(0.95, 0.95)]:
		if _sikka_open(map, at + c * PAVE_STEP):
			return true
	return false


## Open ground for a lane's paving: not in a building or the water, and not well inside a street
## (within a street's last 0.6 m the paving runs on under its edge, no sand left between).
static func _sikka_open(map: Node3D, p: Vector2) -> bool:
	if map._in_building(p) or map._in_water(p):
		return false
	for k: int in map._street_grid.get(Vector2i(floori(p.x / CityMap.GRID), floori(p.y / CityMap.GRID)), []):
		var e: Array = map._street_segs[k]
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, e[0], e[1])) < float(e[2]) - 0.6:
			return false
	return true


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
	# (The glass towers' curtain walls, drawn by the shader: the tinted plaster they had came out
	# beige in the sun, the owner rating the look 4/10, Dec 13. The server has no looks.)
	if name == "glass":
		return glass_wall() if not MapKit.bare else MapKit.building("grey_plaster_03", 3.0, "1k", Color(0.74, 0.84, 0.9))
	# (White paint, limed in the shader as Tripoli's: riyadh_city's rough white came out a grey,
	# flaked rock across Deira.)
	if name == "white":
		return MapKit.building("grey_plaster_03", 2.0, "1k", Color(1.0, 0.98, 0.94), "", 0.7)
	# (Bare grey concrete: the scan's own yellow taken out, a cool tint and less colour, as the
	# modern style's own walls.)
	if name == "concrete":
		return MapKit.building("concrete_wall_008", 3.0, "1k", Color(0.88, 0.92, 1.0), "", 0.0, 0.0, Color(0.88, 0.88, 0.88), 0.4, 0.55)
	# (Silver aluminium cladding: the smooth plaster, lighter and cooler, nearly without colour.)
	if name == "cladding":
		return MapKit.building("grey_plaster_03", 3.0, "1k", Color(0.95, 1.0, 1.0), "", 0.25, 0.0, Color(0.88, 0.88, 0.88), 0.2, 0.3)
	return load("res://scenes/maps/styles/riyadh_city.gd").look(name, mat)


## Deira's and Bur Dubai's concrete blocks of the 70s to the 90s, as they stand: painted, mostly an
## off-white or a cream, then a sand beige, and now and then a pale yellow, a light grey or a
## peach (the owner rated the look 4/10, Dec 13; the bare plaster read as dark mud). The paint is
## the wall shader's whitewash (PAINT_COAT of it) shifted by the block's vertex colour, so no new
## material and no draw call. Red over green in every one: the shader's painted skirting (the
## Maghreb's blue or green feet) only comes under a greener tint.
const PAINT_COAT := 0.78
const PAINTS := [
	# (Strong: the shader takes the vertex colour only half way into its lime, and a colour stops
	# at 1, so a warmer paint is less blue and green, not more red. Pure red came out a dusky pink.)
	[30, Color(1.0, 0.96, 0.86)],  # off-white
	[26, Color(1.0, 0.9, 0.66)],  # cream
	[18, Color(1.0, 0.84, 0.58)],  # sand beige
	[9, Color(1.0, 0.93, 0.42)],  # pale yellow
	[9, Color(0.9, 0.9, 0.9)],  # light grey
	[8, Color(1.0, 0.76, 0.62)],  # peach
]


## A block's paint by its place, a little lighter or darker than its neighbour's.
static func paint(c: Vector2) -> Color:
	var h := posmod(hash(Vector2i(roundi(c.x * 3.0), roundi(c.y * 3.0))), 1000000)
	var pick := h % 100
	var col: Color = PAINTS[0][1]
	for p: Array in PAINTS:
		if pick < int(p[0]):
			col = p[1]
			break
		pick -= int(p[0])
	return col.darkened(float(h / 100 % 10) * 0.012)


## Bur Dubai's and Deira's roofs from the plane (the owner, Dec 12: "realistic, not boxes"; the
## Najdi coats made the old town one brown slab): mostly whitewashed, the rest bare grey concrete,
## light bitumen sheet and now and then a sandy old one (_roof_tops then makes each a little
## lighter or darker than the next). `hh` is the building's hash, `old` an old house (more of the sandy and limed ones).
const ROOF_WHITE := Color(0.78, 0.77, 0.75)
const ROOF_CONCRETE := Color(0.62, 0.62, 0.6)
const ROOF_SHEET := Color(0.5, 0.5, 0.5)
const ROOF_SAND := Color(0.86, 0.78, 0.66)
## How much sand settles on those roofs (building.gdshader sand_settle): the whole settled patch
## made every coat the sand's orange from the plane, Dec 21.
const ROOF_SAND_SETTLE := 0.25
## The plaster under those coats (a neutral white; the walls' grey_plaster_03 is beige).
const ROOF_PLASTER := "white_rough_plaster"
## The far roofs (the city round, CityMap._sky_prism): lifted this far from their walls' colour to
## ROOF_WHITE.
const FAR_ROOF_LIFT := 0.55


static func roof_coat(hh: int, old: bool) -> Color:
	var pick := posmod(hh / 13, 20)
	var coat := ROOF_WHITE
	if old:
		# (Sand, bare concrete and sheet among the whitewash on the old houses too: whitewash and sand
		# alone came out one cream from the plane, Dec 21.)
		coat = ROOF_SAND if pick < 5 else (ROOF_CONCRETE if pick < 9 else (ROOF_SHEET if pick < 11 else ROOF_WHITE))
	elif pick < 5:
		coat = ROOF_CONCRETE
	elif pick < 7:
		coat = ROOF_SHEET
	elif pick < 9:
		coat = ROOF_SAND
	return coat


## An old house's courtyard (Bastakiya's and Deira's houses round an open yard, a palm or a neem
## in it, Dec 13): a square well cut out of the roof, COURT_SIDE of the roof's side, its walls down
## COURT_DEEP to a sunlit sand floor, so from the plane it reads as a yard with depth and shade, not
## a dark patch painted on the roof. Old houses outside the fighting area only (nobody walks there).
const COURT_SIDE := 0.36
const COURT_DEEP := 3.2
const COURT_FLOOR := Color(0.86, 0.76, 0.6)
const COURT_TREE := Color(0.3, 0.42, 0.2)
const COURT_TRUNK := Color(0.36, 0.28, 0.2)


## Half the courtyard's side, or 0 for a roof that gets none.
static func court_well(map: Node3D, poly: PackedVector2Array, c: Vector2, foot: float, hh: int) -> float:
	if foot < 110.0 or hh % 4 == 0:
		return 0.0
	var r := sqrt(foot) * COURT_SIDE * 0.5
	for q: Vector2 in [c + Vector2(-r, -r), c + Vector2(r, -r), c + Vector2(r, r), c + Vector2(-r, r)]:
		if not map._well_inside(q, poly, 2.0):
			return 0.0
	return r


## Whether a house gets a courtyard, decided as its walls go up (CityMap._buildings): an old house
## (no finish of the grown town's) wholly past the fighting area, chosen by place. Kept on the
## building (court, court_c) for its roof's coat (riyadh_city._roof_tops); (x, z, half side), or 0.
static func court_for(map: Node3D, b: Dictionary, poly: PackedVector2Array) -> Vector3:
	if b.has("look") or b.has("gulf") or poly.size() < 4 or float(b.get("height", 0.0)) < 6.0:
		return Vector3.ZERO
	var play := Rect2(map._play_centre - map.play_half(), map.play_half() * 2.0).grow(4.0)
	var c := Vector2.ZERO
	for q in poly:
		if play.has_point(q):
			return Vector3.ZERO
		c += q
	c /= poly.size()
	var hh := posmod(hash(Vector2i(roundi(c.x * 7.0), roundi(c.y * 7.0))), 1000000)
	var r := court_well(map, poly, c, absf(_area2(poly)), hh)
	if r <= 0.0:
		return Vector3.ZERO
	b["court"] = r
	b["court_c"] = [c.x, c.y]
	return Vector3(c.x, c.y, r)


## How far down a courtyard's floor is under its roof (deeper in a taller house, a light well).
static func court_depth(h: float) -> float:
	return minf(clampf(h * 0.45, COURT_DEEP, 7.0), h - 0.4)


## The courtyard's floor and walls for collision (a ray from the sky stops on its floor).
static func court_faces(faces: PackedVector3Array, court: Vector3, y1: float) -> void:
	var low := y1 - court_depth(y1)
	var r := court.z
	var p := [Vector2(court.x - r, court.y - r), Vector2(court.x + r, court.y - r), Vector2(court.x + r, court.y + r), Vector2(court.x - r, court.y + r)]
	faces.append_array(PackedVector3Array([Vector3(p[0].x, low, p[0].y), Vector3(p[2].x, low, p[2].y), Vector3(p[1].x, low, p[1].y),
		Vector3(p[0].x, low, p[0].y), Vector3(p[3].x, low, p[3].y), Vector3(p[2].x, low, p[2].y)]))
	for i in 4:
		var a: Vector2 = p[i]
		var b: Vector2 = p[(i + 1) % 4]
		faces.append_array(PackedVector3Array([Vector3(a.x, y1, a.y), Vector3(b.x, y1, b.y), Vector3(b.x, low, b.y),
			Vector3(a.x, y1, a.y), Vector3(b.x, low, b.y), Vector3(a.x, low, a.y)]))


## Whether `at` is over a house's courtyard (court_for), `margin` round it.
static func in_court(b: Dictionary, at: Vector2, margin: float) -> bool:
	if not b.has("court"):
		return false
	var r := float(b["court"]) + margin
	return absf(at.x - float(b["court_c"][0])) < r and absf(at.y - float(b["court_c"][1])) < r


static func _area2(poly: PackedVector2Array) -> float:
	var a := 0.0
	for i in poly.size():
		a += poly[i].cross(poly[(i + 1) % poly.size()])
	return a * 0.5


## The roof's pieces with the well (2r square at c) cut out: the parts left, right, in front and
## behind it, each a plain polygon (a hole can't be triangulated).
static func cut_well(tops: Array, c: Vector2, r: float) -> Array:
	var big := 1000.0
	var strips: Array[PackedVector2Array] = [
		_rect(c.x - big, c.y - big, c.x - r, c.y + big), _rect(c.x + r, c.y - big, c.x + big, c.y + big),
		_rect(c.x - r, c.y - big, c.x + r, c.y - r), _rect(c.x - r, c.y + r, c.x + r, c.y + big)]
	var out: Array = []
	for top: PackedVector2Array in tops:
		for strip in strips:
			for piece: PackedVector2Array in Geometry2D.intersect_polygons(top, strip):
				if piece.size() >= 3 and not Geometry2D.is_polygon_clockwise(piece):
					out.append(piece)
	return out


static func _rect(x0: float, z0: float, x1: float, z1: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1)])


## The well's four walls (facing in, a little darker than the roof), its floor, and a tree in the
## middle on most (a round crown on a trunk, a few triangles).
static func court_walls(st: SurfaceTool, c: Vector2, r: float, y: float, h: float, coat: Color) -> void:
	var low := y - court_depth(h)
	var wall := coat * Color(0.86, 0.84, 0.8)
	wall.a = 1.0
	var p := [Vector2(c.x - r, c.y - r), Vector2(c.x + r, c.y - r), Vector2(c.x + r, c.y + r), Vector2(c.x - r, c.y + r)]
	for i in 4:
		var a: Vector2 = p[i]
		var b: Vector2 = p[(i + 1) % 4]
		var n3 := c - (a + b) * 0.5
		var n := Vector3(n3.x, 0.0, n3.y).normalized()
		_court_tri(st, Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), Vector3(b.x, low, b.y), n, wall)
		_court_tri(st, Vector3(a.x, y, a.y), Vector3(b.x, low, b.y), Vector3(a.x, low, a.y), n, wall)
	_court_tri(st, Vector3(p[0].x, low, p[0].y), Vector3(p[1].x, low, p[1].y), Vector3(p[2].x, low, p[2].y), Vector3.UP, COURT_FLOOR)
	_court_tri(st, Vector3(p[0].x, low, p[0].y), Vector3(p[2].x, low, p[2].y), Vector3(p[3].x, low, p[3].y), Vector3.UP, COURT_FLOOR)
	if r < 1.6 or int(c.x * 3.0 + c.y * 5.0) % 3 == 0:
		return
	# A crown (a neem or a sidr in the yard): a rounded eight-sided dome, widest a third of the way
	# up, its top a little over the roof, a trunk under it.
	var crown := minf(r * 0.8, 2.8)
	var base_y := low + (y - low) * 0.4
	var tall := y + 0.8 - base_y
	var at := Vector3(c.x, 0.0, c.y)
	_court_tri(st, at + Vector3(-0.15, low, 0.0), at + Vector3(0.15, low, 0.0), at + Vector3(0.0, base_y, 0.0), Vector3.FORWARD, COURT_TRUNK)
	_court_tri(st, at + Vector3(0.0, low, -0.15), at + Vector3(0.0, low, 0.15), at + Vector3(0.0, base_y, 0.0), Vector3.RIGHT, COURT_TRUNK)
	var rings := [[0.0, 0.55], [0.35, 1.0], [0.72, 0.72], [1.0, 0.0]]
	for i in rings.size() - 1:
		for k in 8:
			var a0 := TAU * float(k) / 8.0
			var a1 := TAU * float(k + 1) / 8.0
			var p0 := _ring_pt(at, a0, crown * rings[i][1], base_y + tall * rings[i][0])
			var p1 := _ring_pt(at, a1, crown * rings[i][1], base_y + tall * rings[i][0])
			var q0 := _ring_pt(at, a0, crown * rings[i + 1][1], base_y + tall * rings[i + 1][0])
			var q1 := _ring_pt(at, a1, crown * rings[i + 1][1], base_y + tall * rings[i + 1][0])
			var mid := (p0 + p1 + q0 + q1) * 0.25
			var n := (mid - Vector3(c.x, base_y + tall * 0.35, c.y)).normalized()
			var col := COURT_TREE * (0.8 + 0.08 * float((k + i) % 3) + 0.1 * float(i))
			_court_tri(st, p0, p1, q1, n, col)
			if rings[i + 1][1] > 0.0:
				_court_tri(st, p0, q1, q0, n, col)


static func _ring_pt(at: Vector3, ang: float, rad: float, y: float) -> Vector3:
	return Vector3(at.x + cos(ang) * rad, y, at.z + sin(ang) * rad)


static func _court_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, col: Color) -> void:
	if (b - a).cross(c - a).dot(n) > 0.0:
		var t := b
		b = c
		c = t
	col.a = 1.0
	for v: Vector3 in [a, b, c]:
		st.set_color(col)
		st.set_normal(n)
		st.add_vertex(v)


## The glass towers' wall (gulf_glass.gdshader), one material for them all; its mean colour for
## the far proxies (CityMap._wall_mean reads "far_mean").
static var _glass: ShaderMaterial
## A modern district's tower or block finish for the old one `was` ("stone" or "cream"), chosen by
## the place of its first corner `first` ([x, z]): a sandstone tower (TOWER_LEVELS and up) two in five
## "cladding", three in ten "concrete"; a cream block three in ten "concrete"; else as it was.
static func modern_look(was: String, levels: int, first: Array) -> String:
	var pick := posmod(hash(Vector2i(roundi(float(first[0]) * 3.0), roundi(float(first[1]) * 3.0))), 20)
	if was == "stone" and levels >= TOWER_LEVELS:
		return "cladding" if pick < 8 else ("concrete" if pick < 14 else was)
	if was == "cream":
		return "concrete" if pick < 6 else was
	return was


static func glass_wall() -> ShaderMaterial:
	if _glass == null:
		_glass = ShaderMaterial.new()
		_glass.shader = load("res://scenes/maps/styles/gulf_glass.gdshader")
		_glass.set_shader_parameter("far_mean", Color(0.2, 0.27, 0.3))
	return _glass


## A glass tower drawn by its wall alone, no windows' geometry (CityMap._buildings skips its facade
## job): six storeys and up of the "glass" look, not one a player goes into.
static func curtain(b: Dictionary) -> bool:
	return String(b.get("look", "")) == "glass" and int(b.get("levels", 0)) >= 6


## Shops on the ground floor (CityMap._shopfront, _shopfront_signs: glass bays under a coloured
## band, signs over about half, roller shutters over some), as Deira's streets and Bur Dubai's souq
## have them nearly door to door (the owner, Dec 12: "when you land in a city, as if you were really
## there"): every house or commercial building of two floors or more, but the old coral houses (the
## generated ones, and Bastakiya's own, HERITAGE in Dubai's frame: lanes of courtyard houses and
## museums, no shops).
const HERITAGE := {"dubai": Rect2(20.0, -200.0, 300.0, 270.0)}


## Bur Dubai's and Deira's own shop signs (tools/assets/gulf_sign_atlas.py, drawn by us, no real
## business or brand): the lit panel boxes over the souk shops, Arabic over English, 24 trades and
## made-up names. The ten painted signs shared with Jeddah and Riyadh repeated every few doors down
## Dubai's 1,100 bays (the owner: the city should feel real, Dec 14). One picture, so a street's
## signs stay one draw call.
const SIGN_ATLAS := "res://assets/ui/street/gulf_sign_atlas.jpg"
const SIGN_UV := [
	Rect2(0.0039, 0.0039, 0.3281, 0.1201),
	Rect2(0.3359, 0.0039, 0.3281, 0.1201),
	Rect2(0.6680, 0.0039, 0.3281, 0.1201),
	Rect2(0.0039, 0.1279, 0.3281, 0.1201),
	Rect2(0.3359, 0.1279, 0.3281, 0.1201),
	Rect2(0.6680, 0.1279, 0.3281, 0.1201),
	Rect2(0.0039, 0.2520, 0.3281, 0.1201),
	Rect2(0.3359, 0.2520, 0.3281, 0.1201),
	Rect2(0.6680, 0.2520, 0.3281, 0.1201),
	Rect2(0.0039, 0.3760, 0.3281, 0.1201),
	Rect2(0.3359, 0.3760, 0.3281, 0.1201),
	Rect2(0.6680, 0.3760, 0.3281, 0.1201),
	Rect2(0.0039, 0.5000, 0.3281, 0.1201),
	Rect2(0.3359, 0.5000, 0.3281, 0.1201),
	Rect2(0.6680, 0.5000, 0.3281, 0.1201),
	Rect2(0.0039, 0.6240, 0.3281, 0.1201),
	Rect2(0.3359, 0.6240, 0.3281, 0.1201),
	Rect2(0.6680, 0.6240, 0.3281, 0.1201),
	Rect2(0.0039, 0.7480, 0.3281, 0.1201),
	Rect2(0.3359, 0.7480, 0.3281, 0.1201),
	Rect2(0.6680, 0.7480, 0.3281, 0.1201),
	Rect2(0.0039, 0.8721, 0.3281, 0.1201),
	Rect2(0.3359, 0.8721, 0.3281, 0.1201),
	Rect2(0.6680, 0.8721, 0.3281, 0.1201),
]
## Each sign's width over its height (all the same box).
const SIGN_ASPECT := 2.732


## How bright the rooms behind the windows and the shop glass are by day (openings.gdshader's
## inside_light, 0.6 elsewhere): from the sunlit street a shop or a flat behind glass is dim, and
## at 0.6 the shop rows' rooms read as bright white empty houses, open to the street (the owner,
## Dec 13: "some houses show from the inside").
const INSIDE_LIGHT := 0.32
## The roofs' tanks, dishes and stair rooms drawn nearer than elsewhere (CityMap.ROOF_PROPS_FAR):
## Bur Dubai's and Deira's roofs are two or three floors over lanes 3 to 6 m wide, hidden from the
## ground past a block or two, and drawn to 360 m on medium they were 22 draw calls of a Deira
## lane view, Dec 14. From the plane, the roofs beyond them are bare as before.
const ROOF_PROPS_FAR := [160.0, 220.0, 320.0, 450.0]


static func shop_building(map: Node, b: Dictionary) -> bool:
	if String(b.get("kind", "")) not in ["house", "commercial"] or int(b.get("levels", 1)) < 2:
		return false
	var kind := String(b.get("gulf", ""))
	# (A shop inside it on OpenStreetMap: shops below, even an old house's.)
	if kind in ["coral", "museum"] and not b.has("shops"):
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


## Deira's Spice Souk as it stands, off the creek by the old souk's abra station: the lanes of Old
## Baladiya Street (the map's footway of that name) under a shade of palm-frond slats on timber,
## light coming through in stripes; open sacks of spices rolled down at the rim in front of the
## shops (red chilli, turmeric, cumin, dried limes, saffron's orange, cinnamon, frankincense), two
## rows deep against the wall, baskets on top, brass lanterns hanging from every other beam, a
## board at the lane's ends "سوق التوابل". All of it ours (drawn here), no brand. The sacks are
## solid; the shade is a roof to land on, as the Gold Souk's.
const SPICE_LANE := "Old Baladiya Street"
const SPICE_ROOF_Y := 4.6
const SPICE_SPAN := 6.4
const SPICE_BEAM := 2.4
const SPICE_STEP := 3.2
const SPICE_FAR := 220.0
const SPICES := [Color(0.62, 0.1, 0.06), Color(0.86, 0.62, 0.08), Color(0.48, 0.32, 0.16),
	Color(0.36, 0.3, 0.14), Color(0.88, 0.4, 0.08), Color(0.55, 0.28, 0.14), Color(0.86, 0.8, 0.62),
	Color(0.2, 0.32, 0.12)]
const BURLAP := Color(0.62, 0.5, 0.33)


static func spice_souk(map: Node3D) -> Dictionary:
	var lanes: Array = []
	for s: Dictionary in map.data["streets"]:
		if String(s.get("name", "")) == SPICE_LANE and String(s.get("kind", "")) == "footway":
			lanes.append(s["pts"])
	if lanes.is_empty():
		return {}
	var body := StaticBody3D.new()
	body.name = "SpiceSouk"
	body.set_meta("surface", 2)
	map.add_child(body)
	var roof := SurfaceTool.new()
	roof.begin(Mesh.PRIMITIVE_TRIANGLES)
	var goods := SurfaceTool.new()
	goods.begin(Mesh.PRIMITIVE_TRIANGLES)
	var timber := Color(0.3, 0.19, 0.11)
	var frond := Color(0.72, 0.6, 0.4)
	var brass := Color(0.7, 0.52, 0.2)
	var total := 0.0
	var sacks := 0
	var lanterns := 0
	var longest: Array = []
	for pts: Array in lanes:
		if pts.size() > longest.size():
			longest = pts
		var carry := 0.0
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var run := a.distance_to(b)
			if run < 0.5:
				continue
			total += run
			var d := (b - a) / run
			var n := Vector2(-d.y, d.x)
			var yaw := atan2(d.x, d.y)
			var half := SPICE_SPAN * 0.5
			# The shade: slats of fronds across the lane, a hand's width apart, on two purlins.
			var a0 := a - d * 0.5
			var b0 := b + d * 0.5
			var t := 0.0
			while t < run + 1.0:
				var p := a0 + d * t
				_box(roof, _v(p, SPICE_ROOF_Y + 0.18), Vector3(SPICE_SPAN, 0.05, 0.22), yaw, frond * (0.9 + float(posmod(roundi(t * 7.0), 5)) * 0.04))
				t += 0.36
			for side: float in [-1.0, 1.0]:
				var q0 := a0 + n * side * (half - 0.6)
				var q1 := b0 + n * side * (half - 0.6)
				_box(roof, _v((q0 + q1) * 0.5, SPICE_ROOF_Y + 0.08), Vector3(0.16, 0.16, a0.distance_to(b0)), yaw, timber)
			# The beams across, posts under every other one, a lantern from the others.
			var k := 0
			t = 0.0
			while t <= run:
				var p := a + d * t
				_box(roof, _v(p, SPICE_ROOF_Y - 0.05), Vector3(SPICE_SPAN + 0.3, 0.2, 0.18), yaw, timber)
				if k % 2 == 0:
					for side: float in [-1.0, 1.0]:
						var q := p + n * side * (half - 0.25)
						if not map._in_building(q):
							_box(roof, _v(q, SPICE_ROOF_Y * 0.5), Vector3(0.2, SPICE_ROOF_Y, 0.2), yaw, timber)
				else:
					_box(goods, _v(p, SPICE_ROOF_Y - 0.55), Vector3(0.02, 0.8, 0.02), yaw, brass.darkened(0.5))
					var l := Vector3(p.x, SPICE_ROOF_Y - 1.2, p.y)
					_tube(goods, l, l + Vector3.UP * 0.3, 0.12, 0.16, brass)
					_tube(goods, l + Vector3.UP * 0.3, l + Vector3.UP * 0.42, 0.16, 0.04, brass.darkened(0.2))
					lanterns += 1
				k += 1
				t += SPICE_BEAM
			var shape := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(SPICE_SPAN, 0.3, run + 1.0)
			shape.shape = box
			shape.transform = Transform3D(Basis(Vector3.UP, yaw), _v((a + b) * 0.5, SPICE_ROOF_Y + 0.2))
			body.add_child(shape)
			# The sacks against the shop fronts: where a wall stands within reach of the lane.
			t = carry
			while t < run:
				var p := a + d * t
				for side: float in [-1.0, 1.0]:
					var wall := -1.0
					var o := 1.2
					while o <= 4.5:
						if map._in_building(p + n * side * o):
							wall = o
							break
						o += 0.25
					if wall < 0.0:
						continue
					var h := posmod(hash(Vector2i(roundi(p.x * 3.0), roundi(p.y * 3.0)) + Vector2i(int(side), 0)), 1000)
					var back := p + n * side * (wall - 0.45)
					var front := p + n * side * (wall - 1.0)
					for row in 2:
						var line := back if row == 0 else front
						var count := 4 if row == 0 else 3
						for j in count:
							var at := line + d * (float(j) - (count - 1) * 0.5) * 0.66
							_sack(goods, at, 0.28, 0.62 if row == 0 else 0.48, SPICES[(h + j * 3 + row * 5) % SPICES.size()])
							sacks += 1
					# A basket on the back row now and then.
					if h % 3 == 0:
						var bk := Vector3(back.x, 0.66, back.y)
						_tube(goods, bk, bk + Vector3.UP * 0.18, 0.18, 0.26, Color(0.56, 0.42, 0.24))
					_solid(body, (back + front) * 0.5, Vector3(1.3, 0.7, 2.7), yaw, 0.35)
				t += SPICE_STEP
			carry = t - run
	if map.server_only:
		return {"spice_souk_m": total, "spice_sacks": sacks}
	# The boards at the main lane's two ends.
	var font: Font = load("res://assets/fonts/IBMPlexSansArabic-Bold.ttf")
	for end in 2:
		var p0 := Vector2(longest[0][0], longest[0][1]) if end == 0 else Vector2(longest[-1][0], longest[-1][1])
		var p1 := Vector2(longest[1][0], longest[1][1]) if end == 0 else Vector2(longest[-2][0], longest[-2][1])
		var d := (p1 - p0).normalized()
		var yaw := atan2(d.x, d.y)
		_box(roof, _v(p0, SPICE_ROOF_Y + 0.9), Vector3(SPICE_SPAN + 0.8, 1.2, 0.4), yaw, timber)
		_box(roof, _v(p0 - d * 0.21, SPICE_ROOF_Y + 0.9), Vector3(SPICE_SPAN - 0.8, 0.9, 0.04), yaw, Color(0.14, 0.24, 0.2))
		var label := Label3D.new()
		label.text = "سوق التوابل\nSpice Souk"
		label.font = font
		label.font_size = 64
		label.pixel_size = 0.0072
		label.line_spacing = -18.0
		label.modulate = Color(0.95, 0.85, 0.6)
		label.outline_size = 0
		label.shaded = true
		label.double_sided = false
		label.visibility_range_end = 90.0
		label.transform = Transform3D(Basis(Vector3.UP, yaw + PI), _v(p0 - d * 0.25, SPICE_ROOF_Y + 0.9))
		label.name = "SpiceSoukBoard_%d" % end
		map.add_child(label)
	for pair: Array in [[roof, "SpiceSoukRoof", true], [goods, "SpiceSoukGoods", false]]:
		var st: SurfaceTool = pair[0]
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.roughness = 0.85
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		st.set_material(m)
		st.generate_normals()
		var mi := MeshInstance3D.new()
		mi.name = pair[1]
		mi.mesh = st.commit()
		mi.visibility_range_end = SPICE_FAR
		# (The shade's slats cast the souk's stripes of sun; the goods under it none to speak of.)
		if not pair[2]:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = 70.0
		map.add_child(mi)
	return {"spice_souk_m": total, "spice_sacks": sacks, "spice_lanterns": lanterns}


## Deira's Municipality Museum (1957, at the Spice Souk's creek end) drawn as itself: a long
## whitewashed house of two floors with the wooden verandah all along its front upstairs, on
## timber posts down to the street, a teak balustrade round it and the roof's eaves over it, green
## shutters on the upper windows behind, a plaque by the door. The front is the long wall nearest
## the souk's lane. The deck and posts are solid.
const MUSEUM := "Dubai Municipality Museum"
const MUSEUM_DEPTH := 2.2
const MUSEUM_POST := 2.3


static func municipality(map: Node3D) -> Dictionary:
	var poly := PackedVector2Array()
	var h := 0.0
	for b: Dictionary in map.data["buildings"]:
		if String(b.get("name", "")) == MUSEUM:
			poly = map._poly(b["poly"])
			h = float(b["height"])
			break
	if poly.size() < 4:
		return {}
	var lane: Array = []
	for st0: Dictionary in map.data["streets"]:
		if String(st0.get("name", "")) == SPICE_LANE:
			lane.append_array(st0["pts"])
	var c := CityMap._centroid(poly)
	# The front: of the long walls, the one whose middle is nearest the lane (or the first).
	var best := -1
	var best_d := INF
	var longest := 0.0
	for i in poly.size():
		longest = maxf(longest, poly[i].distance_to(poly[(i + 1) % poly.size()]))
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		if a.distance_to(b) < longest * 0.8:
			continue
		var m := (a + b) * 0.5
		var d := INF
		for q: Array in lane:
			d = minf(d, m.distance_to(Vector2(q[0], q[1])))
		if best < 0 or d < best_d:
			best = i
			best_d = d
	var a := poly[best]
	var b := poly[(best + 1) % poly.size()]
	var along := (b - a).normalized()
	var out := Vector2(-along.y, along.x)
	if out.dot((a + b) * 0.5 - c) < 0.0:
		out = -out
	var yaw := atan2(along.x, along.y)
	var run := a.distance_to(b)
	var floor_y := h * 0.5
	var teak := Color(0.36, 0.22, 0.12)
	var white := Color(0.95, 0.94, 0.9)
	var shutter := Color(0.2, 0.36, 0.3)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := StaticBody3D.new()
	body.name = "MuseumVerandah"
	map.add_child(body)
	var mid := (a + b) * 0.5 + out * (MUSEUM_DEPTH * 0.5)
	# The deck, its fascia, and the eaves over it.
	_box(st, _v(mid, floor_y - 0.1), Vector3(MUSEUM_DEPTH, 0.22, run), yaw, teak.darkened(0.15))
	_box(st, _v(mid + out * (MUSEUM_DEPTH * 0.5), floor_y - 0.2), Vector3(0.06, 0.36, run), yaw, white)
	_box(st, _v(mid + out * 0.2, h + 0.12), Vector3(MUSEUM_DEPTH + 0.8, 0.12, run + 0.6), yaw, white.darkened(0.08))
	_solid(body, mid, Vector3(MUSEUM_DEPTH, 0.22, run), yaw, floor_y - 0.1)
	# The posts, street to eaves, and the balustrade between them.
	var n := maxi(int(run / MUSEUM_POST), 2)
	var posts := 0
	for k in n + 1:
		var p := a + along * (run * float(k) / n) + out * (MUSEUM_DEPTH - 0.12)
		_box(st, _v(p, (h + 0.1) * 0.5), Vector3(0.2, h + 0.1, 0.2), yaw, teak)
		_solid(body, p, Vector3(0.24, h, 0.24), yaw, h * 0.5)
		posts += 1
	var rail := mid + out * (MUSEUM_DEPTH * 0.5 - 0.12)
	_box(st, _v(rail, floor_y + 0.95), Vector3(0.1, 0.08, run), yaw, teak)
	_box(st, _v(rail, floor_y + 0.12), Vector3(0.08, 0.06, run), yaw, teak)
	var t := 0.15
	while t < run:
		var p := a + along * t + out * (MUSEUM_DEPTH - 0.12)
		_box(st, _v(p, floor_y + 0.53), Vector3(0.05, 0.8, 0.05), yaw, teak.lightened(0.08))
		t += 0.16
	# The ends of the verandah railed too.
	for e: Vector2 in [a, b]:
		var em := e + out * (MUSEUM_DEPTH * 0.5)
		_box(st, _v(em, floor_y + 0.95), Vector3(MUSEUM_DEPTH, 0.08, 0.1), yaw, teak)
	# Green shutters, folded open either side of the upper windows (the facade's own windows sit
	# along the wall at the floor's bays).
	var bays := maxi(int(run / 3.0), 1)
	for k in bays:
		var w := a + along * (run * (float(k) + 0.5) / bays) + out * 0.06
		for side: float in [-1.0, 1.0]:
			_box(st, _v(w + along * side * 0.85, floor_y + 1.6), Vector3(0.04, 1.4, 0.5), yaw, shutter)
	st.set_material(_museum_material())
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "MuseumVerandahMesh"
	mi.mesh = st.commit()
	mi.visibility_range_end = 320.0
	map.add_child(mi)
	var label := Label3D.new()
	label.text = "متحف بلدية دبي\nDubai Municipality Museum"
	label.font = load("res://assets/fonts/IBMPlexSansArabic-Bold.ttf")
	label.font_size = 40
	label.pixel_size = 0.006
	label.modulate = Color(0.25, 0.2, 0.15)
	label.outline_size = 0
	label.shaded = true
	label.double_sided = false
	label.visibility_range_end = 45.0
	label.name = "MuseumPlaque"
	var door := (a + b) * 0.5 + along * 2.2 + out * 0.04
	label.transform = Transform3D(Basis(Vector3.UP, atan2(out.x, out.y)), _v(door, 2.4))
	map.add_child(label)
	return {"museum_posts": posts}


static func _museum_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.8
	return m


## An open sack of spice at `at`: jute, its rim rolled down, a heap of the spice standing in it.
static func _sack(st: SurfaceTool, at: Vector2, r: float, h: float, spice: Color) -> void:
	var g := Vector3(at.x, 0.0, at.y)
	_tube(st, g, g + Vector3.UP * h, r * 0.92, r, BURLAP)
	_tube(st, g + Vector3.UP * (h - 0.08), g + Vector3.UP * (h + 0.02), r + 0.06, r + 0.06, BURLAP.darkened(0.15))
	_tube(st, g + Vector3.UP * (h - 0.02), g + Vector3.UP * (h + 0.16), r * 0.98, 0.04, spice)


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
## The apron out over the shallows (m) and its top (m up). The lip no higher than a player walks up
## out of the water: with no step-up the 0.35 m capsule meets a 0.1 m edge at 44 degrees from the
## vertical, under the 50 a body climbs (NetPlayer.floor_max_angle); 0.16 m met it at 57, a wall.
const QUAY_APRON := 1.1
const QUAY_LIP := 0.1
## How near along the bank a road runs (|cos| of the angle) for its stretch of bank to be faced.
const ROADSIDE_DOT := 0.85
const QUAY_CONCRETE := "res://assets/textures/concrete_wall_008/concrete_wall_008_diff_1k.jpg"
static func quays(map: Node3D) -> Dictionary:
	var counts := {"quay_m": 0.0, "bollards": 0, "cargo": 0, "roadside_m": 0.0, "aprons": 0}
	if not map.data.get("gulf_grown", false):
		return counts
	var centre: Vector2 = map._play_centre
	var segs := _street_segments(map, centre, BOATS_REACH + 60.0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# (The quay itself, its wall, coping and paving, in a second surface: concrete laid on it.)
	var sq := SurfaceTool.new()
	sq.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := StaticBody3D.new()
	body.name = "CreekCargo"
	body.set_meta("surface", 2)
	map.add_child(body)
	# (Over the concrete picture, a warm mid grey, a cool tint to take its yellow out: the wharf's sun-bleached concrete, the
	# coping lighter, the paving a shade warmer with the sand on it, the waterline green-black.)
	var concrete := Color(0.62, 0.66, 0.78)
	var paving := Color(0.6, 0.63, 0.74)
	var weed := Color(0.32, 0.36, 0.3)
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
				if map._in_building(mid + n * 1.5) or map._in_water(mid + n * 3.0):
					continue
				# (Where a road runs along the bank, the creek's corniche: the wall and the apron, no
				# paving over the road, no bollards or cargo in it. Not where one crosses: a bridge.)
				var roadside := false
				var street := _street_near(segs, mid, 3.0)
				if not street.is_empty():
					if absf(((street[1] as Vector2) - (street[0] as Vector2)).normalized().dot(d)) < ROADSIDE_DOT:
						continue
					roadside = true
				k += 1
				counts["quay_m"] += p0.distance_to(p1)
				# The wall's face down into the water, and its coping: an apron QUAY_APRON out over the
				# shallows, so the wharf ends in a straight concrete edge over deep water, not in the
				# clear shallows' sand (the cloud shots, Dec 14). Short of the moored boats (1.2 m out).
				var w0 := p0 - n * QUAY_APRON
				var w1 := p1 - n * QUAY_APRON
				_quad(sq, _v(w0, -1.6), _v(w1, -1.6), _v(w1, QUAY_LIP), _v(w0, QUAY_LIP), concrete.darkened(0.2))
				# The waterline: weed and the tide's stain along the foot of the wall.
				_quad(sq, _v(w0 - n * 0.01, -0.3), _v(w1 - n * 0.01, -0.3), _v(w1 - n * 0.01, 0.1), _v(w0 - n * 0.01, 0.1), weed)
				_quad(sq, _v(w0, QUAY_LIP), _v(w1, QUAY_LIP), _v(p1 + n * 0.3, QUAY_LIP), _v(p0 + n * 0.3, QUAY_LIP), concrete.lightened(0.08))
				# (The coping's inland step down to the paving.)
				_quad(sq, _v(p0 + n * 0.3, QUAY_LIP), _v(p1 + n * 0.3, QUAY_LIP), _v(p1 + n * 0.3, 0.05), _v(p0 + n * 0.3, 0.05), concrete)
				# (Stood on: the apron is solid, on the server too.)
				var apron := CollisionShape3D.new()
				var slab := BoxShape3D.new()
				slab.size = Vector3(p0.distance_to(p1), QUAY_LIP + 0.3, QUAY_APRON + 0.3)
				apron.shape = slab
				apron.transform = Transform3D(Basis(Vector3.UP, atan2(d.x, d.y) + PI * 0.5), _v(mid - n * (QUAY_APRON - 0.3) * 0.5, (QUAY_LIP - 0.3) * 0.5))
				body.add_child(apron)
				counts["aprons"] += 1
				if not roadside:
					_quad(sq, _v(p0 + n * 0.3, 0.05), _v(p1 + n * 0.3, 0.05), _v(p1 + n * QUAY_TOP, 0.05), _v(p0 + n * QUAY_TOP, 0.05), paving)
				# A bollard each step and a tyre on the face below it.
				var yaw := atan2(d.x, d.y)
				if roadside:
					counts["roadside_m"] += p0.distance_to(p1)
					continue
				# (At the edge of the apron, where the ropes go; the tyre on the face below.)
				var edge := p0 - n * (QUAY_APRON - 0.45)
				_box(st, _v(edge, QUAY_LIP + 0.3), Vector3(0.34, 0.6, 0.34), yaw, black)
				_box(st, _v(edge, QUAY_LIP + 0.62), Vector3(0.48, 0.08, 0.48), yaw, black)
				_box(st, _v(p0 - n * (QUAY_APRON + 0.11), -0.25), Vector3(0.75, 0.75, 0.22), yaw, black.lightened(0.05))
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
	# The quay in concrete (the cloud shots, Dec 14: a flat grey strip, no wall to it), laid in world
	# space so no seams between the 9 m steps.
	var mq := StandardMaterial3D.new()
	mq.vertex_color_use_as_albedo = true
	mq.albedo_texture = load(QUAY_CONCRETE)
	mq.uv1_triplanar = true
	mq.uv1_world_triplanar = true
	mq.uv1_scale = Vector3.ONE / 3.0
	mq.roughness = 0.92
	sq.set_material(mq)
	sq.generate_normals()
	# (Its own instance, casting no shadow: flat at the water, it threw none worth two shadow passes
	# a view. The bollards and the cargo keep theirs.)
	var mi_q := MeshInstance3D.new()
	mi_q.name = "CreekQuayWall"
	mi_q.mesh = sq.commit()
	mi_q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	map.add_child(mi)
	map.add_child(mi_q)
	return counts


## The street segment within margin of p ([a, b, width]), or [] where none is.
static func _street_near(segs: Array, p: Vector2, margin: float) -> Array:
	for s: Array in segs:
		var q := Geometry2D.get_closest_point_to_segment(p, s[0], s[1])
		if p.distance_to(q) < float(s[2]) * 0.5 + margin:
			return s
	return []


static func _near_street(segs: Array, p: Vector2, margin: float) -> bool:
	for s: Array in segs:
		var q := Geometry2D.get_closest_point_to_segment(p, s[0], s[1])
		if p.distance_to(q) < float(s[2]) * 0.5 + margin:
			return true
	return false


## How far past the fighting area Deira's and Bur Dubai's lanes (7 to 12 m) have cars parked along
## them (CityMap._parked_cars, one side, half up on the kerb).
const LANE_CARS := 40.0

## The street at ground level where a player lands (the lead, Dec 13: "street-level realism"), round
## the fighting area (DRESS_REACH past it): what Deira's and Bur Dubai's streets have on them.
##  - Fabric sun shades over the shops' bays (faded greens, blues, maroon, sand; some striped).
##  - The municipality's green bins on the pavement, flattened cartons and a bag of rubbish by them
##    (the bins solid: cover, on the server too).
##  - Street-name plates on poles where a named street starts and every DRESS_PLATE_STEP metres,
##    the map's own names (Arabic over English), the city's blue plates.
##  - Wear: oil stains where cars stand, sand blown along the kerbs and the walls' feet, litter.
## All of it ours (drawn from code), no brands. Clients draw it in DRESS_CELL squares, each one
## mesh (one draw) with the opaque parts and one with the stains, none past DRESS_FAR.
const DRESS_REACH := 30.0
const DRESS_CELL := 240.0
const DRESS_FAR := 250.0
const DRESS_BIN_STEP := 42.0
const DRESS_PLATE_STEP := 130.0
const AWNING_SHARE := 55
const AWNING_COLOURS := [Color(0.18, 0.42, 0.3), Color(0.16, 0.3, 0.5), Color(0.5, 0.16, 0.14), Color(0.78, 0.7, 0.52),
	Color(0.82, 0.5, 0.16), Color(0.32, 0.5, 0.56), Color(0.62, 0.62, 0.6)]
static func street_dress(map: Node3D) -> Dictionary:
	var counts := {"awnings": 0, "bins": 0, "plates": 0, "stains": 0}
	if not map.data.get("gulf_grown", false):
		return counts
	var area := Rect2(map._play_centre - map.play_half(), map.play_half() * 2.0).grow(DRESS_REACH)
	var client: bool = not map.server_only
	var chunks := {}
	var body := StaticBody3D.new()
	body.name = "GulfStreetBins"
	# (Plastic: a dull knock, no sparks.)
	body.set_meta("surface", 2)
	map.add_child(body)
	# The bins first (solid: on the server too), then what only clients draw.
	var kerbs := _kerb_index(map)
	var si := -1
	for s: Dictionary in map.data["streets"]:
		si += 1
		var w := float(s["width"])
		if w < 5.0 or String(s["kind"]) in ["footway", "path", "steps", "motorway", "trunk"]:
			continue
		var pts: Array = s["pts"]
		var carry := 9.0 + float(posmod(si * 7, 20))
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var d := a.distance_to(b)
			if d < 0.5:
				continue
			var dir := (b - a) / d
			var t := carry
			while t < d:
				var sgn := 1.0 if int(t / DRESS_BIN_STEP + si) % 2 == 0 else -1.0
				var out := Vector2(dir.y, -dir.x) * sgn
				var spot := a + dir * t + out * (w * 0.5 + 0.95)
				t += DRESS_BIN_STEP
				if not area.has_point(spot) or not _bin_room(map, spot, dir, out):
					continue
				var y := _kerb_y(kerbs, spot)
				var yaw := atan2(-out.x, -out.y)
				var shape := CollisionShape3D.new()
				var box := BoxShape3D.new()
				box.size = Vector3(1.3, 1.2, 1.05)
				shape.shape = box
				shape.transform = Transform3D(Basis(Vector3.UP, yaw), _v(spot, y + 0.6))
				body.add_child(shape)
				map._prop_spots.append(spot)
				var key := Vector2i(floori(spot.x / 4.0), floori(spot.y / 4.0))
				for gx in range(-1, 2):
					for gz in range(-1, 2):
						var k2 := key + Vector2i(gx, gz)
						if not map._props_grid.has(k2):
							map._props_grid[k2] = []
						(map._props_grid[k2] as Array).append(spot)
				counts["bins"] += 1
				if client:
					_bin(_dress_st(chunks, spot, 0), spot, y, dir, out, posmod(hash(key), 1000))
			carry = t - d
	if not client:
		return counts
	counts["awnings"] = _awnings(map, chunks, area)
	counts["plates"] = _plates(map, chunks, area, kerbs)
	counts["stains"] = _wear(map, chunks, area)
	# (The shades' fabric is one sheet, seen from above and below: the souq bays' shader, its vertex
	# colour as it is, both sides, as the StandardMaterial3D it was; an awning comes down with its
	# building.)
	var solid := ShaderMaterial.new()
	solid.shader = DamasceneStyle.SOUQ_SHOPS_SHADER
	solid.set_shader_parameter("roughness", 0.88)
	var stain := StandardMaterial3D.new()
	stain.vertex_color_use_as_albedo = true
	stain.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	stain.render_priority = -4
	stain.albedo_texture = RangeFx._soft_texture()
	stain.roughness = 1.0
	for key: Vector2i in chunks:
		for kind in 2:
			var st: SurfaceTool = (chunks[key] as Array)[kind]
			if st == null:
				continue
			st.set_material(solid if kind == 0 else stain)
			if kind == 0:
				st.generate_normals()
			var mi := MeshInstance3D.new()
			mi.name = "GulfDress_%d_%d_%d" % [key.x, key.y, kind]
			mi.mesh = st.commit()
			mi.visibility_range_end = DRESS_FAR
			mi.visibility_range_end_margin = 8.0
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			# (No shadows: the shades' and bins' cost a street view 5 to 7 draw calls, and the sun
			# straight over the Gulf's streets most of the day casts them small.)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# (Measured from the square's middle: its things are up to DRESS_CELL * 0.7 nearer.)
			mi.position = Vector3.ZERO
			map.add_child(mi)
	return counts


## The chunk's SurfaceTool for the opaque things (0) or the stains (1), begun when first asked.
## (`fall_tag`: the building what is drawn next hangs on, for the shelling, CUSTOM0: an awning comes
## down with its building; anything else 0, none.)
static func _dress_st(chunks: Dictionary, at: Vector2, kind: int, fall_tag := Color(0, 0, 0, 0)) -> SurfaceTool:
	var key := Vector2i(floori(at.x / DRESS_CELL), floori(at.y / DRESS_CELL))
	if not chunks.has(key):
		chunks[key] = [null, null]
	var pair: Array = chunks[key]
	if pair[kind] == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		if kind == 0:
			st.set_custom_format(0, SurfaceTool.CUSTOM_R_FLOAT)
		pair[kind] = st
	if kind == 0:
		(pair[kind] as SurfaceTool).set_custom(0, fall_tag)
	return pair[kind]


## Room for a bin on the pavement at `spot`: off buildings, doorways, cars, the street (a crossing
## street's) and the other props, a body's room beside it.
static func _bin_room(map: Node3D, spot: Vector2, dir: Vector2, out: Vector2) -> bool:
	for q: Vector2 in [spot, spot + dir * 0.8, spot - dir * 0.8, spot + out * 0.6, spot - out * 0.6, spot + dir * 1.9]:
		if map._in_building(q) or map._in_water(q):
			return false
	if map._on_street(spot) or map._by_a_door(spot) or map._in_a_car(spot, 1.0):
		return false
	for q: Vector2 in map._props_grid.get(Vector2i(floori(spot.x / 4.0), floori(spot.y / 4.0)), []):
		if q.distance_to(spot) < 2.5:
			return false
	return true


## The pavement's pieces (CityMap.sidewalk_pieces) by 10 m cell, for _kerb_y.
static func _kerb_index(map: Node3D) -> Dictionary:
	var cells := {}
	for p: Array in map.sidewalk_pieces:
		var a: Vector2 = p[0]
		var b: Vector2 = p[1]
		var reach := float(p[3]) + float(p[4]) + 1.0
		var lo := Vector2i(floori((minf(a.x, b.x) - reach) / 10.0), floori((minf(a.y, b.y) - reach) / 10.0))
		var hi := Vector2i(floori((maxf(a.x, b.x) + reach) / 10.0), floori((maxf(a.y, b.y) + reach) / 10.0))
		for cx in range(lo.x, hi.x + 1):
			for cy in range(lo.y, hi.y + 1):
				var k := Vector2i(cx, cy)
				if not cells.has(k):
					cells[k] = []
				(cells[k] as Array).append(p)
	return cells


## The ground's height at `p`: the pavement's top where a piece of it is, else the street's.
static func _kerb_y(cells: Dictionary, p: Vector2) -> float:
	for piece: Array in cells.get(Vector2i(floori(p.x / 10.0), floori(p.y / 10.0)), []):
		var a: Vector2 = piece[0]
		var b: Vector2 = piece[1]
		var out: Vector2 = piece[2]
		var half := float(piece[3])
		var along := (b - a).normalized()
		var t := (p - a).dot(along)
		var off := (p - a).dot(out)
		if t >= -0.2 and t <= a.distance_to(b) + 0.2 and off >= half and off <= half + float(piece[4]):
			return CityMap.CURB_H
	return 0.02


## A municipality bin (green, a white band, its lid, two wheels), facing the street, with cartons
## flattened against it and a black bag of rubbish beside it.
static func _bin(st: SurfaceTool, at: Vector2, y: float, dir: Vector2, out: Vector2, h: int) -> void:
	var yaw := atan2(dir.x, dir.y)
	var green := Color(0.16, 0.38, 0.2).darkened(float(h % 5) * 0.03)
	_box(st, _v(at, y + 0.58), Vector3(1.05, 1.0, 1.28), yaw, green)
	_box(st, _v(at, y + 0.72), Vector3(1.07, 0.1, 1.3), yaw, Color(0.86, 0.86, 0.82))
	_box(st, _v(at - out * 0.04, y + 1.12), Vector3(1.15, 0.07, 1.36), yaw + float(h % 7 - 3) * 0.01, green.darkened(0.25))
	for side: float in [-0.4, 0.4]:
		_box(st, _v(at + dir * side + out * 0.42, y + 0.1), Vector3(0.1, 0.2, 0.2), yaw, Color(0.06, 0.06, 0.06))
	var card := Color(0.6, 0.48, 0.32)
	if h % 3 != 0:
		_box(st, _v(at + dir * 1.05 - out * 0.15, y + 0.42), Vector3(0.06, 0.8, 0.7), yaw + 0.25, card)
		_box(st, _v(at + dir * 1.18 - out * 0.05, y + 0.32), Vector3(0.05, 0.6, 0.55), yaw - 0.2, card.lightened(0.08))
	if h % 2 == 0:
		_box(st, _v(at - dir * 1.0 + out * 0.1, y + 0.22), Vector3(0.55, 0.42, 0.5), yaw + 0.4, Color(0.05, 0.05, 0.06))


## Sun shades over the shops' bays, as CityMap._shopfront_signs lays the bays out: a sloping sheet
## from above the sign board out over the pavement, a hem along its front. Returns how many.
static func _awnings(map: Node3D, chunks: Dictionary, area: Rect2) -> int:
	var n := 0
	for b: Dictionary in map.data["buildings"]:
		var hgt: float = b["height"]
		var floors := clampi(int(b["levels"]), 1, 40)
		var floor_h := hgt / floors
		if floor_h < 2.9 or floors < 2 or not shop_building(map, b):
			continue
		var poly: PackedVector2Array = CityMap._poly(b["poly"])
		if poly.size() < 3:
			continue
		if Geometry2D.is_polygon_clockwise(poly):
			poly.reverse()
		var count := poly.size()
		var longest := 0
		for i in count:
			if poly[i].distance_to(poly[(i + 1) % count]) > poly[longest].distance_to(poly[(longest + 1) % count]):
				longest = i
		var glass_top := minf(2.9, floor_h - 0.75)
		var y0 := glass_top + 1.0
		var fall_tag := Color(float(int(map.call("fall_of", b)) + 1), 0.0, 0.0, 0.0)
		for i in count:
			var a := poly[i]
			var bb := poly[(i + 1) % count]
			var edge := bb.distance_to(a)
			if edge < 2.2:
				continue
			var dir := (bb - a) / edge
			var out := Vector2(dir.y, -dir.x)
			var mid := (a + bb) * 0.5
			if not area.has_point(mid) or map._in_building(mid + out * 1.2) or map._in_building(mid + out * 1.6):
				continue
			var bays := maxi(1, floori((edge - 0.6) / CityMap.SHOP_BAY))
			for k in bays:
				var t := (k + 0.5) / bays * edge
				if i == longest and absf(t - edge * 0.5) < CityMap.SHOP_BAY * 0.5 + 0.4:
					continue
				var at := a + dir * t
				var h := posmod(hash(Vector2i(roundi(at.x * 10.0), roundi(at.y * 10.0))), 10000)
				if h % 100 >= AWNING_SHARE:
					continue
				var half := (edge / bays - 0.4) * 0.5
				var deep := 1.1 + float(h % 4) * 0.1
				var col: Color = AWNING_COLOURS[(h / 100) % AWNING_COLOURS.size()]
				col = col.lerp(Color(0.8, 0.76, 0.66), float(h / 7 % 30) / 100.0)
				var striped := (h / 1000) % 3 == 0
				var st := _dress_st(chunks, at, 0, fall_tag)
				var strips := 5 if striped else 1
				for s in strips:
					var u0 := -half + 2.0 * half * s / strips
					var u1 := -half + 2.0 * half * (s + 1) / strips
					var c := col if s % 2 == 0 else Color(0.9, 0.88, 0.82)
					var w0 := at + dir * u0 + out * 0.05
					var w1 := at + dir * u1 + out * 0.05
					_quad(st, _v(w0, y0), _v(w1, y0), _v(w1 + out * deep, y0 - 0.38), _v(w0 + out * deep, y0 - 0.38), c)
					_quad(st, _v(w0 + out * deep, y0 - 0.38), _v(w1 + out * deep, y0 - 0.38), _v(w1 + out * deep, y0 - 0.62), _v(w0 + out * deep, y0 - 0.62), c.darkened(0.12))
				# Its two arms back to the wall.
				for u: float in [-half + 0.05, half - 0.05]:
					var p := at + dir * u
					_quad(st, _v(p + out * 0.05, y0 - 0.02), _v(p + out * 0.05, y0 - 0.06), _v(p + out * deep, y0 - 0.44), _v(p + out * deep, y0 - 0.4), Color(0.2, 0.2, 0.2))
				n += 1
	return n


## The blue street-name plates: on a pole on the pavement where each named street starts (within
## the area) and then every DRESS_PLATE_STEP metres, the name in Arabic over its English, facing
## the street. Returns how many.
static func _plates(map: Node3D, chunks: Dictionary, area: Rect2, kerbs: Dictionary) -> int:
	var n := 0
	var font: Font = load("res://assets/fonts/IBMPlexSansArabic-Bold.ttf")
	var blue := Color(0.08, 0.22, 0.48)
	for s: Dictionary in map.data["streets"]:
		var ar := String(s.get("name_ar", "")).replace(char(0x200f), "").strip_edges()
		var en := String(s.get("name", "")).strip_edges()
		if ar == "" or String(s["kind"]) in ["motorway", "trunk", "steps", "path"]:
			continue
		var w := float(s["width"])
		var pts: Array = s["pts"]
		var walked := 0.0
		var next := 6.0
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var d := a.distance_to(b)
			if d < 0.5:
				continue
			var dir := (b - a) / d
			while next < walked + d:
				var at := a + dir * (next - walked)
				next += DRESS_PLATE_STEP
				if not area.has_point(at):
					continue
				for sgn: float in [1.0, -1.0]:
					var out := Vector2(dir.y, -dir.x) * sgn
					var spot := at + out * (w * 0.5 + 0.5)
					if map._in_building(spot) or map._in_building(spot + out * 0.4) or map._by_a_door(spot) or map._in_a_car(spot, 0.6) or map._in_water(spot):
						continue
					var y := _kerb_y(kerbs, spot)
					var yaw := atan2(dir.x, dir.y)
					var st := _dress_st(chunks, spot, 0)
					_box(st, _v(spot, y + 1.4), Vector3(0.07, 2.8, 0.07), yaw, Color(0.5, 0.5, 0.48))
					var long := maxi(ar.length(), int(en.length() * 0.55))
					var plate_w := clampf(0.25 + long * 0.11, 0.9, 2.6)
					var face := spot - out * 0.05
					_box(st, _v(face, y + 2.45), Vector3(0.04, 0.5, plate_w), yaw, Color(0.92, 0.92, 0.9))
					_box(st, _v(face - out * 0.005, y + 2.45), Vector3(0.042, 0.44, plate_w - 0.06), yaw, blue)
					var label := Label3D.new()
					label.text = ar if en == "" else ar + "\n" + en
					label.font = font
					label.font_size = 40
					label.line_spacing = -10.0
					label.pixel_size = 0.0045 if en == "" else 0.0036
					label.modulate = Color(0.97, 0.97, 0.95)
					label.outline_size = 0
					label.shaded = false
					label.double_sided = false
					label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					label.visibility_range_end = 45.0
					label.width = plate_w / label.pixel_size
					label.autowrap_mode = TextServer.AUTOWRAP_OFF
					var to_street := -out
					label.transform = Transform3D(Basis(Vector3.UP, atan2(to_street.x, to_street.y)), _v(face - out * 0.03, y + 2.45))
					label.name = "StreetPlate_%d" % n
					map.add_child(label)
					n += 1
					break
			walked += d
	return n


## Oil stains where cars stand and drip, sand blown along the kerbs and the walls' feet, and litter
## (paper, plastic) by the walls. Returns how many stains and drifts.
static func _wear(map: Node3D, chunks: Dictionary, area: Rect2) -> int:
	var n := 0
	var si := -1
	for s: Dictionary in map.data["streets"]:
		si += 1
		var w := float(s["width"])
		if w < 5.0 or String(s["kind"]) in ["footway", "path", "steps"]:
			continue
		var pts: Array = s["pts"]
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var d := a.distance_to(b)
			if d < 1.0 or not (area.has_point(a) or area.has_point(b)):
				continue
			var dir := (b - a) / d
			var side := Vector2(dir.y, -dir.x)
			var t := 2.0
			while t < d:
				var at := a + dir * t
				t += 5.0
				var h := posmod(hash(Vector2i(roundi(at.x * 3.0), roundi(at.y * 3.0))), 100000)
				if not area.has_point(at):
					continue
				# A stain, nearer the kerbs than the middle (where cars stand).
				if h % 100 < 45:
					var across := (float(h / 100 % 100) / 100.0 - 0.5) * 2.0
					across = signf(across) * pow(absf(across), 0.5) * (w * 0.5 - 0.8)
					var r := 0.5 + float(h / 10000 % 10) * 0.12
					_blot(_dress_st(chunks, at, 1), at + side * across, 0.045, dir, r, r * (0.6 + float(h % 7) * 0.08), Color(0.04, 0.04, 0.04, 0.32 + float(h % 5) * 0.04))
					n += 1
				# Sand along a kerb.
				if (h / 3) % 100 < 30:
					var sg := 1.0 if (h / 7) % 2 == 0 else -1.0
					var p := at + side * sg * (w * 0.5 - 0.35)
					if not map._in_building(p):
						_blot(_dress_st(chunks, p, 1), p, 0.05, dir, 2.4, 0.55, Color(0.44, 0.34, 0.22, 0.6))
						n += 1
				# Litter at the wall's foot past the pavement.
				if (h / 11) % 100 < 22:
					var sg := 1.0 if (h / 13) % 2 == 0 else -1.0
					var p := at + side * sg * (w * 0.5 + 1.4)
					if not map._in_building(p) and not map._on_street(p):
						var st := _dress_st(chunks, p, 0)
						for k in 3:
							var q := p + dir * (float(k) - 1.0) * 0.4 + side * sg * float((h / (17 + k)) % 5) * 0.08
							var col: Color = [Color(0.92, 0.92, 0.88), Color(0.3, 0.5, 0.7), Color(0.75, 0.2, 0.15), Color(0.85, 0.8, 0.6)][(h / (3 + k)) % 4]
							_box(st, _v(q, 0.2), Vector3(0.18, 0.02, 0.12 + k * 0.04), float(h % 628) / 100.0 + k, col)
	return n


## A flat soft blot on the ground (a stain, a drift), along `dir`.
static func _blot(st: SurfaceTool, at: Vector2, y: float, dir: Vector2, along: float, across: float, col: Color) -> void:
	var u := dir * along
	var v := Vector2(dir.y, -dir.x) * across
	var c := [at - u - v, at + u - v, at + u + v, at - u + v]
	var uv := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	for k: int in [0, 1, 2, 0, 2, 3]:
		# (Lit as the ground is: unshaded, the drifts shone in the dark.)
		st.set_color(col)
		st.set_normal(Vector3.UP)
		st.set_uv(uv[k])
		st.add_vertex(_v(c[k], y))


## Al Fahidi Fort (about 1787, Dubai Museum since 1971) dressed as itself: the danjal (the
## timber beam ends that stand out of a Gulf fort's towers and walls under the crenellations),
## the museum's courtyard (a dhow up on trestles, a barasti hut of palm fronds with its frond
## wind tower, water jars, a bench), two old cannons on timber carriages by the gate, the flag
## over the inner tower, its name plate by the gate, and the paved square round it (the square
## was bare earth, its stones none, and the tufts of grass with it). The fort's walls and towers
## are CityMap._walled_fort's; this adds to them. Collision for the boat, the hut and the cannons
## on the server too. Returns the counts.
const FAHIDI := "Al Fahidi Fort"
## The square's slabs (m), how far out from the fort's walls it is paved (m), and how far the
## dress is drawn (m).
const PAVE_STEP := 1.5
const PAVE_REACH := 18.0
const FAHIDI_FAR := 260.0
const FAHIDI_DHOW_SCALE := 0.55
static func fahidi(map: Node3D) -> Dictionary:
	var counts := {"danjal": 0, "paved_m2": 0.0, "pieces": 0}
	var fort: Dictionary = {}
	for b: Dictionary in map.data["buildings"]:
		if String(b.get("name", "")) == FAHIDI and String(b.get("kind", "")) == "fort":
			fort = b
			break
	if fort.is_empty():
		return counts
	var poly := CityMap._poly(fort["poly"])
	if Geometry2D.is_polygon_clockwise(poly):
		poly.reverse()
	var long := CityMap._fort_walls(poly)
	if long.size() != 4:
		return counts
	var n := poly.size()
	var fc := CityMap._centroid(poly)
	var wall_h := minf(float(fort["height"]), 9.5)
	# The towers as _walled_fort finds them: the outline's points between the long walls.
	var towers: Array = []
	for k in 4:
		var pts := PackedVector2Array()
		var i := (long[k] + 1) % n
		while true:
			pts.append(poly[i])
			if i == long[(k + 1) % 4]:
				break
			i = (i + 1) % n
		var c := CityMap._centroid(pts)
		var r := 0.0
		for q in pts:
			r += q.distance_to(c) / pts.size()
		towers.append([c, clampf(r, 2.2, 4.0)])
	# The walls: [a, b, along, out] with `out` away from the courtyard; the gate's the one facing
	# furthest west, as there.
	var walls: Array = []
	var gate_k := 0
	var west := -INF
	for k in 4:
		var a := poly[long[k]]
		var b := poly[(long[k] + 1) % n]
		var d := (b - a).normalized()
		var out := Vector2(d.y, -d.x)
		if out.dot((a + b) * 0.5 - fc) < 0.0:
			out = -out
		walls.append([a, b, d, out])
		if -out.x > west:
			west = -out.x
			gate_k = k
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := StaticBody3D.new()
	body.name = "FahidiCourtyard"
	body.set_meta("surface", 2)
	map.add_child(body)
	var timber := Color(0.33, 0.22, 0.13)
	var dark_timber := Color(0.22, 0.15, 0.09)
	# The danjal: a ring of beam ends round each tower under its top, and a row along each wall.
	for t: Array in towers:
		var c: Vector2 = t[0]
		var r := float(t[1])
		var top := wall_h + 4.5
		var y := wall_h + 2.7
		var rad := lerpf(r + 0.3, r * 0.85, y / top)
		for j in 10:
			var dir := Vector2.from_angle(TAU * (j + 0.25) / 10.0)
			_box(st, _v(c + dir * (rad + 0.3), y), Vector3(0.13, 0.13, 0.9), atan2(dir.x, dir.y), timber)
			counts["danjal"] += 1
	for w: Array in walls:
		var a: Vector2 = w[0]
		var b: Vector2 = w[1]
		var d: Vector2 = w[2]
		var out: Vector2 = w[3]
		var e := a.distance_to(b)
		var y := wall_h - 0.9
		var lean := 0.35 * y / wall_h
		for j in floori(e / 2.4):
			var p := a.lerp(b, (j + 0.5) / floori(e / 2.4))
			if p.distance_to(a) < 3.5 or p.distance_to(b) < 3.5:
				continue
			_box(st, _v(p - out * lean + out * 0.32, y), Vector3(0.12, 0.12, 0.8), atan2(out.x, out.y), timber)
			counts["danjal"] += 1
	# The gate's wall: its middle, along and out.
	var gw: Array = walls[gate_k]
	var gd: Vector2 = gw[2]
	var gout: Vector2 = gw[3]
	var gmid: Vector2 = ((gw[0] as Vector2) - gd).lerp((gw[1] as Vector2) + gd, 0.5)
	# Two cannons on their carriages either side of the gate, pointing out over the square.
	for s: float in [-1.0, 1.0]:
		var at := gmid + gout * 3.2 + gd * s * 3.6
		_cannon(st, body, at, gout)
		counts["pieces"] += 1
	# The name plate by the gate: timber board on the wall, the name in Arabic over English.
	var plate_at := gmid + gd * 2.6 + gout * 0.15
	_box(st, _v(plate_at, 2.5), Vector3(1.9, 0.75, 0.06), atan2(gout.x, gout.y), dark_timber)
	var label := Label3D.new()
	label.name = "FahidiPlate"
	label.text = "حصن الفهيدي\nAl Fahidi Fort"
	label.font = load("res://assets/fonts/IBMPlexSansArabic-Bold.ttf")
	label.font_size = 40
	label.line_spacing = -10.0
	label.pixel_size = 0.0042
	label.modulate = Color(0.95, 0.88, 0.7)
	label.outline_size = 0
	label.shaded = false
	label.double_sided = false
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.visibility_range_end = 45.0
	label.transform = Transform3D(Basis(Vector3.UP, atan2(gout.x, gout.y)), _v(plate_at + gout * 0.05, 2.5))
	if not map.server_only:
		map.add_child(label)
	else:
		label.free()
	# The museum's courtyard. The dhow up on trestles along the wall to the gate's left, inside.
	var sw: Array = walls[(gate_k + 1) % 4]
	var sd: Vector2 = sw[2]
	var sin_: Vector2 = -(sw[3] as Vector2)
	var dhow_at: Vector2 = ((sw[0] as Vector2) + (sw[1] as Vector2)) * 0.5 + sin_ * (CityMap.FORT_WALL + 3.4)
	var dl: float = float(BOATS["gulf_dhow_01"][0]) * FAHIDI_DHOW_SCALE
	var db: float = float(BOATS["gulf_dhow_01"][1]) * FAHIDI_DHOW_SCALE
	for j in 3:
		var tp := dhow_at + sd * (float(j) - 1.0) * dl * 0.3
		_box(st, _v(tp, 0.45), Vector3(db * 0.9, 0.9, 0.35), atan2(sd.x, sd.y), timber)
	var dhow_xf := Transform3D(Basis(Vector3.UP, atan2(-sd.y, sd.x)).scaled(Vector3.ONE * FAHIDI_DHOW_SCALE), _v(dhow_at, 0.85))
	_solid(body, dhow_at, Vector3(db, 2.4, dl * 0.9), atan2(sd.x, sd.y), 0.85 + 1.2)
	counts["pieces"] += 1
	# The barasti hut against the wall to the gate's right: palm-frond walls on a timber frame, a
	# low pitched roof, a frond wind tower on it, its doorway toward the courtyard.
	var hw: Array = walls[(gate_k + 3) % 4]
	var hd: Vector2 = hw[2]
	var hin: Vector2 = -(hw[3] as Vector2)
	var hut_at: Vector2 = ((hw[0] as Vector2) + (hw[1] as Vector2)) * 0.5 + hin * (CityMap.FORT_WALL + 2.4)
	_barasti(st, hut_at, hd, hin)
	_solid(body, hut_at, Vector3(4.2, 2.7, 3.2), atan2(hin.x, hin.y), 1.35)
	counts["pieces"] += 1
	# Water jars by the hut and a timber bench along the gate's wall, inside.
	for j in 5:
		var jp := hut_at + hd * (2.9 + (j % 3) * 0.75) + hin * (0.5 + (j / 3) * 0.8)
		_jar(st, jp, 0.32, 0.85, Color(0.62, 0.42, 0.28).darkened(0.08 * (j % 2)))
		counts["pieces"] += 1
	# An abra up on blocks across the courtyard, and the old well (a round kerb, a timber frame
	# with its pulley over it).
	var abra_at := fc + gd * 5.5 - gout * 2.0
	for j in 2:
		_box(st, _v(abra_at + gout * (float(j) - 0.5) * 5.0, 0.3), Vector3(2.4, 0.6, 0.4), atan2(gout.x, gout.y), Color(0.42, 0.4, 0.37))
	var abra_xf := Transform3D(Basis(Vector3.UP, atan2(-gout.y, gout.x)), _v(abra_at, 0.6))
	_solid(body, abra_at, Vector3(2.6, 1.6, 9.5), atan2(gout.x, gout.y), 1.2)
	counts["pieces"] += 1
	var well_at := fc - gd * 5.5 + gout * 3.0
	var wring := Geometry2D.convex_hull(PackedVector2Array(range(12).map(func(j: int) -> Vector2: return well_at + Vector2.from_angle(TAU * j / 12.0) * 1.0)))
	for i in wring.size() - 1:
		var a := wring[i]
		var b := wring[i + 1]
		var rad := (((a + b) * 0.5) - well_at).normalized()
		_box(st, _v((a + b) * 0.5, 0.4), Vector3(a.distance_to(b) + 0.06, 0.8, 0.26), atan2(rad.x, rad.y), Color(0.6, 0.53, 0.43).darkened(0.05 * (i % 2)))
	_quad(st, _v(well_at + Vector2(-0.8, -0.8), 0.6), _v(well_at + Vector2(-0.8, 0.8), 0.6), _v(well_at + Vector2(0.8, 0.8), 0.6), _v(well_at + Vector2(0.8, -0.8), 0.6), Color(0.05, 0.05, 0.06))
	for s: float in [-1.0, 1.0]:
		_box(st, _v(well_at + gd * s * 1.05, 1.3), Vector3(0.14, 2.6, 0.14), 0.0, timber)
	_box(st, _v(well_at, 2.55), Vector3(0.12, 0.12, 2.3), atan2(gd.x, gd.y), timber)
	_tube(st, _v(well_at - gd * 0.12, 2.35), _v(well_at + gd * 0.12, 2.35), 0.18, 0.18, dark_timber)
	_solid(body, well_at, Vector3(2.1, 0.8, 2.1), 0.0, 0.4)
	counts["pieces"] += 1
	var bench_at := gmid - gout * (CityMap.FORT_WALL + 1.0) + gd * 6.0
	_box(st, _v(bench_at, 0.42), Vector3(3.2, 0.08, 0.6), atan2(gout.x, gout.y), timber)
	for s: float in [-1.3, 1.3]:
		_box(st, _v(bench_at + gd * s, 0.2), Vector3(0.12, 0.4, 0.5), atan2(gout.x, gout.y), dark_timber)
	# The flag over the inner tower across from the gate (_walled_fort's square watchtower).
	var ow: Array = walls[(gate_k + 2) % 4]
	var oin: Vector2 = -(ow[3] as Vector2)
	var tower_m: Vector2 = ((ow[0] as Vector2) + (ow[1] as Vector2)) * 0.5 + oin * (CityMap.FORT_WALL + 3.0)
	_flag(st, tower_m, wall_h + 8.0, ow[2])
	# The square round it: stone slabs where it was bare earth, out to PAVE_REACH from the walls,
	# not on the streets, the houses, the towers or inside the fort.
	var segs := _street_segments(map, fc, 140.0)
	var lo := fc - Vector2(80, 80)
	var tiles := {}
	var stone := Color(0.6, 0.53, 0.43)
	var grout := Color(0.4, 0.35, 0.29)
	for ix in int(160.0 / PAVE_STEP):
		for iz in int(160.0 / PAVE_STEP):
			var key := Vector2i(floori(lo.x / PAVE_STEP) + ix, floori(lo.y / PAVE_STEP) + iz)
			var q := (Vector2(key) + Vector2(0.5, 0.5)) * PAVE_STEP
			if Geometry2D.is_point_in_polygon(q, poly):
				continue
			var near := INF
			for i in n:
				near = minf(near, Geometry2D.get_closest_point_to_segment(q, poly[i], poly[(i + 1) % n]).distance_to(q))
			if near > PAVE_REACH:
				continue
			var in_tower := false
			for t: Array in towers:
				if q.distance_to(t[0]) < float(t[1]) + 0.6:
					in_tower = true
			if in_tower or map._in_building(q) or map._near_building(q, 0.4) or _near_street(segs, q, 0.6) or map._in_water(q):
				continue
			tiles[key] = true
			var h0 := posmod(hash(key), 97)
			var c0 := (Vector2(key)) * PAVE_STEP
			var c1 := c0 + Vector2(PAVE_STEP, PAVE_STEP)
			var g := 0.05
			_quad(st, Vector3(c0.x, 0.025, c0.y), Vector3(c0.x, 0.025, c1.y), Vector3(c1.x, 0.025, c1.y), Vector3(c1.x, 0.025, c0.y), grout)
			_quad(st, Vector3(c0.x + g, 0.04, c0.y + g), Vector3(c0.x + g, 0.04, c1.y - g), Vector3(c1.x - g, 0.04, c1.y - g), Vector3(c1.x - g, 0.04, c0.y + g),
				stone.darkened(float(h0 % 7) * 0.018).lightened(float(h0 % 3) * 0.02))
	counts["paved_m2"] = tiles.size() * PAVE_STEP * PAVE_STEP
	map.set_meta("paved_tiles", tiles)
	if map.server_only:
		return counts
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.92
	m.vertex_color_is_srgb = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(m)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "FahidiDress"
	mi.mesh = st.commit()
	mi.visibility_range_end = FAHIDI_FAR
	map.add_child(mi)
	var dhow := MapKit.merged_mesh("gulf_dhow_01")
	if dhow:
		var dm := MeshInstance3D.new()
		dm.name = "FahidiDhow"
		dm.mesh = dhow
		dm.transform = dhow_xf
		dm.visibility_range_end = FAHIDI_FAR * 0.6
		map.add_child(dm)
	var abra := MapKit.merged_mesh("gulf_abra_01")
	if abra:
		var am := MeshInstance3D.new()
		am.name = "FahidiAbra"
		am.mesh = abra
		am.transform = abra_xf
		am.visibility_range_end = FAHIDI_FAR * 0.5
		map.add_child(am)
	return counts


## A solid box for the courtyard's things: `size` (across, up, along `yaw`), its middle `mid_y` up.
static func _solid(body: StaticBody3D, at: Vector2, size: Vector3, yaw: float, mid_y: float) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.transform = Transform3D(Basis(Vector3.UP, yaw), _v(at, mid_y))
	body.add_child(shape)


## An old cannon on its timber carriage at `at`, its muzzle toward `dir`.
static func _cannon(st: SurfaceTool, body: StaticBody3D, at: Vector2, dir: Vector2) -> void:
	var yaw := atan2(dir.x, dir.y)
	var side := Vector2(-dir.y, dir.x)
	var wood := Color(0.36, 0.24, 0.14)
	var iron := Color(0.12, 0.12, 0.12)
	_box(st, _v(at, 0.45), Vector3(0.62, 0.36, 1.6), yaw, wood)
	for s: float in [-1.0, 1.0]:
		for f: float in [-0.5, 0.5]:
			_wheel(st, at + side * s * 0.38 + dir * f, side, 0.34, wood.darkened(0.25))
	# The barrel, its breech a little down (an octagon in two lengths, the muzzle narrower).
	var b0 := Vector3(at.x, 0.8, at.y) - Vector3(dir.x, 0.0, dir.y) * 0.75
	var b1 := Vector3(at.x, 0.92, at.y) + Vector3(dir.x, 0.0, dir.y) * 1.25
	_tube(st, b0, b0.lerp(b1, 0.55), 0.19, 0.16, iron)
	_tube(st, b0.lerp(b1, 0.55), b1, 0.15, 0.13, iron)
	_solid(body, at, Vector3(0.9, 1.1, 2.2), yaw, 0.55)


## A wheel of `r` at `at` on the axle `axle` (an octagon of a slab).
static func _wheel(st: SurfaceTool, at: Vector2, axle: Vector2, r: float, col: Color) -> void:
	var a3 := Vector3(axle.x, 0.0, axle.y).normalized()
	var c := Vector3(at.x, r, at.y)
	_tube(st, c - a3 * 0.05, c + a3 * 0.05, r, r, col)


## An eight-sided tube from `a` to `b`, radius `ra` to `rb`, with its ends closed.
static func _tube(st: SurfaceTool, a: Vector3, b: Vector3, ra: float, rb: float, col: Color) -> void:
	var ax := (b - a).normalized()
	var u := ax.cross(Vector3.UP)
	if u.length() < 0.01:
		u = ax.cross(Vector3.RIGHT)
	u = u.normalized()
	var v := ax.cross(u).normalized()
	var ring_a: Array[Vector3] = []
	var ring_b: Array[Vector3] = []
	for j in 8:
		var ang := TAU * j / 8.0
		var off := u * cos(ang) + v * sin(ang)
		ring_a.append(a + off * ra)
		ring_b.append(b + off * rb)
	for j in 8:
		var k := (j + 1) % 8
		_quad(st, ring_a[j], ring_a[k], ring_b[k], ring_b[j], col)
		for v3: Vector3 in [a, ring_a[k], ring_a[j], b, ring_b[j], ring_b[k]]:
			st.set_color(col.darkened(0.15))
			st.add_vertex(v3)


## A water jar: a fat eight-sided pot narrowing to its neck.
static func _jar(st: SurfaceTool, at: Vector2, r: float, h: float, col: Color) -> void:
	var g := Vector3(at.x, 0.0, at.y)
	_tube(st, g, g + Vector3.UP * h * 0.45, r * 0.65, r, col)
	_tube(st, g + Vector3.UP * h * 0.45, g + Vector3.UP * h * 0.85, r, r * 0.4, col)
	_tube(st, g + Vector3.UP * h * 0.85, g + Vector3.UP * h, r * 0.35, r * 0.42, col.darkened(0.1))


## A barasti hut at `at`: 4 m along `along`, 3 m deep toward `inward` (its doorway on that side).
static func _barasti(st: SurfaceTool, at: Vector2, along: Vector2, inward: Vector2) -> void:
	var frond := Color(0.6, 0.5, 0.33)
	var rib := Color(0.42, 0.33, 0.2)
	var yaw := atan2(along.x, along.y)
	var hl := 2.0
	var hd := 1.5
	var wall_h := 2.3
	var c := [at - along * hl - inward * hd, at + along * hl - inward * hd, at + along * hl + inward * hd, at - along * hl + inward * hd]
	for i in 4:
		var a: Vector2 = c[i]
		var b: Vector2 = c[(i + 1) % 4]
		_quad(st, _v(a, 0.0), _v(b, 0.0), _v(b, wall_h), _v(a, wall_h), frond.darkened(0.04 * i))
		# The frond bundles' ribs, upright every 0.4 m, outside.
		var e := a.distance_to(b)
		var o := (((a + b) * 0.5) - at).normalized()
		for j in floori(e / 0.4):
			var p := a.lerp(b, (j + 0.5) / floori(e / 0.4)) + o * 0.04
			_box(st, _v(p, wall_h * 0.5), Vector3(0.05, wall_h, 0.05), yaw, rib)
	# Its doorway, on the courtyard side.
	var door := at + inward * (hd + 0.02)
	_quad(st, _v(door - along * 0.5, 0.0), _v(door + along * 0.5, 0.0), _v(door + along * 0.5, 1.9), _v(door - along * 0.5, 1.9), Color(0.1, 0.08, 0.06))
	# The roof: two slopes up to a ridge along it, overhanging.
	var ridge_h := wall_h + 0.9
	var r0 := at - along * (hl + 0.3)
	var r1 := at + along * (hl + 0.3)
	for s: float in [-1.0, 1.0]:
		var e0 := r0 + inward * s * (hd + 0.35)
		var e1 := r1 + inward * s * (hd + 0.35)
		_quad(st, _v(e0, wall_h - 0.1), _v(e1, wall_h - 0.1), _v(r1, ridge_h), _v(r0, ridge_h), frond.darkened(0.12))
	# The gable ends.
	for e: Vector2 in [r0, r1]:
		var a := e - inward * (hd + 0.35)
		var b := e + inward * (hd + 0.35)
		for v3: Vector3 in [_v(a, wall_h - 0.1), _v(b, wall_h - 0.1), _v(e, ridge_h)]:
			st.set_color(frond.darkened(0.06))
			st.add_vertex(v3)
	# The frond wind tower over one end: a square shaft open on four sides at the top.
	var wt := at - along * 1.1
	_box(st, _v(wt, ridge_h + 0.9), Vector3(1.1, 1.8, 1.1), yaw, frond)
	_box(st, _v(wt, ridge_h + 1.9), Vector3(1.25, 0.12, 1.25), yaw, rib)
	for s: float in [-1.0, 1.0]:
		_box(st, _v(wt + along * s * 0.56, ridge_h + 1.25), Vector3(0.7, 0.8, 0.04), yaw, Color(0.12, 0.1, 0.08))
		_box(st, _v(wt + inward * s * 0.56, ridge_h + 1.25), Vector3(0.04, 0.8, 0.7), yaw, Color(0.12, 0.1, 0.08))


## A flagpole on the tower at `at` (its roof `roof` up) with the national flag flying along
## `along`: the red band at the hoist, then green, white and black.
static func _flag(st: SurfaceTool, at: Vector2, roof: float, along: Vector2) -> void:
	var pole_h := 6.0
	_box(st, _v(at, roof + pole_h * 0.5), Vector3(0.1, pole_h, 0.1), 0.0, Color(0.88, 0.88, 0.86))
	var top := roof + pole_h - 0.1
	var fl := 2.4
	var fh := 1.2
	var p0 := at + along * 0.06
	var bands := [[0.0, 0.25, 0.0, 1.0, Color(0.78, 0.1, 0.12)],
		[0.25, 1.0, 2.0 / 3.0, 1.0, Color(0.0, 0.45, 0.22)],
		[0.25, 1.0, 1.0 / 3.0, 2.0 / 3.0, Color(0.96, 0.96, 0.95)],
		[0.25, 1.0, 0.0, 1.0 / 3.0, Color(0.06, 0.06, 0.06)]]
	for bnd: Array in bands:
		# (A little sag along it, as in a light wind.)
		var a := p0 + along * fl * float(bnd[0])
		var b := p0 + along * fl * float(bnd[1])
		var y0 := top - fh + fh * float(bnd[2])
		var y1 := top - fh + fh * float(bnd[3])
		var sa := 0.12 * float(bnd[0])
		var sb := 0.12 * float(bnd[1])
		_quad(st, _v(a, y0 - sa), _v(b, y0 - sb), _v(b, y1 - sb), _v(a, y1 - sa), bnd[4])


## The abra stations on Dubai Creek, where OpenStreetMap has them (gulf_real.frame's metres per
## city): a timber pontoon out from the quay where the abras come alongside, a shade over it on
## timber posts with its fascia and crenels, benches, fenders and mooring posts, and the station's
## name on its fascia (Arabic over English). The deck is solid (on the server too: a fight can go
## out onto it); the rest is drawn on clients. Within ABRA_REACH of the fighting area.
const ABRA_STATIONS := {
	"dubai": [[-549.2, -131.9, "محطة عبرة بر دبي", "Bur Dubai Abra Station"],
		[-327.0, -165.0, "محطة عبرة السوق القديم", "Old Souk Abra Station"],
		[-51.4, -402.3, "محطة عبرة سوق ديرة القديم", "Deira Old Souk Abra Station"]],
	"deira": [[-252.7, 537.3, "محطة عبرة سوق ديرة القديم", "Deira Old Souk Abra Station"],
		[-528.3, 774.6, "محطة عبرة السوق القديم", "Old Souk Abra Station"]],
}
## The crossings (the abras' own routes across the creek, a dirham a ride): between two stations,
## by their English names, as they run.
const ABRA_ROUTES := [["Old Souk Abra Station", "Deira Old Souk Abra Station"],
	["Bur Dubai Abra Station", "Deira Old Souk Abra Station"]]
## Abras on each crossing at once.
const ABRA_CROSSERS := 3
const ABRA_REACH := 600.0
const ABRA_DECK := Vector2(13.0, 6.5)
const ABRA_FAR := 320.0
const ABRA_RAMP := 2.2
const ABRA_RAMP_W := 4.0
## Abras crossing the creek between the stations (abra_stations, built first): each route checked
## to run over water all the way (a bend of the creek between: none), ABRA_CROSSERS on it, moved
## by gulf_abra_crossing.gd in one multimesh. Clients only. Returns how many.
static func crossings(map: Node3D) -> int:
	var docks: Dictionary = map.get_meta("abra_docks", {})
	if map.server_only or docks.is_empty():
		return 0
	var routes: Array = []
	for pair: Array in ABRA_ROUTES:
		if not docks.has(pair[0]) or not docks.has(pair[1]):
			continue
		var a: Vector2 = docks[pair[0]][0]
		var b: Vector2 = docks[pair[1]][0]
		# Straight across, or round a bend: by one turning point out in the creek, the nearest to
		# the straight line that keeps both legs on the water.
		var way := PackedVector2Array()
		if _wet_line(map, a, b):
			way = PackedVector2Array([a, b])
		else:
			var mid := (a + b) * 0.5
			var across := (b - a).normalized().orthogonal()
			for k in range(1, 16):
				for sgn: float in [1.0, -1.0]:
					var turn_at := mid + across * sgn * float(k) * 15.0
					if way.is_empty() and map._in_water(turn_at) and _wet_line(map, a, turn_at) and _wet_line(map, turn_at, b):
						way = PackedVector2Array([a, turn_at, b])
		if not way.is_empty():
			routes.append(way)
	if routes.is_empty():
		return 0
	var mesh := MapKit.merged_mesh("gulf_abra_01")
	if mesh == null:
		return 0
	var settings: Node = map.get_tree().root.get_node_or_null("Settings") if map.is_inside_tree() else null
	var level := clampi(int(settings.graphics) if settings else 1, 0, 3)
	var node := MultiMeshInstance3D.new()
	node.name = "AbraCrossings"
	node.set_script(load("res://scenes/maps/styles/gulf_abra_crossing.gd"))
	node.set("routes", routes)
	node.set("per_route", ABRA_CROSSERS)
	node.set("surface", CityMap.water_level_at(100.0) - float(BOATS["gulf_abra_01"][2]))
	node.set("boat_mesh", mesh)
	node.set("water", CityMap.water_level_at(100.0))
	node.set("half_length", float(BOATS["gulf_abra_01"][0]) * 0.5)
	node.visibility_range_end = BOATS_FAR[level]
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if level >= 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	map.add_child(node)
	return routes.size() * ABRA_CROSSERS


static func _wet_line(map: Node3D, a: Vector2, b: Vector2) -> bool:
	var steps := maxi(4, int(a.distance_to(b) / 6.0))
	for k in range(1, steps):
		if not map._in_water(a.lerp(b, float(k) / float(steps))):
			return false
	return true


static func abra_stations(map: Node3D) -> int:
	var list: Array = ABRA_STATIONS.get(String(map.city), [])
	var decks: Array[PackedVector2Array] = []
	map.set_meta("abra_decks", decks)
	if list.is_empty() or not map.data.get("gulf_grown", false):
		return 0
	var centre: Vector2 = map._play_centre
	var font: Font = load("res://assets/fonts/IBMPlexSansArabic-Bold.ttf")
	var body := StaticBody3D.new()
	body.name = "AbraStations"
	body.set_meta("surface", 1)
	map.add_child(body)
	var surface := CityMap.water_level_at(100.0)
	var made := 0
	for s: Array in list:
		var p := Vector2(float(s[0]), float(s[1]))
		if p.distance_to(centre) > ABRA_REACH:
			continue
		# The bank nearest the station's point, and which way the water is.
		var best := INF
		var q := Vector2.ZERO
		var d := Vector2.ZERO
		for e: Array in map._deep_water:
			var ring: PackedVector2Array = e[1]
			for i in ring.size():
				var a := ring[i]
				var b := ring[(i + 1) % ring.size()]
				if a.distance_to(b) < 4.0:
					continue
				var c := Geometry2D.get_closest_point_to_segment(p, a, b)
				if c.distance_to(p) < best:
					best = c.distance_to(p)
					q = c
					d = (b - a).normalized()
		if best > 80.0:
			continue
		var w := Vector2(-d.y, d.x)
		if not map._in_water(q + w * 4.0):
			w = -w
		if not map._in_water(q + w * 4.0):
			continue
		var yaw := atan2(w.x, w.y)
		var hl := ABRA_DECK.x * 0.5
		var mid := q + w * (ABRA_DECK.y * 0.5 - 0.6)
		var deck := PackedVector2Array([mid - d * hl - w * ABRA_DECK.y * 0.5, mid + d * hl - w * ABRA_DECK.y * 0.5,
			mid + d * hl + w * ABRA_DECK.y * 0.5, mid - d * hl + w * ABRA_DECK.y * 0.5])
		decks.append(deck)
		# (Where an abra ties up to cross from here: off the deck's water side; crossings.)
		var docks: Dictionary = map.get_meta("abra_docks", {})
		docks[String(s[3])] = [mid + w * (ABRA_DECK.y * 0.5 + 1.8), d]
		map.set_meta("abra_docks", docks)
		# (Its deck over the drawn water, a ramp up to it from the quay.)
		var top := surface + 0.3
		_solid(body, mid, Vector3(ABRA_DECK.x, top - (surface - 0.4), ABRA_DECK.y), yaw, (top + surface - 0.4) * 0.5)
		var r0 := q - w * (0.6 + ABRA_RAMP)
		var r1 := q - w * 0.6
		var slope := atan2(top - 0.06, ABRA_RAMP)
		var ramp := CollisionShape3D.new()
		var rbox := BoxShape3D.new()
		rbox.size = Vector3(ABRA_RAMP_W, 0.2, ABRA_RAMP / cos(slope) + 0.1)
		ramp.shape = rbox
		ramp.transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -slope), _v((r0 + r1) * 0.5, (top + 0.06) * 0.5 - 0.1))
		body.add_child(ramp)
		made += 1
		if map.server_only:
			continue
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var plank := Color(0.5, 0.36, 0.22)
		var dark := Color(0.2, 0.14, 0.09)
		var cream := Color(0.82, 0.74, 0.6)
		# The pontoon under the deck, the deck's planks across it, and the fenders round its water
		# sides.
		_box(st, _v(mid, (top + surface - 0.45) * 0.5 - 0.06), Vector3(ABRA_DECK.x, top - surface + 0.3, ABRA_DECK.y), yaw, Color(0.24, 0.24, 0.25))
		var planks := int(ABRA_DECK.x / 0.3)
		for j in planks:
			var pp := mid + d * (-hl + (j + 0.5) * ABRA_DECK.x / planks)
			_box(st, _v(pp, top), Vector3(ABRA_DECK.x / planks - 0.03, 0.05, ABRA_DECK.y), yaw, plank.darkened(float(posmod(j * 7, 5)) * 0.04))
		for e: Array in [[w, ABRA_DECK.y * 0.5, ABRA_DECK.x], [d, hl, ABRA_DECK.y], [-d, hl, ABRA_DECK.y]]:
			var o: Vector2 = e[0]
			_box(st, _v(mid + o * (float(e[1]) + 0.12), top - 0.25), Vector3(float(e[2]), 0.4, 0.22), atan2(o.x, o.y), Color(0.08, 0.08, 0.08))
		# The ramp: planks up from the quay, its sides closed.
		var rh := d * ABRA_RAMP_W * 0.5
		_quad(st, _v(r0 - rh, 0.06), _v(r0 + rh, 0.06), _v(r1 + rh, top + 0.02), _v(r1 - rh, top + 0.02), plank.darkened(0.08))
		for sgn: float in [-1.0, 1.0]:
			var e0 := r0 + rh * sgn
			var e1 := r1 + rh * sgn
			_quad(st, _v(e0, 0.0), _v(e1, 0.0), _v(e1, top + 0.02), _v(e0, 0.06), dark)
			_box(st, _v(e1 - w * 0.05, top + 0.5), Vector3(0.1, 1.0, 0.1), yaw, dark)
		# Mooring posts along the water edge.
		for j in 4:
			var mp := mid + w * (ABRA_DECK.y * 0.5 - 0.25) + d * (-hl + 1.0 + j * (ABRA_DECK.x - 2.0) / 3.0)
			_box(st, _v(mp, top + 0.35), Vector3(0.22, 0.7, 0.22), yaw, dark)
		# The shade: six timber posts and a flat roof, cream fascia with a band of crenels on top.
		var roof_y := 3.3
		for sx: float in [-1.0, 0.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var pp := mid + d * sx * (hl - 0.7) + w * sz * (ABRA_DECK.y * 0.5 - 0.7)
				_box(st, _v(pp, top + (roof_y - top) * 0.5), Vector3(0.22, roof_y - top, 0.22), yaw, plank.darkened(0.15))
		_box(st, _v(mid, roof_y + 0.12), Vector3(ABRA_DECK.x + 0.6, 0.24, ABRA_DECK.y + 0.6), yaw, cream.darkened(0.08))
		for e: Array in [[w, ABRA_DECK.y * 0.5 + 0.3, ABRA_DECK.x + 0.6], [-w, ABRA_DECK.y * 0.5 + 0.3, ABRA_DECK.x + 0.6],
				[d, hl + 0.3, ABRA_DECK.y + 0.6], [-d, hl + 0.3, ABRA_DECK.y + 0.6]]:
			var o: Vector2 = e[0]
			var along := Vector2(-o.y, o.x)
			var fp: Vector2 = mid + o * float(e[1])
			_box(st, _v(fp, roof_y + 0.45), Vector3(float(e[2]), 0.7, 0.12), atan2(o.x, o.y), cream)
			_box(st, _v(fp + o * 0.02, roof_y + 0.25), Vector3(float(e[2]), 0.12, 0.12), atan2(o.x, o.y), plank)
			var nc := int(float(e[2]) / 1.6)
			for j in nc:
				var cp := fp + along * (-float(e[2]) * 0.5 + (j + 0.5) * float(e[2]) / nc)
				_box(st, _v(cp, roof_y + 0.92), Vector3(0.5, 0.25, 0.12), atan2(o.x, o.y), cream.darkened(0.06))
		# Two benches along the land side.
		for sx: float in [-1.0, 1.0]:
			var bp := mid - w * (ABRA_DECK.y * 0.5 - 1.0) + d * sx * 3.0
			_box(st, _v(bp, top + 0.45), Vector3(2.8, 0.07, 0.5), yaw, plank.lightened(0.08))
			_box(st, _v(bp - w * 0.22, top + 0.75), Vector3(2.8, 0.5, 0.06), yaw, plank.lightened(0.08))
			for f: float in [-1.1, 1.1]:
				_box(st, _v(bp + d * f, top + 0.22), Vector3(0.08, 0.44, 0.45), yaw, dark)
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.roughness = 0.88
		m.vertex_color_is_srgb = true
		st.set_material(m)
		st.generate_normals()
		var mi := MeshInstance3D.new()
		mi.name = "AbraStation_%d" % made
		mi.mesh = st.commit()
		mi.visibility_range_end = ABRA_FAR
		# (Seen across the creek, not stood under: no shadow passes for it.)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		map.add_child(mi)
		# Two abras alongside the deck's front, waiting for passengers.
		var abra_mesh := MapKit.merged_mesh("gulf_abra_01")
		if abra_mesh:
			var beam: float = BOATS["gulf_abra_01"][1]
			var alongside: Array[Transform3D] = []
			for sx: float in [-1.0, 1.0]:
				var ap := mid + w * (ABRA_DECK.y * 0.5 + beam * 0.5 + 0.35) + d * sx * 3.0
				if map._in_water(ap + d * 4.5) and map._in_water(ap - d * 4.5) and map._in_water(ap + w * beam):
					var bow := d * sx
					alongside.append(Transform3D(Basis(Vector3.UP, atan2(-bow.y, bow.x)), _v(ap, surface - float(BOATS["gulf_abra_01"][2]))))
			if not alongside.is_empty():
				var no_tints: Array[Color] = []
				map._instances(abra_mesh, alongside, ABRA_FAR * 0.6, false, 0.0, no_tints)
		# Its name on the land side's fascia.
		var label := Label3D.new()
		label.name = "AbraStationName_%d" % made
		label.text = String(s[2]) + "\n" + String(s[3])
		label.font = font
		label.font_size = 48
		label.line_spacing = -12.0
		label.pixel_size = 0.0052
		label.modulate = Color(0.32, 0.2, 0.1)
		label.outline_size = 0
		label.shaded = false
		label.double_sided = false
		label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		label.visibility_range_end = 90.0
		var face := mid - w * (ABRA_DECK.y * 0.5 + 0.38)
		label.transform = Transform3D(Basis(Vector3.UP, atan2(-w.x, -w.y)), _v(face, roof_y + 0.48))
		map.add_child(label)
	return made


## Open ground in the fighting area that the square cover (CityMap._square_cover, every third
## 13 m square well clear of streets and walls) left with nothing to hide behind: a spot every
## OPEN_GAP metres or more where no wall, water or thing stands within OPEN_REACH m in any of 16
## ways, off the bots' street lines, doorways and parked cars, 3 m clear of walls for the group
## itself. Bur Dubai's squares off the souks and the wharves' backs; Deira's round the Gold Souk.
const OPEN_REACH := 8.0
const OPEN_GAP := 16.0
const OPEN_MOST := 60
static func open_ground(map: Node) -> Array[Vector2]:
	var spots: Array[Vector2] = []
	var c: Vector2 = map._play_centre
	var half: Vector2 = map.play_half()
	var taken: Array[Vector2] = []
	taken.append_array(map.cover_spots)
	var x := c.x - half.x + 2.0
	while x < c.x + half.x and spots.size() < OPEN_MOST:
		var z := c.y - half.y + 2.0
		while z < c.y + half.y and spots.size() < OPEN_MOST:
			var p := Vector2(x, z)
			z += 4.0
			if map.in_no_combat(Vector3(p.x, 0.0, p.y)) or map._near_street_line(p, 3.0) or map._by_a_door(p) or map._in_a_car(p, 3.0):
				continue
			if not _open_round(map, p):
				continue
			var near := false
			for q: Vector2 in taken:
				if q.distance_to(p) < OPEN_GAP:
					near = true
					break
			if near:
				continue
			spots.append(p)
			taken.append(p)
		x += 4.0
	return spots


static func _open_round(map: Node, p: Vector2) -> bool:
	for k in 16:
		var d := Vector2.from_angle(k * TAU / 16.0)
		var t := 0.0
		while t <= OPEN_REACH:
			var q := p + d * t
			if map._in_building(q) or map._in_water(q):
				return false
			for o: Vector2 in map._props_grid.get(Vector2i(floori(q.x / 4.0), floori(q.y / 4.0)), []):
				if o.distance_to(q) < 0.9:
					return false
			t += 1.0
	return true
