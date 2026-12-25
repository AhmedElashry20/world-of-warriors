class_name CaireneStyle
extends RefCounted
## The Cairene style's three districts, each with its own look (they were drawn alike: the same worn
## walls and wooden bays in a Khedivial downtown and in Khartoum as in Islamic Cairo). They share the Nile valley's plaster over brick,
## and CityMap builds all three; this file says where they part:
##   cairo           Al-Muizz Street, Islamic Cairo: worn plaster over red brick, wooden mashrabiya
##                   bays, the ground floors under faded canvas awnings.
##   cairo_downtown  Wust El-Balad's Khedivial blocks (1870s-1930s): smooth cream and ochre render
##                   with no brick showing, a string course along each floor, a deep cornice under
##                   the roof, a moulded hood over each window, wrought-iron balconies on most upper
##                   windows (no mashrabiyas: these are Paris-style apartment blocks), shopfronts on
##                   the ground floor, asphalt streets with pavements.
##   khartoum        The Arab Souq's 1950s-70s blocks: dusty ochre and pink render worn to the
##                   blocks, deep concrete sun hoods over the windows, a cantilevered concrete canopy
##                   over the shops along the street (the souq's shaded walks), a painted band under
##                   the parapet, no mashrabiyas, asphalt streets with pavements on sandy ground.
## Everything here is drawn into the facades' openings mesh (CityMap._facade's `st`) as flat
## rectangles, above head height or flush with the wall: nothing a body walks into, so the server
## (which draws none of it) and its clients agree on where one can go.

const OLD_CAIRO := "cairo"
## The land round each district (the real buildings round it and the streets between them, from
## tools/maps/cairene_grow.py), added when it is loaded: the owner, Dec 12, wants the cities big.
const GROW := "res://data/maps_grow/%s.json"
const DOWNTOWN := "cairo_downtown"
const KHARTOUM := "khartoum"

## Downtown's render: cream to ochre, picked per building by CityMap's own tint.
## How far from a player's eyes the windows, shutters, bays and balconies (the facades' meshes) are
## drawn, by the tier's view distance `d` (CityMap._facade_reach): downtown's were the most of every
## street view on the low tier, up to a million triangles of the 0.6-0.8 million drawn down Talaat
## Harb and Maamari (Dec 13), drawn to the whole 260 m where past 180 m a window is a few pixels.
## The boulevards are wider than Baghdad's lanes, so they end later. The walls go on to d.
const FACADE_REACH_MIN := 180.0
const FACADE_REACH_PART := 0.6
static func facade_reach(d: float) -> float:
	if d <= 0.0:
		return FACADE_REACH_MIN * 2.0
	return minf(d, maxf(FACADE_REACH_MIN, d * FACADE_REACH_PART))


const DOWNTOWN_STONE := Color(0.56, 0.5, 0.41)
const DOWNTOWN_IRON := Color(0.06, 0.06, 0.06)
## One upper window in this many has no balcony (the rest have one).
const DOWNTOWN_BALCONY_SKIP := 3
const DOWNTOWN_GRIME := Color(0.27, 0.23, 0.18)
## Cairo's street name plates: blue enamel with a white rim (no words on ours).
const PLATE_BLUE := Color(0.06, 0.16, 0.42)
const PLATE_RIM := Color(0.85, 0.85, 0.82)
const BALCONY_OUT := 0.7
const RAIL_H := 0.95
const BAR_GAP := 0.13
## Khartoum's concrete (sun hoods, canopies) and the painted bands under its parapets.
const KHARTOUM_CONCRETE := Color(0.55, 0.5, 0.44)
const KHARTOUM_BANDS := [Color(0.62, 0.22, 0.16), Color(0.16, 0.36, 0.5), Color(0.2, 0.42, 0.3), Color(0.82, 0.68, 0.36)]
const HOOD_OUT := 0.55
const CANOPY_OUT := 1.7
## Awnings over Al-Muizz's ground floors.
## Sun-faded canvas, one colour an awning (in bright bands side by side they read as flags):
## brick red, ochre, olive, indigo, plain canvas.
const AWNING_CLOTH := [Color(0.42, 0.17, 0.12), Color(0.55, 0.4, 0.18), Color(0.3, 0.32, 0.2),
	Color(0.18, 0.2, 0.3), Color(0.56, 0.5, 0.4)]
const AWNING_OUT := 1.2


## Adds the land round the district to its map file's `data` (as the gulf's GulfStyle.grow, without
## water: the Nile's banks are left open ground). The fighting area stays where it was ("focus").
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
	(data["buildings"] as Array).append_array(g["buildings"])
	# (The Nile banks and the gardens round the grown square, from OpenStreetMap.)
	for key: String in ["water", "grounds"]:
		var extra: Array = g.get(key, [])
		if extra.is_empty():
			continue
		if data.get(key) is Array:
			(data[key] as Array).append_array(extra)
		else:
			data[key] = extra
	data["size"] = g["size"]
	data["focus"] = g["focus"]
	data["grown"] = true
	# (The lawns of its squares and gardens, which the import did not keep: plazas_dress.)
	for a: Dictionary in _plaza_areas(city_name):
		if String(a.get("kind", "")) == "grass":
			if not data.get("grounds") is Array:
				data["grounds"] = []
			(data["grounds"] as Array).append({"kind": "grass", "poly": a["poly"]})


## The squares, car parks and lawns OpenStreetMap maps round the district
## (data/maps/<city>_plazas.json, by tools/maps/maghrebi_plazas.py --grass), or none.
static func _plaza_areas(city_name: String) -> Array:
	var f := FileAccess.open("res://data/maps/%s_plazas.json" % city_name, FileAccess.READ)
	if f == null:
		return []
	var d: Variant = JSON.parse_string(f.get_as_text())
	return (d as Dictionary).get("areas", []) if d is Dictionary else []


## Before the buildings: the squares and car parks known (no grass through their paving, cars in the
## car parks' bays: MaghrebiStyle.plazas).
static func prepare_plazas(map: CityMap) -> void:
	CityMap.MaghrebiStyle.plazas(map)


## Tahrir Square and Downtown's other squares, car parks and lawns, drawn as Tripoli's and Algiers'
## are (CityMap.MaghrebiStyle: stone slabs, asphalt with bays, planted beds with a stone edge): they were the
## district's bare sand, Tahrir's middle a desert lot with the obelisk in it (the tester, Dec 19).
## Its counts.
static func plazas_dress(map: CityMap) -> Dictionary:
	var counts := {}
	if CityMap.MaghrebiStyle.plazas(map).is_empty() and _plaza_areas(map.city).is_empty():
		return counts
	var segs: Array = CityMap.GulfStyle._street_segments(map, map._play_centre, map.area_half * 1.5 + 80.0)
	var tools := {}
	CityMap.MaghrebiStyle._plaza_ground(map, tools, segs, counts)
	CityMap.MaghrebiStyle._grass_beds(map, tools, map.area_half + CityMap.MaghrebiStyle.PLAZA_FAR, counts)
	if not map.server_only:
		var m: Material = CityMap.MaghrebiStyle.seafront_material()
		var far: float = minf(CityMap.MaghrebiStyle.PROPS_FAR, map.detail_distance * 0.5) if map.detail_distance > 0.0 else CityMap.MaghrebiStyle.PROPS_FAR
		for key: Vector2i in tools:
			var props: SurfaceTool = (CityMap.MaghrebiStyle._props as Dictionary).get(tools[key])
			if props == null:
				continue
			props.set_material(m)
			var mesh := props.commit()
			if mesh.get_surface_count() == 0:
				continue
			var mi := MeshInstance3D.new()
			mi.name = "PlazaEdges_%d_%d" % [key.x, key.y]
			mi.mesh = mesh
			mi.visibility_range_end = far
			mi.visibility_range_end_margin = 10.0
			map._detail_nodes.append(mi)
			map.add_child(mi)
	CityMap.MaghrebiStyle._props.clear()
	return counts


static func _city(map: CityMap) -> String:
	return map.city if String(map.data.get("style", "")) == "cairene" else ""


# --- Hooks CityMap calls ----------------------------------------------------------

## The walls and ground for this district, or {} to keep the style's own.
static func materials(map: CityMap) -> Dictionary:
	var own := _materials(map)
	if own.is_empty():
		return own
	for k: String in ["wall", "stone"]:
		own[k] = _weathered(_city(map), k, own[k])
	return own


## How each district's walls have aged ([streaks, streak run, dust band height, its colour, foot
## shadow, AO]; building.gdshader). Old Cairo: centuries of dust and the odd rain, runs under every
## mashrabiya and ledge and a high dust band in the narrow lanes. Downtown: the Khedivial facades'
## soot and rain runs, long and dark under the cornices. Khartoum: the haboob's red-brown dust
## high up the walls, few runs (it seldom rains). Same shader, a copy with its own settings: nothing
## more to compile on the phone, no triangle more. (2026-12-14: the walls read clean and flat as
## new paint from the street.)
const WEATHER := {
	OLD_CAIRO: [0.45, 2.2, 1.5, Color(0.78, 0.69, 0.56), 0.3, 0.65],
	DOWNTOWN: [0.5, 2.8, 1.2, Color(0.74, 0.68, 0.6), 0.3, 0.65],
	KHARTOUM: [0.25, 1.6, 1.9, Color(0.8, 0.64, 0.5), 0.28, 0.6],
}
static var _weather_cache := {}


static func _weathered(city: String, name: String, mat: Variant) -> Variant:
	if MapKit.bare or not WEATHER.has(city) or not (mat is ShaderMaterial):
		return mat
	var key := "%s/%s/%d" % [city, name, (mat as Object).get_instance_id()]
	if _weather_cache.has(key):
		return _weather_cache[key]
	var w: Array = WEATHER[city]
	var m := (mat as ShaderMaterial).duplicate() as ShaderMaterial
	# (The stone of the monuments and footings less: dressed stone sheds the dust.)
	var k := 1.0 if name == "wall" else 0.6
	m.set_shader_parameter("streaks", float(w[0]) * k)
	m.set_shader_parameter("streak_run", w[1])
	m.set_shader_parameter("grime_height", float(w[2]) * (1.0 if name == "wall" else 0.8))
	m.set_shader_parameter("grime_color", w[3])
	m.set_shader_parameter("contact", w[4])
	m.set_shader_parameter("ao_strength", w[5])
	_weather_cache[key] = m
	return m


static func _materials(map: CityMap) -> Dictionary:
	match _city(map):
		DOWNTOWN:
			# (Smooth render, no brick under it: grey_plaster_03 tinted to the cream of the
			# Khedivial facades; its own relief keeps it from reading as flat paint.)
			return {"wall": MapKit.building("grey_plaster_03", 2.4, "1k", Color(1.0, 0.93, 0.8), "", HousePaint.coat(map.data)),
				"stone": MapKit.building("large_sandstone_blocks_01", 1.6, "1k", Color(0.98, 0.94, 0.86)),
				# (The lots between the blocks packed grey-brown dirt, as Downtown's car parks and
				# empty plots are: the pale sanded cobbles read white from the street and the plane.)
				"ground": "dirt", "ground_tint": Color(0.8, 0.77, 0.73), "ground_sand": 0.12}
		KHARTOUM:
			# (Dusty ochre-pink render, fallen off here and there to the blocks under it; the town
			# plaster's patch shift, fewer and smaller patches than old Cairo's.)
			# (Fewer patches than before, their blocks nearer the render's colour: on the phone they
			# read as dark blotches.)
			return {"wall": MapKit.building("grey_plaster_03", 2.0, "1k", Color(1.0, 0.85, 0.72), "clay_block_wall", HousePaint.coat(map.data), 0.18, Color(0.94, 0.84, 0.75)),
				"stone": MapKit.building("large_sandstone_blocks_01", 1.6, "1k", Color(0.96, 0.86, 0.74)),
				# (Its open ground the town's gravel sand: brown_mud_dry tried, 2026-12-13, read
				# greyer and paler from the street; the footways have the mud: sidewalk.)
				"ground": "gravelly_sand"}
		OLD_CAIRO:
			# (Its plaster fallen off over red brick, as the style's own, but in fewer and smaller
			# patches, the brick nearer the dust's colour: on the phone the old orange-red patches
			# read as leopard spots on every wall. The cobbles a little darker and less sanded:
			# from the street the open lanes read near white. 2026-12-14.)
			return {"wall": MapKit.building("grey_plaster_03", 2.0, "1k", Color(0.93, 0.87, 0.78), "red_brick_plaster_patch_02", 0.0, 0.16, Color(0.8, 0.71, 0.65)),
				"stone": MapKit.building("large_sandstone_blocks_01", 1.6),
				"ground": "cobblestone_square", "ground_tint": Color(0.78, 0.75, 0.7), "ground_sand": 0.15}
	return {}


## The footways' material, here, or null for the town's own (CityMap._sidewalks): on the phone the
## sanded cobbles read near white beside the roads. Downtown's pavements are grey stone, swept,
## with little sand; Khartoum's are mostly bare reddish-brown earth inside the kerbs.
static func sidewalk(map: CityMap) -> Material:
	match _city(map):
		DOWNTOWN:
			return MapKit.ground("cobblestone_square", 1.2, "1k", Color(0.84, 0.82, 0.78), 0.1, 0.3, Color(0.32, 0.29, 0.26), 0.5)
		KHARTOUM:
			return MapKit.ground("brown_mud_dry", 3.0, "1k", Color(1.0, 0.95, 0.9), 0.15, 0.25)
	return null


## The paved lanes' material, here, or `paved` (CityMap._streets' own). Old Cairo's lanes are worn
## stone, greyer and darker than the town's sanded cobbles (on the phone those read near white,
## the whole lane one pale sheet), with more of the shader's dark stains: mop water before the
## shops, oil under the carts, the soot of the braziers (2026-12-14).
static func paving(map: CityMap, paved: Material) -> Material:
	if _city(map) == OLD_CAIRO:
		return MapKit.ground("cobblestone_square", 2.0, "1k", Color(0.74, 0.7, 0.64), 0.3, 0.55, Color(0.26, 0.23, 0.2), 1.0)
	return paved


## The roads' asphalt, here, or `road` (CityMap._streets' own): Khartoum's sand-blown, Downtown's
## with more oil stains (the parked rows, the buses' stops). Same scan, same draw calls.
static func road(map: CityMap, road_mat: Material) -> Material:
	match _city(map):
		DOWNTOWN:
			return MapKit.ground("aerial_asphalt_01", 8.0, "2k", CityMap.ROAD_TINT, 0.2, 0.5, Color(0.1, 0.095, 0.09))
		KHARTOUM:
			return MapKit.ground("aerial_asphalt_01", 8.0, "2k", CityMap.ROAD_TINT.lerp(Color(0.62, 0.55, 0.46), 0.15), 0.55, 0.3, Color(0.14, 0.12, 0.1))
	return road_mat


## Whether this district's streets are the modern city's (asphalt but for the footways, with
## pavements), though its style is an old one: Downtown Cairo and Khartoum's centre are.
static func modern_streets(map: CityMap) -> bool:
	return _city(map) in [DOWNTOWN, KHARTOUM]


## The share of the wide streets' tree spots that get a palm (the rest a lamp): Downtown's
## streets are lamp-lined, with only a palm here and there, and Khartoum's centre has more lamps
## and shade trees than palms (and fewer palms, fewer draw calls at street level). `share` is the
## style's own.
static func palm_share(map: CityMap, share: float) -> float:
	match _city(map):
		DOWNTOWN:
			return 0.08
		KHARTOUM:
			return 0.1
	return share


## Whether the upper floors get wooden mashrabiya bays: in Islamic Cairo only.
static func bays(map: CityMap) -> bool:
	var c := _city(map)
	return c == "" or c == OLD_CAIRO


## Whether a building's ground floor is shops (CityMap._shopfront), here.
static func shops(map: CityMap, floors: int, kind: String, floor_h: float) -> bool:
	if kind not in ["house", "commercial"] or floor_h < 2.9:
		return false
	match _city(map):
		DOWNTOWN:
			return floors >= 3
		KHARTOUM:
			return floors >= 2
	return false


## The boards over Downtown's and Khartoum's glass shops, on their coloured bands (as
## CityMap._shopfront lays the bays out), nearly all of them, in the fighting area and a little past it:
## each says what stands behind its glass (OwnWares.room_at). Into `by_sign` (CityMap._atlas_signs:
## all of them one mesh and one picture a square). Drawn only. How many.
static func shop_signs(map: CityMap, by_sign: Dictionary) -> int:
	var hung := 0
	var area := Rect2(map.play_centre() - map.play_half(), map.play_half() * 2.0).grow(LIFE_MARGIN)
	for b: Dictionary in map.data["buildings"]:
		var floors := clampi(int(b["levels"]), 1, 40)
		var floor_h := float(b["height"]) / floors
		if not shops(map, floors, String(b["kind"]), floor_h):
			continue
		var poly := CityMap._poly(b["poly"])
		if poly.size() < 3 or not area.has_point(poly[0]):
			continue
		if Geometry2D.is_polygon_clockwise(poly):
			poly.reverse()
		var n := poly.size()
		var longest := 0
		var longest_len := 0.0
		for i in n:
			var l := poly[i].distance_to(poly[(i + 1) % n])
			if l > longest_len:
				longest_len = l
				longest = i
		var glass_top := minf(2.9, floor_h - 0.75)
		for i in n:
			var a := poly[i]
			var edge := poly[(i + 1) % n].distance_to(a)
			if edge < 2.2:
				continue
			var dir := (poly[(i + 1) % n] - a) / edge
			var out := Vector2(dir.y, -dir.x)
			if map._in_building(a + dir * edge * 0.5 + out * 1.2):
				continue
			var bays := maxi(1, floori((edge - 0.6) / CityMap.SHOP_BAY))
			for k in bays:
				var t := (k + 0.5) / bays * edge
				if i == longest and absf(t - edge * 0.5) < CityMap.SHOP_BAY * 0.5 + 0.4:
					continue
				var at := a + dir * t
				var hh := posmod(hash(Vector2i(roundi(at.x * 5.0), roundi(at.y * 5.0))), 1000)
				var khartoum := _city(map) == KHARTOUM
				if hh % (3 if khartoum else 6) == 0:
					continue
				# (Khartoum's hang on the front edge of the canopy over the pavement, where there is one.)
				var over := khartoum and not map._in_building(at + out * (CANOPY_OUT + 0.4))
				var height := 0.8 if over else 0.78
				var width := minf(height * OwnWares.SIGN_ASPECT, edge / bays - 0.5)
				height = width / OwnWares.SIGN_ASPECT
				var pick := OwnWares.sign_of(OwnWares.room_at(at), hh / 3) + 1
				(by_sign.get_or_add(pick, []) as Array).append(Transform3D(Basis(Vector3.UP, atan2(out.x, out.y)) * Basis.from_scale(Vector3(width, height, 1.0)),
					Vector3(at.x + out.x * 0.16, glass_top - 0.12 + 0.39, at.y + out.y * 0.16) if not over else
					Vector3(at.x + out.x * (CANOPY_OUT + 0.06), minf(floor_h - 0.25, 3.2) + 0.12 + height * 0.5 - 0.2, at.y + out.y * (CANOPY_OUT + 0.06))))
				hung += 1
	return hung


## A window's own dressing after its frame (upper floors `f` >= 1 only). True when it replaces the
## style's balcony and air conditioner there.
static func window_extra(map: CityMap, st: SurfaceTool, at: Vector2, dir: Vector2, out: Vector2, width: float, y0: float,
		height: float, f: int, floor_h: float, wh: int) -> bool:
	match _city(map):
		DOWNTOWN:
			_hood(map, st, at, dir, out, width + 0.36, y0 + height + 0.1, 0.2, 0.16, DOWNTOWN_STONE)
			if f >= 1 and posmod(wh / 11, DOWNTOWN_BALCONY_SKIP) != 0 and floor_h >= 2.8:
				_iron_balcony(map, st, at, dir, out, width + 0.5, f * floor_h)
			elif f >= 1 and posmod(wh / 7, 2) == 0:
				map._ac_unit(st, at + dir * (width * 0.25), dir, out, y0 - CityMap.AC_SIZE.y - 0.05)
			return true
		KHARTOUM:
			_hood(map, st, at, dir, out, width + 0.3, y0 + height + 0.12, HOOD_OUT, 0.1, KHARTOUM_CONCRETE)
			# Fins down both sides of every other window: the sun is low east and west.
			if posmod(wh / 5, 2) == 0:
				var o3 := Vector3(out.x, 0.0, out.y)
				var d3 := Vector3(dir.x, 0.0, dir.y)
				for side: float in [-1.0, 1.0]:
					var c := Vector3(at.x, y0 + height * 0.5 + 0.06, at.y) + d3 * side * (width * 0.5 + 0.2) + o3 * (0.03 + HOOD_OUT * 0.5)
					map._face(st, c, d3 * side, Vector3.UP, HOOD_OUT * 0.5, height * 0.5 + 0.06, KHARTOUM_CONCRETE.darkened(0.1))
					map._face(st, c, -d3 * side, Vector3.UP, HOOD_OUT * 0.5, height * 0.5 + 0.06, KHARTOUM_CONCRETE.darkened(0.2))
					map._face(st, c + o3 * HOOD_OUT * 0.5, o3, Vector3.UP, 0.04, height * 0.5 + 0.06, KHARTOUM_CONCRETE)
			return false
	return false


## A wall's own dressing after its windows: string courses and cornice (Downtown), the shops'
## canopy and the painted band (Khartoum), the shops' awnings (old Cairo).
static func wall_extra(map: CityMap, st: SurfaceTool, a: Vector2, dir: Vector2, out: Vector2, edge: float, h: float,
		floors: int, floor_h: float, kind: String, shops_here: bool) -> void:
	if kind == "mosque" or h < 3.0:
		return
	match _city(map):
		DOWNTOWN:
			for f in range(1, floors):
				_band(map, st, a, dir, out, edge, f * floor_h - 0.1, 0.22, 0.1, DOWNTOWN_STONE)
			# The cornice: deep under the roof, its underside in its own shade.
			_band(map, st, a, dir, out, edge, h - 0.55, 0.4, 0.42, DOWNTOWN_STONE.lightened(0.05))
			if shops_here:
				# The ground floor's heavier base course over the shops.
				_band(map, st, a, dir, out, edge, floor_h - 0.3, 0.3, 0.16, DOWNTOWN_STONE.darkened(0.08))
			# The foot of the wall darkened by the street's dust and the mop water (under the shop
			# glass only its sill), and the street's blue name plates near the corners.
			_band(map, st, a, dir, out, edge, 0.0, 0.1 if shops_here else 0.5, 0.012, DOWNTOWN_GRIME)
			_plates(map, st, a, dir, out, edge, floor_h + 0.35 if shops_here else 2.75)
		KHARTOUM:
			var hb := posmod(hash(Vector2i(roundi(a.x), roundi(a.y))), KHARTOUM_BANDS.size())
			_band(map, st, a, dir, out, edge, h - 0.7, 0.45, 0.04, KHARTOUM_BANDS[hb])
			_band(map, st, a, dir, out, edge, h - 0.18, 0.18, 0.14, KHARTOUM_CONCRETE)
			if shops_here:
				_canopy(map, st, a, dir, out, edge, minf(floor_h - 0.25, 3.2))
		OLD_CAIRO:
			# (Over the ground floor's own doors and windows: its shops are open wooden fronts,
			# not the modern glass of CityMap._shopfront.)
			if floors >= 2 and kind in ["house", "commercial"] and floor_h >= 2.9 and not map._in_building(a.lerp(a + dir * edge, 0.5) + out * 1.2):
				_awnings(map, st, a, dir, out, edge, floor_h)


# --- Pieces -------------------------------------------------------------------------

## A slab standing `deep` out from the wall over `width` at height `y` (its underside), `thick`
## thick: its top, its underside (darker) and its front edge.
static func _hood(map: CityMap, st: SurfaceTool, at: Vector2, dir: Vector2, out: Vector2, width: float, y: float, deep: float,
		thick: float, col: Color) -> void:
	var o3 := Vector3(out.x, 0.0, out.y)
	var d3 := Vector3(dir.x, 0.0, dir.y)
	var c := Vector3(at.x, y, at.y) + o3 * (0.03 + deep * 0.5)
	map._face(st, c + Vector3.UP * thick, Vector3.UP, o3, width * 0.5, deep * 0.5, col)
	map._face(st, c, Vector3.DOWN, o3, width * 0.5, deep * 0.5, col.darkened(0.3))
	map._face(st, c + o3 * deep * 0.5 + Vector3.UP * thick * 0.5, o3, Vector3.UP, width * 0.5, thick * 0.5, col.darkened(0.05))
	if deep > 0.3:
		for side: float in [-1.0, 1.0]:
			map._face(st, c + d3 * side * width * 0.5 + Vector3.UP * thick * 0.5, d3 * side, Vector3.UP, deep * 0.5, thick * 0.5, col.darkened(0.12))


## A moulding along the whole wall at height `y`, `tall` high and `deep` out, broken where a
## neighbour stands against the wall (CityMap.beside_height), in pieces about 3 m long.
static func _band(map: CityMap, st: SurfaceTool, a: Vector2, dir: Vector2, out: Vector2, edge: float, y: float, tall: float,
		deep: float, col: Color) -> void:
	var pieces := maxi(1, roundi(edge / 3.0))
	var piece := edge / pieces
	var o3 := Vector3(out.x, 0.0, out.y)
	for k in pieces:
		var mid := a + dir * (k + 0.5) * piece
		if map.beside_height(mid, out) > y - 0.1:
			continue
		var c := Vector3(mid.x, y, mid.y) + o3 * (0.03 + deep * 0.5)
		map._face(st, c + o3 * deep * 0.5 + Vector3.UP * tall * 0.5, o3, Vector3.UP, piece * 0.5, tall * 0.5, col)
		map._face(st, c + Vector3.UP * tall, Vector3.UP, o3, piece * 0.5, deep * 0.5, col.lightened(0.04))
		map._face(st, c, Vector3.DOWN, o3, piece * 0.5, deep * 0.5, col.darkened(0.35))


## A street's name plate near each end of a wall 6 m or longer (about half of them), at height `y`,
## where no neighbour stands against the wall there.
static func _plates(map: CityMap, st: SurfaceTool, a: Vector2, dir: Vector2, out: Vector2, edge: float, y: float) -> void:
	if edge < 6.0 or posmod(hash(Vector2i(roundi(a.x * 3.0), roundi(a.y * 3.0))), 2) == 1:
		return
	var o3 := Vector3(out.x, 0.0, out.y)
	for t: float in [0.9, edge - 0.9]:
		var at := a + dir * t
		if map.beside_height(at, out) > y - 0.3:
			continue
		var c := Vector3(at.x, y, at.y) + o3 * 0.03
		map._face(st, c, o3, Vector3.UP, 0.3, 0.17, PLATE_RIM)
		map._face(st, c + o3 * 0.006, o3, Vector3.UP, 0.27, 0.14, PLATE_BLUE)


## A wrought-iron balcony at floor level `y`: a stone slab BALCONY_OUT out, an iron railing round its
## three open sides (top rail, bottom rail, bars every BAR_GAP), the bars a little swelled in the middle.
static func _iron_balcony(map: CityMap, st: SurfaceTool, at: Vector2, dir: Vector2, out: Vector2, width: float, y: float) -> void:
	var o3 := Vector3(out.x, 0.0, out.y)
	var d3 := Vector3(dir.x, 0.0, dir.y)
	var hw := width * 0.5
	var ho := BALCONY_OUT * 0.5
	var base := Vector3(at.x, y, at.y) + o3 * (0.03 + ho)
	var slab := DOWNTOWN_STONE.darkened(0.04)
	map._face(st, base + Vector3.UP * 0.14, Vector3.UP, o3, hw, ho, slab)
	map._face(st, base, Vector3.DOWN, o3, hw, ho, slab.darkened(0.3))
	map._face(st, base + o3 * ho + Vector3.UP * 0.07, o3, Vector3.UP, hw, 0.07, slab)
	var fronts := OwnFronts.tool_of(st)
	if fronts != null:
		# (Its ends too, two scrolled consoles, and our own wrought railing with a belly: OwnFronts.)
		for side: float in [-1.0, 1.0]:
			map._face(st, base + d3 * side * hw + Vector3.UP * 0.07, d3 * side, Vector3.UP, ho, 0.07, slab.darkened(0.06))
			map._merlon(st, base + d3 * side * hw * 0.72 - o3 * ho * 0.4 - Vector3.UP * 0.2, d3, o3, 0.06, 0.2, ho * 0.55, slab.darkened(0.12))
		var bh := posmod(hash(Vector3i(roundi(at.x * 4.0), roundi(y * 2.0), roundi(at.y * 4.0))), 99991)
		OwnFronts.railing(fronts, OwnFronts.Tile.RAIL_SCROLL, Vector3(at.x, 0.0, at.y) + o3 * 0.03, o3, width, BALCONY_OUT - 0.09, y + 0.14, Color.WHITE, 0.09, bh)
		return
	# Two stone consoles under it.
	for side: float in [-0.7, 0.7]:
		map._face(st, base + d3 * side * hw + o3 * 0.0 - Vector3.UP * 0.16, o3, Vector3.UP, 0.06, 0.16, slab.darkened(0.1))
	var top := 0.14 + RAIL_H
	var front := base + o3 * (ho - 0.02)
	# The front's rails and bars (seen from the street: drawn facing out and in, as one sees the
	# far side's through the near).
	for n: Vector3 in [o3, -o3]:
		map._face(st, front + Vector3.UP * top, n, Vector3.UP, hw, 0.025, DOWNTOWN_IRON)
		map._face(st, front + Vector3.UP * 0.24, n, Vector3.UP, hw, 0.02, DOWNTOWN_IRON)
	var bars := maxi(2, floori(width / BAR_GAP))
	for k in bars + 1:
		var x := -hw + width * k / bars
		map._face(st, front + d3 * x + Vector3.UP * (0.14 + RAIL_H * 0.5), o3, Vector3.UP, 0.009, RAIL_H * 0.5, DOWNTOWN_IRON)
	# The two ends: rails and three bars each.
	for side: float in [-1.0, 1.0]:
		var end := base + d3 * side * hw
		map._face(st, end + Vector3.UP * top, d3 * side, Vector3.UP, ho, 0.025, DOWNTOWN_IRON)
		for k in 3:
			var z := -ho + BALCONY_OUT * (k + 1) / 4.0
			map._face(st, end + o3 * z + Vector3.UP * (0.14 + RAIL_H * 0.5), d3 * side, Vector3.UP, 0.009, RAIL_H * 0.5, DOWNTOWN_IRON)


## Khartoum's shop canopy: a concrete slab CANOPY_OUT deep along the whole wall at height `y`, broken
## where a neighbour stands against it, its edge a deeper fascia.
static func _canopy(map: CityMap, st: SurfaceTool, a: Vector2, dir: Vector2, out: Vector2, edge: float, y: float) -> void:
	var pieces := maxi(1, roundi(edge / 3.0))
	var piece := edge / pieces
	var o3 := Vector3(out.x, 0.0, out.y)
	for k in pieces:
		var mid := a + dir * (k + 0.5) * piece
		if map.beside_height(mid, out) > y - 0.1:
			continue
		# Not out over another building (a lane narrower than the canopy).
		if map._in_building(mid + out * (CANOPY_OUT + 0.2)):
			continue
		var c := Vector3(mid.x, y, mid.y) + o3 * (0.03 + CANOPY_OUT * 0.5)
		map._face(st, c + Vector3.UP * 0.16, Vector3.UP, o3, piece * 0.5, CANOPY_OUT * 0.5, KHARTOUM_CONCRETE.darkened(0.15))
		map._face(st, c, Vector3.DOWN, o3, piece * 0.5, CANOPY_OUT * 0.5, KHARTOUM_CONCRETE.darkened(0.4))
		map._face(st, c + o3 * CANOPY_OUT * 0.5 + Vector3.UP * 0.05, o3, Vector3.UP, piece * 0.5, 0.25, KHARTOUM_CONCRETE)


## Al-Muizz's shop awnings: a sloping cloth over each shop bay (as CityMap._shopfront lays them out),
## from the wall at 3.1 m down to 2.55 m at AWNING_OUT, in three panels of one faded canvas colour
## (the middle a shade lighter, where the cloth sags less and takes more sun).
static func _awnings(map: CityMap, st: SurfaceTool, a: Vector2, dir: Vector2, out: Vector2, edge: float, floor_h: float) -> void:
	var bays := maxi(1, floori((edge - 0.6) / CityMap.SHOP_BAY))
	var hi := minf(3.1, floor_h - 0.2)
	var lo := hi - 0.55
	for k in bays:
		var t := (k + 0.5) / bays * edge
		var at := a + dir * t
		if map.beside_height(at, out) > lo - 0.1 or map._in_building(at + out * (AWNING_OUT + 0.2)):
			continue
		var width := edge / bays - 0.35
		var hb := posmod(hash(Vector2i(roundi(at.x * 3.0), roundi(at.y * 3.0))), 97)
		# (One sheet of our own striped or plain cloth, sagging between its seams on the sheet, its
		# underside its own colour in shade.)
		var l := at - dir * width * 0.5
		var r := at + dir * width * 0.5
		var q: Array = [Vector3(l.x, hi, l.y), Vector3(r.x, hi, r.y), Vector3(r.x + out.x * AWNING_OUT, lo, r.y + out.y * AWNING_OUT), Vector3(l.x + out.x * AWNING_OUT, lo, l.y + out.y * AWNING_OUT)]
		var n: Vector3 = ((q[1] as Vector3) - (q[0] as Vector3)).cross((q[3] as Vector3) - (q[0] as Vector3)).normalized()
		if n.y < 0.0:
			n = -n
		var cloth := hb % CityMap.AWNINGS.size()
		CityMap._detail_quad(st, q, n, CityMap.DETAIL_AWNING + cloth)
		map._quad_facing(st, PackedVector3Array(), q[0], q[1], q[2], q[3], -n, (CityMap.AWNINGS[cloth][0] as Color).darkened(0.45))
		# The valance: a short hanging edge along the front.
		var fc := at + out * (AWNING_OUT + 0.03)
		map._face(st, Vector3(fc.x, lo - 0.1, fc.y), Vector3(out.x, 0, out.y), Vector3.UP, width * 0.5, 0.1, (CityMap.AWNINGS[cloth][0] as Color).darkened(0.15))


## Each city's own street props (tools/assets/blender/props_cairene.py), added to what is set down
## by the walls: [model, weight, half size of its solid box, turned, shadows], as CityMap.CLUTTER.
## All stand with their long side along the wall and their front to the street; all are solid,
## on the server too (the picks come from the same hash of the spot everywhere).
const CLUTTER_OWN := {
	OLD_CAIRO: [["cairene_foul_cart", 3, Vector3(0.85, 0.6, 0.42), false, true],
		["cairene_lantern_shop", 4, Vector3(0.81, 1.15, 0.32), false, true]],
	DOWNTOWN: [["cairene_kiosk", 4, Vector3(0.8, 1.12, 0.45), false, true],
		["cairene_foul_cart", 3, Vector3(0.85, 0.6, 0.42), false, true],
		["cairene_vendor_table", 4, Vector3(0.6, 0.4, 0.32), false, true]],
	KHARTOUM: [["cairene_zeer_stand", 8, Vector3(0.6, 0.88, 0.3), false, true],
		["cairene_tea_stall", 6, Vector3(0.7, 0.25, 0.5), false, true],
		["cairene_rakuba", 3, Vector3(1.1, 1.1, 0.75), false, true]],
}


## The clutter sets [by the walls, by doorways] for this city: the shared ones plus its own.
static func clutter_sets(map, wall: Array, door: Array) -> Array:
	var own: Array = CLUTTER_OWN.get(_city(map), [])
	if own.is_empty():
		return [wall, door]
	return [wall + own, door]


## Churches are closed as the mosques are (the owner, Dec 12: "no going into mosques or
## churches"): already solid with no way in, their footprints go into the map's no_combat, so no
## shells fall on them and anyone found on one (its roof, its tower, from a parachute) is put down
## in the street outside (CityMap.out_of_mosque). Downtown Cairo's two cathedrals; no dome or
## minaret is added.
static func close_worship(map, poly: PackedVector2Array) -> void:
	map.no_combat.append(poly)
	var box := Rect2(poly[0], Vector2.ZERO)
	for q in poly:
		box = box.expand(q)
	map._no_combat_boxes.append(box.grow(0.01))


# --- From the air -------------------------------------------------------------------------------
## The owner: "from the plane the city must look real, not boxes". Past the detail distance each
## building is a proxy prism in the far mesh; these give the Cairene districts' proxies their real
## colours and break up their flat roofs with what Cairo's and Khartoum's roofs carry. All of it
## goes into the proxies' few chunk meshes (no draw call added), and none of it is on the server.

## Roof rooms and stair rooms (a wall's colour, a little lighter), water tanks (black, white, blue
## plastic), Old Cairo's bare column stubs left for the next floor.
const FAR_TANKS := [Color(0.13, 0.13, 0.14), Color(0.86, 0.86, 0.83), Color(0.22, 0.38, 0.58), Color(0.16, 0.16, 0.17)]
const FAR_ROOM := Vector3(2.6, 2.4, 2.6)
const FAR_TANK := Vector3(1.1, 1.3, 1.1)
const FAR_STUB := Vector3(0.45, 1.4, 0.45)


## A building's proxy colour. The wall means are linear and vertex colours are read as sRGB
## (vcol.gdshaderinc, since Dec 12), which drew every proxy a dark red-brown: converted here, then
## each house a shade lighter or darker than the next, as no two plastered walls match.
static func far_colour(map, mean: Color, c: Vector2) -> Color:
	if _city(map) == "":
		return mean
	var col := mean.linear_to_srgb()
	var hh := posmod(hash(Vector2i(roundi(c.x * 3.0), roundi(c.y * 3.0))), 1000)
	var shade := (float(hh % 100) / 100.0 - 0.5) * 0.18
	col = Color(clampf(col.r + shade, 0.0, 1.0), clampf(col.g + shade, 0.0, 1.0), clampf(col.b + shade * 0.9, 0.0, 1.0))
	# (Old Cairo's houses greyer and dustier than their plaster's mean: brick, soot, the dust of the
	# roofs. Khartoum's a sandier tan.)
	match _city(map):
		OLD_CAIRO:
			col = col.lerp(Color(0.55, 0.49, 0.42), 0.35)
		KHARTOUM:
			col = col.lerp(Color(0.70, 0.58, 0.45), 0.25)
	# (A touch darker than the plaster's mean, so the blocks read against the pale ground from the
	# plane: shade, dust and the soot of the city's air.)
	return Color(col.r * 0.86, col.g * 0.86, col.b * 0.86)


## What stands on a flat roof, as proxies: a roof room or the stair's room on blocks of three floors
## or more (Downtown's rows of roof rooms on the bigger roofs), one to three water tanks, and on a
## third of Old Cairo's houses the column stubs at the corners. Each part well inside the footprint.
static func roof_far(map, poly: PackedVector2Array, h: float, kind: String, levels: int) -> void:
	var city := _city(map)
	if city == "" or map.server_only or kind not in ["house", "commercial"] or h < 4.0:
		return
	var foot := absf(CityMap._area(poly))
	if foot < 40.0:
		return
	var c := CityMap._centroid(poly)
	var hh := posmod(hash(Vector2i(roundi(c.x * 5.0), roundi(c.y * 5.0))), 1000003)
	var wall: Color = map._proxy_colour
	var keep: Color = wall
	var dir := _long_dir(poly)
	var side := Vector2(-dir.y, dir.x)
	var reach := sqrt(foot) * 0.32
	var placed: Array[Vector2] = []
	# The room: Downtown's bigger roofs a long one, else the stair's room.
	if levels >= 3 and foot >= 60.0:
		var size := FAR_ROOM
		if city == DOWNTOWN and foot >= 220.0:
			size = Vector3(minf(sqrt(foot) * 0.6, 12.0), 2.6, 3.2)
		var at := c + side * reach * (0.5 if hh % 2 == 0 else -0.5)
		if _box_inside(poly, at, dir, size.x * 0.5 + 0.4, size.z * 0.5 + 0.4):
			map._proxy_colour = wall.lightened(0.06)
			map._proxy(_rect(at, dir, size.x * 0.5, size.z * 0.5), h, h + size.y, false)
			placed.append(at)
	# Water tanks.
	var tanks := 1 + (hh / 7) % (3 if city != KHARTOUM else 2)
	for k in tanks * 4:
		if placed.size() >= tanks + (1 if levels >= 3 else 0):
			break
		var ang := float((hh / 11 + k * 97) % 360) * PI / 180.0
		var at := c + Vector2.from_angle(ang) * reach * (0.4 + float((hh / 13 + k * 31) % 60) / 100.0)
		var clear := true
		for p in placed:
			if p.distance_to(at) < 2.2:
				clear = false
		if not clear or not _box_inside(poly, at, dir, FAR_TANK.x * 0.5 + 0.3, FAR_TANK.z * 0.5 + 0.3):
			continue
		map._proxy_colour = FAR_TANKS[(hh / 17 + k) % FAR_TANKS.size()]
		map._proxy(_rect(at, dir, FAR_TANK.x * 0.5, FAR_TANK.z * 0.5), h, h + FAR_TANK.y, false)
		placed.append(at)
	# Old Cairo: the bare concrete column stubs of a floor still to come.
	if city == OLD_CAIRO and hh % 3 == 0 and foot >= 50.0:
		map._proxy_colour = Color(0.58, 0.57, 0.54)
		var inner := Geometry2D.offset_polygon(poly, -0.5)
		if not inner.is_empty():
			var ring: PackedVector2Array = inner[0]
			var step := maxi(1, ring.size() / 4)
			for i in range(0, ring.size(), step):
				map._proxy(_rect(ring[i], dir, FAR_STUB.x * 0.5, FAR_STUB.z * 0.5), h, h + FAR_STUB.y, false)
	map._proxy_colour = keep


## The direction of a footprint's longest wall.
static func _long_dir(poly: PackedVector2Array) -> Vector2:
	var best := Vector2.RIGHT
	var length := 0.0
	for i in poly.size():
		var e := poly[(i + 1) % poly.size()] - poly[i]
		if e.length() > length:
			length = e.length()
			best = e / length
	return best


## A rectangle round `at`, `along` half `hx` and across it half `hz`.
static func _rect(at: Vector2, along: Vector2, hx: float, hz: float) -> PackedVector2Array:
	var across := Vector2(-along.y, along.x)
	return PackedVector2Array([at - along * hx - across * hz, at + along * hx - across * hz,
		at + along * hx + across * hz, at - along * hx + across * hz])


## True when all of that rectangle's corners and its middle are inside the footprint.
static func _box_inside(poly: PackedVector2Array, at: Vector2, along: Vector2, hx: float, hz: float) -> bool:
	for q in _rect(at, along, hx, hz) + PackedVector2Array([at]):
		if not Geometry2D.is_point_in_polygon(q, poly):
			return false
	return true


# --- Downtown's and Khartoum's street life (Dec 13) ------------------------------------------

## Downtown's ground floors lived in (the lead, Dec 13: a street-level realism pass where a player
## lands): goods out in front of the shops, an ahwa's tables, the big green rubbish containers and
## heaps of bags by the walls, and the old black-and-white taxis, microbuses and scooters parked in
## the narrower streets that CityMap._parked_cars leaves empty (it parks only on 12 m or wider) and
## between its cars on the wide ones. All of it is painted from one palette strip
## (tools/assets/blender/props_cairene.py, STREET_COLOURS), so everything in a LIFE_CHUNK square is
## merged into one mesh with one material: one draw call a square, however much stands in it.
## Only in the fighting area and LIFE_MARGIN round it. Built the same on every machine (picked by
## hashes of the spots); the solid ones get a box each, on the server too. Khartoum's centre the
## same way with its own goods and cars (LIFE).
const LIFE_CHUNK := 40.0
const LIFE_MARGIN := 40.0
## How far off a square is drawn by graphics level (low, medium, high, ultra), from its middle
## (a little of the square's size added); shadows from high up. (Low and medium nearer since Dec 14,
## for the phones: a Downtown street view drew 140 thousand triangles of it to 64 m; the clutter
## itself stops at 25-30 m.)
const LIFE_FAR := [32.0, 42.0, 65.0, 80.0]
## Out in front of a shop bay (about one in GOODS_SHARE hundred): [model, weight, half size of its
## solid box (zero: none, chairs and tables one steps round), its depth from the wall].
const SHOP_GOODS := [
	["cairene_fruit_stand", 4, Vector3(0.8, 0.5, 0.42), 0.45],
	["cairene_clothes_rack", 4, Vector3(0.8, 0.88, 0.3), 0.35],
	["cairene_plastics", 3, Vector3.ZERO, 0.4],
	["cairene_cafe", 3, Vector3.ZERO, 0.75],
]
const GOODS_SHARE := 62
## By a building's corner on a street (about one wall end in BIN_SHARE hundred): the container,
## and a heap of bags beside it most times; elsewhere along the walls a heap now and then.
const BIN_SHARE := 22
const BIN_HALF := Vector3(0.68, 0.6, 0.5)
const TRASH_SHARE := 14
## Parked: [model, weight, half length, half width, half height, out from the kerb's line].
## (A taxi's half sizes the real sedan's, CityMap._parked_cars: it is drawn as one, TAXI_PAINTS.)
const LIFE_CARS := [
	["cairene_taxi", 6, 2.3, 0.95, 0.72, 0.95],
	["cairene_microbus", 2, 2.45, 0.9, 1.05, 1.0],
	["cairene_scooter", 3, 0.95, 0.35, 0.55, 0.55],
]
## The taxis' paints, as the real sedan's: Cairo's white taxis (black now and then, the old ones),
## Khartoum's yellow.
const TAXI_PAINTS := {
	"cairene_taxi": [Color(0.92, 0.92, 0.9), Color(0.92, 0.92, 0.9), Color(0.1, 0.1, 0.11)],
	"cairene_khartoum_taxi": [Color(0.88, 0.7, 0.12)],
}
## The minibuses, and what they are painted: white mostly, a cream, a faded blue, a dark red.
const BUSES := ["cairene_microbus", "cairene_amjad"]
const BUS_PAINTS := [Color(0.92, 0.92, 0.9), Color(0.92, 0.92, 0.9), Color(0.86, 0.8, 0.66), Color(0.42, 0.56, 0.68), Color(0.5, 0.14, 0.12)]
## In a 6.5-12 m street, a slot every LANE_STEP metres on one side (which side by the street),
## taken about LANE_SHARE % of the time; on the wider streets between _parked_cars' slots.
const LANE_STEP := 6.5
const LANE_SHARE := 45
const WIDE_SHARE := 30
## Khartoum's centre: a greengrocer's crates, a household shop's basins, a tea lady's stools and
## tables (the ahwa set), clothes now and then; few bins, more heaps; yellow taxis, rakshas,
## amjads and the odd bus parked.
const KHARTOUM_GOODS := [
	["cairene_fruit_stand", 4, Vector3(0.8, 0.5, 0.42), 0.45],
	["cairene_plastics", 4, Vector3.ZERO, 0.4],
	["cairene_cafe", 4, Vector3.ZERO, 0.75],
	["cairene_clothes_rack", 2, Vector3(0.8, 0.88, 0.3), 0.35],
]
const KHARTOUM_CARS := [
	["cairene_raksha", 6, 1.3, 0.67, 0.87, 0.8],
	["cairene_khartoum_taxi", 4, 2.3, 0.95, 0.72, 0.95],
	["cairene_amjad", 3, 2.2, 0.87, 0.9, 1.0],
	["cairene_microbus", 1, 2.45, 0.9, 1.05, 1.0],
]
## Per district: [goods, goods share, bin share, heap share, cars].
const LIFE := {
	DOWNTOWN: [SHOP_GOODS, GOODS_SHARE, BIN_SHARE, TRASH_SHARE, LIFE_CARS],
	KHARTOUM: [KHARTOUM_GOODS, 45, 6, 26, KHARTOUM_CARS],
}


static func street_life(map: CityMap) -> Dictionary:
	var counts := {"goods": 0, "cafes": 0, "bins": 0, "trash": 0, "cars": 0, "chunks": 0}
	if _city(map) == OLD_CAIRO:
		return lane_cover(map)
	if not LIFE.has(_city(map)):
		return counts
	var life: Array = LIFE[_city(map)]
	var goods: Array = life[0]
	var cars: Array = life[4]
	var data: Dictionary = map.data
	var area := Rect2(map.play_centre() - map.play_half(), map.play_half() * 2.0).grow(LIFE_MARGIN)
	var body := StaticBody3D.new()
	body.name = "CaireneStreetLife"
	body.set_meta("surface", 2)
	map.add_child(body)
	var car_body := StaticBody3D.new()
	car_body.name = "CaireneParked"
	car_body.set_meta("surface", 4)
	map.add_child(car_body)
	var picks := {}
	# The shops' goods and the bins and heaps, by the walls.
	for b: Dictionary in data["buildings"]:
		var kind := String(b["kind"])
		if kind not in ["house", "commercial"]:
			continue
		var poly := CityMap._poly(b["poly"])
		if poly.size() < 3 or not area.has_point(poly[0]):
			continue
		if Geometry2D.is_polygon_clockwise(poly):
			poly.reverse()
		var h := float(b["height"])
		var floors := clampi(int(b["levels"]), 1, 40)
		var floor_h := h / floors
		var shops_here := shops(map, floors, kind, floor_h)
		var longest := 0
		var longest_len := 0.0
		for i in poly.size():
			var l := poly[i].distance_to(poly[(i + 1) % poly.size()])
			if l > longest_len:
				longest_len = l
				longest = i
		for i in poly.size():
			var a := poly[i]
			var e := poly[(i + 1) % poly.size()] - a
			var edge := e.length()
			if edge < 2.2:
				continue
			var dir := e / edge
			var out := Vector2(dir.y, -dir.x)
			if map._in_building(a + dir * edge * 0.5 + out * 1.2):
				continue
			# A bin at one end of the wall now and then (the street corner's), a heap beside it.
			if edge >= 5.0:
				var at := a + dir * 1.0
				var hb := hash(Vector2i(roundi(at.x * 5.0), roundi(at.y * 5.0)))
				if posmod(hb, 100) < int(life[2]) and _set_by_wall(map, body, picks, "cairene_bin", at, dir, out, BIN_HALF, BIN_HALF.z, hb):
					counts["bins"] += 1
					if posmod(hb / 100, 3) != 0 and _set_by_wall(map, body, picks, "cairene_trash", at + dir * 1.75, dir, out, Vector3.ZERO, 0.5, hb / 7):
						counts["trash"] += 1
			if shops_here:
				var bays := maxi(1, floori((edge - 0.6) / CityMap.SHOP_BAY))
				for k in bays:
					var t := (k + 0.5) / bays * edge
					if i == longest and absf(t - edge * 0.5) < CityMap.SHOP_BAY * 0.5 + 0.4:
						continue
					var at := a + dir * t
					var hh := hash(Vector2i(roundi(at.x * 5.0), roundi(at.y * 5.0)))
					if posmod(hh, 100) >= int(life[1]):
						continue
					var spec: Array = CityMap._weighted(goods, hh / 100)
					if _set_by_wall(map, body, picks, spec[0], at, dir, out, spec[2], float(spec[3]), hh):
						counts["cafes" if spec[0] == "cairene_cafe" else "goods"] += 1
			else:
				# Along a plain wall a heap of bags now and then.
				var t := 2.5
				while t < edge - 2.0:
					var at := a + dir * t
					t += 6.0
					var hh := hash(Vector2i(roundi(at.x * 5.0), roundi(at.y * 5.0)))
					if posmod(hh, 100) < int(life[3]) and _set_by_wall(map, body, picks, "cairene_trash", at, dir, out, Vector3.ZERO, 0.5, hh):
						counts["trash"] += 1
	# The cars, after the goods (a stall keeps its pavement; a car keeps off a doorway).
	var mine: Array = []
	for st: Dictionary in data["streets"]:
		var w := float(st["width"])
		if w < 6.5 or String(st["kind"]) in ["footway", "path", "steps", "pedestrian", "living_street", "service", "motorway", "trunk", "cycleway", "track"]:
			continue
		var wide := w >= 12.0
		var pts: Array = st["pts"]
		var street_side := 1.0 if posmod(hash(String(st.get("name", "")) + str(pts[0])), 2) == 0 else -1.0
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var d := a.distance_to(b)
			if d < 9.0 or not (area.has_point(a) or area.has_point(b)):
				continue
			var dir := (b - a) / d
			var side := Vector2(dir.y, -dir.x)
			# (On the wide streets halfway between _parked_cars' slots: it parks from 4 m every 12.)
			var t := 10.0 if wide else 4.0
			var step := 12.0 if wide else LANE_STEP
			while t < d - 4.0:
				for sgn: float in ([-1.0, 1.0] if wide else [street_side]):
					var base := a + dir * t
					var h := hash(Vector2i(roundi(base.x * 4.0 + sgn), roundi(base.y * 4.0)))
					if posmod(h, 100) >= (WIDE_SHARE if wide else LANE_SHARE):
						continue
					var spec: Array = CityMap._weighted(cars, h / 100)
					var spot := base + side * sgn * (w * 0.5 - float(spec[5]))
					if _park(map, car_body, picks, mine, spec, spot, dir, h):
						counts["cars"] += 1
				t += step
	map.cars.append_array(mine)
	# The open lots' cover, after the goods and the cars (it keeps off both).
	var cover := lane_cover(map)
	counts["lane_cover"] = cover["lane_cover"]
	counts["cover_chunks"] = cover["chunks"]
	if map.server_only:
		return counts
	counts["chunks"] = _merge_life(map, picks)
	return counts


## Sets `model` against the wall at `at` (its front to the street, `depth` its depth), when there
## is room: not in a building at any corner, clear of doorways (1.2 m), cars, other props, water,
## and with room for a body to pass in front. A solid one gets its box. True when it was set.
static func _set_by_wall(map: CityMap, body: StaticBody3D, picks: Dictionary, model: String, at: Vector2, dir: Vector2,
		out: Vector2, half: Vector3, depth: float, hh: int) -> bool:
	var along := half.x if half != Vector3.ZERO else (1.3 if model == "cairene_cafe" else 0.8)
	var spot := at + out * (depth + 0.08)
	for q: Vector2 in [spot + dir * along + out * depth, spot - dir * along + out * depth, spot + dir * along - out * (depth - 0.05),
			spot - dir * along - out * (depth - 0.05), spot]:
		if map._in_building(q) or map._in_water(q):
			return false
	if map._door_distance(spot) < along + 1.0 or map._in_a_car(spot, 1.0) or map._by_a_prop(spot, along + 0.6):
		return false
	if not map._room_for_body(spot + out * (depth + 1.0)):
		return false
	var yaw := atan2(out.x, out.y) + (float(posmod(hh / 11, 30)) - 15.0) * 0.004
	_pick_life(picks, model, Transform3D(Basis(Vector3.UP, yaw), Vector3(spot.x, 0.0, spot.y)))
	_hold(map, spot, half != Vector3.ZERO)
	if half != Vector3.ZERO:
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = half * 2.0
		col.shape = box
		col.transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(spot.x, half.y, spot.y))
		body.add_child(col)
	return true


## Parks `spec`'s car at `spot` along `dir` when it fits: its corners and ends out of the buildings
## and the water, clear of the cars already parked (theirs and ours) and the props, not before a
## doorway. Adds it to `mine` (as CityMap.cars has them) and its box to `body`.
static func _park(map: CityMap, body: StaticBody3D, picks: Dictionary, mine: Array, spec: Array, spot: Vector2, dir: Vector2, h: int) -> bool:
	var hl := float(spec[2])
	var hw := float(spec[3])
	var side := Vector2(dir.y, -dir.x)
	for q: Vector2 in [spot + dir * (hl + 0.3), spot - dir * (hl + 0.3), spot + side * (hw + 0.2), spot - side * (hw + 0.2),
			spot + dir * hl + side * hw, spot + dir * hl - side * hw, spot - dir * hl + side * hw, spot - dir * hl - side * hw]:
		if map._in_building(q) or map._in_water(q) or map._in_a_car(q, 0.4):
			return false
		for c: Array in mine:
			var to: Vector2 = q - (c[0] as Vector2)
			if to.length() < 6.0 and absf(to.dot(c[1])) < float(c[2]) + 0.5 and absf(to.cross(c[1])) < float(c[3]) + 0.4:
				return false
	if map._by_a_door(spot) or map._by_a_prop(spot, hl + 0.5):
		return false
	var heading := atan2(-dir.y, dir.x) + (PI if posmod(h / 7, 2) == 0 else 0.0)
	var basis := Basis(Vector3.UP, heading)
	# A taxi as the streets' real sedan in a taxi's paint (CityMap._parked_cars draws them with its
	# own, in the same squares: no draw call more): the palette strip's taxi was a few boxes, read
	# as a toy car a few metres off (the tester, Dec 19).
	var paints: Array = TAXI_PAINTS.get(spec[0], [])
	if not paints.is_empty() and map._car_sets.size() == 5:
		var sb := Basis(Vector3.UP, atan2(-dir.x, -dir.y) + (PI if posmod(h / 7, 2) == 0 else 0.0))
		(map._car_sets[0] as Array[Transform3D]).append(Transform3D(sb, Vector3(spot.x, 0.0, spot.y)))
		(map._car_sets[1] as Array[Color]).append(paints[posmod(h / 13, paints.size())])
	elif CarModel.OWN and String(spec[0]) in BUSES and map._car_sets.size() == 5:
		# (Our own minibus, where the palette strip's was a few boxes: CarModel.own_mesh.)
		var sb := Basis(Vector3.UP, atan2(-dir.x, -dir.y) + (PI if posmod(h / 7, 2) == 0 else 0.0))
		# (An amjad is a smaller one of the same.)
		if spec[0] == "cairene_amjad":
			sb = sb.scaled_local(Vector3(0.95, 0.88, 0.92))
		(map.parked_buses[0] as Array[Transform3D]).append(Transform3D(sb, Vector3(spot.x, 0.0, spot.y)))
		(map.parked_buses[1] as Array[Color]).append(BUS_PAINTS[posmod(h / 13, BUS_PAINTS.size())])
	else:
		_pick_life(picks, spec[0], Transform3D(basis, Vector3(spot.x, 0.0, spot.y)))
	mine.append([spot, dir, hl, hw])
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(hl * 2.0, float(spec[4]) * 2.0, hw * 2.0)
	col.shape = box
	col.transform = Transform3D(basis, Vector3(spot.x, float(spec[4]), spot.y))
	body.add_child(col)
	return true


static func _pick_life(picks: Dictionary, model: String, xf: Transform3D) -> void:
	if not picks.has(model):
		picks[model] = []
	(picks[model] as Array).append(xf)


## A spot taken, as CityMap._clutter keeps its own (so spawns, cover and other props keep off it).
static func _hold(map: CityMap, spot: Vector2, solid: bool) -> void:
	map._prop_spots.append(spot)
	map.clutter_spots.append([spot, solid])
	var key := Vector2i(floori(spot.x / 4.0), floori(spot.y / 4.0))
	for gx in range(-1, 2):
		for gz in range(-1, 2):
			var k2 := key + Vector2i(gx, gz)
			if not map._props_grid.has(k2):
				map._props_grid[k2] = []
			(map._props_grid[k2] as Array).append(spot)


## Every pick merged by LIFE_CHUNK squares into one mesh each, in the first model's palette
## material (they all share the strip). Returns how many squares.
static func _merge_life(map: CityMap, picks: Dictionary, reach: Array = LIFE_FAR, label := "CaireneLife", size := LIFE_CHUNK) -> int:
	var settings: Node = map.get_tree().root.get_node_or_null("Settings") if map.is_inside_tree() else null
	if settings and "clutter" in settings.perf_off:
		return 0
	var level := clampi(int(settings.graphics) if settings else 1, 0, 3)
	OwnWares.warm()
	var meshes := {}
	var mat: Material = null
	for m: String in picks:
		# (Our own piece in its place, OwnWares.STREET_PIECES: gathered below in one mesh a square.)
		if not OwnWares.street_piece(m, 0).is_empty():
			meshes[m] = null
			continue
		var mesh := MapKit.merged_mesh(m)
		if mesh == null or mesh.get_surface_count() == 0:
			push_warning("CaireneStyle: street model missing: %s" % m)
			continue
		meshes[m] = mesh
		if mat == null:
			mat = mesh.surface_get_material(0)
	var chunks := {}
	for m: String in meshes:
		for xf: Transform3D in picks[m]:
			var key := Vector2i(floori(xf.origin.x / size), floori(xf.origin.z / size))
			if not chunks.has(key):
				chunks[key] = []
			(chunks[key] as Array).append([m, xf])
	var far: float = float(reach[level]) + size * 0.35
	for key: Vector2i in chunks:
		var centre := Vector3((key.x + 0.5) * size, 0.0, (key.y + 0.5) * size)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var own := OwnWares.Batch.new()
		var old := 0
		for p: Array in chunks[key]:
			var xf: Transform3D = p[1]
			var hh := hash(Vector2i(roundi(xf.origin.x * 5.0), roundi(xf.origin.z * 5.0)))
			xf.origin -= centre
			var mesh: ArrayMesh = meshes[p[0]]
			if mesh == null:
				own.add(OwnWares.piece(OwnWares.street_piece(p[0], hh)), xf, 0.0)
				continue
			old += 1
			for s in mesh.get_surface_count():
				st.append_from(mesh, s, xf)
		var made: Array[ArrayMesh] = []
		if old > 0:
			# (Packed: 16 bytes a vertex for 28; 2.7 million of them in Old Cairo's carts and stalls.)
			made.append(st.commit(null, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES))
			made[0].surface_set_material(0, mat)
		if not own.empty():
			made.append(own.commit())
		for k in made.size():
			var mi := MeshInstance3D.new()
			mi.name = "%s_%d_%d%s" % [label, key.x, key.y, "" if k == 0 else "_own"]
			mi.mesh = made[k]
			mi.position = centre
			mi.visibility_range_end = far
			if level < 2:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			map.add_child(mi)
	return chunks.size()


# --- Old Cairo's cover in its open lanes (Dec 14) -----------------------------------------------

## Old Cairo's lanes and the open cobbles between its houses had nothing to hide behind from one end
## to the other (al-Muizz, al-Mashhad al-Husseini): long sightlines and no cover (the lead, phase 3:
## cover and sightlines). Where a lane or square opens to LANE_OPEN metres clear on every side, about
## one spot in LANE_COVER_SHARE hundred on a LANE_COVER_STEP grid gets a group of the market's own pieces: a
## foul cart with a heap of bags, a fruit stand end to end with a trader's table, or two tables
## staggered. Each stands along the nearest street (in a square, turned by its spot), off its centre line by at least LANE_KEEP
## metres (the walkers' and the bots' way stays open), clear of doorways, props, cars, water and the
## closed mosques and churches. Solid, the same on the server (picked by hashes of the spots). All
## the pieces share the palette strip, so a LIFE_CHUNK square's cover is one mesh: one draw call,
## seen to LANE_COVER_FAR (cover must be seen to be used; nearer than the city's COVER_FAR).
const LANE_COVER_STEP := 9.5
const LANE_COVER_SHARE := 65
const LANE_OPEN := 4.2
const LANE_KEEP := 2.2
const LANE_COVER_FAR := [55.0, 70.0, 100.0, 120.0]
## (Its squares bigger than the street life's: seen further, fewer meshes in view; 2026-12-14,
## 40 m squares added up to 27 draw calls in a view.)
const LANE_COVER_CHUNK := 64.0
## [pieces: [model, x along, z across, half size of its solid box (zero: none)]], the group's
## half length along the street (for the room checks).
const LANE_GROUPS := [
	[[["cairene_foul_cart", 0.0, 0.0, Vector3(0.85, 0.6, 0.42)], ["cairene_trash", 1.55, 0.1, Vector3.ZERO]], 2.1],
	[[["cairene_fruit_stand", -0.85, 0.0, Vector3(0.8, 0.5, 0.42)], ["cairene_vendor_table", 0.75, 0.05, Vector3(0.6, 0.4, 0.32)]], 1.7],
	[[["cairene_vendor_table", -0.55, 0.0, Vector3(0.6, 0.4, 0.32)], ["cairene_vendor_table", 0.6, 0.7, Vector3(0.6, 0.4, 0.32)], ["cairene_trash", -1.6, 0.25, Vector3.ZERO]], 2.1],
]
## Downtown's empty lots (Dec 14): a kiosk with a trader's table, a bin with its heap, a foul cart
## with a table. All but the heaps solid.
const DOWNTOWN_COVER := [
	[[["cairene_kiosk", -0.5, 0.0, Vector3(0.8, 1.12, 0.45)], ["cairene_vendor_table", 0.95, 0.05, Vector3(0.6, 0.4, 0.32)]], 1.6],
	[[["cairene_bin", -0.4, 0.0, BIN_HALF], ["cairene_trash", 0.95, 0.1, Vector3.ZERO]], 1.5],
	[[["cairene_foul_cart", -0.5, 0.0, Vector3(0.85, 0.6, 0.42)], ["cairene_vendor_table", 1.15, 0.1, Vector3(0.6, 0.4, 0.32)]], 1.9],
]
## Khartoum's open sand between its houses: a shade of poles and mats with a heap, the water jars'
## stand by a tea seller's, a bin with its heap.
const KHARTOUM_COVER := [
	[[["cairene_rakuba", 0.0, 0.0, Vector3(1.1, 1.1, 0.75)], ["cairene_trash", 1.7, 0.2, Vector3.ZERO]], 2.2],
	[[["cairene_zeer_stand", -0.75, 0.0, Vector3(0.6, 0.88, 0.3)], ["cairene_tea_stall", 0.75, 0.15, Vector3(0.7, 0.25, 0.5)]], 1.5],
	[[["cairene_bin", -0.4, 0.0, BIN_HALF], ["cairene_trash", 0.95, 0.1, Vector3.ZERO]], 1.5],
]
## Per district: [groups, grid step, share in a hundred]. (Downtown and Khartoum's lots are wider
## than Old Cairo's lanes: a wider step, fewer groups.)
const LANE_SETS := {
	OLD_CAIRO: [LANE_GROUPS, LANE_COVER_STEP, LANE_COVER_SHARE],
	DOWNTOWN: [DOWNTOWN_COVER, 11.0, 48],
	KHARTOUM: [KHARTOUM_COVER, 11.0, 54],
}
## How far a group keeps off an asphalt road's edge (its pavement and a car's door; Old Cairo's
## lanes keep LANE_KEEP off the centre line).
const ROAD_KEEP := 3.0


static func lane_cover(map: CityMap) -> Dictionary:
	var counts := {"lane_cover": 0, "pieces": 0, "chunks": 0}
	if not LANE_SETS.has(_city(map)):
		return counts
	var lane_set: Array = LANE_SETS[_city(map)]
	var groups: Array = lane_set[0]
	var step: float = lane_set[1]
	var body := StaticBody3D.new()
	body.name = "CaireneLaneCover"
	body.set_meta("surface", 2)
	map.add_child(body)
	var picks := {}
	var centre := map.play_centre()
	var half := map.play_half()
	var lines := _street_grid(map, Rect2(centre - half, half * 2.0).grow(20.0))
	var x := centre.x - half.x + step * 0.5
	while x < centre.x + half.x:
		var z := centre.y - half.y + step * 0.5
		while z < centre.y + half.y:
			var h := hash(Vector2i(roundi(x * 3.0) + 7, roundi(z * 3.0) - 11))
			var spot := Vector2(x, z) + Vector2(float(posmod(h, 300)) / 100.0 - 1.5, float(posmod(h / 300, 300)) / 100.0 - 1.5)
			z += step
			if posmod(h / 90000, 100) >= int(lane_set[2]) or not _lane_open(map, lines, spot):
				continue
			# (Out in a square with no street near, turned by the spot.)
			var along := _street_along(lines, spot)
			var dir: Vector2 = along[0] if not along.is_empty() else Vector2.from_angle(float(posmod(h / 17, 4)) * PI * 0.25)
			var group: Array = groups[posmod(h / 7, groups.size())]
			if map._door_distance(spot) < float(group[1]) + 1.2 or map._by_a_prop(spot, float(group[1]) + 1.8) or map._in_a_car(spot, 3.0):
				continue
			if _by_lattice(map, spot, float(group[1]) + 1.6):
				continue
			# Its ends off the centre line too, and room to walk round it on both sides.
			var side := Vector2(dir.y, -dir.x)
			var ok := true
			for q: Vector2 in [spot + dir * float(group[1]), spot - dir * float(group[1])]:
				if map._in_building(q) or map._in_water(q) or _street_near(lines, q):
					ok = false
			if ok and not (map._room_for_body(spot + side * 1.7) or map._room_for_body(spot - side * 1.7)):
				ok = false
			if not ok:
				continue
			var yaw := atan2(-dir.y, dir.x) + (PI if posmod(h / 13, 2) == 0 else 0.0)
			var basis := Basis(Vector3.UP, yaw)
			for piece: Array in group[0]:
				var at := Vector3(spot.x, 0.0, spot.y) + basis * Vector3(float(piece[1]), 0.0, float(piece[2]))
				_pick_life(picks, piece[0], Transform3D(basis, at))
				var hb: Vector3 = piece[3]
				if hb != Vector3.ZERO:
					var col := CollisionShape3D.new()
					var box := BoxShape3D.new()
					box.size = hb * 2.0
					col.shape = box
					col.transform = Transform3D(basis, at + Vector3(0.0, hb.y, 0.0))
					body.add_child(col)
					# (Each solid piece held where it stands, its ends too: the bots' ways across
					# the open, made after this, keep off what is held.)
					var x_axis := basis * Vector3(maxf(hb.x - 0.35, 0.0), 0.0, 0.0)
					var z_axis := basis * Vector3(0.0, 0.0, maxf(hb.z - 0.35, 0.0))
					for e: Vector3 in [at, at + x_axis + z_axis, at + x_axis - z_axis, at - x_axis + z_axis, at - x_axis - z_axis]:
						_hold(map, Vector2(e.x, e.z), true)
				counts["pieces"] += 1
			map.cover_spots.append(spot)
			counts["lane_cover"] += 1
		x += step
	if map.server_only:
		return counts
	counts["chunks"] = _merge_life(map, picks, LANE_COVER_FAR, "CaireneCover", LANE_COVER_CHUNK)
	return counts


## Whether `p` is within `r` of a point of the bots' lattice across the open (CityMap._open_lattice,
## made after this: every LATTICE metres from the fighting area's corner; its ways are tested
## against what is held, its points are not).
static func _by_lattice(map: CityMap, p: Vector2, r: float) -> bool:
	var origin := map.play_centre() - map.play_half() + Vector2(4.0, 4.0)
	var q := origin + ((p - origin) / CityMap.LATTICE).round() * CityMap.LATTICE
	return q.distance_to(p) < r


## Whether `p` is in the open: LANE_OPEN metres clear of every building and water round it, off the
## streets (LANE_KEEP off a lane's centre line, ROAD_KEEP off an asphalt road's edge), out of the closed buildings' ground.
static func _lane_open(map: CityMap, lines: Dictionary, p: Vector2) -> bool:
	if map._in_building(p) or map._in_water(p) or map.in_no_combat(Vector3(p.x, 0.0, p.y)):
		return false
	for k in 8:
		var q := p + Vector2.from_angle(k * PI / 4.0) * LANE_OPEN
		if map._in_building(q) or map._in_water(q):
			return false
	return not _street_near(lines, p)


## The streets' centre-line segments ([a, b, keep]) in `area`, by STREET_CELL squares (each segment in every
## square its box touches): the checks above look only at the few near them (CityMap's own
## _near_street_line goes through every street, too slow for a grid of spots).
const STREET_CELL := 16.0
static func _street_grid(map: CityMap, area: Rect2) -> Dictionary:
	var grid := {}
	var segs: Array = []
	var seen := {}
	for st: Dictionary in map.data["streets"]:
		var pts: Array = st["pts"]
		var keep := float(st.get("width", 6.0)) * 0.5 + ROAD_KEEP if map._asphalt(st) else LANE_KEEP
		for i in pts.size():
			var key := Vector2i(roundi(float(pts[i][0])), roundi(float(pts[i][1])))
			seen[key] = int(seen.get(key, 0)) + (1 if i in [0, pts.size() - 1] else 2)
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			if a.distance_squared_to(b) < 0.01:
				continue
			var box := Rect2(a, Vector2.ZERO).expand(b)
			if not box.grow(JOIN_GAP).intersects(area):
				continue
			segs.append([a, b, keep])
			if box.intersects(area):
				_grid_add(grid, [a, b, keep])
	# The bots' ways from a street's dead end to the nearest other street within JOIN_GAP (CityMap
	# _join_streets links them across the open, after this): kept clear like a lane.
	for st: Dictionary in map.data["streets"]:
		var pts: Array = st["pts"]
		if pts.size() < 2:
			continue
		for end: Array in [pts[0], pts[-1]]:
			var here := Vector2(end[0], end[1])
			if not area.has_point(here) or int(seen.get(Vector2i(roundi(here.x), roundi(here.y)), 0)) > 1:
				continue
			var best := Vector2.INF
			for seg: Array in segs:
				if (seg[0] as Vector2).distance_to(here) < 1.0 or (seg[1] as Vector2).distance_to(here) < 1.0:
					continue
				var c := Geometry2D.get_closest_point_to_segment(here, seg[0], seg[1])
				var d := c.distance_to(here)
				if d >= 1.0 and d <= JOIN_GAP and (best == Vector2.INF or d < best.distance_to(here)):
					best = c
			if best != Vector2.INF:
				_grid_add(grid, [here, best, LANE_KEEP])
	return grid


## CityMap._join_streets' reach from a dead end.
const JOIN_GAP := 14.0


static func _grid_add(grid: Dictionary, seg: Array) -> void:
	var box := Rect2(seg[0], Vector2.ZERO).expand(seg[1])
	for cx in range(floori(box.position.x / STREET_CELL), floori(box.end.x / STREET_CELL) + 1):
		for cz in range(floori(box.position.y / STREET_CELL), floori(box.end.y / STREET_CELL) + 1):
			var k := Vector2i(cx, cz)
			if not grid.has(k):
				grid[k] = []
			(grid[k] as Array).append(seg)


## The segments in the squares round `p` (within one square).
static func _segments_near(lines: Dictionary, p: Vector2) -> Array:
	var out: Array = []
	var k := Vector2i(floori(p.x / STREET_CELL), floori(p.y / STREET_CELL))
	for gx in range(-1, 2):
		for gz in range(-1, 2):
			out.append_array(lines.get(k + Vector2i(gx, gz), []))
	return out


## Whether `p` is within a street's keep ([a, b, keep]: its centre line's distance).
static func _street_near(lines: Dictionary, p: Vector2) -> bool:
	for seg: Array in _segments_near(lines, p):
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, seg[0], seg[1])) < float(seg[2]):
			return true
	return false


## The direction of the street whose centre line is nearest `p` (within STREET_CELL), as [dir], or [].
static func _street_along(lines: Dictionary, p: Vector2) -> Array:
	var best := STREET_CELL
	var out: Array = []
	for seg: Array in _segments_near(lines, p):
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))
		if d < best:
			best = d
			out = [(b - a).normalized()]
	return out
