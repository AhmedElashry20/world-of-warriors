class_name CityMap
extends Node3D
## A real district of an Arab city, built from its map file (data/maps/<city>.json, made by
## tools/maps/import_city.py from OpenStreetMap and Microsoft's building footprints, both ODbL):
## its streets at their real widths and with their names, every building on its real footprint
## at its height, city walls and gates, water. The ground is flat (these old cores are). Heights
## and the whole layout are fixed by the file, so a server and its clients build the same world.
##
## Mosques get a dome and a minaret and are recorded in `no_combat` (the rule is no fighting in
## mosques: they are closed, and their footprints are listed for the game to keep fights out; no one
## goes onto one either: the server puts anyone found on one down outside it, out_of_mosque).

## The asphalt's shade: the scan darkened and warmed a little (sunlit, it read pale lilac; Dec 13).
const ROAD_TINT := Color(0.6, 0.6, 0.57)
const HijaziStyle := preload("res://scenes/maps/styles/hijazi.gd")
const GulfStyle := preload("res://scenes/maps/styles/gulf.gd")
const BaghdadiStyle := preload("res://scenes/maps/styles/baghdadi.gd")
const BaghdadiHome := preload("res://scenes/maps/styles/baghdadi_home.gd")
const MaghrebiStyle := preload("res://scenes/maps/styles/maghrebi.gd")
const CITIES := ["riyadh", "jeddah", "cairo", "damascus", "dubai", "abudhabi", "riyadh_olaya", "jeddah_hamra", "cairo_downtown", "amman", "deira", "baghdad", "tripoli", "algiers", "beirut", "khartoum"]
const DATA := "res://data/maps/%s.json"
## Buildings are drawn in square chunks this wide, so what is off screen is not drawn.
const CHUNK := 100.0
## The props' squares in the modern Gulf cities (_instances).
const MODERN_CHUNK := 250.0
## The walls' squares in Bur Dubai and Deira: their close-packed blocks in seven plasters, in 100 m
## squares, drew 58 batches of walls in a street view (tools/draw_cost.gd, Dec 13). (The walls
## only: the facades' meshes keep their squares, their levels of detail chosen by a mesh's size.)
## 300 m since Dec 13 evening: a Bur Dubai lane's view 390 -> 366 draw calls, the same triangles.
const GULF_WALL_CHUNK := 300.0
func _wall_chunk() -> float:
	# (And Riyadh's: its grown blocks in four or five plasters drew 38 batches of walls down
	# Al-Batha, Dec 13.)
	return GULF_WALL_CHUNK if String(data.get("style", "")) in ["gulf", "najdi"] else CHUNK
## The flat things on the ground (streets, their markings, pavements and kerbs) are one mesh per this
## many metres a side and material: six times CHUNK (Riyadh's street view drew 85 of its 400 for
## them at 200 m; Al-Batha 30 fewer again at 600, Dec 13) and the same triangles, the same look.
const FLAT_CHUNK := 600.0
## The streets' own strips (asphalt, paving, centre lines) in squares this wide: four quarters round
## the middle of any district. Down Al-Batha 13 of the 14 asphalt squares of 600 m, 13 of the 16
## paved ones and 11 of the 14 of centre lines were drawn (37 draw calls, Dec 16), for some 16
## thousand flat triangles in all: culling the squares saved nothing.
const STREET_CHUNK := 4000.0
## Grass is batched in cells this wide (metres) and drawn this far by graphics level.
const GRASS_CELL := 20.0
const GRASS_FAR := [35.0, 50.0, 70.0, 70.0]
## A walled fort's curtain walls are this thick (metres).
const FORT_WALL := 1.6
const PARAPET := 0.7
## The highest an upstairs flight to the roof climbs (above that the house is too tall for one;
## 4.2 m over a 4.4 m run was walked up in the CITY suite).
const ROOF_RISE := 4.4
## Room left round the district edge.
const MARGIN := 4.0
## How far up the bank someone is put who ended up in deep water (metres).
const BANK_OUT := 1.5
## The fighting area: a square this far each way from the district's middle (a 4 v 4 needs
## about 250 m, not a whole district); invisible walls at its edge, and the rest of the district
## stands round it as the city it is.
const PLAY_HALF := 180.0
## A combat operation's, set before build: 48 players need the room (the owner, Nov 7: "make the
## cities bigger"), and a parachute drop a town to land in.
const OP_HALF := 320.0
var area_half := PLAY_HALF
## Water one cannot stand in: [box, ring] each.
var _deep_water: Array = []

var server_only := false
var city := ""
var data: Dictionary = {}
## Footprints (PackedVector2Array, X and Z) of mosques: no fighting there.
var no_combat: Array[PackedVector2Array] = []
## Points along the streets, for bots and townsfolk to walk between, and spawn ends per team.
var waypoints: PackedVector3Array = []
var team_spawns: Array = [[], []]
var _half := Vector2(200, 200)
## The middle of the fighting area: where the district's streets and buildings are densest.
var _play_centre := Vector2.ZERO
## How many palms and lamps were placed (for tests and the showcase).
var props := {}
## Parked cars: [middle, along (unit), half length, half width] each, for the spawn/waypoint check
## (_room_for_body) and the tests.
var cars: Array = []
## Paved areas no grass grows on: [bounds, outline] (MaghrebiStyle.plazas's squares and car parks).
## A member, not a meta: the grass is placed on a worker thread.
var paved_areas: Array = []
## Where palms and lamps stand (their trunks are solid).
var _prop_spots := PackedVector2Array()
## The things set down by the walls (_clutter): [spot, solid].
var clutter_spots: Array = []
## The owner's match maps (woww_match_maps.zip, drawn from OpenStreetMap: credit "Map data ©
## OpenStreetMap contributors"), for the minimap: per district, the picture, the bounds it shows
## (west, south, east, north, degrees, from his README_maps.txt) and where that map lies in the
## picture (pixels: left, top, right, bottom; it sits in a frame with a title, grid letters, a
## north arrow and a scale, found from the frame line). With the bounds the district was imported
## with (tools/maps/import_city.py: south, west, north, east), a world point is placed on it.
const MATCH_MAPS := {
	"riyadh": ["riyadh", [46.708, 24.626, 46.719, 24.635], [78, 223, 1969, 1914], [24.6270, 46.7080, 24.6345, 46.7170]],
	"riyadh_olaya": ["riyadh_olaya", [46.67, 24.706, 46.681, 24.715], [78, 223, 1969, 1914], [24.7060, 46.6700, 24.7150, 46.6810]],
	"jeddah": ["jeddah", [39.181, 21.481, 39.191, 21.49], [86, 168, 1961, 1969], [21.4815, 39.1825, 21.4895, 39.1915]],
	"jeddah_hamra": ["jeddah_hamra", [39.1576, 21.5232, 39.1676, 21.5332], [180, 168, 1867, 1969], [21.5232, 39.1576, 21.5332, 39.1676]],
	"cairo": ["cairo", [31.256, 30.044, 31.267, 30.054], [160, 168, 1887, 1969], [30.0440, 31.2565, 30.0545, 31.2665]],
	"cairo_downtown": ["cairo_downtown", [31.23, 30.041, 31.242, 30.05], [78, 255, 1969, 1882], [30.0410, 31.2300, 30.0500, 31.2420]],
	"damascus": ["damascus", [36.301, 33.507, 36.315, 33.514], [78, 505, 1969, 1632], [33.5080, 36.3010, 33.5140, 36.3100]],
	"dubai": ["dubai", [55.295, 25.259, 55.305, 25.268], [112, 168, 1935, 1969], [25.2610, 55.2950, 25.2660, 55.3020]],
	"abudhabi": ["abudhabi", [54.349, 24.478, 54.36, 24.487], [78, 224, 1969, 1913], [24.4790, 54.3500, 24.4860, 54.3600]],
}
const MATCH_MAP_DIR := "res://assets/ui/match_maps/%s.png"


## This district's match map: [picture (an Image), the map's rectangle in it (pixels), the same
## rectangle in the world (x east, z south, metres)], or [] when there is none.
func match_map() -> Array:
	# (A grown district's new streets are not on the real map's picture: imaged from the heights.)
	if data.get("grown", false):
		return []
	var m: Array = MATCH_MAPS.get(city, [])
	if m.is_empty() or not ResourceLoader.exists(MATCH_MAP_DIR % m[0]):
		return []
	var tex: Texture2D = load(MATCH_MAP_DIR % m[0])
	var img := tex.get_image() if tex else null
	if img == null:
		return []
	if img.is_compressed():
		img.decompress()
	var pic: Array = m[1]
	var px: Array = m[2]
	var own: Array = m[3]
	# The importer's frame: metres round the centre of the district's own bounds.
	var lat0 := (float(own[0]) + float(own[2])) * 0.5
	var lon0 := (float(own[1]) + float(own[3])) * 0.5
	var kx := 111320.0 * cos(deg_to_rad(lat0))
	var kz := 110540.0
	var west := (float(pic[0]) - lon0) * kx
	var east := (float(pic[2]) - lon0) * kx
	var north := -(float(pic[3]) - lat0) * kz
	var south := -(float(pic[1]) - lat0) * kz
	return [img, Rect2(px[0], px[1], float(px[2]) - float(px[0]), float(px[3]) - float(px[1])), Rect2(west, north, east - west, south - north)]


## Where the cover groups in the open squares stand (see _square_cover), for tools and tests.
var cover_spots: Array[Vector2] = []
## The open houses' furniture (clients): floor cushions with back rests along the walls, and the
## rugs, as transforms and colours for _instances (see _furnish).
var _cushions: Array[Transform3D] = []
var _cushion_colours: Array[Color] = []
var _rugs: Array[Transform3D] = []
var _rug_colours: Array[Color] = []
## How many cushions and rugs the open houses got (clients; for the tests).
var furniture := {"cushions": 0, "rugs": 0}
var _props_grid := {}
## The city walls' segments [a, b, bounds], for _near_wall.
var _wall_segs: Array = []
## In front of each open house's doorway: no palm or lamp here.
var _door_fronts := PackedVector2Array()
## The open houses' doors that swing (as TownMap's: the same calls from the range): each
## {"pivot", "open", "base_yaw", "mid"}, shut at first (PUBG's houses; the owner's phone, Dec 13:
## "no houses open"). Index i is the same on every machine (the build is the same).
var doors_list: Array = []
## [doorway's middle, along the wall, out to the street] for each, until _hang_doors.
var _doors_to_hang: Array = []
## doors_list's indices by DOOR_CELL cells of their middles (door_near).
var _door_cells := {}
## The drawn leaves: one multimesh, a leaf an instance (door i is instance i).
var _door_leaves: MultiMeshInstance3D
## The same by DOOR_CELL cells (see _door_distance).
var _door_grid := {}
## The parked cars by CAR_GRID cells (see _in_a_car); made for this many cars.
var _car_grid := {}
var _car_grid_count := -1
const CAR_GRID := 8.0
const DOOR_CELL := 4.0
## How many grass tufts were planted (clients; see _grass).
var grass_tufts := 0
var _grass_task := -1
var _grass_job: Array[Transform3D] = []
## Where the palms stand (for the tools).
var palm_spots := PackedVector2Array()
## Where the street lamps stand (their light: one knows his place near them at night, SkyNav).
var lamp_spots := PackedVector2Array()
## How many streets are closed off at the fighting area's edge.
var barriers := 0
## Great courtyard mosques (the Umayyad Mosque): see _great_mosque.
var great_mosques: Array[PackedVector2Array] = []
## The middle of each great mosque's courtyard, and its tallest minaret's middle.
var great_yards: PackedVector2Array = []
var great_minarets: PackedVector2Array = []
## Forts built as walls round an open courtyard with corner towers (see _walled_fort).
var walled_forts: Array[PackedVector2Array] = []
## Each walled fort's gate: [middle of the gateway on the outer face, outward direction].
var fort_gates: Array = []
## The walled forts' parts as [footprint, height] for the minimap (walls, towers, watchtower, rooms;
## the courtyard and the gateway open).
var _fort_shapes: Array = []
## Footprints of the houses that can be entered, and the wall of each that has the doorway.
var entered: Array[PackedVector2Array] = []
var entered_doors: Array[int] = []
## The modern towers' open ground-floor lobbies (see _modern_lobbies): each lobby's floor, its
## street side its first wall.
var lobbies: Array[PackedVector2Array] = []
## Each lobby tower's lobbies along its walls, for its facade: Vector2i of its first corner (in
## decimetres) -> [[wall, from, to (m along the wall)], ...].
var _lobby_spans := {}
## How many open houses have a stair to an upper floor.
var upper_floors := 0
## Each stair (see _stair_for) with "top", the floor it reaches.
var stairs: Array = []
## The flights from an upper floor up to the roof (flat roofs are walked on, behind the parapet),
## each as in `stairs` with "base", the floor it starts from.
var roof_stairs: Array = []
## Places in the open houses for bots to hold: {"to": Vector3, "via": [door outside, door inside,
## (stair foot, stair top)]}.
var house_spots: Array = []
var _patrol := PackedVector3Array()
## Each barrier row's middle and the street's direction there ([Vector2, Vector2]).
var barrier_spots: Array = []
## Each building's bounds and footprint, for quick inside tests.
var _boxes: Array = []
## Grid cells (Vector2i) -> the _boxes entries touching them (see _near).
var _grid := {}
const GRID := 20.0
var _openings: ShaderMaterial
## The vertex colour of plain faces now being built (each building's tint; white otherwise).
var _tint := Color.WHITE
## Whether the building being built is cut into houses along its long walls (HousePaint.cuts).
var _cut_walls := false
## The walls with shops of our own along their foot (RiyadhCity.shop_walls; read on the facades' threads).
var shop_wall_keys := {}
## Whether a pipe comes down where they meet (_facade).
var _pipes := false
var _lit_windows: ShaderMaterial
## Facades to draw, by chunk ("x_z_w" -> [[footprint, height, floors, kind, open, open upper floor,
## door wall, draw the facade, wind tower or []], ...]) and not made yet; the worker task drawing
## some of them, those chunks' keys and jobs.
var _facade_jobs := {}
var _facade_task := -1
var _facade_keys: Array = []
var _facade_doing: Array = []
## True from the build until the facades are drawn and added (facades_done is then emitted).
var facades_pending := false
signal facades_done
static var _lamp_glow: StandardMaterial3D
var _pools: Array[GeometryInstance3D] = []
## Whether the night lights are on (see set_night).
var night := false
## Wind towers built ([centre, half side, top]): their slots are cut in with the openings.
var _towers: Array = []
## The street network as a graph (nodes at the streets' corners, links along them), for routes.
var _graph := AStar3D.new()
## The street graph and the open ground's lattice, for the bots (route_open).
var _open_graph: AStar3D = null


static func load_data(city_name: String) -> Dictionary:
	var f := FileAccess.open(DATA % city_name, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary and city_name == "riyadh":
		# (The land round the real district: scenes/maps/styles/riyadh_city.gd.)
		RiyadhCity.grow(city_name, parsed)
	elif parsed is Dictionary and String(parsed.get("style", "")) in ["gulf", "gulf_modern"]:
		# (The land and the creek round Al Fahidi and Deira, and the real cities round Qasr Al Hosn,
		# Al-Olaya and Al-Hamra: scenes/maps/styles/gulf.gd.)
		GulfStyle.grow(city_name, parsed)
	elif parsed is Dictionary and String(parsed.get("style", "")) == "cairene":
		# (The real buildings round Al-Muizz, Downtown and the Arab Souq: styles/cairene.gd.)
		CaireneStyle.grow(city_name, parsed)
	return parsed if parsed is Dictionary else {}


func build(city_name: String, dedicated: bool) -> void:
	city = city_name
	server_only = dedicated
	data = load_data(city_name)
	if data.is_empty():
		push_error("CityMap: no map file for %s" % city_name)
		return
	var size: Array = data["size"]
	_half = Vector2(float(size[0]), float(size[1])) * 0.5
	# A district's own fighting area ("play_half" in its map file, metres each way from the middle):
	# a big city plays bigger than the 4 v 4 default (the owner, Dec 12: the cities big). Never
	# smaller than the mode asked for (a combat operation's OP_HALF), and play_half() still keeps it
	# inside the district.
	if data.has("play_half"):
		area_half = maxf(area_half, float(data["play_half"]))
	_build_at = Time.get_ticks_usec()
	# (A server's materials without their textures, while this builds: see MapKit.bare.)
	MapKit.bare = dedicated
	# (Modern Gulf landmarks at their real heights, before anything is built from them.)
	if String(data.get("style", "")) == "gulf_modern":
		load("res://scenes/maps/styles/gulf_landmarks.gd").fix(self)
		_build_lap("gulf_landmarks")
	_square_great_mosques()
	_build_lap("_square_great_mosques")
	_vary_heights()
	_build_lap("_vary_heights")
	_play_centre = _focus_square() if data.has("focus") else _densest_square()
	_build_lap("_play_centre")
	# (Al-Balad's lanes lined with houses of its own, the fight kept where it was: styles/hijazi.gd.)
	if String(data.get("style", "")) == "hijazi":
		HijaziStyle.infill(data, _play_centre)
		_build_lap("hijazi_infill")
	_index_water()
	_build_lap("_index_water")
	_ground()
	_build_lap("_ground")
	# (Which Gulf buildings have shops below, kept before the facades are drawn on other threads.)
	if String(data.get("style", "")) == "gulf":
		GulfStyle.shops(self, PackedVector2Array([Vector2.ZERO]), 2, "house", 3.0)
	elif String(data.get("style", "")) == "gulf_modern":
		GulfStyle.modern_shops_at(self, PackedVector2Array([Vector2.ZERO]))
	elif String(data.get("style", "")) == "maghrebi":
		MaghrebiStyle.prepare(self)
	elif String(data.get("style", "")) == "cairene":
		CaireneStyle.prepare_plazas(self)
	_buildings()
	_build_lap("_buildings")
	if String(data.get("style", "")) == "baghdadi":
		BaghdadiHome.settle(self)
	if not server_only:
		_make_occluders()
		_build_lap("_occluders")
		make_contact_map()
		_build_lap("_contact_map")
	if String(data.get("style", "")) == "gulf_modern":
		load("res://scenes/maps/styles/gulf_landmarks.gd").dress(self)
	if String(data.get("style", "")) == "damascene":
		DamasceneStyle.dress(self)
		_build_lap("_damascene_dress")
	if String(data.get("style", "")) == "baghdadi":
		BaghdadiStyle.dress(self)
		_build_lap("_baghdadi_dress")
		BaghdadiStyle.rasheed(self)
		_build_lap("_baghdadi_rasheed")
	if String(data.get("style", "")) == "maghrebi":
		MaghrebiStyle.dress(self)
		_build_lap("_maghrebi_dress")
	# The grass worked out beside the rest (it reads the buildings and doorways, all known now; the
	# buildings' index made here first, on this thread).
	if not server_only:
		_near(Vector2.ZERO)
		var density := _grass_density()
		_grass_task = WorkerThreadPool.add_task(func() -> void: _grass_job = _grass_points(density), true, "grass")
	if not server_only:
		_furniture_meshes()
		if String(data.get("style", "")) == "baghdadi":
			BaghdadiHome.finish(self)
		_build_lap("_furniture_meshes")
	_walls()
	_build_lap("_walls")
	if not server_only:
		_streets()
		_build_lap("_streets")
		_water()
		_build_lap("_water")
		_skyline(_sky_data)
		_build_lap("_skyline")
		# (The Gulf cities' streets seen from the plane: styles/gulf.gd far_streets.)
		if data.get("gulf_grown", false):
			_far_flat = GulfStyle.far_streets(self)
			for f: Array in _far_flat:
				(f[0] as Node).set_meta("sky", true)
			set_view(detail_distance)
			_build_lap("gulf_far_streets")
		_proxies()
		_build_lap("_proxies")
	# (On the server too: the curb's ramps are walked on.)
	_sidewalks()
	_build_lap("_sidewalks")
	_crossings()
	_build_lap("_crossings")
	_roof_props()
	_build_lap("_roof_props")
	if String(data.get("style", "")) == "baghdadi":
		BaghdadiHome.roofs(self)
		_build_lap("baghdad_roofs")
	if String(data.get("style", "")) == "maghrebi":
		_alley_arches()
		_build_lap("_alley_arches")
	if not server_only:
		_lane_lines()
		_build_lap("_lane_lines")
	# (Qasr Al Hosn's paved plaza and palm beds, styles/gulf_plaza.gd: before the street palms,
	# which its palms join, one multimesh.)
	var plaza := {}
	if String(data.get("style", "")) == "gulf_modern":
		plaza = load("res://scenes/maps/styles/gulf_plaza.gd").dress(self)
		_build_lap("gulf_plaza")
	_street_props()
	props.merge(plaza)
	_build_lap("_street_props")
	_parked_cars()
	_build_lap("_parked_cars")
	# (Damascus's and Amman's narrower streets lined with cars too: styles/damascene.gd lane_cars.)
	if String(data.get("style", "")) == "damascene":
		props["lane_cars"] = DamasceneStyle.lane_cars(self)
		_build_lap("damascene_lane_cars")
	if not server_only and RiyadhCity.OPEN_SHOPS > 0 and String(data.get("style", "")) == "najdi" and data.get("grown", false):
		RiyadhCity.shop_walls(self)
	_clutter()
	_build_lap("_clutter")
	# (The Levant's long open lanes get a fruit stand or a pair of road barriers: styles/damascene.gd street_cover.)
	if String(data.get("style", "")) == "damascene":
		props["street_cover"] = DamasceneStyle.street_cover(self)
		_build_lap("damascene_street_cover")
	# (Tripoli's corniche and its old harbour where a player lands: styles/maghrebi.gd.)
	if String(data.get("style", "")) == "maghrebi":
		props["seafront"] = MaghrebiStyle.seafront(self)
		_build_lap("maghrebi_seafront")
		# (Its long open lanes and streets: a fruit stand or a pair of road barriers, as the Levant's.)
		if not MaghrebiStyle._old_cover and not MaghrebiStyle._old_streets:
			props["street_cover"] = MaghrebiStyle.street_cover(self)
			_build_lap("maghrebi_street_cover")
	# (Downtown Cairo's ground floors: goods, ahwas, bins, taxis and microbuses: styles/cairene.gd.)
	if String(data.get("style", "")) == "cairene":
		props["street_life"] = CaireneStyle.street_life(self)
		_build_lap("cairene_street_life")
	_draw_parked_cars()
	if String(data.get("style", "")) == "cairene":
		props["plazas"] = CaireneStyle.plazas_dress(self)
		_build_lap("cairene_plazas")
	# (Deira's gold and spice souqs dressed as Al-Balad's are: stalls, sacks, shades.)
	if String(data.get("style", "")) in ["hijazi", "gulf"]:
		props["souq"] = HijaziStyle.souq(self)
		_build_lap("hijazi_souq")
		if String(data.get("style", "")) == "hijazi":
			props["roofs"] = HijaziStyle.roofs(self)
			_build_lap("hijazi_roofs")
	# (Abras and dhows moored along Dubai Creek: styles/gulf.gd.)
	if String(data.get("style", "")) == "gulf":
		# (The abra stations first: the moored boats keep off their pontoons.)
		props["abra_stations"] = GulfStyle.abra_stations(self)
		_build_lap("gulf_abra_stations")
		props["boats"] = GulfStyle.boats(self)
		# (And abras crossing between the stations, moving.)
		props["abra_crossers"] = GulfStyle.crossings(self)
		_build_lap("gulf_boats")
		# (Al Fahidi Fort's danjal, courtyard, cannons, flag and paved square: styles/gulf.gd.)
		props.merge(GulfStyle.fahidi(self))
		_build_lap("gulf_fahidi")
		props["gold_souk_m"] = GulfStyle.gold_souk(self)
		props.merge(GulfStyle.spice_souk(self))
		props.merge(GulfStyle.municipality(self))
		props.merge(GulfStyle.quays(self))
		_build_lap("gulf_quays")
		_build_lap("gulf_gold_souk")
	# (Al-Olaya's Kingdom Centre with its open top is styles/gulf_landmarks.gd's.)
	if String(data.get("style", "")) == "gulf_modern":
		props["landmarks"] = GulfStyle.landmarks(self)
		# (Its streets' plates, lights, bins and litter where a player lands: styles/gulf_street.gd.)
		props.merge(load("res://scenes/maps/styles/gulf_street.gd").dress(self))
		_build_lap("gulf_street")
		# (The corniche, between its road and the sea: styles/gulf_corniche.gd.)
		props.merge(load("res://scenes/maps/styles/gulf_corniche.gd").dress(self))
		_build_lap("gulf_corniche")
	_shop_signs()
	_prepare_night_shops()
	_build_lap("_shop_signs")
	_hang_the_lanterns()
	_build_lap("_hang_the_lanterns")
	# (A grown district's roofs and walls dressed: scenes/maps/styles/riyadh_city.gd.)
	if data.get("grown", false) and not server_only:
		props.merge(RiyadhCity.dress(self))
		_build_lap("riyadh_dress")
	# (Bur Dubai's and Deira's streets where a player lands: shades, bins, name plates, wear.)
	if String(data.get("style", "")) == "gulf":
		props["street_dress"] = GulfStyle.street_dress(self)
		_build_lap("gulf_street_dress")
		# (The lanes between the houses paved, not bare sand: GulfStyle.sikkas.)
		props["sikka_m2"] = GulfStyle.sikkas(self)
		_build_lap("gulf_sikkas")
	if not server_only:
		WorkerThreadPool.wait_for_task_completion(_grass_task)
		# (No tufts through a paved plaza: styles/gulf_plaza.gd's cells.)
		if has_meta("plaza_cells"):
			var paved: Dictionary = get_meta("plaza_cells")
			var cell: float = load("res://scenes/maps/styles/gulf_plaza.gd").CELL
			var kept: Array[Transform3D] = []
			for x in _grass_job:
				if not paved.has(Vector2i(floori(x.origin.x / cell), floori(x.origin.z / cell))):
					kept.append(x)
			_grass_job = kept
		_grass_draw(_unpaved(_grass_job))
		_build_lap("_grass")
	_bounds()
	_build_lap("_bounds")
	_barriers()
	_build_lap("_barriers")
	_waypoints()
	_build_lap("_waypoints")
	if not server_only:
		_start_facades()
		_build_lap("_start_facades")
	MapKit.bare = false


## Time each step of build took (msec), for finding what makes loading slow (build_times).
var build_times := {}
var _build_at := 0


func _build_lap(step: String) -> void:
	var now := Time.get_ticks_usec()
	build_times[step] = (now - _build_at) / 1000.0
	_build_at = now


## Draws every chunk's facades on worker threads (they only read the map data and the building
## index, built by now), then adds them from _process. The game keeps running meanwhile (a client
## building a district no longer stops answering the server for seconds).
## Every district's windows from PLAIN_FROM metres up on the low tier (all styles since Dec 16; their
## shutters kept, without their plank joins) (set on the main thread,
## read by the workers): the frame's face painted flat on the wall, no reveals, edges or glazing
## bars. About forty triangles a window were the most of a street view's on the owner's low-end
## phone (Abu Dhabi: 10.5 million in its windows, the ones near drawn in full, Dec 14); up there,
## from the street, their depth is a few pixels. Medium and up keep them all. (From the second storey
## since part 16: from 15 m it was; the street's own shop floor keeps its full frames.)
var _plain_high := false
## Whether each square being made (_facade_doing) is plain from the ground up (PLAIN_OUTSIDE).
var _facade_plain: Array[bool] = []
const PLAIN_FROM := 7.0
## The windows are made only where they can be seen: in the squares (_facade_jobs) within the view of
## someone in the fighting area, the tier's view distance and FACADE_SPARE metres past its edges. All
## of a big district's were made and kept whatever the view (Cairo: 25 million vertices, 860 MB, and a
## peak of 2.2 GB while loading, Dec 24), though a phone on Low never draws one past 260 m. The rest
## stay as jobs, made in the background if the view is ever set farther (set_view).
const FACADE_SPARE := 60.0
## In a match with no plane a square is drawn while its middle is within the windows' reach of the eye
## (the renderer's own measure: _facade_reach), so one whose middle is farther than that from the
## fighting area's edge is never drawn at all. A mesh's middle is its windows', up to this far from
## its square's (m). (Cairo on Low: 71 squares of 100 made, 2.5 of its 10 million vertices less.)
const SQUARE_SPARE := 25.0
## The low tier's squares this far outside the fighting area (m) have every window as PLAIN_FROM's,
## and their bays, awnings and air conditioners without their small parts: nobody comes nearer.
const PLAIN_OUTSIDE := 24.0
## How far past the fighting area they are made or being made (INF: everywhere).
var _facade_within := 0.0
## Whether the view's distance was set since (set_view), and so what detail_distance says counts.
var _view_set := false
## Made everywhere at once (tools that show or export the whole district).
var facades_everywhere := false
## Chunks made and not yet added (worker threads fill it; the main thread empties it as it goes, so
## a district's meshes are never all held twice).
var _facade_ready: Array = []
var _facade_lock := Mutex.new()
## The near-only work of the chunks made so far, by its square: [mesh arrays, ...] (HijaziStyle).
var work_parts := {}


## The keys of the squares of `jobs` within `reach` metres of the rectangle `area` (squares of `side`).
static func facade_keys_within(jobs: Dictionary, area: Rect2, reach: float, side: float) -> Array:
	if reach == INF:
		return jobs.keys()
	var near := area.grow(reach)
	return jobs.keys().filter(func(key: String) -> bool:
		var at := key.split("_")
		return near.intersects(Rect2(int(at[0]) * side, int(at[1]) * side, side, side)))


## Of the squares `keys`, those whose middle is within `reach` metres of the rectangle `area`.
static func facade_keys_drawn(keys: Array, area: Rect2, reach: float, side: float) -> Array:
	return keys.filter(func(key: String) -> bool:
		var at := key.split("_")
		return square_off(Vector2(int(at[0]) + 0.5, int(at[1]) + 0.5) * side, area) <= reach)


## How far `p` is outside `area` (0 inside it).
static func square_off(p: Vector2, area: Rect2) -> float:
	return p.distance_to(p.clamp(area.position, area.end))


## Whether anyone flies over it (a combat operation's plane and drop); the range says not in the
## other matches, before build.
var seen_from_air := true


## How far past the fighting area windows can be seen with the view set to `d` metres (0: as far as
## there is). In a match with no plane every eye is a street's or a roof's, and the old towns'
## windows end nearer for those (_facade_reach).
func _facades_seen(d: float) -> float:
	if d <= 0.0 or facades_everywhere:
		return INF
	if not seen_from_air and String(data.get("style", "")) in NEAR_FACADE_STYLES:
		return _street_reach(d) + FACADE_SPARE
	return d + FACADE_SPARE


## More of the windows, for a view of `d` metres from the fighting area.
func _more_facades(d: float) -> void:
	var reach := _facades_seen(d)
	# (_facade_within 0: still building, _start_facades makes the first of them.)
	if _facade_within == 0.0 or reach <= _facade_within or facades_pending or _facade_task >= 0 or _facade_jobs.is_empty() or server_only:
		return
	_facade_within = reach
	_queue_facades()
	_run_facades()


func _queue_facades() -> void:
	var side := DamasceneStyle.FACADE_CHUNK if String(data.get("style", "")) == "damascene" else CHUNK
	var area := Rect2(_play_centre - play_half(), play_half() * 2.0)
	_facade_keys = facade_keys_within(_facade_jobs, area, _facade_within, side)
	if _facade_within < INF and not seen_from_air and String(data.get("style", "")) in NEAR_FACADE_STYLES:
		_facade_keys = facade_keys_drawn(_facade_keys, area, _facade_within - FACADE_SPARE + SQUARE_SPARE, side)
	_facade_doing.clear()
	_facade_plain.clear()
	for key: String in _facade_keys:
		var corner := key.split("_")
		var square := Rect2(int(corner[0]) * side, int(corner[1]) * side, side, side)
		_facade_plain.append(_plain_high and _facade_within < INF and not seen_from_air and not area.grow(PLAIN_OUTSIDE).intersects(square))
		_facade_doing.append(_facade_jobs[key])
		_facade_jobs.erase(key)


func _run_facades() -> void:
	if _facade_keys.is_empty():
		return
	_facade_task = WorkerThreadPool.add_group_task(_facades_for, _facade_keys.size(), -1, true, "facades")


func _start_facades() -> void:
	_near(Vector2.ZERO)
	_openings_material()
	_lit_material()
	if OwnFronts.ready():
		OwnFronts.material()
	# (Read before the workers ask for them.)
	if OwnWares.ready():
		OwnWares.warm()
	if String(data.get("style", "")) == "baghdadi":
		BaghdadiStyle.warm(self)
	_plain_high = _gfx_level() == 0
	_pipes = HousePaint.OWN and String(data.get("style", "")) in ["cairene", "damascene", "baghdadi"]
	var settings: Node = get_tree().root.get_node_or_null("Settings") if is_inside_tree() else null
	# (Built with no game round it, a test's or a tool's district is whole.)
	_facade_within = _facades_seen(float(Quality.tier(_gfx_level())["far"])) if settings and has_skyline() else INF
	_queue_facades()
	facades_pending = true
	_run_facades()


## How many of the facades' chunks are made (0..1), while they are being made.
func facades_progress() -> float:
	if _facade_task < 0 or _facade_keys.is_empty():
		return 1.0 if not facades_pending else 0.0
	return float(WorkerThreadPool.get_group_processed_element_count(_facade_task)) / _facade_keys.size()


## Worker thread: one chunk's facades, as mesh arrays (no scene or renderer calls here).
func _facades_for(i: int) -> void:
	var sw := SurfaceTool.new()
	sw.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lit := SurfaceTool.new()
	lit.begin(Mesh.PRIMITIVE_TRIANGLES)
	# The glass on a mesh of its own, with UVs across each pane (the shader's curtain): the rest has
	# none (a mesh's vertices have them all or none; on all of a district's facades they were 100 MB
	# more of vertices in Cairo).
	var glass := SurfaceTool.new()
	glass.begin(Mesh.PRIMITIVE_TRIANGLES)
	# (Its doors, railings and what hangs there, on their own sheet: OwnFronts.)
	var fronts := SurfaceTool.new()
	fronts.begin(Mesh.PRIMITIVE_TRIANGLES)
	sw.set_meta("fronts", fronts)
	if _facade_plain[i]:
		sw.set_meta("plain", true)
	# (Tripoli's and Algiers' open shops and their goods: MaghrebiStyle.shopfront.)
	var wares: OwnWares.Batch = OwnWares.Batch.new() if String(data.get("style", "")) == "maghrebi" and OwnWares.ready() else null
	if wares:
		sw.set_meta("wares", wares)
	var any_lit := false
	# (Jeddah's rawasheen's work and frames, near only, in meshes of their own: HijaziStyle.work_tool.)
	var work := {}
	if String(data.get("style", "")) == "hijazi":
		sw.set_meta("work", work)
	for tool: SurfaceTool in [sw, lit, glass, fronts]:
		tool.set_custom_format(0, SurfaceTool.CUSTOM_R_FLOAT)
	for job: Array in _facade_doing[i]:
		var fall_tag := Color(float(int(job[9]) + 1) if job.size() > 9 else 0.0, 0.0, 0.0, 0.0)
		for tool: SurfaceTool in [sw, lit, glass, fronts]:
			tool.set_custom(0, fall_tag)
			# (For what a style draws apart from it for this building, HijaziStyle.work_tool.)
			tool.set_meta("fall_tag", fall_tag)
		if job[7]:
			_facade(sw, job[0], job[1], job[2], job[3], job[4], job[5], job[6], lit, glass)
		if not (job[8] as Array).is_empty():
			_tower_slots(sw, job[8])
	var made := [_facade_arrays(sw), _facade_arrays(lit), _facade_arrays(glass), _facade_arrays(fronts, false)]
	if wares and not wares.empty():
		made.append(wares.made().slice(0, 2))
	var near_work := HijaziStyle.work_arrays(work) if not work.is_empty() else {}
	_facade_lock.lock()
	_facade_ready.append(made)
	for key: Vector2i in near_work:
		if not work_parts.has(key):
			work_parts[key] = []
		(work_parts[key] as Array).append(near_work[key])
	_facade_lock.unlock()


## Occlusion culling (the project's rendering/occlusion_culling): the solid buildings' walls, a
## little inside them, as occluders, so what a street's houses hide is not drawn at all. Down a
## long street most of a district is behind the houses on either side: Al-Batha's views drew
## 456-516 batches, most of them chunks of ground, walls, windows and parked cars that could not
## be seen (Dec 13). Only the shut buildings (none a player can walk into: from inside an open
## house its own walls would hide the street through its door) and only 4 m high or more. One
## occluder a CHUNK square; the renderer tests each object's box against them on the CPU.
const OCCLUDE_FROM := 4.0
const OCCLUDE_IN := 0.3
var _occ_verts := {}
var _occ_idx := {}
func _occluder_walls(poly: PackedVector2Array, h: float) -> void:
	if h < OCCLUDE_FROM or poly.size() < 3:
		return
	var inner := Geometry2D.offset_polygon(poly, -OCCLUDE_IN)
	if inner.is_empty() or (inner[0] as PackedVector2Array).size() < 3:
		return
	var ring: PackedVector2Array = inner[0]
	var c := _centroid(ring)
	var key := Vector2i(floori(c.x / CHUNK), floori(c.y / CHUNK))
	var verts: PackedVector3Array = _occ_verts.get(key, PackedVector3Array())
	var idx: PackedInt32Array = _occ_idx.get(key, PackedInt32Array())
	var top := h - OCCLUDE_IN
	var n := ring.size()
	var base := verts.size()
	for p: Vector2 in ring:
		verts.append(Vector3(p.x, 0.0, p.y))
		verts.append(Vector3(p.x, top, p.y))
	for i in n:
		var j := (i + 1) % n
		var a0 := base + i * 2
		var b0 := base + j * 2
		idx.append_array([a0, b0, b0 + 1, a0, b0 + 1, a0 + 1])
	# (And the roof, from the air: what a flat roof hides below it is nothing, but from the plane a
	# block of roofs hides the streets' far side.)
	var tri := Geometry2D.triangulate_polygon(ring)
	if not tri.is_empty():
		var rb := verts.size()
		for p: Vector2 in ring:
			verts.append(Vector3(p.x, top, p.y))
		for t in tri:
			idx.append(rb + t)
	_occ_verts[key] = verts
	_occ_idx[key] = idx


## An open house's walls as an occluder too (Baghdad, Dec 14): from inside a room the whole
## city was drawn through its four walls (150-180 batches, 0.55-0.73 M triangles a view), and the
## streets lined with open houses had nothing to hide what stood behind them. Its outer walls, 2 cm
## out from their faces (none of the room's own furniture behind it), the doorway left open, up to
## the ground floor's ceiling only when there is a floor above (whose windows look out).
const OCCLUDE_OUT := 0.02
func _occluder_open(poly: PackedVector2Array, top: float, door: int) -> void:
	if top < 2.6 or poly.size() < 3:
		return
	var c := _centroid(poly)
	var key := Vector2i(floori(c.x / CHUNK), floori(c.y / CHUNK))
	var verts: PackedVector3Array = _occ_verts.get(key, PackedVector3Array())
	var idx: PackedInt32Array = _occ_idx.get(key, PackedInt32Array())
	var n := poly.size()
	for i in n:
		var a := poly[i]
		var b := poly[(i + 1) % n]
		var dir := (b - a).normalized()
		var out := Vector2(dir.y, -dir.x)
		if Geometry2D.is_point_in_polygon((a + b) * 0.5 + out * 0.05, poly):
			out = -out
		var pieces: Array = [[a, b, 0.0, top]]
		if i == door:
			var mid := (a + b) * 0.5
			pieces = [[a, mid - dir * 0.6, 0.0, top], [mid + dir * 0.6, b, 0.0, top], [mid - dir * 0.6, mid + dir * 0.6, 2.3, top]]
		for pc: Array in pieces:
			var p: Vector2 = (pc[0] as Vector2) + out * OCCLUDE_OUT
			var q: Vector2 = (pc[1] as Vector2) + out * OCCLUDE_OUT
			if p.distance_to(q) < 0.2 or float(pc[3]) - float(pc[2]) < 0.2:
				continue
			var base := verts.size()
			verts.append(Vector3(p.x, pc[2], p.y))
			verts.append(Vector3(q.x, pc[2], q.y))
			verts.append(Vector3(q.x, pc[3], q.y))
			verts.append(Vector3(p.x, pc[3], p.y))
			idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
	_occ_verts[key] = verts
	_occ_idx[key] = idx


func _make_occluders() -> void:
	for key: Vector2i in _occ_verts:
		var occ := ArrayOccluder3D.new()
		occ.set_arrays(_occ_verts[key], _occ_idx[key])
		var oi := OccluderInstance3D.new()
		oi.name = "Occluder_%d_%d" % [key.x, key.y]
		oi.occluder = occ
		add_child(oi)
	occluders_made = _occ_verts.size()
	_occ_verts.clear()
	_occ_idx.clear()
var occluders_made := 0


## The ground darkened along the foot of every wall (the shade a wall gives the street by it: the
## phone's renderer has no ambient occlusion, and the buildings stood on the paving as if pasted;
## graphics 4/10, the owner, Dec 13). The buildings' outlines are drawn into a CONTACT_PX-metre
## grey map over the district, its mipmaps blur them, and the ground shader (ground.gdshader,
## global `contact_map`, `contact_rect`) darkens by it. No draw call of its own.
const CONTACT_PX := 1.0
const CONTACT_MAX := 4096
var _contact_polys: Array[PackedVector2Array] = []
var contact_map_size := Vector2i.ZERO
func make_contact_map() -> void:
	if _contact_polys.is_empty():
		RenderingServer.global_shader_parameter_set("contact_rect", Vector4.ZERO)
		return
	var lo := Vector2(INF, INF)
	var hi := -lo
	for poly in _contact_polys:
		for v in poly:
			lo = lo.min(v)
			hi = hi.max(v)
	lo -= Vector2(16, 16)
	hi += Vector2(16, 16)
	var px := maxf(CONTACT_PX, maxf(hi.x - lo.x, hi.y - lo.y) / CONTACT_MAX)
	var w := mini(ceili((hi.x - lo.x) / px), CONTACT_MAX)
	var h := mini(ceili((hi.y - lo.y) / px), CONTACT_MAX)
	var bytes := PackedByteArray()
	bytes.resize(w * h)
	for poly in _contact_polys:
		var n := poly.size()
		for i in n:
			var a := (poly[i] - lo) / px
			var b := (poly[(i + 1) % n] - lo) / px
			var steps := maxi(1, ceili(a.distance_to(b) * 2.0))
			for k in steps + 1:
				var q := a.lerp(b, float(k) / steps)
				var x := int(q.x)
				var y := int(q.y)
				if x >= 0 and y >= 0 and x < w and y < h:
					bytes[y * w + x] = 255
	_contact_polys.clear()
	var img := Image.create_from_data(w, h, false, Image.FORMAT_L8, bytes)
	img.generate_mipmaps()
	RenderingServer.global_shader_parameter_set("contact_map", ImageTexture.create_from_image(img))
	RenderingServer.global_shader_parameter_set("contact_rect", Vector4(lo.x, lo.y, 1.0 / (w * px), 1.0 / (h * px)))
	contact_map_size = Vector2i(w, h)
	print("[city] contact map %dx%d at %.1f m/px" % [w, h, px])


## The facades' levels of detail made (tools/facade_size_probe.gd): meshes with them, levels, their
## index bytes, and the triangles were every mesh drawn at its coarsest.
var facade_lod_stats := {}
func _note_lods(arrays: Array, lods: Dictionary) -> void:
	var n := (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() if arrays[Mesh.ARRAY_INDEX] != null else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var wide := (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() > 65535
	var coarsest := n
	for size: float in lods:
		var idx: PackedInt32Array = lods[size]
		coarsest = mini(coarsest, idx.size())
		facade_lod_stats["lod_bytes"] = int(facade_lod_stats.get("lod_bytes", 0)) + idx.size() * (4 if wide else 2)
	facade_lod_stats["levels"] = int(facade_lod_stats.get("levels", 0)) + lods.size()
	facade_lod_stats["meshes"] = int(facade_lod_stats.get("meshes", 0)) + (1 if not lods.is_empty() else 0)
	facade_lod_stats["coarsest"] = int(facade_lod_stats.get("coarsest", 0)) + coarsest / 3


## A chunk's facade mesh (worker thread): its arrays, indexed (its quads were two triangles of three
## vertices each, every corner twice over: 13.6 million vertices of facades in Cairo), and its
## levels of detail ({screen size: indices}, Godot's mesh simplifier, as an imported model's): at
## the Highest tier the district's windows, frames, reveals, shutters and bays were drawn in full
## to 700 m, thirty to forty triangles a window where it is less than a pixel. The renderer picks
## the level by the tier's mesh_lod_threshold (Quality: 1 pixel at the Highest).
## [arrays, lods]; empty arrays for an empty mesh.
const FACADE_LOD_FROM := 512
func _facade_arrays(st: SurfaceTool, levels := true) -> Array:
	var arrays := st.commit_to_arrays()
	# (Nothing in it, e.g. a chunk with no window lit: indexing an empty tool is an error.)
	if arrays.size() <= Mesh.ARRAY_VERTEX or arrays[Mesh.ARRAY_VERTEX] == null or (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty():
		return [arrays, {}]
	var indexed := SurfaceTool.new()
	indexed.create_from_arrays(arrays)
	indexed.index()
	arrays = indexed.commit_to_arrays()
	if not levels or arrays.size() <= Mesh.ARRAY_INDEX or arrays[Mesh.ARRAY_INDEX] == null or (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() < FACADE_LOD_FROM * 3:
		return [arrays, {}]
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, null, "", FALL_FORMAT if _has_fall_tags(arrays) else 0)
	# (Faces more than 25 degrees apart keep their own normals: the frames' and reveals' edges
	# stay sharp.)
	im.generate_lods(25.0, 60.0, [])
	var lods := {}
	for l in im.get_surface_lod_count(0):
		var idx := im.get_surface_lod_indices(0, l)
		# (The simplifier can take a small mesh down to nothing: a level must have triangles.)
		if idx.size() >= 3:
			lods[im.get_surface_lod_size(0, l)] = idx
	# (The simplifier may split vertices by their normals: its arrays, which its levels index.)
	return [im.get_surface_arrays(0), lods]


func _process(_dt: float) -> void:
	var frame_t0 := Time.get_ticks_usec()
	if not _falling.is_empty():
		_falls_step(_dt)
	_far_flat_by_height()
	if _paint_task >= 0 and WorkerThreadPool.is_task_completed(_paint_task):
		_night_painted()
	_process_timed(_dt)
	FrameCost.add("city", frame_t0)


func _process_timed(_dt: float) -> void:
	if _facade_task < 0:
		if facades_pending and _facade_keys.is_empty():
			facades_pending = false
			facades_done.emit()
		return
	var last := WorkerThreadPool.is_group_task_completed(_facade_task)
	_facade_lock.lock()
	var ready := _facade_ready
	_facade_ready = []
	_facade_lock.unlock()
	_add_facades(ready)
	if not last:
		return
	WorkerThreadPool.wait_for_group_task_completion(_facade_task)
	_facade_task = -1
	_facade_doing.clear()
	_facade_keys.clear()
	if facades_pending:
		facades_pending = false
		facades_done.emit()
		# (The view set farther while they were being made.)
		if _view_set:
			_more_facades(detail_distance)
		return
	# (More of them, made during the match: what the styles do once theirs are drawn.)
	match String(data.get("style", "")):
		"hijazi":
			HijaziStyle._roshan_meshes(self)
		"damascene":
			DamasceneStyle.near_facade_shadows(self)


## Chunks' windows made on the worker threads, put in the scene.
func _add_facades(chunks: Array) -> void:
	for made: Array in chunks:
		for k in made.size():
			var arrays: Array = made[k][0]
			# (A chunk with nothing lit gives back empty arrays.)
			if arrays.size() <= Mesh.ARRAY_VERTEX or not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array or (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty():
				continue
			var mesh := ArrayMesh.new()
			var lods: Dictionary = made[k][1]
			# (The frames, doors and shutters packed: 16-bit positions, under 2 mm over a square's
			# 100 m, and normals; 20 bytes a vertex for 28, less for a phone's chip to fetch too. Not
			# the glass: its UVs' whole part is the window's number, which rounding would change.)
			var packed: int = Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES if k == 0 else 0
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods, (FALL_FORMAT if _has_fall_tags(arrays) else 0) | packed)
			_note_lods(arrays, lods)
			mesh.surface_set_material(0, _lit_material() if k == 1 else OwnFronts.material() if k == 3 else OwnWares.material(OwnWares.low()) if k == 4 else _openings_material())
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			# The glass and the lit windows' glow lie flat on the walls, 3 to 5 cm out: their
			# shadows cannot be seen, and every shadow cascade drew them again.
			# (On low graphics the frames and shutters too: set into the walls, their shadows are a
			# few centimetres and every cascade drew the whole chunk again.)
			# (Bur Dubai's and Deira's too: their frames and shutters set in coral and lime walls cast
			# 240 thousand shadow triangles in a Deira lane on medium, for shadows of a few centimetres.)
			if k >= 1 or _gfx_level() == 0 or String(data.get("style", "")) == "gulf":
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			_facade_nodes.append(mi)
			if k >= 3:
				# (Its own reach, and its shadow only on the two better levels.)
				var level := _gfx_level()
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if level >= 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.visibility_range_end = minf(OwnFronts.SEEN[level], _facade_reach(detail_distance) if detail_distance > 0.0 else INF)
				continue
			# (Bur Dubai's, Deira's, Riyadh's, Baghdad's and the Levant's windows end nearer: _facade_reach.
			# And Tripoli's and Algiers': their shutters, balcony rails and grilles were the most
			# triangles of every street view on the low tier, 110-300 thousand, Dec 13. Cairo's,
			# downtown's and Khartoum's too: up to a million in a downtown street view.)
			if String(data.get("style", "")) in NEAR_FACADE_STYLES:
				_near_facades.append(mi)
				mi.visibility_range_end = _facade_reach(detail_distance)
				continue
			_detail_nodes.append(mi)
			if detail_distance > 0.0:
				mi.visibility_range_end = _detail_end(detail_distance)


func _exit_tree() -> void:
	if _night_props:
		_night_props.put_back()
		_night_props = null
	if _paint_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_paint_task)
		_paint_task = -1
	# (The menus' scenes and the desert have no lamps of a city that is gone.)
	if night_map:
		NightLight.show(null, Vector4.ZERO, false)
	if _fall_tex != null:
		RenderingServer.global_shader_parameter_set("collapse_on", 0.0)
	if contact_map_size != Vector2i.ZERO:
		RenderingServer.global_shader_parameter_set("contact_rect", Vector4.ZERO)
	if _facade_task >= 0:
		WorkerThreadPool.wait_for_group_task_completion(_facade_task)
		_facade_task = -1


## The district's real name, e.g. "الرياض — الديرة".
func title(arabic: bool) -> String:
	if arabic:
		return "%s — %s" % [data.get("city_ar", ""), data.get("district_ar", "")]
	return "%s — %s" % [data.get("city", ""), data.get("district", "")]


func spawn_point(i: int) -> Vector3:
	return waypoints[i % waypoints.size()] if not waypoints.is_empty() else Vector3(0, 0.1, 0)


## The fighting area's middle: of candidate squares every 20 m (kept inside the district), the
## one holding the most street corners and buildings (a square on an open plaza or a park makes
## a poor fight and an unconnected street graph), with a bonus for holding a fort.
## The fighting area's middle where the district names one ("focus": the heart of it, as Baghdad's
## Al-Mutanabbi Street and Al-Qishla), kept far enough in for the whole square to lie inside.
func _focus_square() -> Vector2:
	var p := play_half()
	var f: Array = data["focus"]
	return Vector2(clampf(float(f[0]), -_half.x + p.x, _half.x - p.x), clampf(float(f[1]), -_half.y + p.y, _half.y - p.y))


func _densest_square() -> Vector2:
	var p := play_half()
	var points := PackedVector2Array()
	for st: Dictionary in data["streets"]:
		for q: Array in st["pts"]:
			points.append(Vector2(q[0], q[1]))
	for b: Dictionary in data["buildings"]:
		points.append(_centroid(_poly(b["poly"])))
	var forts := PackedVector2Array()
	for b: Dictionary in data["buildings"]:
		if String(b["kind"]) == "fort":
			forts.append(_centroid(_poly(b["poly"])))
	# Points counted once into 20 m cells; a candidate square adds up its cells (going through
	# every point for every candidate took seconds in Cairo).
	var cells := {}
	for q in points:
		var key := Vector2i(floori(q.x / 20.0), floori(q.y / 20.0))
		cells[key] = int(cells.get(key, 0)) + 1
	var cands: Array = []
	var top := 1
	var x := -_half.x + p.x
	while x <= _half.x - p.x + 0.01:
		var z := -_half.y + p.y
		while z <= _half.y - p.y + 0.01:
			var n := 0
			for gx in range(floori((x - p.x) / 20.0), floori((x + p.x) / 20.0)):
				for gz in range(floori((z - p.y) / 20.0), floori((z + p.y) / 20.0)):
					n += int(cells.get(Vector2i(gx, gz), 0))
			var has_fort := false
			for f in forts:
				has_fort = has_fort or (absf(f.x - x) < p.x * 0.7 and absf(f.y - z) < p.y * 0.7)
			cands.append([Vector2(x, z), n, has_fort])
			top = maxi(top, n)
			z += 20.0
		x += 20.0
	# The landmark counts: a square holding a fort well inside it gets half the busiest square's
	# score on top (Riyadh's fight then takes in Al Masmak, not only the densest lanes).
	var best := Vector2.ZERO
	var best_score := -1.0
	for c: Array in cands:
		var score: float = float(c[1]) + (0.5 * top if c[2] else 0.0)
		if score > best_score:
			best_score = score
			best = c[0]
	return best


## Middle of the fighting area.
func play_centre() -> Vector2:
	return _play_centre


## Half the fighting area's sides (X and Z): area_half, or less in a smaller district.
func play_half() -> Vector2:
	return Vector2(minf(area_half, _half.x), minf(area_half, _half.y))


## A water's outline, or none when it is not one: the importer closes a river bank that runs out of the
## district with a straight line, and where that line is as long as the outline is wide (Deira's creek:
## 2.2 km across a district 1.1 km wide; Dubai's, Beirut's) it cuts the land in two and floods one half:
## the whole of Deira's fighting area was under it, swimmable. A sea's outline runs along the edge and
## is kept; a river's two banks closed by a short crossing (Baghdad's Tigris, 308 m of 1.8 km) are kept.
func _water_ring(w: Dictionary) -> PackedVector2Array:
	var poly := _poly(w["poly"])
	if poly.size() < 3 or w.get("sea", false):
		return poly
	var lo := poly[0]
	var hi := poly[0]
	for q in poly:
		lo = Vector2(minf(lo.x, q.x), minf(lo.y, q.y))
		hi = Vector2(maxf(hi.x, q.x), maxf(hi.y, q.y))
	var close := poly[0].distance_to(poly[poly.size() - 1])
	if close > 100.0 and close > 0.6 * lo.distance_to(hi) and not (_on_edge(poly[0]) and _on_edge(poly[poly.size() - 1])):
		return PackedVector2Array()
	return poly


func _index_water() -> void:
	for w: Dictionary in data["water"]:
		var poly := _water_ring(w)
		if poly.size() < 3:
			continue
		var low := poly[0]
		var high := poly[0]
		for q in poly:
			low = Vector2(minf(low.x, q.x), minf(low.y, q.y))
			high = Vector2(maxf(high.x, q.x), maxf(high.y, q.y))
		_deep_water.append([Rect2(low, high - low), poly])
		_index_wade(poly)


## Whether a point lies in water of the map (a bridge or not): nothing grows there.
func _in_water(p: Vector2) -> bool:
	for e: Array in _deep_water:
		if (e[0] as Rect2).has_point(p) and Geometry2D.is_point_in_polygon(p, e[1]):
			return true
	return false


## City water drawn over the ground: its base 4 cm up, the deep part WATER_RISE higher, in
## a smooth ramp WATER_RAMP metres wide from the bank (the swimmer lies on the bed, eye 0.42 m up: the surface at
## his chest, 2026-12-04). Presentation only: swimming is still decided by `in_deep_water`.
const WATER_BASE_Y := 0.04
const WATER_RISE := 0.26
const WATER_RAMP := 6.0
## The newest water's distance maps for its tessellation (see _shore_depth).
var _shore_cpu: Dictionary = {}
## The waters drawn raised: [Rect2 box, outline].
var _raised_water: Array = []


static func _ring_box(ring: PackedVector2Array) -> Rect2:
	var low := ring[0]
	var high := ring[0]
	for q in ring:
		low = Vector2(minf(low.x, q.x), minf(low.y, q.y))
		high = Vector2(maxf(high.x, q.x), maxf(high.y, q.y))
	return Rect2(low, high - low)


## The height of a raised water's surface `d` metres from the bank.
static func water_level_at(d: float) -> float:
	return WATER_BASE_Y + WATER_RISE * smoothstep(0.0, WATER_RAMP, d)


## The drawn surface's height at (x, z); -INF where no raised water is drawn.
func water_surface_at(x: float, z: float) -> float:
	var here := Vector2(x, z)
	for e: Array in _raised_water:
		var ring: PackedVector2Array = e[1]
		if not (e[0] as Rect2).has_point(here) or not Geometry2D.is_point_in_polygon(here, ring):
			continue
		var d := 1.0e9
		for i in ring.size():
			var a := ring[i]
			var b := ring[(i + 1) % ring.size()]
			if _on_edge(a) and _on_edge(b):
				continue
			d = minf(d, Geometry2D.get_closest_point_to_segment(here, a, b).distance_to(here))
		for seg: Array in e[2]:
			d = minf(d, maxf(Geometry2D.get_closest_point_to_segment(here, seg[0], seg[1]).distance_to(here) - float(seg[2]), 0.0))
		return water_level_at(d)
	return -INF


## How far from the bank the shallows reach (m): one wades there (PROJECT_NOTES.md "Surfaces": shallow
## water 0.70 / 1.30), the bed well under the 1.2 m that makes one swim. Beyond it is deep water.
const WADE_BAND := 2.0
## The cells (1 m, by Vector2i) within WADE_BAND of a bank, either side of it: whether one lies
## inside the water is asked when a point is (in_wade_band).
var _wade_cells: Dictionary = {}


## Marks the cells within WADE_BAND of each of a water's banks (not its edges on the district's
## border, where the water goes on out of the map: no bank there).
func _index_wade(ring: PackedVector2Array) -> void:
	var reach := WADE_BAND + 0.7
	for i in ring.size():
		var a := ring[i]
		var b := ring[(i + 1) % ring.size()]
		if _on_edge(a) and _on_edge(b):
			continue
		var x0 := floori(minf(a.x, b.x) - reach)
		var x1 := floori(maxf(a.x, b.x) + reach)
		var y0 := floori(minf(a.y, b.y) - reach)
		var y1 := floori(maxf(a.y, b.y) + reach)
		for cx in range(x0, x1 + 1):
			for cy in range(y0, y1 + 1):
				var c := Vector2(cx + 0.5, cy + 0.5)
				if Geometry2D.get_closest_point_to_segment(c, a, b).distance_to(c) <= WADE_BAND:
					_wade_cells[Vector2i(cx, cy)] = true


## Whether (x, z) is in the shallows: inside a water, within WADE_BAND of a bank, and not on a
## street (a bridge). One wades there; swimming starts past it (in_deep_water).
func in_wade_band(x: float, z: float) -> bool:
	return not _wade_cells.is_empty() and _wade_cells.has(Vector2i(floori(x), floori(z))) and _in_water(Vector2(x, z)) and not _on_street(Vector2(x, z))


## Whether (x, z) is in deep water (a street crossing it is a bridge): swimming. The shallows
## along the bank (in_wade_band) are waded, not swum.
func in_deep_water(x: float, z: float) -> bool:
	var here := Vector2(x, z)
	for e: Array in _deep_water:
		if (e[0] as Rect2).has_point(here) and Geometry2D.is_point_in_polygon(here, e[1]) and not _on_street(here):
			return not _wade_cells.has(Vector2i(floori(x), floori(z)))
	return false


## Where someone standing at `at` in deep water comes ashore (the bank nearest them, BANK_OUT
## metres up it); Vector3.INF when they are not in it. A street crossing the water is a bridge.
func ashore(at: Vector3) -> Vector3:
	var here := Vector2(at.x, at.z)
	for e: Array in _deep_water:
		var ring: PackedVector2Array = e[1]
		if not (e[0] as Rect2).has_point(here) or not Geometry2D.is_point_in_polygon(here, ring) or _on_street(here):
			continue
		var bank := ring[0]
		for i in ring.size():
			var q := Geometry2D.get_closest_point_to_segment(here, ring[i], ring[(i + 1) % ring.size()])
			if q.distance_to(here) < bank.distance_to(here):
				bank = q
		var out := bank + (bank - here).normalized() * BANK_OUT
		return Vector3(out.x, 0.1, out.y)
	return Vector3.INF


## Where bots go on patrol: the street points and the places inside the open houses.
func bot_patrol() -> PackedVector3Array:
	if _patrol.is_empty():
		_patrol = waypoints.duplicate()
		for hs: Dictionary in house_spots:
			_patrol.append(hs["to"])
	return _patrol


## Where crowds are heard: the street points nearest four spots round the fighting area's middle.
func crowd_spots() -> Array:
	var out: Array = []
	for off: Vector2 in [Vector2(-50, -50), Vector2(50, -50), Vector2(50, 50), Vector2(-50, 50)]:
		var want := _play_centre + off
		var best := Vector3.INF
		for w in waypoints:
			if best == Vector3.INF or Vector2(w.x, w.z).distance_to(want) < Vector2(best.x, best.z).distance_to(want):
				best = w
		if best != Vector3.INF:
			out.append(best + Vector3(0, 1.5, 0))
	return out


## How loud the city's distant traffic is (dB): Cairo loudest, old Damascus quietest.
func traffic_db() -> float:
	return {"cairo": -6.0, "riyadh": -10.0, "jeddah": -9.0, "abudhabi": -10.0, "dubai": -13.0, "damascus": -18.0}.get(city, -12.0) as float


## The height of the highest surface over each pixel of a `side` x `side` image whose north-west
## corner is `corner` with `px`-metre pixels (row by row, 0 for open ground): every footprint at its
## height and the city walls, from the map's data, not by rays. Safe on a worker thread (it only
## reads the data): the minimap builds its image off the main thread with it.
func minimap_heights(corner: Vector2, px: float, side: int) -> PackedFloat32Array:
	var hs := PackedFloat32Array()
	hs.resize(side * side)
	hs.fill(0.0)
	var shapes: Array = _fort_shapes.duplicate()
	var fort_centres := PackedVector2Array()
	for f in walled_forts:
		fort_centres.append(_centroid(f))
	for b: Dictionary in data["buildings"]:
		var bp := _poly(b["poly"])
		# A walled fort is drawn from its parts (its courtyard open).
		if String(b["kind"]) == "fort" and not fort_centres.is_empty():
			var bc := _centroid(bp)
			var is_fort := false
			for fc in fort_centres:
				is_fort = is_fort or fc.distance_to(bc) < 0.5
			if is_fort:
				continue
		shapes.append([bp, float(b["height"])])
	for w: Dictionary in data.get("walls", []):
		var pts: Array = w["pts"]
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b2 := Vector2(pts[i + 1][0], pts[i + 1][1])
			if a.distance_to(b2) < 0.2:
				continue
			var side_v := (b2 - a).normalized().orthogonal() * 1.0
			shapes.append([PackedVector2Array([a - side_v, b2 - side_v, b2 + side_v, a + side_v]), float(w["height"])])
	for sh: Array in shapes:
		var poly: PackedVector2Array = sh[0]
		var h: float = sh[1]
		var lo := poly[0]
		var hi := poly[0]
		for q in poly:
			lo = lo.min(q)
			hi = hi.max(q)
		var x0 := maxi(floori((lo.x - corner.x) / px), 0)
		var x1 := mini(ceili((hi.x - corner.x) / px), side - 1)
		var y0 := maxi(floori((lo.y - corner.y) / px), 0)
		var y1 := mini(ceili((hi.y - corner.y) / px), side - 1)
		for y in range(y0, y1 + 1):
			var wz := corner.y + (y + 0.5) * px
			for x in range(x0, x1 + 1):
				var k := y * side + x
				if hs[k] >= h:
					continue
				if Geometry2D.is_point_in_polygon(Vector2(corner.x + (x + 0.5) * px, wz), poly):
					hs[k] = h
	return hs


## The square the minimap images: what a player can see on it from inside the fighting area (the
## area and the map's reach, 55 m, round it), not the whole district.
func minimap_area() -> Rect2:
	var half := area_half + 60.0
	return Rect2(_play_centre - Vector2(half, half), Vector2(half, half) * 2.0)


## The district's streets for the map: [points (PackedVector2Array, x east, z south), width in metres].
func minimap_roads() -> Array:
	var out: Array = []
	for st: Dictionary in data["streets"]:
		var pts := PackedVector2Array()
		for q: Array in st["pts"]:
			pts.append(Vector2(q[0], q[1]))
		if pts.size() >= 2:
			out.append([pts, float(st.get("width", 6.0))])
	return out


## True when `at` stands inside a mosque's footprint.
func in_no_combat(at: Vector3) -> bool:
	return _mosque_at(Vector2(at.x, at.z)) >= 0


## The index in no_combat of the mosque whose footprint `here` is in, -1 when none.
func _mosque_at(here: Vector2) -> int:
	var boxed := _no_combat_boxes.size() == no_combat.size()
	for k in no_combat.size():
		if boxed and not _no_combat_boxes[k].has_point(here):
			continue
		if Geometry2D.is_point_in_polygon(here, no_combat[k]):
			return k
	return -1


## Mosques are closed: no one goes in, nor up on them (the owner, Nov 22: "no one is allowed into
## these mosques"). Their walls are solid and have no gate, but the roof of the house next door is
## a jump away, and a parachute comes down anywhere: someone standing on a mosque (its roof, its
## dome, a great mosque's courtyard) is put down in the street outside its nearest wall, MOSQUE_OUT
## metres from it.
const MOSQUE_OUT := 1.2
var _no_combat_boxes: Array[Rect2] = []


## The points outside footprint `poly` where someone at `here` (inside it) would be put down,
## nearest first: off each wall's point nearest `here` along the wall's outward side, MOSQUE_OUT
## out and twice and three times that (a parked car or a lamp may stand by the wall). None inside
## the footprint nor nearer than MOSQUE_OUT to any of its walls (an L-shaped one's other arm, the
## wall round its inner corner).
static func mosque_exits(here: Vector2, poly: PackedVector2Array) -> PackedVector2Array:
	var found: Array = []
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		if a.distance_to(b) < 0.05:
			continue
		var dir := (b - a).normalized()
		var q := Geometry2D.get_closest_point_to_segment(here, a, b)
		var out := Vector2(dir.y, -dir.x)
		if Geometry2D.is_point_in_polygon(a.lerp(b, 0.5) + out * 0.05, poly):
			out = -out
		for k: float in [1.0, 2.0, 3.0]:
			var p := q + out * MOSQUE_OUT * k
			if not Geometry2D.is_point_in_polygon(p, poly) and _clearance(p, poly) > MOSQUE_OUT - 1e-4:
				found.append([here.distance_squared_to(p), p])
	found.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
	var exits := PackedVector2Array()
	for e: Array in found:
		exits.append(e[1])
	return exits


## How far `p` is from the nearest of footprint `poly`'s walls.
static func _clearance(p: Vector2, poly: PackedVector2Array) -> float:
	var best := INF
	for i in poly.size():
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % poly.size()])))
	return best


## Where someone standing at `at` on or in a mosque is put down (see MOSQUE_OUT): the nearest of
## its exits where a body fits (not in another building, a car, the water or another mosque) and
## inside the fighting area if `at` is, at the ground; failing all of them the nearest street point.
## Vector3.INF when `at` is not on a mosque.
func out_of_mosque(at: Vector3) -> Vector3:
	var here := Vector2(at.x, at.z)
	var k := _mosque_at(here)
	if k < 0:
		return Vector3.INF
	# (Kept inside the fighting area when found inside it; a parachute may come down outside.)
	var lim := play_half() - Vector2(1.0, 1.0)
	var inside := absf(here.x - _play_centre.x) <= lim.x and absf(here.y - _play_centre.y) <= lim.y
	for p in mosque_exits(here, no_combat[k]):
		var off := p - _play_centre
		if inside and (absf(off.x) > lim.x or absf(off.y) > lim.y):
			continue
		if _room_for_body(p) and _mosque_at(p) < 0 and ashore(Vector3(p.x, 0.0, p.y)) == Vector3.INF:
			return Vector3(p.x, 0.1, p.y)
	var best := Vector3.INF
	for w in waypoints:
		if _mosque_at(Vector2(w.x, w.z)) < 0 and (best == Vector3.INF or Vector2(w.x, w.z).distance_squared_to(here) < Vector2(best.x, best.z).distance_squared_to(here)):
			best = w
	return Vector3(best.x, 0.1, best.z) if best != Vector3.INF else Vector3.INF


# --- Materials ----------------------------------------------------------------

## The open ground's sets that are paving, not earth or sand: no grass grows across them, only in
## the joints along the foot of the walls (_grass_points).
const PAVED_GROUNDS := ["cobblestone_square", "concrete_wall_008"]
## The open cobbles' tint when the style gives none.
const COBBLE_TINT := Color(0.8, 0.77, 0.72)
## How far out from a wall weeds grow on paved ground (metres).
const PAVED_GRASS_WALL := 2.2
## The open ground is paving (set by _ground, before the grass is worked out).
var _paved_ground := false


## Walls, monuments and ground for the district's style.
func _style_materials() -> Dictionary:
	match String(data.get("style", "najdi")):
		"cairene":
			# (Downtown Cairo and Khartoum have their own: styles/cairene.gd.)
			var own := CaireneStyle.materials(self)
			if not own.is_empty():
				return own
			# (Its plaster fallen off in patches over red brick, as old Cairo's walls are.)
			return {"wall": MapKit.building("grey_plaster_03", 2.0, "1k", Color(0.95, 0.89, 0.8), "red_brick_plaster_patch_02", 0.0, 0.025, Color(0.74, 0.66, 0.62)),
				"stone": MapKit.building("large_sandstone_blocks_01", 1.6), "ground": "cobblestone_square"}
		"damascene":
			# (Each of Damascus, Amman and Beirut its own: scenes/maps/styles/damascene.gd.)
			return DamasceneStyle.materials(data)
		"gulf":
			# (Deira's and Bur Dubai's blocks painted a light cream: the darker tint read brown in the shade.)
			# (Painted: the bare plaster set tinted cream came out a dark mud brown in the sun, Dec 13;
			# each block's own paint is its vertex colour, GulfStyle.paint.)
			return {"wall": MapKit.building("grey_plaster_03", 2.0, "1k", Color(0.97, 0.93, 0.84), "", GulfStyle.PAINT_COAT),
				"stone": MapKit.building("large_sandstone_blocks_01", 1.6, "1k", Color(0.95, 0.9, 0.8)), "ground": "gravelly_sand"}
		# Historic Jeddah: white plaster fallen off in patches over the coral stone (manqabi)
		# under it, paved lanes.
		"hijazi":
			# (Its patches and roofs toned: HijaziStyle.walled.)
			return HijaziStyle.materials()
		# Old Baghdad: bare yellow brick (the red bricks' scan turned to the buff of its fired clay, 2026-11: it came out
		# teal and orange like camouflage, 2026-12-04; the sandstone's courses, tinted buff, read as fired clay).
		# (Its own yellow bricks since 2026-12-12: styles/baghdadi.gd.)
		"baghdadi":
			return BaghdadiStyle.materials()
		# Tripoli's old city: whitewash over the stone, renewed every year, paved lanes.
		"maghrebi":
			# (The smooth plaster, white: the rough white set is flaked with dark patches all over,
			# and on the owner's phone the "whitewashed" houses came out a dirty grey, Nov 16.)
			# (grey_plaster_03 under the lime, not beige_wall_002: the lime keeps the plaster's relief, and the beige
			# had none, a flat white from close up, 2026-12-04.)
			# (And the tint alone did not whiten it: the plaster's own colour is beige, brown in the
			# shade. Lime-washed in the shader, MapKit.building's `whitewash`.)
			# (Its roof terraces the style's light grey, not the walls' lime: from the plane they blew
			# out to pure white in the sun, the lead's sweep, 2026-12-13.)
			return {"wall": MaghrebiStyle.roofed(MapKit.building("grey_plaster_03", 2.0, "1k", Color.WHITE, "", 0.9)),
				"stone": MapKit.building("large_sandstone_blocks_01", 1.6, "1k", Color(0.97, 0.93, 0.85)), "ground": "cobblestone_square"}
		"gulf_modern":
			return {"wall": MapKit.building("concrete_wall_008", 3.0, "1k", Color(0.86, 0.92, 1.0), "", 0.0, 0.0, Color(0.88, 0.88, 0.88), 0.3, 0.45),
				"stone": MapKit.building("large_sandstone_blocks_01", 1.6), "ground": "concrete_wall_008"}
	# (perf_off "worn": the plain plaster, for measuring what the worn patches cost.)
	var settings: Node = get_tree().root.get_node_or_null("Settings") if is_inside_tree() else null
	var worn := "" if settings and "worn" in settings.perf_off else "clay_block_wall"
	# Old Riyadh's mud plaster (najdi_mud_plaster: generated with Gemini and made a tiling PBR set by
	# tools/assets/make_pbr_set.py, its brightness matched to the scanned clay_plaster it replaces;
	# docs/ASSETS.md). The straw and hand-smoothed swirls of a Najdi wall the scan did not have.
	return {"wall": MapKit.building("najdi_mud_plaster", 2.2, "2k", Color.WHITE, worn, 0.0, 0.0, Color(0.88, 0.88, 0.88), NAJDI_CHROMA, NAJDI_CHROMA_SUN),
		"stone": MapKit.building("large_sandstone_blocks_01", 1.6), "ground": "gravelly_sand"}


# --- Ground -------------------------------------------------------------------

func _ground() -> void:
	var body := StaticBody3D.new()
	body.set_meta("surface", 1)
	add_child(body)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(_half.x * 2.0 + 40.0, 2.0, _half.y * 2.0 + 40.0)
	shape.shape = box
	shape.position = Vector3(0, -1.0, 0)
	body.add_child(shape)
	if server_only:
		return
	var mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(_half.x * 2.0 + 40.0, _half.y * 2.0 + 40.0)
	mi.mesh = plane
	var mats := _style_materials()
	var ground := mats["ground"] as String
	_paved_ground = ground in PAVED_GROUNDS
	# (Its repeat broken up and stained here and there: MapKit.ground. Sand on paved ground. A
	# style may give its own tint and sand: "ground_tint", "ground_sand".)
	# (The open cobbles toned down and less sanded by default, as Old Cairo's were: in the sun
	# Damascus's squares and lanes read near white from the street, 2026-12-14.)
	var cobbles := ground == "cobblestone_square"
	mi.material_override = MapKit.ground(ground, 3.0, "2k" if ground == "gravelly_sand" else "1k",
		mats.get("ground_tint", COBBLE_TINT if cobbles else Color.WHITE),
		mats.get("ground_sand", 0.0 if ground == "gravelly_sand" else (0.18 if cobbles else 0.4)), 0.2)
	if ground == "gravelly_sand" and not mats.has("ground_tint"):
		mi.material_override = MapKit.desert()
	# (Baghdad's dusty paving: styles/baghdadi.gd.)
	if String(data.get("style", "")) == "baghdadi":
		mi.material_override = BaghdadiStyle.ground(ground)
	# (Jeddah's pale stone slabs, the lanes' own: styles/hijazi.gd.)
	if String(data.get("style", "")) == "hijazi":
		mi.material_override = HijaziStyle.paving()
	add_child(mi)
	# The ground round the district, out to the horizon (it floated in a void from the air): the
	# city's, dusty asphalt, where the city goes on round it (_skyline), else the desert.
	_sky_data = load_skyline(city)
	var round_ground := MapKit.ground("aerial_asphalt_01", 8.0, "1k", Color(0.94, 0.9, 0.84), 0.5, 0.3) if not _sky_data.is_empty() \
		else MapKit.desert("1k", 0.25)
	MapKit.apron(self, _half + Vector2(20.0, 20.0), func(_x: float, _z: float) -> float: return 0.0, round_ground,
		SKY_GROUND if not _sky_data.is_empty() else 3000.0)


# --- The city round the district -----------------------------------------------

## The rest of the real city round the district (data/maps/<city>_skyline.json, made by
## tools/maps/skyline.py from the owner's OpenStreetMap extracts): every district stood alone in a
## flat desert to the horizon (the owner's phone, Riyadh, Nov 17: a lane ending in sand), where the
## real city goes on for kilometres. Each of the file's squares (50 m) with buildings in OSM gets a
## block covering as much of it as they do (its middle a little off the square's), as high as they
## stand there on average; the tall buildings (30 m and more) within SKY_TALL_REACH of the middle
## stand on their own footprints at their own heights, OSM's names with them, and the highest of
## those further out to the data's 12 km are drawn pulled in to the view's reach (skyline_far.gdshader).
## Walls with rows of windows (one floor, SKY_FLOOR, by one bay, SKY_BAY), lit at night; flat roofs.
## Drawn only (no collision: past the fighting area's walls), with no shadows; the blocks in the
## scene's fog, the tall buildings in a haze thinning with height (skyline_haze.gdshaderinc); nothing
## within SKY_KEEP_OFF of the district's own buildings' bounds. Client only.
const SKY_KEEP_OFF := 12.0
const SKY_TALL_REACH := 2600.0
const SKY_MIN_BUILT := 0.08
const SKY_FLOOR := 3.4
const SKY_BAY := 4.0
const SKY_SLICES := 8
## How far the view goes in a district with the city round it (its camera's far plane, fit_view):
## past the furthest block (2.1 km from the middle, 2.7 km from a corner of the district) and the far
## towers pulled in to 3.35-3.55 km. The haze leaves 1.3% at 2.7 km. The graphics tier's own view
## distance (Quality.TIERS "far") is then how far the district's own buildings are drawn in full
## (set_view), their proxies (_proxies) beyond.
const SKY_SEEN := 3600.0
## The far towers drawn (past SKY_TALL_REACH): those standing at least SKY_FAR_ANGLE high (radians,
## their height over their distance from the middle), the SKY_FAR_MOST highest so.
const SKY_FAR_ANGLE := 0.012
const SKY_FAR_MOST := 300
## The ground round a district with the city round it reaches this far (MapKit.apron's outer).
const SKY_GROUND := 4200.0
## The blocks' wall colours are sRGB, as picked, made linear and dimmed by this (a painted wall's
## albedo, as the scanned textures': 0.17 to 0.49 for the district's walls).
const SKY_ALBEDO := 0.8
## A proxy stands this far inside its building's walls and under its roof, so while both are drawn
## (the 2 m before the swap) the real one hides it.
const PROXY_INSET := 0.25
## Old Riyadh's paving (riyadh_old_paving: worn limestone pavers, generated with Gemini and made a
## tiling PBR set by tools/assets/make_pbr_set.py, its brightness matched to cobblestone_square;
## docs/ASSETS.md); the other old cities keep the scanned cobbles.
## The old quarters' streets. Dec 14 (the owner's ambientCG, CC0): small setts laid in fans
## (PavingStones150) tried in Damascus at two sizes against these cobbles, the same draw calls and
## triangles, but no clear gain (washed out in the lanes, docs/TEST_REPORT.md): the cobbles kept, the
## fans kept to try. WOW_SPOT_PAVING=<set> lays another for a before/after look (tools/spot_shots.gd).
const OLD_PAVING := "cobblestone_square"


func paving_set() -> String:
	var forced := OS.get_environment("WOW_SPOT_PAVING")
	if forced != "" and PAVING_SCALE.has(forced):
		return forced
	var style := String(data.get("style", "najdi"))
	if style == "najdi":
		# Medium and up: real interlocking concrete pavers (ambientCG PavingStones071, CC0), as on
		# Riyadh's sidewalks; Low keeps the one generated set (Batha, Dec 17).
		return "PavingStones071" if _gfx_level() >= Quality.MEDIUM else "riyadh_old_paving"
	return OLD_PAVING if style in OLD_STYLES else "cobblestone_square"


## How much larger a paving set's tile is laid than the cobbles' (its stones bigger in the picture:
## about seven across against the cobbles' twelve; the fans' setts a little smaller than the cobbles).
const PAVING_SCALE := {"cobblestone_square": 1.0, "riyadh_old_paving": 1.3, "PavingStones150": 1.4, "PavingStones071": 0.45}
## A set's brightness against the cobbles' (its diffuse map's mean, measured at 64 x 64: the fans
## 0.88 of the cobbles'). Old Riyadh's pavers 0.82: at full brightness the noon sun washed
## the slabs to one flat tan at the player's feet; dimmed, their joints read (Batha, Dec 17). The
## interlocking pavers, a mid-grey scan, 0.86 to sit near them.
const PAVING_BRIGHT := {"PavingStones150": 1.12, "riyadh_old_paving": 0.7, "PavingStones071": 0.86}
## How much of the mud plaster's orange stays on the wall (building.gdshader `chroma`): the scan is a
## 4:2:1 orange-brown that no sky light turns to beige in shade (Riyadh door view 2026-12-04).
const NAJDI_CHROMA := 0.5
## And on a face the sun shines on (the sunlit wall stays tan).
const NAJDI_CHROMA_SUN := 0.85
## najdi_mud_plaster's mean colour (linear), measured as the others below.
const NAJDI_MUD_MEAN := Color(0.176, 0.1, 0.044)
## The mean colour (linear) of each wall texture set's diffuse map, measured from the files
## (assets/textures/<set>/<set>_diff_1k.jpg at 64 x 64): a proxy's walls are it times the
## material's tint and the building's own.
const WALL_MEANS := {
	"clay_plaster": Color(0.169, 0.101, 0.044), "grey_plaster_03": Color(0.321, 0.247, 0.163),
	"najdi_mud_plaster": NAJDI_MUD_MEAN,
	"beige_wall_002": Color(0.225, 0.157, 0.091), "white_rough_plaster": Color(0.492, 0.487, 0.451),
	"red_brick_plaster_patch_02": Color(0.236, 0.126, 0.062), "concrete_wall_008": Color(0.264, 0.235, 0.161),
	"large_sandstone_blocks_01": Color(0.297, 0.243, 0.147), "plaster_stone_wall_02": Color(0.293, 0.238, 0.177),
	"damascus_ablaq": Color(0.333, 0.295, 0.225),
}
## The walls' colours round each style's district: the modern city's, not the old quarter's.
const SKY_COLOURS := {
	"najdi": [Color(0.86, 0.78, 0.66), Color(0.8, 0.72, 0.6), Color(0.9, 0.86, 0.78), Color(0.76, 0.66, 0.54)],
	"hijazi": [Color(0.9, 0.87, 0.8), Color(0.82, 0.78, 0.7), Color(0.94, 0.92, 0.88), Color(0.74, 0.7, 0.64)],
	"cairene": [Color(0.74, 0.62, 0.5), Color(0.66, 0.54, 0.43), Color(0.8, 0.72, 0.6), Color(0.64, 0.58, 0.52)],
	"damascene": [Color(0.84, 0.8, 0.72), Color(0.76, 0.72, 0.66), Color(0.9, 0.88, 0.82), Color(0.68, 0.64, 0.58)],
	"baghdadi": [Color(0.78, 0.66, 0.5), Color(0.7, 0.6, 0.46), Color(0.84, 0.76, 0.62), Color(0.64, 0.58, 0.5)],
	"maghrebi": [Color(0.84, 0.82, 0.78), Color(0.79, 0.77, 0.73), Color(0.86, 0.84, 0.77), Color(0.72, 0.7, 0.66)],
	"gulf": [Color(0.94, 0.91, 0.84), Color(0.88, 0.84, 0.76), Color(0.96, 0.95, 0.92), Color(0.8, 0.76, 0.7)],
	"gulf_modern": [Color(0.92, 0.9, 0.86), Color(0.78, 0.8, 0.82), Color(0.66, 0.72, 0.78), Color(0.86, 0.82, 0.74)],
}
## How many blocks and tall buildings were drawn round the district, the far ones pulled in, and
## the district's buildings (and minarets, domes) given a proxy (for tests and tools).
var skyline_blocks := 0
var skyline_towers: Array[String] = []
var skyline_far := 0
var proxies := 0
## How far the district's own buildings are drawn in full (set_view; 0: as far as the camera sees).
var detail_distance := 0.0
## load_skyline's for this district (read once, for the ground round it and the blocks).
var _sky_data := {}
## The city round's materials (night, haze), the proxies' (detail) and the tall ones' (haze).
var _sky_mats: Array[ShaderMaterial] = []
var _haze_mats: Array[ShaderMaterial] = []
var _proxy_mat: ShaderMaterial
## The district's own buildings' meshes (chunks, facades): their visibility ends at detail_distance.
var _detail_nodes: Array[GeometryInstance3D] = []
## Bur Dubai's and Deira's windows, doors and shutters (the facades' meshes): drawn to
## GULF_FACADE_REACH metres, their walls on to detail_distance. Down the old towns' streets a window
## past that is a pixel or two; their facades' squares cost about 90 draw calls of a street view, a
## third of them past it (tools/draw_cost.gd, Dec 13).
var _near_facades: Array[GeometryInstance3D] = []
## Every facade mesh, near ones and the rest.
var _facade_nodes: Array[GeometryInstance3D] = []
const NEAR_FACADE_STYLES := ["gulf", "najdi", "baghdadi", "damascene", "maghrebi", "cairene"]
const GULF_FACADE_REACH := 200.0
## Bur Dubai's and Deira's own buildings, from a player's eyes (under FAR_FLAT_HIGH): drawn in full to
## GULF_STREET_DETAIL metres, their proxies on from there. Past it, down a long creekside road or over
## an open square, a two-storey coral house is a few pixels behind the haze, yet every chunk of them
## was its own draw call to the tier's view distance (400 m on medium). From the plane, to d again.
const GULF_STREET_DETAIL := 250.0
func _detail_end(d: float) -> float:
	if d > 0.0 and _far_flat_low and String(data.get("style", "")) == "gulf":
		return minf(d, GULF_STREET_DETAIL)
	return d
## (From the plane, the drop or a roof far up, FAR_FLAT_HIGH and over, the windows go on to d:
## seen from above, a town of bare blocks.)
func _facade_reach(d: float) -> float:
	return _street_reach(d) if _far_flat_low else d


func _street_reach(d: float) -> float:
	# (Baghdad's own reach, by the tier's view distance: styles/baghdadi.gd.)
	if String(data.get("style", "")) == "baghdadi":
		return BaghdadiStyle.facade_reach(d)
	if String(data.get("style", "")) == "cairene":
		return CaireneStyle.facade_reach(d)
	if String(data.get("style", "")) == "damascene":
		return DamasceneStyle.facade_reach(d)
	return GULF_FACADE_REACH if d <= 0.0 else minf(d, GULF_FACADE_REACH)
## Proxies to draw by the key of the chunk mesh their building is in ([poly, y0, y1, colour, windows])
## and each chunk mesh's bounds' middle; the key and colour of the building being built.
var _proxy_jobs := {}
var _proxy_centres := {}
var _proxy_key := ""
var _proxy_colour := Color.WHITE
## The roofs' colour against the walls' on the proxies and the city round (a style's darker flat
## roofs: BaghdadiStyle.ROOF), as building.gdshader's roof_tint does on the buildings.
var _sky_roof := Color.WHITE
## How far the far roofs are lifted to whitewash (Bur Dubai and Deira, as their near ones are:
## GulfStyle.roof_coat); 0 elsewhere.
var _sky_roof_lift := 0.0


## The file of the city round district `city_name` ({} when there is none).
static func load_skyline(city_name: String) -> Dictionary:
	var f := FileAccess.open("res://data/maps/%s_skyline.json" % city_name, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	return parsed if parsed is Dictionary else {}


## Whether the city round the district is drawn (a client of a district with its file).
func has_skyline() -> bool:
	return not _sky_mats.is_empty()


## The modern districts on the low tier: their buildings in full to this distance (the tier's own
## 260 m elsewhere), their proxies (the far blocks with their windows painted, one mesh a chunk:
## the city's own coarse level, as a hierarchical LOD's) on from there. The towers' facades past it
## were tens of draw calls and about a tenth of a street view's triangles, alike to the eye from the
## street (Abu Dhabi and Al-Olaya, Dec 14: tools/spot_shots.gd).
const MODERN_LOW_DETAIL := 160.0
## The player's camera `cam` in this district, after Quality.apply set its far plane to the graphics
## tier's view distance: the district's own buildings drawn in full to that distance, their proxies
## beyond, and the camera's far plane SKY_SEEN, where the city round it is drawn (Range._apply_graphics).
## perf_off "skyline" (measuring on a device): none of the city round or the proxies, the camera as
## the tier has it.
func fit_view(cam: Camera3D) -> void:
	var settings: Node = get_tree().root.get_node_or_null("Settings") if is_inside_tree() else null
	var off: bool = settings != null and "skyline" in settings.perf_off
	for n in get_children():
		if n.has_meta("sky"):
			(n as Node3D).visible = not off
	_show_rims()
	if off or not has_skyline():
		set_view(0.0)
		return
	set_view(minf(cam.far, MODERN_LOW_DETAIL) if String(data.get("style", "")) == "gulf_modern" and _gfx_level() == 0 else cam.far)
	cam.far = SKY_SEEN


## The district's own buildings drawn in full to `d` metres from the view (measured, as Godot does
## for a visibility range, to the middle of each chunk mesh's bounds), their proxies beyond (0: in
## full as far as the camera sees, no proxies). The flat things on the ground (streets, pavements,
## lines: about 300 meshes in Riyadh, each with no range of its own, cut off by the old far plane)
## to twice that past their nearest edge, FLAT_REACH; the ground itself and the big ones always.
const FLAT_REACH := 2.0
const FLAT_MOST := 400.0
## `from_above`: for the map's picture taken straight down (HudMinimap), which sees no windows: no more
## of them are made for it, and those there are left out of it (every window of the district, some
## seven million triangles in Cairo, were drawn in that one frame a second into the match).
func set_view(d: float, from_above := false) -> void:
	# (Baghdad's buildings give way to their proxies nearer on the low tier: styles/baghdadi.gd.)
	if String(data.get("style", "")) == "baghdadi":
		d = BaghdadiStyle.detail_reach(d)
	# (Damascus's, Beirut's and Amman's too, where their windows end, DamasceneStyle.FACADE_REACH: past
	# it their walls stood bare to the low tier's 260 m, blank beige boxes, before the proxies' painted
	# windows took over; the QA look review, Beirut and Amman on Low, Dec 21.)
	if String(data.get("style", "")) == "damascene" and d > 0.0 and d <= 300.0:
		d = minf(d, DamasceneStyle.FACADE_REACH)
	detail_distance = d
	for n in _facade_nodes:
		if is_instance_valid(n):
			n.visible = not from_above
	if not from_above:
		_view_set = _facade_within > 0.0
		_more_facades(d)
	for n in _detail_nodes:
		if is_instance_valid(n):
			n.visibility_range_end = _detail_end(d)
	for n in _near_facades:
		if is_instance_valid(n):
			n.visibility_range_end = _facade_reach(d)
	if _proxy_mat:
		_proxy_mat.set_shader_parameter("detail", _detail_end(d))
	if d > 0.0 and _flat_nodes.is_empty():
		_flat_nodes = _flat_meshes()
	var reach := FLAT_REACH_LOW if _far_flat_low and String(data.get("style", "")) == "maghrebi" else FLAT_REACH
	for f: Array in _flat_nodes:
		if is_instance_valid(f[0]):
			(f[0] as GeometryInstance3D).visibility_range_end = d * reach + float(f[1]) if d > 0.0 else 0.0
	# (Far-off streets, shown from where the near ones stop: none when the near ones go all the way.)
	for f: Array in _far_flat:
		if is_instance_valid(f[0]):
			(f[0] as GeometryInstance3D).visible = d > 0.0 and not _far_flat_low
			(f[0] as GeometryInstance3D).visibility_range_begin = d * FLAT_REACH + float(f[1])


## The far-off streets lie flat on the ground: from a player's eyes, past the near ones, they are
## thinner than a pixel and behind the buildings, yet each square of them was a draw call (47 in
## Al-Olaya's streets, 2026-12-12). Shown only with the camera FAR_FLAT_HIGH metres up or more
## (the plane, the drop, a roof's view far off); hidden again on the way down.
const FAR_FLAT_HIGH := 40.0
var _far_flat_low := false
## Tripoli's and Algiers' squares look a long way over the town and the bay: from a player's eyes
## (under FAR_FLAT_HIGH) their streets' and grounds' squares are drawn to the detail distance once
## past their nearest edge, not twice (Martyrs' Square drew 42 squares of paving and 23 of asphalt,
## thinner than a pixel past the houses). From the plane, twice again.
const FLAT_REACH_LOW := 1.0


func _far_flat_by_height() -> void:
	var maghrebi := String(data.get("style", "")) == "maghrebi"
	if _far_flat.is_empty() and not maghrebi and _near_facades.is_empty() and _proxy_rims.is_empty():
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var low := cam.global_position.y < FAR_FLAT_HIGH
	if low == _far_flat_low:
		return
	_far_flat_low = low
	for n in _near_facades:
		if is_instance_valid(n):
			n.visibility_range_end = _facade_reach(detail_distance)
	if (maghrebi and not _flat_nodes.is_empty()) or (String(data.get("style", "")) == "gulf" and detail_distance > 0.0):
		set_view(detail_distance)
	for f: Array in _far_flat:
		if is_instance_valid(f[0]):
			(f[0] as GeometryInstance3D).visible = detail_distance > 0.0 and not low
	_show_rims()


func _show_rims() -> void:
	var settings: Node = get_tree().root.get_node_or_null("Settings") if is_inside_tree() else null
	var off: bool = settings != null and "skyline" in settings.perf_off
	for mi in _proxy_rims:
		if is_instance_valid(mi):
			mi.visible = not _far_flat_low and not off


## The district's flat things with no visibility range of their own, up to FLAT_MOST across: [node,
## half its size across].
var _flat_nodes: Array = []
## The far-off streets (styles/gulf.gd far_streets): [node, half its size across].
var _far_flat: Array = []
func _flat_meshes() -> Array:
	var detail := {}
	for n in _detail_nodes:
		detail[n] = true
	var out: Array = []
	var stack: Array[Node] = [self]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if not n is GeometryInstance3D or detail.has(n) or n.has_meta("sky") or (n as GeometryInstance3D).visibility_range_end > 0.0:
			continue
		var ab := (n as GeometryInstance3D).get_aabb()
		var across := maxf(ab.size.x, ab.size.z)
		if ab.size.y < 1.0 and across <= FLAT_MOST:
			out.append([n, across * 0.5])
	return out


## The tall buildings' haze from the scene's fog `env` and its `sun` (Range, once its light is set).
func set_haze(env: Environment, sun: DirectionalLight3D) -> void:
	var haze := env.fog_light_color.srgb_to_linear() * env.fog_light_energy
	var glow := Vector3.ZERO
	var to_sun := Vector3.UP
	if sun:
		var c := sun.light_color.srgb_to_linear() * sun.light_energy * env.fog_sun_scatter
		glow = Vector3(c.r, c.g, c.b)
		to_sun = (sun.global_basis if sun.is_inside_tree() else sun.basis).z.normalized()
	for m in _haze_mats:
		m.set_shader_parameter("haze", Vector3(haze.r, haze.g, haze.b))
		m.set_shader_parameter("density", env.fog_density)
		m.set_shader_parameter("sun_to", to_sun)
		m.set_shader_parameter("sun_glow", glow)
	if sun and not server_only and not "souq" in _perf_off():
		SouqLight.light(self, to_sun, sun.light_color, sun.light_energy, _gfx_level())


## How much of the haze a point `h` metres up sees between it and the ground (skyline_haze's
## sky_thinning: 1 at the ground; the mean of exp(-y / HAZE_HEIGHT) up to it).
const HAZE_HEIGHT := 150.0
static func sky_thinning(h: float) -> float:
	return 1.0 if h < 1.0 else HAZE_HEIGHT * (1.0 - exp(-h / HAZE_HEIGHT)) / h


## Where the district's own buildings stand (the bounds of all of them), grown by SKY_KEEP_OFF.
func _own_bounds() -> Rect2:
	var box := Rect2(-_half, _half * 2.0)
	for b: Dictionary in data.get("buildings", []):
		for q: Array in b["poly"]:
			box = box.expand(Vector2(q[0], q[1]))
	return box.grow(SKY_KEEP_OFF)


func _sky_material(path: String, windows := Vector4(0.25, 0.75, 0.3, 0.75)) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(path)
	m.set_shader_parameter("win", windows)
	m.set_shader_parameter("night", 1.0 if night else 0.0)
	_sky_mats.append(m)
	if path != "res://scenes/maps/skyline.gdshader":
		m.set_shader_parameter("haze_height", HAZE_HEIGHT)
		_haze_mats.append(m)
	return m


## A block's colour from its style's sRGB pick (linear, dimmed by SKY_ALBEDO).
static func _sky_colour(c: Color) -> Color:
	var l := c.srgb_to_linear()
	return Color(l.r * SKY_ALBEDO, l.g * SKY_ALBEDO, l.b * SKY_ALBEDO)


## The city round the district from `sky` (load_skyline's): see SKY_KEEP_OFF.
func _skyline(sky: Dictionary) -> void:
	if sky.is_empty():
		return
	var keep_off := _own_bounds()
	# (Nothing of the city round it stands in a creek drawn past the edge: styles/gulf.gd.)
	var creek: bool = data.get("gulf_grown", false)
	var colours: Array = SKY_COLOURS.get(String(data.get("style", "")), SKY_COLOURS["najdi"])
	var blocks := {}
	var tall := {}
	# (In SKY_SLICES slices by the way they lie from the middle: a view takes in two or three of
	# them, and few meshes are few draw calls on a phone.)
	var put := func(chunks: Dictionary, at: Vector2) -> SurfaceTool:
		var key := posmod(floori((at.angle() + PI) / TAU * SKY_SLICES), SKY_SLICES)
		if not chunks.has(key):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			chunks[key] = st
		return chunks[key]
	# The tall buildings first: the squares under them get no block of their own.
	var taken := {}
	var far: Array = []
	var cell := float(sky["cell"])
	var origin := Vector2(sky["origin"][0], sky["origin"][1])
	for t: Dictionary in sky.get("tall", []):
		var poly := _poly(t["poly"])
		if poly.size() < 3:
			continue
		var mid := _centroid(poly)
		var box := Rect2(poly[0], Vector2.ZERO)
		for q in poly:
			box = box.expand(q)
		if box.intersects(keep_off) or (creek and _in_water(mid)):
			continue
		var col := _sky_colour(colours[posmod(int(mid.x * 3.0 + mid.y * 7.0), colours.size())])
		# (Dubai's towers round the creek in glass and white concrete, not the old town's sand.)
		if creek:
			col = _sky_colour(GulfStyle.tower_colour(mid))
		if mid.length() > SKY_TALL_REACH:
			var angle := float(t["height"]) / mid.length()
			if angle >= SKY_FAR_ANGLE:
				far.append([mid.length(), angle, poly, mid, float(t["height"]), col])
			continue
		_sky_prism(put.call(tall, mid), poly, float(t["min"]), float(t["height"]), col)
		skyline_towers.append(String(t["name"]) if String(t["name"]) != "" else String(t.get("name_ar", "")))
		for gx in range(floori((box.position.x - origin.x) / cell), floori((box.end.x - origin.x) / cell) + 1):
			for gz in range(floori((box.position.y - origin.y) / cell), floori((box.end.y - origin.y) / cell) + 1):
				taken[Vector2i(gx, gz)] = true
	# (Round a grown Gulf city, Microsoft's footprints stand in for the grid's blocks out to
	# GulfStyle.FAR_RING: styles/gulf.gd far_ring.)
	var ring := GulfStyle.far_rect(self) if creek else Rect2()
	if creek:
		skyline_blocks += GulfStyle.far_ring(self, put, blocks, colours, taken, sky)
	var cols := int(sky["cols"])
	var rows := int(sky["rows"])
	var built: Array = sky["built"]
	var height: Array = sky["height"]
	for row in rows:
		for col_i in cols:
			var k := row * cols + col_i
			var share := float(built[k])
			if share < SKY_MIN_BUILT or taken.has(Vector2i(col_i, row)):
				continue
			# (Chosen by place: every machine draws the same.)
			var h := hash(Vector2i(col_i, row) + Vector2i(7919, 104729))
			var r1 := float(h & 1023) / 1023.0
			var r2 := float((h >> 10) & 1023) / 1023.0
			var r3 := float((h >> 20) & 1023) / 1023.0
			# A city block, not one box: the cell less its street (8-14 m), cut into lots (one to
			# four: houses side by side), each its own height and colour, some left empty (a
			# courtyard, a gap) as the cell is less built. From the plane the city round reads as
			# streets of houses, not a grid of squares (the owner, Dec 12; cairene agent's note).
			var street := lerpf(8.0, 14.0, r1)
			var jit := Vector2((r2 - 0.5) * 4.0, (r3 - 0.5) * 4.0)
			var block := Rect2(origin + Vector2(col_i * cell, row * cell) + Vector2(street, street) * 0.5 + jit, Vector2(cell - street, cell - street))
			if block.intersects(keep_off) or (creek and (_in_water(block.get_center()) or ring.has_point(block.get_center()))):
				continue
			var far_cell := block.get_center().length() > SKY_LOTS_REACH
			var nx := 1 if far_cell else 1 + (h >> 4) % 2
			var nz := 1 if far_cell else 1 + (h >> 7) % 2
			var keep := clampf(share * 1.4, 0.5, 1.0)
			var base_top := clampf(float(height[k]), SKY_FLOOR, 90.0)
			var lots := 0
			for ix in nx:
				for iz in nz:
					var hl := hash(Vector3i(col_i, row, ix * 7 + iz))
					var q1 := float(hl & 1023) / 1023.0
					var q2 := float((hl >> 10) & 1023) / 1023.0
					if nx * nz > 1 and q1 > keep and not (lots == 0 and ix * nz + iz == nx * nz - 1):
						continue
					var lot := Rect2(block.position + Vector2(block.size.x * ix / nx, block.size.y * iz / nz), Vector2(block.size.x / nx, block.size.y / nz)).grow(-0.35)
					if share < 0.3 and nx * nz == 1:
						# (Sparse: a detached house in its plot.)
						var side := cell * sqrt(maxf(share, 0.12)) * lerpf(0.8, 1.0, q2)
						lot = Rect2(lot.get_center() - Vector2(side, side) * 0.5, Vector2(side, side))
					var top := clampf(base_top * lerpf(0.7, 1.35, q2), SKY_FLOOR, 90.0)
					top = maxf(snappedf(top, SKY_FLOOR), SKY_FLOOR)
					var c0 := _sky_colour(colours[posmod(hl, colours.size())])
					var poly := PackedVector2Array([lot.position, Vector2(lot.end.x, lot.position.y), lot.end, Vector2(lot.position.x, lot.end.y)])
					_sky_prism(put.call(blocks, lot.get_center()), poly, 0.0, top, c0.darkened(q1 * 0.1), SKY_BAY, SKY_FLOOR, Vector2.INF, 0.0, minf(lot.size.x, lot.size.y) >= SKY_RIM_MIN)
					lots += 1
			skyline_blocks += 1
	_sky_meshes(blocks, "Skyline_%d", _sky_material("res://scenes/maps/skyline.gdshader"))
	_sky_meshes(tall, "SkyTall_%d", _sky_material("res://scenes/maps/skyline_tall.gdshader"))
	if far.is_empty():
		return
	# The far ones, the highest in the view first, then painted farthest first (their order in the
	# mesh: see skyline_haze). Each from the ground (a part high on a tower stands on the parts under
	# it, which may not be among them).
	far.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	far = far.slice(0, SKY_FAR_MOST)
	far.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var fst := SurfaceTool.new()
	fst.begin(Mesh.PRIMITIVE_TRIANGLES)
	for f: Array in far:
		_sky_prism(fst, f[2], 0.0, f[4], f[5], SKY_BAY, SKY_FLOOR, f[3])
		skyline_far += 1
	var mi := _sky_mesh(fst, "SkyFar", _sky_material("res://scenes/maps/skyline_far.gdshader"), false)
	# (Drawn where they are pulled to, not where they stand: never left out for being past the far
	# plane, and painted before every other transparent thing, behind them all.)
	mi.custom_aabb = AABB(Vector3(-14000.0, -100.0, -14000.0), Vector3(28000.0, 1300.0, 28000.0))
	mi.sorting_offset = -100000.0
	mi.sorting_use_aabb_center = false


func _sky_meshes(chunks: Dictionary, name_fmt: String, mat: ShaderMaterial) -> void:
	for key: int in chunks:
		_sky_mesh(chunks[key], name_fmt % key, mat)


func _sky_mesh(st: SurfaceTool, node_name: String, mat: ShaderMaterial, shared := true) -> MeshInstance3D:
	if shared:
		# (Corners shared by a face's two triangles become one vertex.)
		st.index()
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta("sky", true)
	add_child(mi)
	return mi


## A prism over footprint `poly` from `y0` to `y1`: its walls lit and seen from outside with rows of
## windows (UV: `bay` metres a bay across, `floor_h` a floor up from the ground; `bay` 0: no windows),
## its roof from above (flat). With `at` (UV2) a proxy's or far tower's point, `at_y` its height
## (COLOR.a, / 128). Into `st`.
func _sky_prism(st: SurfaceTool, poly: PackedVector2Array, y0: float, y1: float, col: Color, bay := SKY_BAY, floor_h := SKY_FLOOR, at := Vector2.INF, at_y := 0.0, rim := true, hidden := {}, rim_st: SurfaceTool = null) -> void:
	var ring := poly.duplicate()
	if Geometry2D.is_polygon_clockwise(ring):
		ring.reverse()
	var c := Color(col.r, col.g, col.b, clampf(at_y / 128.0, 0.0, 1.0))
	var around := 0.0
	for i in ring.size():
		var a := ring[i]
		var b := ring[(i + 1) % ring.size()]
		var seg := a.distance_to(b)
		if seg < 0.05:
			continue
		var d := (b - a) / seg
		var out := Vector2(d.y, -d.x)
		if Geometry2D.is_point_in_polygon(a.lerp(b, 0.5) + out * 0.05, ring):
			out = -out
		var n := Vector3(out.x, 0.0, out.y)
		var u0 := around / bay if bay > 0.0 else 0.0
		var u1 := (around + seg) / bay if bay > 0.0 else 0.0
		around += seg
		var v0 := y0 / floor_h if bay > 0.0 else 0.0
		var v1 := y1 / floor_h if bay > 0.0 else 0.0
		var pa := Vector3(a.x, y0, a.y)
		var pb := Vector3(b.x, y0, b.y)
		var pc := Vector3(b.x, y1, b.y)
		var pd := Vector3(a.x, y1, a.y)
		# (`hidden`: the ring's walls against a neighbour as tall, never seen; their windows' count
		# along the ring kept.)
		if hidden.has(i):
			continue
		_sky_tri(st, [pa, pb, pc], [Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1)], n, c, at)
		_sky_tri(st, [pa, pc, pd], [Vector2(u0, v0), Vector2(u1, v1), Vector2(u0, v1)], n, c, at)
	var roof := col.darkened(0.08) * Color(_sky_roof.r, _sky_roof.g, _sky_roof.b)
	if _sky_roof_lift > 0.0:
		roof = roof.lerp(GulfStyle.ROOF_WHITE, _sky_roof_lift)
	roof.a = c.a
	# The roof's rim, SKY_RIM in from its edge (UV.x 0 at the edge, 1 inside it and over the rest):
	# the shader paints the parapet's top and the shade inside it there (from the plane the roofs
	# were flat boxes' tops). A footprint too small or too odd for it keeps a plain roof.
	var inner := _sky_inset(ring, SKY_RIM) if rim else PackedVector2Array()
	var flat := ring if inner.is_empty() else inner
	if not inner.is_empty():
		for i in ring.size():
			var j := (i + 1) % ring.size()
			var oa := Vector3(ring[i].x, y1, ring[i].y)
			var ob := Vector3(ring[j].x, y1, ring[j].y)
			var ia := Vector3(inner[i].x, y1, inner[i].y)
			var ib := Vector3(inner[j].x, y1, inner[j].y)
			# (`rim_st`: the rim into its own mesh, drawn only from up high: CityMap._proxy_rims.)
			_sky_tri(rim_st if rim_st else st, [oa, ob, ib], [Vector2.ZERO, Vector2.ZERO, Vector2.RIGHT], Vector3.UP, roof, at)
			_sky_tri(rim_st if rim_st else st, [oa, ib, ia], [Vector2.ZERO, Vector2.RIGHT, Vector2.RIGHT], Vector3.UP, roof, at)
	var tri := Geometry2D.triangulate_polygon(flat)
	var inside := Vector2.RIGHT
	for k in range(0, tri.size() - 2, 3):
		var ps: Array = []
		for j in 3:
			var q := flat[tri[k + j]]
			ps.append(Vector3(q.x, y1, q.y))
		_sky_tri(st, ps, [inside, inside, inside], Vector3.UP, roof, at)


## How wide a far roof's painted rim is (its parapet and the shade inside it), metres.
const SKY_RIM := 1.0
## A lot narrower than this keeps a plain roof (the rim's eight triangles saved where it would
## not be seen); the city round is cut into lots out to SKY_LOTS_REACH from the middle, one block
## a cell past it (seen only at the edge of the view).
const SKY_RIM_MIN := 20.0
const SKY_LOTS_REACH := 2300.0


## `ring` (counter-clockwise) with every corner moved `w` in along its two edges' bisector, the same
## corners in the same order; [] when that turns it inside out or makes it cross itself.
static func _sky_inset(ring: PackedVector2Array, w: float) -> PackedVector2Array:
	var n := ring.size()
	if n < 3 or n > 64:
		return PackedVector2Array()
	var out := PackedVector2Array()
	out.resize(n)
	for i in n:
		var a := ring[(i - 1 + n) % n]
		var b := ring[i]
		var c := ring[(i + 1) % n]
		var d1 := (b - a).normalized()
		var d2 := (c - b).normalized()
		if d1 == Vector2.ZERO or d2 == Vector2.ZERO:
			return PackedVector2Array()
		# (Counter-clockwise: inside is to the left of each edge.)
		var n1 := Vector2(-d1.y, d1.x)
		var n2 := Vector2(-d2.y, d2.x)
		var bis := (n1 + n2)
		if bis.length() < 0.2:
			return PackedVector2Array()
		bis = bis.normalized()
		var k := w / maxf(bis.dot(n1), 0.35)
		out[i] = b + bis * k
	if Geometry2D.is_polygon_clockwise(out) != Geometry2D.is_polygon_clockwise(ring):
		return PackedVector2Array()
	if absf(_area(out)) < absf(_area(ring)) * 0.25:
		return PackedVector2Array()
	for i in n:
		var p1 := out[i]
		var p2 := out[(i + 1) % n]
		for j in range(i + 2, n):
			if (j + 1) % n == i:
				continue
			if Geometry2D.segment_intersects_segment(p1, p2, out[j], out[(j + 1) % n]) != null:
				return PackedVector2Array()
	return out


## One triangle seen from the side `n` is on (Godot shows a, b, c from (c - a) x (b - a)'s side).
static func _sky_tri(st: SurfaceTool, ps: Array, uvs: Array, n: Vector3, col: Color, at := Vector2.INF) -> void:
	var order := [0, 1, 2]
	if ((ps[2] as Vector3) - (ps[0] as Vector3)).cross((ps[1] as Vector3) - (ps[0] as Vector3)).dot(n) < 0.0:
		order = [0, 2, 1]
	for j: int in order:
		st.set_normal(n)
		st.set_color(col)
		st.set_uv(uvs[j])
		if at.is_finite():
			st.set_uv2(at)
		st.add_vertex(ps[j])


# --- The district's own buildings past the detail distance -----------------------

## Each of the district's buildings (and its mosque's minaret and dome) as a plain prism with painted
## windows, drawn past detail_distance (set_view) where its chunk's own mesh is not: so the whole
## district is seen to the far plane, not cut off at the graphics tier's view distance (Medium
## 400 m: from the middle of a 900 m district its far side and all round it was sky). Colours: the
## wall texture's mean times its tint and the building's own (WALL_MEANS); the style's windows
## (WINDOWS). Client only, in SKY_SLICES meshes like the city round it.
func _proxy(poly: PackedVector2Array, y0: float, y1: float, windows := true) -> void:
	if server_only or _proxy_key.is_empty():
		return
	if not _proxy_jobs.has(_proxy_key):
		_proxy_jobs[_proxy_key] = []
	(_proxy_jobs[_proxy_key] as Array).append([poly, y0, y1, _proxy_colour, windows, _fall_cur])


## A round or many-sided thing (a minaret, a dome's bulk) as a `sides`-sided prism of radius `r`.
func _proxy_ring(at: Vector2, r: float, y0: float, y1: float, sides: int) -> void:
	var poly := PackedVector2Array()
	for i in sides:
		var a := TAU * (i + 0.5) / sides
		poly.append(at + Vector2(cos(a), sin(a)) * r)
	_proxy(poly, y0, y1, false)


## A wall material's colour from far off: its texture's mean times its tint, whitewashed as the
## shader does (linear).
## The lime wash's own colour (building.gdshader's `lime`, before its relief and coats).
const LIME := Color(0.82, 0.8, 0.76)
static func _wall_mean(mat: Material) -> Color:
	var sm := mat as ShaderMaterial
	# (A wall drawn by its shader alone gives its own: GulfStyle.glass_wall.)
	if sm and sm.get_shader_parameter("far_mean") is Color:
		return sm.get_shader_parameter("far_mean")
	var tex: Texture2D = sm.get_shader_parameter("albedo_tex") if sm else null
	if tex == null:
		return Color(0.25, 0.2, 0.15)
	var set_name := tex.resource_path.get_file().split("_diff_")[0]
	var mean: Color = WALL_MEANS.get(set_name, Color(0.25, 0.2, 0.15))
	var tint: Variant = sm.get_shader_parameter("tint")
	if tint is Color:
		var t := (tint as Color).srgb_to_linear()
		mean = Color(mean.r * t.r, mean.g * t.g, mean.b * t.b)
	var wash: Variant = sm.get_shader_parameter("whitewash")
	if wash is float and float(wash) > 0.0:
		mean = mean.lerp(LIME, clampf(float(wash), 0.0, 1.0))
	# (And its colour taken down toward grey as the shader does, `chroma` in the shade and
	# `chroma_sun` in the sun, half and half: Amman's grey-white limestone came out far off in the
	# sandstone scan's own yellow, a tan city round the grey one near.)
	var ch: Variant = sm.get_shader_parameter("chroma")
	var ch_sun: Variant = sm.get_shader_parameter("chroma_sun")
	if (ch is float and float(ch) != 1.0) or (ch_sun is float and float(ch_sun) != 1.0):
		var keep := ((float(ch) if ch is float else 1.0) + (float(ch_sun) if ch_sun is float else 1.0)) * 0.5
		var grey := mean.r * 0.3 + mean.g * 0.59 + mean.b * 0.11
		mean = Color(grey, grey, grey).lerp(mean, keep)
	return mean


## The styles whose far city is built lean (BaghdadiStyle.lean_proxies): old cities built wall to
## wall from OSM outlines with many corners.
const LEAN_PROXY_STYLES := ["baghdadi", "cairene", "damascene", "najdi"]


func _proxies() -> void:
	var style := String(data.get("style", "najdi"))
	var spec: Array = WINDOWS.get(style, WINDOWS["najdi"])
	var bay := float(spec[3])
	var windows := Vector4(0.5 - float(spec[0]) / (2.0 * bay), 0.5 + float(spec[0]) / (2.0 * bay),
		float(spec[2]) / SKY_FLOOR, minf((float(spec[2]) + float(spec[1])) / SKY_FLOOR, 0.95))
	var chunks := {}
	var rims := {}
	# (Baghdad: the proxies' outlines simplified and their walls against a neighbour as tall left
	# out, BaghdadiStyle.lean_proxies; the other cities as before.)
	# (Cairo too since Dec 19: its old city's proxies were 274 of a street view's 503 thousand
	# triangles on the low tier, LEAN_PROXY_STYLES.)
	if style in LEAN_PROXY_STYLES:
		proxies = BaghdadiStyle.lean_proxies(self, chunks, windows, bay, rims)
		_proxy_jobs.clear()
		if chunks.is_empty():
			return
		_proxy_mat = _sky_material("res://scenes/maps/skyline.gdshader", windows)
		_proxy_mat.set_shader_parameter("proxy", true)
		_proxy_mat.set_shader_parameter("detail", detail_distance if style == "baghdadi" else _detail_end(detail_distance))
		_sky_meshes(chunks, "SkyProxy_%d", _proxy_mat)
		_rim_meshes(rims)
		return
	for key: String in _proxy_jobs:
		var centre: Vector3 = _proxy_centres.get(key, Vector3.INF)
		if not centre.is_finite():
			continue
		for job: Array in _proxy_jobs[key]:
			var poly: PackedVector2Array = job[0]
			if Geometry2D.is_polygon_clockwise(poly):
				poly = poly.duplicate()
				poly.reverse()
			var best := PackedVector2Array()
			# (The largest of what is left: a hole is inside it, a narrow part cut off is smaller.)
			for p: PackedVector2Array in Geometry2D.offset_polygon(poly, -PROXY_INSET):
				if absf(_area(p)) > absf(_area(best)):
					best = p
			if best.size() < 3:
				continue
			var y1 := maxf(float(job[2]) - PROXY_INSET, float(job[1]) + 0.5)
			var at := Vector2(centre.x, centre.z)
			var key_s := posmod(floori((_centroid(best).angle() + PI) / TAU * SKY_SLICES), SKY_SLICES)
			if not chunks.has(key_s):
				for into: Dictionary in [chunks, rims]:
					var st := SurfaceTool.new()
					st.begin(Mesh.PRIMITIVE_TRIANGLES)
					st.set_custom_format(0, SurfaceTool.CUSTOM_R_FLOAT)
					into[key_s] = st
			_fall_tag(chunks[key_s], rims[key_s], int(job[5]) if job.size() > 5 else -1)
			_sky_prism(chunks[key_s], best, float(job[1]), y1, job[3], bay if job[4] else 0.0, SKY_FLOOR, at, centre.y, true, {}, rims[key_s])
			proxies += 1
	_proxy_jobs.clear()
	if chunks.is_empty():
		return
	_proxy_mat = _sky_material("res://scenes/maps/skyline.gdshader", windows)
	_proxy_mat.set_shader_parameter("proxy", true)
	_proxy_mat.set_shader_parameter("detail", _detail_end(detail_distance))
	_sky_meshes(chunks, "SkyProxy_%d", _proxy_mat)
	_rim_meshes(rims)


## The proxies' roof rims (the parapet's top and the shade inside it, two triangles a wall) in
## meshes of their own, drawn only with the camera FAR_FLAT_HIGH up or more: from a player's eyes a
## far roof is never seen, yet the rims were 2 of every 5 of the proxies' triangles (Cairo's street
## view on the low tier: the proxies 223 of 452 thousand, Dec 19).
var _proxy_rims: Array[MeshInstance3D] = []
func _rim_meshes(rims: Dictionary) -> void:
	for key: int in rims:
		var mi := _sky_mesh(rims[key], "SkyProxyRim_%d" % key, _proxy_mat)
		if mi.mesh == null or mi.mesh.get_surface_count() == 0:
			mi.free()
			continue
		mi.visible = not _far_flat_low
		_proxy_rims.append(mi)


## The proxies' shadows, cast only while the player is in the air (Range._air_shadows): from 250 m
## up most of the district is drawn as its proxies, which cast none, and the whole city below came
## out flat (Dec 14). On the ground they stay off: their slices span the district, so every one of
## them would be in the sun's shadow pass every frame.
var _proxy_shadows := false
func proxy_shadows(on: bool) -> void:
	if on == _proxy_shadows:
		return
	_proxy_shadows = on
	for n in get_children():
		if n is MeshInstance3D and String(n.name).begins_with("SkyProxy_"):
			(n as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# --- Buildings ----------------------------------------------------------------

## Every footprint extruded to its height, with a parapet round flat roofs; mosques also get a
## dome and a minaret. One mesh per (chunk, material) and one collision body for all of them.
func _buildings() -> void:
	var style_gulf := String(data.get("style", "")) == "gulf"
	var style_baghdadi := String(data.get("style", "")) == "baghdadi"
	if style_baghdadi:
		_sky_roof = Color(BaghdadiStyle.ROOF.x, BaghdadiStyle.ROOF.y, BaghdadiStyle.ROOF.z)
	if String(data.get("style", "")) == "hijazi":
		_sky_roof = Color(HijaziStyle.ROOF.x, HijaziStyle.ROOF.y, HijaziStyle.ROOF.z)
	if style_gulf:
		_sky_roof_lift = GulfStyle.FAR_ROOF_LIFT
	var style_modern := String(data.get("style", "")) == "gulf_modern"
	var mats := _style_materials()
	var tools := {}
	var faces := PackedVector3Array()
	# The canopies after the buildings: their posts keep out of every doorway's way, and a doorway
	# is known only once its house is built (one post stood in a Baghdad doorway).
	var all_then_canopies: Array = data["buildings"].filter(func(x: Dictionary) -> bool: return String(x["kind"]) != "roof") \
		+ data["buildings"].filter(func(x: Dictionary) -> bool: return String(x["kind"]) == "roof")
	for b: Dictionary in all_then_canopies:
		# (The last one that can fall ends where this one begins: its walls' and roof's collision.)
		_close_fall(faces)
		_close_part(faces)
		var poly := _poly(b["poly"])
		if poly.size() < 3:
			continue
		if Geometry2D.is_polygon_clockwise(poly):
			poly.reverse()
		var h: float = b["height"]
		var kind: String = b["kind"]
		var mat: Material = mats["stone"] if kind in ["mosque", "fort", "worship", "public"] else mats["wall"]
		# A walled fort is mud plaster like the houses round it, not cut stone.
		if kind == "fort" and _fort_walls(poly).size() == 4:
			mat = mats["wall"]
			# (Abu Dhabi's Qasr Al Hosn is coral stone and sea-shell lime, limed white: styles/gulf.gd.)
			if style_modern:
				mat = GulfStyle.fort_lime()
		# (A grown district's own wall finishes: scenes/maps/styles/riyadh_city.gd.)
		if b.has("look"):
			if style_baghdadi:
				mat = BaghdadiStyle.look(String(b["look"]), mat)
			elif String(data.get("style", "")) == "maghrebi":
				# (Tripoli's and Algiers' colonial blocks round the medina: styles/maghrebi.gd.)
				mat = MaghrebiStyle.look(String(b["look"]), mat)
			# (Bur Dubai's and Deira's grown "cream" blocks painted as the district's own: GulfStyle.paint.)
			elif style_gulf and String(b["look"]) == "cream":
				pass
			else:
				mat = GulfStyle.look(String(b["look"]), mat) if style_gulf or style_modern else RiyadhCity.look(String(b["look"]), mat)
		# (Tripoli's Red Castle in its own plaster: styles/maghrebi.gd.)
		elif kind == "fort" and String(data.get("style", "")) == "maghrebi":
			mat = MaghrebiStyle.castle(b, mat)
		# (The Gulf's old houses: gypsum plaster worn off the coral stone under it, styles/gulf.gd.)
		elif style_gulf and kind == "house" and GulfStyle.coral(b):
			mat = GulfStyle.coral_wall()
		# (Riyadh's walls on Medium and up, the second developer's: env/riyadh/riyadh_look.gd.)
		if RiyadhLook.on(self, _gfx_level()):
			mat = RiyadhLook.wall(mat, String(b.get("look", "")), kind, _gfx_level())
		var c := _centroid(poly)
		_tint = _building_tint(c)
		# (Deira's and Bur Dubai's concrete blocks each in its own paint: styles/gulf.gd.)
		if style_gulf and mat == mats["wall"]:
			_tint = GulfStyle.paint(c)
		# (Beirut's, Downtown Cairo's, Khartoum's and Damascus's houses each in its own: HousePaint.)
		var own_paint: bool = mat == mats["wall"] and HousePaint.painted(data)
		if own_paint:
			_tint = HousePaint.paint(data, c)
		# (Al-Batha's and Al-Malaz's cream and white blocks: one brown they were, not told from the mud ones.)
		var riyadh_paint: bool = HousePaint.OWN and String(data.get("style", "")) == "najdi" and String(b.get("look", "")) in ["cream", "white"]
		if riyadh_paint:
			mat = RiyadhCity.look("painted", mat)
			_tint = HousePaint.riyadh(c, String(b["look"]) == "white")
		# (Al-Amin mosque and the Egyptian Museum, each dressed as itself: OwnLandmarks.)
		var own_landmark := OwnLandmarks.which(b)
		if own_landmark != "":
			mat = OwnLandmarks.wall(own_landmark, mat)
			_tint = OwnLandmarks.tint(own_landmark)
		_cut_walls = HousePaint.OWN and not server_only and kind in ["house", "commercial"] and mat == mats["wall"] and String(data.get("style", "")) in HousePaint.STYLES
		# (A landmark drawn as itself, Amman's Roman Theater and the like: styles/damascene.gd.)
		if String(data.get("style", "")) == "damascene" and DamasceneStyle.landmark(self, b, poly, faces):
			continue
		# (And Baghdad's: Al-Qishla and Al-Mustansiriya, styles/baghdadi.gd.)
		if style_baghdadi and BaghdadiStyle.landmark(self, b, poly, faces):
			continue
		# (And Tripoli's: the Arch of Marcus Aurelius, styles/maghrebi.gd.)
		if String(data.get("style", "")) == "maghrebi" and MaghrebiStyle.landmark(self, b, poly, faces):
			continue
		# (And Abu Dhabi's: the Cultural Foundation, styles/gulf_landmarks.gd.)
		if style_modern and b.has("gulf_landmark") and load("res://scenes/maps/styles/gulf_landmarks.gd").landmark(self, b, poly, faces):
			continue
		var wc := _wall_chunk()
		var key := "%d_%d_%s" % [floori(c.x / wc), floori(c.y / wc), mat.get_instance_id()]
		# (Its proxy past the detail distance, measured to the middle of this chunk's mesh.)
		_proxy_key = key if kind != "roof" else ""
		var mean := _wall_mean(mat) if not server_only else Color.WHITE
		_proxy_colour = Color(mean.r * _tint.r, mean.g * _tint.g, mean.b * _tint.b)
		# (A painted Gulf block's paint: the shader takes it only half way into its lime, so the proxy too.)
		if style_gulf and mat == mats["wall"]:
			var half_paint := Color.WHITE.lerp(_tint, 1.0 - 0.5 * GulfStyle.PAINT_COAT)
			_proxy_colour = Color(mean.r * half_paint.r, mean.g * half_paint.g, mean.b * half_paint.b)
		elif own_paint or riyadh_paint:
			var part_paint := Color.WHITE.lerp(_tint, 1.0 - 0.5 * (HousePaint.RIYADH_COAT if riyadh_paint else HousePaint.coat(data)))
			_proxy_colour = Color(mean.r * part_paint.r, mean.g * part_paint.g, mean.b * part_paint.b)
		if String(data.get("style", "")) == "cairene":
			_proxy_colour = CaireneStyle.far_colour(self, _proxy_colour, c)
		# (Jeddah's far blocks as warm as its near walls: styles/hijazi.gd.)
		if String(data.get("style", "")) == "hijazi":
			_proxy_colour = HijaziStyle.far_colour(_proxy_colour)
		var st: SurfaceTool = tools.get(key)
		if st == null and not server_only:
			st = SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			# (Each vertex carries its building's number + 1, for the shelling's collapse: collapse.gdshaderinc.)
			st.set_custom_format(0, SurfaceTool.CUSTOM_R_FLOAT)
			st.set_material(mat)
			tools[key] = st
		var fall_id := _open_fall(b, poly, h, faces, c, mat)
		_open_part(poly, faces, fall_id)
		_fall_cur = fall_id
		# (Kept by its first corner too: what is built on it later, its roof's coat and tanks,
		# carries it. Not written into its entry: what reads the entries hashes them, and a new key
		# moved the props of Riyadh's roofs.)
		if fall_id >= 0:
			_fall_by_corner[Vector2(b["poly"][0][0], b["poly"][0][1])] = fall_id
		if st:
			st.set_custom(0, Color(float(fall_id + 1), 0.0, 0.0, 0.0))
			st.set_meta("fall_tag", Color(float(fall_id + 1), 0.0, 0.0, 0.0))
		if kind == "roof":
			# A covered souq or a canopy: a roof slab over the street, open underneath.
			_extrude(st, faces, poly, h - 0.3, h, false)
			# On posts (it floated 6 m up over Riyadh's square with nothing under it): one at each
			# corner and about every CANOPY_POST metres along its edges, a little in from the edge.
			for i in poly.size():
				var a := poly[i]
				var e := poly[(i + 1) % poly.size()] - a
				var n := maxi(1, roundi(e.length() / CANOPY_POST))
				for k in n:
					var at := a + e * (float(k) / n)
					at += (c - at).normalized() * minf(0.35, (c - at).length() * 0.5)
					# Not on a street running under it (the bots walk the streets' lines: posts there
					# held Riyadh's bots up on their way to Masmak).
					if _near_street_line(at, POST_CLEAR) or _before_a_door(at):
						continue
					var q := POST_SIZE * 0.5
					_extrude(st, faces, PackedVector2Array([at + Vector2(-q, -q), at + Vector2(q, -q), at + Vector2(q, q), at + Vector2(-q, q)]), 0.0, h - 0.3, false)
					canopy_posts.append(at)
			continue
		var enter := kind == "house" and _enterable(poly, c) \
				and not (String(data.get("style", "")) == "damascene" and DamasceneStyle.closed(b))
		var door := door_edge(poly) if enter else -1
		if enter:
			# (Marked: inside it is indoors, whatever a ray up from the floor meets, see indoors.)
			b["entered"] = true
			_extrude_open(st, faces, poly, h, door, int(b["levels"]))
			if style_baghdadi and not server_only:
				_occluder_open(poly, minf(h, 3.4) if not _stair_for(poly, h, door).is_empty() else h, door)
			# (Its walls over the lanes standing out, styles/maghrebi.gd: with an upper floor one can
			# go up to, only the door's wall, the others' windows being open through them.)
			if String(data.get("style", "")) == "maghrebi":
				MaghrebiStyle.juts(self, st, faces, poly, h, int(b["levels"]), door if not _stair_for(poly, h, door).is_empty() else -1)
			entered.append(poly)
			entered_doors.append(door)
			var da := poly[door]
			var db := poly[(door + 1) % poly.size()]
			var dd := (db - da).normalized()
			var front := (da + db) * 0.5 + Vector2(dd.y, -dd.x) * 1.2
			_door_fronts.append(front)
			_doors_to_hang.append([(da + db) * 0.5, dd, Vector2(dd.y, -dd.x)])
			# (Taken out, added to and put back: a packed array is a value, and appending to the one
			# the dictionary handed out left every cell empty.)
			var dk := Vector2i(floori(front.x / DOOR_CELL), floori(front.y / DOOR_CELL))
			var cell: PackedVector2Array = _door_grid.get(dk, PackedVector2Array())
			cell.append(front)
			_door_grid[dk] = cell
		if not server_only:
			_contact_polys.append(poly)
		var walled := kind == "fort" and not enter and _walled_fort(st, faces, poly, h)
		var great := kind == "mosque" and _great_mosque(st, faces, poly)
		if walled:
			walled_forts.append(poly)
		elif great:
			great_mosques.append(poly)
		elif not enter and not great:
			# (An old Bur Dubai or Deira house round an open courtyard, past the fighting area: the
			# roof left open over it, styles/gulf.gd.)
			var court := GulfStyle.court_for(self, b, poly) if style_gulf and kind == "house" else Vector3.ZERO
			# (The modern districts' towers and blocks: a lobby or two open on their ground floor,
			# _modern_lobbies; Abu Dhabi's, Al-Olaya's and Al-Hamra's fighting areas had 16, 3 and no
			# building to go into, Dec 14.)
			var ground: PackedVector2Array = _lobby_tower(st, faces, poly, h, int(b["levels"])) \
					if style_modern and kind in ["house", "commercial"] else PackedVector2Array()
			if ground.is_empty():
				_extrude(st, faces, poly, 0.0, h, kind != "mosque" and kind != "worship", court)
			# (The Casbah's floors standing out over its lanes on timber logs: styles/maghrebi.gd.)
			if kind == "house" and String(data.get("style", "")) == "maghrebi":
				MaghrebiStyle.juts(self, st, faces, poly, h, int(b["levels"]))
			if not server_only and not kind in ["mosque", "worship", "fort"]:
				_occluder_walls(poly if ground.is_empty() else ground, h)
		_proxy(poly, 0.0, h, not kind in ["mosque", "fort", "worship"])
		if String(data.get("style", "")) == "cairene":
			CaireneStyle.roof_far(self, poly, h, kind, int(b["levels"]))
		if st and String(data.get("style", "")) == "najdi" and kind != "mosque" and not walled and not great:
			_crenellate(st, poly, h + PARAPET)
		# Damascus: thin courses of dark stone (ablaq) along the foot of the mosques', churches' and
		# public buildings' walls, in their own stone (DamasceneStyle.paint_ablaq).
		if st and kind in ["mosque", "public", "worship"] and not great and String(data.get("style", "")) == "damascene" and DamasceneStyle.painted_ablaq(data):
			DamasceneStyle.paint_ablaq(self, st, poly, h)
		# Gulf houses: a wind tower on about a third of the middling ones (chosen by place, so
		# every machine picks the same).
		var foot := absf(_area(poly))
		var towers_new := false
		if st and kind == "fort" and not walled:
			_fort(st, faces, poly, h)
		if st and String(data.get("style", "")) == "gulf" and kind == "house" and GulfStyle.wind_tower(b, c, foot):
			_wind_tower(st, faces, poly, h)
			towers_new = true
		# (The modern districts' glass towers: their curtain walls are the wall's shader alone,
		# styles/gulf_glass.gdshader, no windows' geometry.)
		if not server_only and own_landmark == "" and not (style_modern and not enter and GulfStyle.curtain(b)):
			# The windows, doors and the like are drawn later on worker threads (see
			# _start_facades): about 9 of Cairo's 12 s of building.
			var fc := DamasceneStyle.FACADE_CHUNK if String(data.get("style", "")) == "damascene" else CHUNK
			var key_w := "%d_%d_w" % [floori(c.x / fc), floori(c.y / fc)]
			if not _facade_jobs.has(key_w):
				_facade_jobs[key_w] = []
			(_facade_jobs[key_w] as Array).append([poly, h, int(b["levels"]), kind, enter, enter and not _stair_for(poly, h, door).is_empty(), door,
				not walled and not great, _towers[_towers.size() - 1] if towers_new else [], fall_id])
		# Every house of worship, a church as a mosque (the owner, Dec 12: "سوى مساجد او كنائس"):
		# closed, no fighting there and no one on it (out_of_mosque puts them down outside).
		if kind == "mosque" or kind == "worship":
			no_combat.append(poly)
			var mbox := Rect2(poly[0], Vector2.ZERO)
			for mq in poly:
				mbox = mbox.expand(mq)
			_no_combat_boxes.append(mbox.grow(0.01))
			if kind == "mosque" and not server_only and not great and own_landmark == "":
				_mosque_top(st, poly, h)
		if own_landmark != "":
			OwnLandmarks.dress(self, own_landmark, st, poly, h)
		elif kind == "worship" and String(data.get("style", "")) == "cairene":
			CaireneStyle.close_worship(self, poly)
	_close_fall(faces)
	_close_part(faces)
	_fall_cur = -1
	_solid_buildings(faces)
	_proxy_key = ""
	_hang_doors()
	_fall_looks()
	for key: String in tools:
		var st: SurfaceTool = tools[key]
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		# Both sides cast: a wall faces out only, so the one turned from the sun cast nothing, and a
		# street's shadow ended at the roof's far edge with the parapet's merlons' shadows standing
		# apart from it on the sunlit ground (the QA look review, Riyadh's Al Thahira on Low, Dec 21).
		# The same draws.
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		add_child(mi)
		_detail_nodes.append(mi)
		_proxy_centres[key] = mi.mesh.get_aabb().get_center()


## Walls round `poly` (counter-clockwise seen from above, in X/Z) from y0 to y1, a flat roof
## and, with `parapet`, a low wall standing round the roof's edge. Faces go into the mesh (when
## `st` is given) and into `faces` for collision.
## The wall from `a` to `b` in its houses (HousePaint.cuts): drawn only.
func _wall_houses(st: SurfaceTool, a: Vector2, b: Vector2, y0: float, top: float, cuts: PackedFloat32Array) -> void:
	var whole := _tint
	var dir := (b - a).normalized()
	var from := 0.0
	var none := PackedVector3Array()
	for k in cuts.size() + 1:
		var to := cuts[k] if k < cuts.size() else a.distance_to(b)
		var p := a + dir * from
		var q := a + dir * to
		var c := (p + q) * 0.5
		_tint = _house_shade(c, whole)
		_quad(st, none, Vector3(q.x, y0, q.y), Vector3(p.x, y0, p.y), Vector3(p.x, top, p.y), Vector3(q.x, top, q.y))
		from = to
	_tint = whole


func _house_shade(c: Vector2, whole: Color) -> Color:
	if HousePaint.painted(data):
		return HousePaint.paint(data, c)
	match String(data.get("style", "")):
		"gulf":
			return GulfStyle.paint(c)
		"maghrebi":
			return whole
	return _building_tint(c)


func _extrude(st: SurfaceTool, faces: PackedVector3Array, poly: PackedVector2Array, y0: float, y1: float, parapet: bool, court := Vector3.ZERO) -> void:
	var top := y1 + (PARAPET if parapet else 0.0)
	var n := poly.size()
	for i in n:
		var a := poly[i]
		var b := poly[(i + 1) % n]
		# Wound from b to a: from a to b (as it was) the walls faced inwards, so from outside a
		# building's near walls were not drawn and its far walls and ceiling were seen through, the
		# windows standing in the air (the owner's phone, Oct 31: a mosque and a 41-floor tower in
		# Abu Dhabi; a small house's far wall a few metres behind its windows passed for its front).
		var p0 := Vector3(b.x, y0, b.y)
		var p1 := Vector3(a.x, y0, a.y)
		var p2 := Vector3(a.x, top, a.y)
		var p3 := Vector3(b.x, top, b.y)
		# (A long block's wall drawn as the houses in it, each its own shade; what stops a bullet whole.)
		var cuts := HousePaint.cuts(a, b) if st and _cut_walls and parapet else PackedFloat32Array()
		if not cuts.is_empty():
			_quad(null, faces, p0, p1, p2, p3)
			_wall_houses(st, a, b, y0, top, cuts)
			continue
		_quad(st, faces, p0, p1, p2, p3)
	if court.z > 0.0:
		# (Its roof round a courtyard's opening, GulfStyle.court_for: the pieces about it.)
		var whole := poly.duplicate()
		if Geometry2D.is_polygon_clockwise(whole):
			whole.reverse()
		GulfStyle.court_faces(faces, court, y1)
		for piece: PackedVector2Array in GulfStyle.cut_well([whole], Vector2(court.x, court.y), court.z):
			var pt := Geometry2D.triangulate_polygon(piece)
			for k in range(0, pt.size(), 3):
				var a := Vector3(piece[pt[k]].x, y1, piece[pt[k]].y)
				var b := Vector3(piece[pt[k + 1]].x, y1, piece[pt[k + 1]].y)
				var cc := Vector3(piece[pt[k + 2]].x, y1, piece[pt[k + 2]].y)
				if (b - a).cross(cc - a).y > 0.0:
					var t := b
					b = cc
					cc = t
				faces.append_array(PackedVector3Array([a, b, cc]))
				if st:
					for v: Vector3 in [a, b, cc]:
						st.set_color(_tint)
						st.set_normal(Vector3.UP)
						st.add_vertex(v)
	var tris := Geometry2D.triangulate_polygon(poly) if court.z <= 0.0 else PackedInt32Array()
	for k in range(0, tris.size(), 3):
		# (Wound to face up: it faced down, so standing on a roof the owner saw the street 15 m
		# under his feet, Nov 1; measured: every roof triangle of Deira's houses faced down.)
		var t := [poly[tris[k]], poly[tris[k + 1]], poly[tris[k + 2]]]
		var roof := PackedVector3Array([Vector3(t[0].x, y1, t[0].y), Vector3(t[1].x, y1, t[1].y), Vector3(t[2].x, y1, t[2].y)])
		faces.append_array(roof)
		if st:
			for v in roof:
				st.set_color(_tint)
				st.set_normal(Vector3.UP)
				st.add_vertex(v)
	if parapet and st:
		# The parapet's inner face, a little in from the edge (walking on the roof hits it).
		var inner := Geometry2D.offset_polygon(poly, -0.25)
		if inner.size() == 1:
			var ip: PackedVector2Array = inner[0]
			for i in ip.size():
				var a := ip[i]
				var b := ip[(i + 1) % ip.size()]
				# (Wound from a to b, the other way from the walls above: it faces in, over the roof.)
				_quad(st, PackedVector3Array(), Vector3(a.x, y1, a.y), Vector3(b.x, y1, b.y), Vector3(b.x, top, b.y), Vector3(a.x, top, a.y))
		# A coping along the parapet's top in the whitewashed towns, near the fighting: a band
		# standing a hand out from the wall, its underside in shade (the roofs' edges were bare
		# box corners; the owner, Nov 16: "the houses").
		if String(data.get("style", "")) == "maghrebi" and _centroid(poly).distance_to(_play_centre) < area_half + COPING_REACH:
			var out_ring := Geometry2D.offset_polygon(poly, COPING_OUT)
			if out_ring.size() == 1 and (out_ring[0] as PackedVector2Array).size() == n:
				var op: PackedVector2Array = out_ring[0]
				var none := PackedVector3Array()
				var low := top - COPING_DEEP
				for i in op.size():
					var a := op[i]
					var b := op[(i + 1) % op.size()]
					var mid := Vector3((a.x + b.x) * 0.5, 0.0, (a.y + b.y) * 0.5)
					var c2 := _centroid(poly)
					var outward := (mid - Vector3(c2.x, 0.0, c2.y)).normalized()
					# Its face, its underside and its top.
					_quad_facing(st, none, Vector3(a.x, low, a.y), Vector3(b.x, low, b.y), Vector3(b.x, top + 0.02, b.y), Vector3(a.x, top + 0.02, a.y), outward, Color(0.97, 0.97, 0.97))
					var ia := a.lerp(c2, 0.02) - Vector2(outward.x, outward.z) * COPING_OUT
					var ib := b.lerp(c2, 0.02) - Vector2(outward.x, outward.z) * COPING_OUT
					_quad_facing(st, none, Vector3(a.x, low, a.y), Vector3(b.x, low, b.y), Vector3(ib.x, low, ib.y), Vector3(ia.x, low, ia.y), Vector3.DOWN, Color(0.7, 0.7, 0.72))
					_quad_facing(st, none, Vector3(a.x, top + 0.02, a.y), Vector3(b.x, top + 0.02, b.y), Vector3(ib.x, top + 0.02, ib.y), Vector3(ia.x, top + 0.02, ia.y), Vector3.UP, Color(0.97, 0.97, 0.97))
			# A horn on each square corner of the roof's wall, as the old whitewashed houses of the
			# Maghreb have: the roofs' line against the sky was a row of flat box tops.
			for i in n:
				var prev := poly[(i + n - 1) % n]
				var at := poly[i]
				var next := poly[(i + 1) % n]
				if at.distance_to(prev) < HORN_WALL or at.distance_to(next) < HORN_WALL:
					continue
				var d0 := (prev - at).normalized()
				var d1 := (next - at).normalized()
				# (Counter-clockwise: an outer corner turns left; near enough square.)
				if (at - prev).cross(next - at) <= 0.0 or absf(d0.dot(d1)) > 0.35:
					continue
				var base := [at, at + d0 * HORN_WIDE, at + (d0 + d1) * HORN_WIDE, at + d1 * HORN_WIDE]
				var peak := at + (d0 + d1) * HORN_WIDE * 0.3
				var apex := Vector3(peak.x, top + HORN_TALL, peak.y)
				var heart := Vector3(peak.x, top, peak.y)
				for k in 4:
					var q0 := Vector3(base[k].x, top, base[k].y)
					var q1 := Vector3(base[(k + 1) % 4].x, top, base[(k + 1) % 4].y)
					var nrm := (apex - q0).cross(q1 - q0).normalized()
					var tri := [q0, q1, apex]
					# (A triangle is seen from the side away from (b - a) x (c - a), see _tri; it
					# was taken the other way, and the horns were seen from inside.)
					if nrm.dot((q0 + q1) * 0.5 - heart) < 0.0:
						tri = [q1, q0, apex]
						nrm = -nrm
					for v: Vector3 in tri:
						st.set_color(_tint)
						st.set_normal(nrm)
						st.add_vertex(v)


const HORN_WALL := 1.6
const HORN_WIDE := 0.34
const HORN_TALL := 0.5
const COPING_OUT := 0.07
const COPING_DEEP := 0.14
const COPING_REACH := 70.0


## Houses in the fighting area that can be entered: footprints of 14-1200 m² with at most 14
## corners and a wall long enough for a door that faces open ground (see door_edge). (Every
## other one used to be left shut, and the door had to be on the longest wall: a player found
## few houses to go into; then only 30-250 m² with 8 corners: 39% open, the owner, Nov 4: "let me
## go into any house".)
const ENTER_SMALLEST := 14.0
const ENTER_LARGEST := 1200.0
const ENTER_CORNERS := 14
## Open ground a doorway needs in front of it (metres): a lane wide enough to walk down.
const DOOR_FRONT := 2.2
## Things lying in an open house (_loot_places): one more for every LOOT_PER_AREA m² of its
## floor, LOOT_PER_HOUSE at most (the owner, Nov 4: "every house with resources in it").
const LOOT_PER_AREA := 60.0
const LOOT_PER_HOUSE := 4
func _enterable(poly: PackedVector2Array, c: Vector2) -> bool:
	if absf(c.x - _play_centre.x) > play_half().x - 4.0 or absf(c.y - _play_centre.y) > play_half().y - 4.0:
		return false
	var foot := absf(_area(poly))
	# (Any house the owner can walk up to, Nov 4: "let me go into any house". From 14 m² up to a big
	# block's ground floor, 1,200 m²; it was 30-250 m² and 8 corners: 39% of the fighting area's
	# houses opened, none in Olaya.)
	if foot < ENTER_SMALLEST or foot > ENTER_LARGEST or poly.size() > ENTER_CORNERS:
		return false
	if door_edge(poly) < 0:
		return false
	# Not when another footprint cuts well into it (its walls would stand inside the house);
	# neighbours drawn by the two sources overlap a little along shared walls, which is fine.
	var limit := maxf(3.0, 0.08 * foot)
	for e: Array in _near(c):
		var other: PackedVector2Array = e[1]
		# Itself (the copy in the index may run the other way round).
		if _centroid(other).distance_to(c) < 0.01:
			continue
		var shared := 0.0
		for piece in Geometry2D.intersect_polygons(poly, other):
			shared += absf(_area(piece))
		if shared > limit:
			return false
	return true


## The wall of a house for its doorway: the longest one at least 3 m long with open ground in
## front of its middle for 3 m (a lane narrower than that has no doorways onto it), no other
## footprint just inside it and no city wall in front; -1 if none.
func door_edge(poly: PackedVector2Array) -> int:
	var order := range(poly.size())
	order.sort_custom(func(x: int, y: int) -> bool:
		return poly[x].distance_to(poly[(x + 1) % poly.size()]) > poly[y].distance_to(poly[(y + 1) % poly.size()]))
	for i: int in order:
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		if a.distance_to(b) < 2.0:
			return -1
		var dir := (b - a).normalized()
		var out := Vector2(dir.y, -dir.x)
		var mid := (a + b) * 0.5
		if not _open_in_front(mid, dir, out):
			continue
		# Nor another footprint reaching inside, just behind the doorway, nor a city wall in front.
		if _in_other_building(mid - out * 0.4, poly) or _in_other_building(mid - out * 1.2, poly):
			continue
		# (From 1.2 m inside too: Algiers' Casbah wall runs 1.4 m inside a 42 m house front drawn
		# over it, and its face stood 0.4 m behind the doorway.)
		if _near_wall(mid - out * 1.2, mid + out * 3.1, 1.3):
			continue
		# The house deep enough behind the doorway to step in, and the street in front inside the
		# fighting area (not up against its invisible edge).
		if not Geometry2D.is_point_in_polygon(mid - out * 1.2, poly):
			continue
		var front := mid + out * 3.1 - _play_centre
		if absf(front.x) > play_half().x - 0.6 or absf(front.y) > play_half().y - 0.6:
			continue
		return i
	return -1


func _by_a_door(spot: Vector2) -> bool:
	return _door_distance(spot) < 2.4


## How far the nearest doorway's front is from `p`, up to DOOR_CELL metres (INF beyond). (From
## the doorways by cells: going through all of them for each of thousands of places by the walls
## took most of a second of a big area's loading.)
func _door_distance(p: Vector2) -> float:
	var best := INF
	var c := Vector2i(floori(p.x / DOOR_CELL), floori(p.y / DOOR_CELL))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for f: Vector2 in _door_grid.get(c + Vector2i(dx, dz), PackedVector2Array()):
				best = minf(best, f.distance_to(p))
	return best


## No footprint in the 1.2 x DOOR_FRONT strip in front of a doorway (sampled every 0.35 m: a corner of a
## neighbour can poke into it between coarser samples).
func _open_in_front(mid: Vector2, dir: Vector2, out: Vector2) -> bool:
	for k in int(DOOR_FRONT / 0.35) + 1:
		for side: float in [-0.55, 0.0, 0.55]:
			if _in_building(mid + out * (0.3 + k * 0.35) + dir * side):
				return false
	return true


## True when `p` is inside a footprint other than `own`.
func _in_other_building(p: Vector2, own: PackedVector2Array) -> bool:
	var c := _centroid(own)
	for e: Array in _near(p):
		if _centroid(e[1]).distance_to(c) > 0.01 and (e[0] as Rect2).grow(0.5).has_point(p) and Geometry2D.is_point_in_polygon(p, e[1]):
			return true
	return false


## True when a city wall comes within `r` metres of the segment from `p` to `q`.
func _near_wall(p: Vector2, q: Vector2, r: float) -> bool:
	if _wall_segs.is_empty() and not data.get("walls", []).is_empty():
		for w: Dictionary in data["walls"]:
			var pts: Array = w["pts"]
			for i in pts.size() - 1:
				var a := Vector2(pts[i][0], pts[i][1])
				var b := Vector2(pts[i + 1][0], pts[i + 1][1])
				_wall_segs.append([a, b, Rect2(a, Vector2.ZERO).expand(b)])
	var span := Rect2(p, Vector2.ZERO).expand(q).grow(r)
	for seg: Array in _wall_segs:
		if not span.intersects((seg[2] as Rect2).grow(0.01)):
			continue
		var hits := Geometry2D.get_closest_points_between_segments(p, q, seg[0], seg[1])
		if (hits[0] as Vector2).distance_to(hits[1]) < r:
			return true
	return false


static func _longest_edge(poly: PackedVector2Array) -> int:
	var best := 0
	for i in poly.size():
		if poly[i].distance_to(poly[(i + 1) % poly.size()]) > poly[best].distance_to(poly[(best + 1) % poly.size()]):
			best = i
	return best


## The corners of an open house's wall piece from `p` to `q` (along the outline, as the map keeps
## it) between heights `y0` and `y1`, wound to be seen from outside (_quad), as _extrude's are: from
## q to p. (Wound from p to q until Nov 27, the open houses' outer walls faced in: from outside the
## street saw their inside faces up to the ceiling, lit as rooms, and above that nothing but the
## parapet, windows and rain spouts standing in the air, the wall's collision still there; from
## inside, the outer walls' plaster. `open_wall(q, p, ...)` is the inside face.)
static func open_wall(p: Vector2, q: Vector2, y0: float, y1: float) -> Array:
	return [Vector3(q.x, y0, q.y), Vector3(p.x, y0, p.y), Vector3(p.x, y1, p.y), Vector3(q.x, y1, q.y)]


## An enterable house: the walls of _extrude with a doorway (1.2 x 2.3 m) in the middle of wall
## `door`, the same walls seen from inside (lit as an interior: vertex alpha 0) up to a solid
## ceiling at one storey (or the roof, if lower), the roof and parapet above.
func _extrude_open(st: SurfaceTool, faces: PackedVector3Array, poly: PackedVector2Array, h: float, door: int, levels := 1) -> void:
	var top := h + PARAPET
	var ceil_y := minf(h, 3.4)
	# (Limewash gone cream indoors where the houses wear paint: through an upstairs window pure white read as a
	# blank panel stuck on the wall.)
	var limed := String(data.get("style", "")) == "gulf" or (HousePaint.painted(data) and _tint != Color.WHITE)
	var inside := Color(0.80, 0.72, 0.60, 0) if HousePaint.OWN and limed else Color(1, 1, 1, 0)
	var n := poly.size()
	var none := PackedVector3Array()
	# Two storeys (a four-cornered house 6.4 m or taller, the wall across from the door long
	# enough): a stair up along that wall to an opening in the floor above.
	var stair := _stair_for(poly, h, door)
	var upper := not stair.is_empty()
	var inner_top := h if upper else ceil_y
	for i in n:
		var a := poly[i]
		var b := poly[(i + 1) % n]
		var pieces: Array = [[a, b, 0.0, top]]
		if i == door:
			var mid := (a + b) * 0.5
			var d := (b - a).normalized() * 0.6
			pieces = [[a, mid - d, 0.0, top], [mid + d, b, 0.0, top], [mid - d, mid + d, 2.3, top]]
		elif upper:
			# Upstairs windows open through the wall, where the facade has its windows.
			var wins := _upper_windows(poly, i, h, levels)
			if not wins.is_empty():
				var dir := (b - a).normalized()
				var wy0: float = wins[0][1]
				var wy1: float = wy0 + float(wins[0][2])
				pieces = [[a, b, 0.0, wy0], [a, b, wy1, top]]
				var t := 0.0
				for wn: Array in wins:
					var half_w := float(wn[3]) * 0.5
					pieces.append([a + dir * t, a + dir * (float(wn[0]) - half_w), wy0, wy1])
					t = float(wn[0]) + half_w
				pieces.append([a + dir * t, b, wy0, wy1])
		for pc: Array in pieces:
			var p: Vector2 = pc[0]
			var q: Vector2 = pc[1]
			var y0: float = pc[2]
			var y1: float = pc[3]
			var outer := open_wall(p, q, y0, y1)
			_quad(st, faces, outer[0], outer[1], outer[2], outer[3])
			# The inside face, as far up as the ceiling (or the roof, with an upper floor).
			if st and y0 < inner_top:
				var inner := open_wall(q, p, y0, inner_top)
				_quad(st, none, inner[0], inner[1], inner[2], inner[3], inside)
	# Up to the roof from the upper floor, along the door's wall, when there is room beside the
	# first stair (flat Arab roofs are lived on: a second flight and an opening in the roof).
	# (Not in a tall house: one flight climbs at most ROOF_RISE.)
	var to_roof := _stair_for(poly, h, door, door) if upper and h - ceil_y <= ROOF_RISE else {}
	# The roof over everything; with an upper floor its underside is that floor's ceiling.
	var roof_slabs: Array = [poly]
	if not to_roof.is_empty():
		roof_slabs = Geometry2D.clip_polygons(poly, to_roof["hole"])
	for rs: PackedVector2Array in roof_slabs:
		if Geometry2D.is_polygon_clockwise(rs):
			continue
		_flat(st, faces, rs, h, true, _tint)
		if upper:
			_flat(st, none, rs, h, false, inside)
	if not to_roof.is_empty():
		_stair_steps(st, faces, to_roof, h, ceil_y)
	# The ceiling of the ground floor (with the stair's opening cut out of it, when there is
	# one): seen from below, and from above as the upper floor.
	var slabs: Array = [poly]
	if upper:
		slabs = Geometry2D.clip_polygons(poly, stair["hole"])
	for slab: PackedVector2Array in slabs:
		if Geometry2D.is_polygon_clockwise(slab):
			continue
		_flat(st, faces, slab, ceil_y, false, inside)
		if upper:
			_flat(st, none, slab, ceil_y, true, inside)
	if upper:
		stair["poly"] = poly
		stair["h"] = h
		stair["levels"] = levels
		_stair_steps(st, faces, stair, ceil_y)
	var spots_from := house_spots.size()
	_add_house_spots(poly, door, stair, ceil_y, levels, h, to_roof)
	# (Baghdad's rooms have their own: tiles, paint, a wardrobe, the television..., styles/baghdadi_home.gd.)
	if String(data.get("style", "")) == "baghdadi":
		BaghdadiHome.furnish(self, st != null and not MapKit.bare, poly, door, stair, ceil_y, house_spots.slice(spots_from), h, levels)
	elif st:
		_furnish(poly, door, stair)
	if st:
		var ring := Geometry2D.offset_polygon(poly, -0.25)
		if ring.size() == 1:
			var ip: PackedVector2Array = ring[0]
			for i in ip.size():
				var a2 := ip[i]
				var b2 := ip[(i + 1) % ip.size()]
				_quad(st, none, Vector3(b2.x, h, b2.y), Vector3(a2.x, h, a2.y), Vector3(a2.x, top, a2.y), Vector3(b2.x, top, b2.y))


## The modern towers' ground-floor lobbies: on a tower or block of three floors or more in the
## fighting area, a lobby LOBBY_WIDE metres across (less on a shorter wall) and as deep as the
## building allows (LOBBY_DEEP), open to the street on each long wall with open ground in front
## (as a house's doorway, door_edge), up to LOBBY_MOST a building and LOBBY_APART apart. Its
## ceiling is the first floor's (3.4 to 4.8 m). Players and bots go in; things lie in it as in an
## open house (_add_house_spots), and a reception desk at the back of a deep one is cover.
## (Dec 14: in Abu Dhabi's fighting area 16 buildings could be entered, in Al-Olaya's 3 and in
## Al-Hamra's none, against Old Riyadh's 432: the big footprints, 1,500 to 42,000 m2, were past
## an open house's size. Loot indoors: 54, 8 and 0 things against Old Riyadh's 1,103.)
const LOBBY_WIDE := 14.0
const LOBBY_NARROW := 6.0
const LOBBY_DEEP := [12.0, 9.0, 7.0, 5.5]
const LOBBY_EDGE := 10.0
const LOBBY_MOST := 4
const LOBBY_APART := 30.0
## Every so many metres of a building's walls one lobby (and one at least).
const LOBBY_EVERY := 90.0
## The lobby floor's tint on its wall's stone (a lighter polished floor, lit as an interior).
const LOBBY_FLOOR := Color(0.8, 0.8, 0.82, 0.0)


## The lobbies a modern building opens on its ground floor (none outside the fighting area or under
## three floors): [[wall, from, to, floor (its first wall on the street), ceiling height], ...].
func _modern_lobbies(poly: PackedVector2Array, h: float, levels: int) -> Array:
	var floors := clampi(levels, 1, 40)
	if floors < 3 or h < 9.0:
		return []
	var box := Rect2(poly[0], Vector2.ZERO)
	for p in poly:
		box = box.expand(p)
	var area := Rect2(_play_centre - play_half(), play_half() * 2.0)
	if not area.intersects(box):
		return []
	var foot := absf(_area(poly))
	if foot < 120.0:
		return []
	var ceil_y := clampf(h / floors, 3.4, 4.8)
	var n := poly.size()
	var perimeter := 0.0
	var order: Array = []
	for i in n:
		var len_i := poly[i].distance_to(poly[(i + 1) % n])
		perimeter += len_i
		if len_i >= LOBBY_EDGE:
			order.append(i)
	order.sort_custom(func(x: int, y: int) -> bool:
		return poly[x].distance_to(poly[(x + 1) % n]) > poly[y].distance_to(poly[(y + 1) % n]))
	var most := clampi(floori(perimeter / LOBBY_EVERY), 1, LOBBY_MOST)
	var out_list: Array = []
	var fronts := PackedVector2Array()
	for i: int in order:
		if out_list.size() >= most:
			break
		var a := poly[i]
		var b := poly[(i + 1) % n]
		var edge := a.distance_to(b)
		var dir := (b - a) / edge
		var out := Vector2(dir.y, -dir.x)
		var mid := (a + b) * 0.5
		if fronts.size() > 0 and Array(fronts).any(func(f: Vector2) -> bool: return f.distance_to(mid) < LOBBY_APART):
			continue
		if not _open_in_front(mid, dir, out) or _near_wall(mid - out * 1.2, mid + out * 3.1, 1.3):
			continue
		if _in_water(mid + out * 2.0) or _in_water(mid + out * 4.0):
			continue
		var wide := clampf(edge - 4.0, LOBBY_NARROW, LOBBY_WIDE)
		var t0 := edge * 0.5 - wide * 0.5
		var t1 := edge * 0.5 + wide * 0.5
		var fa := a + dir * t0
		var fb := a + dir * t1
		# The lobby and the street in front of it inside the fighting area (not up against its edge).
		var inner_area := area.grow(-1.5)
		if not inner_area.has_point(fa + out * 3.1) or not inner_area.has_point(fb + out * 3.1):
			continue
		for deep: float in LOBBY_DEEP:
			var room := PackedVector2Array([fa, fb, fb - out * deep, fa - out * deep])
			if not _lobby_fits(room, poly) or not inner_area.has_point(room[2]) or not inner_area.has_point(room[3]):
				continue
			out_list.append([i, t0, t1, room, ceil_y])
			fronts.append(mid)
			break
	return out_list


## True when a lobby's floor lies inside its own building (a little off its other walls) and in
## no other.
func _lobby_fits(room: PackedVector2Array, poly: PackedVector2Array) -> bool:
	var inner := Geometry2D.offset_polygon(room, -0.05)
	if inner.size() != 1:
		return false
	var shrunk: PackedVector2Array = inner[0]
	var inside := 0.0
	for piece in Geometry2D.intersect_polygons(shrunk, poly):
		inside += absf(_area(piece))
	if inside < absf(_area(shrunk)) * 0.995:
		return false
	# The back corners at least 0.6 m in from every other wall of the building.
	for k in [2, 3]:
		var p := room[k]
		for j in poly.size():
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, poly[j], poly[(j + 1) % poly.size()])) < 0.6:
				return false
	var c := _centroid(room)
	for e: Array in _near(c):
		var other: PackedVector2Array = e[1]
		if _centroid(other).distance_to(_centroid(poly)) < 0.01:
			continue
		if not (e[0] as Rect2).intersects(Rect2(room[0], Vector2.ZERO).expand(room[1]).expand(room[2]).expand(room[3])):
			continue
		var shared := 0.0
		for piece in Geometry2D.intersect_polygons(shrunk, other):
			shared += absf(_area(piece))
		if shared > 0.5:
			return false
	return true


## A modern tower with its lobbies (_modern_lobbies): its walls from the lobbies' ceiling up as
## _extrude's, under them the ground floor's walls round the footprint less the lobbies (their
## inner walls lit as an interior), each lobby's ceiling, two columns across a wide one's front and
## a reception desk at the back of a deep one. Returns that ground floor's outline (for its
## occluder: none in front of a lobby), or nothing when it has no lobby (drawn as before).
func _lobby_tower(st: SurfaceTool, faces: PackedVector3Array, poly: PackedVector2Array, h: float, levels: int) -> PackedVector2Array:
	var list := _modern_lobbies(poly, h, levels)
	if list.is_empty():
		return PackedVector2Array()
	# The ground floor less each lobby (cut a metre past the wall); a lobby that splits it or leaves
	# a hole is dropped.
	var ground := poly
	var kept: Array = []
	for lob: Array in list:
		var room: PackedVector2Array = lob[3]
		var out := (room[0] - room[3]).normalized()
		var cut := PackedVector2Array([room[0] + out, room[1] + out, room[2], room[3]])
		var pieces := Geometry2D.clip_polygons(ground, cut)
		if pieces.size() != 1 or Geometry2D.is_polygon_clockwise(pieces[0]):
			continue
		ground = pieces[0]
		kept.append(lob)
	if kept.is_empty():
		return PackedVector2Array()
	var ceil_y: float = kept[0][4]
	var inside := Color(1, 1, 1, 0)
	var none := PackedVector3Array()
	_extrude(st, faces, poly, ceil_y, h, true)
	var n := ground.size()
	for i in n:
		var a := ground[i]
		var b := ground[(i + 1) % n]
		var on_wall := _on_outline((a + b) * 0.5, poly)
		_quad(st, faces, Vector3(b.x, 0.0, b.y), Vector3(a.x, 0.0, a.y), Vector3(a.x, ceil_y, a.y), Vector3(b.x, ceil_y, b.y),
			Color.WHITE if on_wall else inside)
	var spans: Array = []
	for lob: Array in kept:
		var room: PackedVector2Array = lob[3]
		var wide := room[0].distance_to(room[1])
		var deep := room[1].distance_to(room[2])
		var dir := (room[1] - room[0]) / wide
		var out := Vector2(dir.y, -dir.x)
		_flat(st, faces, room, ceil_y, false, inside)
		# Its floor in the wall's stone, a hand over the ground (seen only: no step at the way in).
		_flat(st, none, room, 0.03, true, LOBBY_FLOOR)
		# Two columns a third of the way across a wide front, 1.2 m in.
		if wide >= 10.0:
			for third: float in [1.0 / 3.0, 2.0 / 3.0]:
				var at := room[0] + dir * (wide * third) - out * 1.2
				var q := 0.35
				_extrude(st, faces, PackedVector2Array([at + Vector2(-q, -q), at + Vector2(q, -q), at + Vector2(q, q), at + Vector2(-q, q)]), 0.0, ceil_y, false)
		# A reception desk at the back of a deep one (chest high: cover).
		if deep >= 9.0 and wide >= 10.0:
			var half := minf(2.0, wide * 0.15)
			var dm := (room[0] + room[1]) * 0.5 - out * (deep - 1.5)
			var desk := PackedVector2Array([dm - dir * half + out * 0.4, dm + dir * half + out * 0.4, dm + dir * half - out * 0.4, dm - dir * half - out * 0.4])
			if Geometry2D.is_polygon_clockwise(desk):
				desk.reverse()
			_extrude(st, faces, desk, 0.0, 1.1, false)
		lobbies.append(room)
		_add_house_spots(room, 0, {}, ceil_y, 1, h)
		# Its front kept clear as a doorway's (cover, cars and posts keep out of its way).
		var front := (room[0] + room[1]) * 0.5 + out * 1.2
		_door_fronts.append(front)
		var dk := Vector2i(floori(front.x / DOOR_CELL), floori(front.y / DOOR_CELL))
		var cell: PackedVector2Array = _door_grid.get(dk, PackedVector2Array())
		cell.append(front)
		_door_grid[dk] = cell
		spans.append([lob[0], lob[1], lob[2]])
	_lobby_spans[_lobby_key(poly)] = spans
	return ground


static func _lobby_key(poly: PackedVector2Array) -> Vector2i:
	return Vector2i(roundi(poly[0].x * 10.0), roundi(poly[0].y * 10.0))


## True when `p` lies on the outline of `poly` (within 5 cm).
static func _on_outline(p: Vector2, poly: PackedVector2Array) -> bool:
	for j in poly.size():
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, poly[j], poly[(j + 1) % poly.size()])) < 0.05:
			return true
	return false


## The lobby spans along wall `i` of a lobby tower (_lobby_spans), or none.
func _lobby_spans_on(spans: Array, i: int) -> Array:
	return spans.filter(func(s: Array) -> bool: return int(s[0]) == i)


static func _in_spans(spans: Array, t: float, margin: float) -> bool:
	for s: Array in spans:
		if t > float(s[1]) - margin and t < float(s[2]) + margin:
			return true
	return false


## The windows the facade draws on the first floor of wall `i` (its plain ones: the mashrabiyas
## of Cairo and Damascus stay closed), as [distance along the wall from its first corner, sill
## height, height, width]; none on a wall against a neighbour or a wall too short.
func _upper_windows(poly: PackedVector2Array, i: int, h: float, levels: int) -> Array:
	var w: Array = WINDOWS.get(String(data.get("style", "najdi")), WINDOWS["najdi"])
	var floors := clampi(levels, 1, 40)
	if floors < 2:
		return []
	var a := poly[i]
	var b := poly[(i + 1) % poly.size()]
	var edge := a.distance_to(b)
	if edge < 2.2:
		return []
	var dir := (b - a) / edge
	if _in_building((a + b) * 0.5 + Vector2(dir.y, -dir.x) * 1.2):
		return []
	var floor_h := h / floors
	var y0: float = floor_h + float(w[2])
	if y0 + float(w[1]) > h - 0.3:
		return []
	var count := floori((edge - 1.0) / float(w[3]))
	var out: Array = []
	for k in count:
		if String(data.get("style", "")) in BAY_STYLES and k % 2 == 0 and CaireneStyle.bays(self):
			continue
		var t := (k + 0.5) / count * edge
		# Not where a neighbour stands right outside this window (near a wall's end).
		if _in_building(a + dir * t + Vector2(dir.y, -dir.x) * 0.7):
			continue
		out.append([t, y0, float(w[1]), float(w[0])])
	return out


## Furnishes an open house's ground floor as a majlis: floor cushions with back rests along each
## wall long enough (2 m) but the doorway's and the stair's, 0.6 m clear of the corners; and a rug
## in the middle of the room, half its size or less. Seen only (no collision): nobody is held up
## and the room's middle, where the townspeople shelter, stays open to walk through. Big halls too
## (they were left bare over 250 m2; every house opens now). Colours: one fabric a house, one rug a house, from palettes.
func _furnish(poly: PackedVector2Array, door: int, stair: Dictionary) -> void:
	if absf(_area(poly)) > ENTER_LARGEST:
		return
	var inner_rooms := Geometry2D.offset_polygon(poly, -0.05)
	if inner_rooms.size() != 1:
		return
	var room: PackedVector2Array = inner_rooms[0]
	var h := hash(Vector2i(roundi(poly[0].x * 10.0), roundi(poly[0].y * 10.0)))
	var fabrics := [Color(0.78, 0.16, 0.12), Color(0.62, 0.1, 0.16), Color(0.26, 0.46, 0.3), Color(0.86, 0.6, 0.2), Color(0.26, 0.34, 0.62)]
	var fabric: Color = fabrics[h % fabrics.size()]
	var stair_wall := (door + 2) % 4 if not stair.is_empty() else -1
	var n := poly.size()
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
		var count := int((edge - 1.2) / 1.02)
		var start := (edge - count * 1.02) * 0.5 + 0.51
		for k in count:
			# 0.08 m off the wall: inside the room shrunk by 0.05 m, which the corners are tested
			# against (at 0.03 m every cushion's back corners fell outside it).
			var mid := a + dir * (start + k * 1.02) + inward * 0.08
			# All four corners of the cushion inside the room (an L-shaped house's inner corner).
			var ok := true
			for c: Vector2 in [mid + dir * 0.5, mid - dir * 0.5, mid + dir * 0.5 + inward * 0.72, mid - dir * 0.5 + inward * 0.72]:
				if not Geometry2D.is_point_in_polygon(c, room):
					ok = false
					break
			if not ok:
				continue
			var basis := Basis(Vector3(dir.x, 0, dir.y), Vector3.UP, Vector3(inward.x, 0, inward.y))
			_cushions.append(Transform3D(basis, Vector3(mid.x, 0.0, mid.y)))
			_cushion_colours.append(fabric.lightened(float((h / 7 + k) % 3) * 0.05))
	# The rug: on the room's longest wall's line, in the middle, half the room's size or less.
	var long := _longest_edge(poly)
	var la := poly[long]
	var lb := poly[(long + 1) % n]
	var along := (lb - la).normalized()
	var across := Vector2(-along.y, along.x)
	var c := _centroid(poly)
	if not Geometry2D.is_point_in_polygon(c, room):
		return
	var half_l := 0.0
	var half_w := 0.0
	for p in poly:
		half_l = maxf(half_l, absf((p - c).dot(along)))
		half_w = maxf(half_w, absf((p - c).dot(across)))
	var size := Vector2(minf(half_l * 0.9, 2.2), minf(half_w * 0.8, 1.5))
	if size.x < 0.7 or size.y < 0.5:
		return
	for q: Vector2 in [c + along * size.x + across * size.y, c - along * size.x + across * size.y, c + along * size.x - across * size.y, c - along * size.x - across * size.y]:
		if not Geometry2D.is_point_in_polygon(q, room):
			return
	var rb := Basis(Vector3(along.x, 0, along.y) * size.x * 2.0, Vector3.UP, Vector3(across.x, 0, across.y) * size.y * 2.0)
	_rugs.append(Transform3D(rb, Vector3(c.x, 0.0, c.y)))
	var rugs := [Color(1, 1, 1), Color(0.9, 0.85, 0.8), Color(0.8, 0.9, 1.0), Color(1.0, 0.92, 0.75)]
	_rug_colours.append(rugs[(h / 11) % rugs.size()])


## The furniture's meshes, drawn once with every house's cushions and rugs.
func _furniture_meshes() -> void:
	furniture = {"cushions": _cushions.size(), "rugs": _rugs.size()}
	_instances(_cushion_mesh(), _cushions, 45.0, true, 0.0, _cushion_colours)
	_instances(_rug_mesh(), _rugs, 45.0, false, 0.0, _rug_colours)


## A floor cushion 1 m long against a wall (the wall along local z 0, the room towards +z): a
## seat 0.7 m deep and 0.14 m high and a back rest 0.2 m deep up to 0.55 m, the sides a shade
## darker. White: the instance colour is the fabric.
static func _cushion_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://scenes/maps/furniture.gdshader")
	st.set_material(mat)
	_box(st, Vector3(-0.49, 0.0, 0.0), Vector3(0.49, 0.14, 0.7), Color(0.95, 0.95, 0.95))
	_box(st, Vector3(-0.47, 0.14, 0.02), Vector3(0.47, 0.55, 0.22), Color(0.85, 0.85, 0.85))
	return st.commit()


## A rug 1 x 1 m (scaled by its transform) lying on the floor, our own sadu-style weave.
static func _rug_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://scenes/maps/furniture.gdshader")
	mat.set_shader_parameter("weave", _rug_texture())
	st.set_material(mat)
	var q := [[Vector3(-0.5, 0.012, -0.5), Vector2(0, 0)], [Vector3(0.5, 0.012, -0.5), Vector2(1, 0)], [Vector3(0.5, 0.012, 0.5), Vector2(1, 1)], [Vector3(-0.5, 0.012, 0.5), Vector2(0, 1)]]
	# (clockwise seen from above, as _box's tops: the old order faced down, so no rug ever showed)
	for idx in [0, 1, 2, 0, 2, 3]:
		st.set_normal(Vector3.UP)
		st.set_color(Color.WHITE)
		st.set_uv(q[idx][1])
		st.add_vertex(q[idx][0])
	return st.commit()


## A box from `lo` to `hi`, its faces shaded a little by which way they face.
static func _box(st: SurfaceTool, lo: Vector3, hi: Vector3, col: Color) -> void:
	var faces := [
		[Vector3.UP, [Vector3(lo.x, hi.y, lo.z), Vector3(hi.x, hi.y, lo.z), Vector3(hi.x, hi.y, hi.z), Vector3(lo.x, hi.y, hi.z)]],
		[Vector3.BACK, [Vector3(lo.x, lo.y, hi.z), Vector3(lo.x, hi.y, hi.z), Vector3(hi.x, hi.y, hi.z), Vector3(hi.x, lo.y, hi.z)]],
		[Vector3.FORWARD, [Vector3(hi.x, lo.y, lo.z), Vector3(hi.x, hi.y, lo.z), Vector3(lo.x, hi.y, lo.z), Vector3(lo.x, lo.y, lo.z)]],
		[Vector3.RIGHT, [Vector3(hi.x, lo.y, hi.z), Vector3(hi.x, hi.y, hi.z), Vector3(hi.x, hi.y, lo.z), Vector3(hi.x, lo.y, lo.z)]],
		[Vector3.LEFT, [Vector3(lo.x, lo.y, lo.z), Vector3(lo.x, hi.y, lo.z), Vector3(lo.x, hi.y, hi.z), Vector3(lo.x, lo.y, hi.z)]],
	]
	for f: Array in faces:
		var nrm: Vector3 = f[0]
		var v: Array = f[1]
		var shade := 1.0 if nrm == Vector3.UP else 0.82
		for idx in [0, 1, 2, 0, 2, 3]:
			st.set_normal(nrm)
			st.set_color(Color(col.r * shade, col.g * shade, col.b * shade))
			st.add_vertex(v[idx])


## Our own weave in the sadu manner: a red ground, black and white bands at both ends, a row of
## diamonds down the middle and small ticks between.
static func _rug_texture() -> ImageTexture:
	var w := 64
	var hgt := 128
	var img := Image.create(w, hgt, false, Image.FORMAT_RGBA8)
	var red := Color(0.56, 0.12, 0.1)
	var black := Color(0.08, 0.06, 0.06)
	var white := Color(0.88, 0.84, 0.76)
	var ochre := Color(0.78, 0.55, 0.2)
	for y in hgt:
		for x in w:
			var col := red
			var band := mini(y, hgt - 1 - y)
			if band < 4:
				col = black
			elif band < 8:
				col = white if (x / 4) % 2 == 0 else black
			elif band < 12:
				col = black
			else:
				# Diamonds down the middle, 32 px tall.
				var dy := absf(float((y - 12) % 32) - 16.0)
				var dx := absf(float(x) - w * 0.5)
				var d := dx + dy
				if d < 10.0:
					col = white if d < 6.0 else black
					if d < 2.5:
						col = ochre
				elif (x < 8 or x >= w - 8) and (y / 4) % 2 == 0:
					col = white
			# A little unevenness in the wool.
			var j := float(hash(Vector2i(x, y)) % 100) / 100.0 * 0.08
			img.set_pixel(x, y, col.darkened(j))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Places inside an open house for bots to hold, and the way in to each: the middle of the
## ground floor (through the doorway), and with an upper floor a spot a metre inside an upstairs
## window (through the doorway and up the stair).
func _add_house_spots(poly: PackedVector2Array, door: int, stair: Dictionary, floor_y: float, levels: int, h: float, to_roof := {}) -> void:
	# None in a house the fighting area's invisible edge runs through (a Tripoli house's stair stood
	# across it, and the way up stopped at the edge halfway).
	for p in poly:
		var rel := p - _play_centre
		if absf(rel.x) > play_half().x - 0.6 or absf(rel.y) > play_half().y - 0.6:
			return
	var a := poly[door]
	var b := poly[(door + 1) % poly.size()]
	var mid := (a + b) * 0.5
	var dir := (b - a).normalized()
	var out := Vector2(dir.y, -dir.x)
	var outside := mid + out * 1.5
	var inside := mid - out * 1.2
	var room := _centroid(poly)
	# (The middle, if it is reached straight from just inside the doorway without leaving the house:
	# in an L-shaped one that way crossed its own wall at the inner corner, Damascus.)
	if not Geometry2D.is_point_in_polygon(room, poly) or not _room_inside(room, poly) or not _way_inside(mid - out * 1.2, room, poly):
		# Straight in from the doorway, as deep as the house allows (a narrow wing's far wall was
		# under 2.5 m in: the place stood outside it, Deira).
		room = mid - out * 1.2
		for depth: float in [2.5, 3.5, 2.0, 1.6]:
			var cand := mid - out * depth
			if Geometry2D.is_point_in_polygon(cand, poly) and _room_inside(cand, poly):
				room = cand
				break
	var via: Array = [Vector3(outside.x, 0.1, outside.y), Vector3(inside.x, 0.1, inside.y)]
	house_spots.append({"to": Vector3(room.x, 0.1, room.y), "via": via, "room": true, "loot": _loot_places(room, poly)})
	if stair.is_empty():
		return
	var sdir: Vector2 = stair["dir"]
	var sin_: Vector2 = stair["in"]
	# On the first step (0.8 m from the corner), and at the top
	# a step off to the side onto the floor (straight on could be past the far wall).
	var foot: Vector2 = (stair["start"] as Vector2) + sin_ * 0.5 + sdir * 0.1
	var top_end: Vector2 = (stair["start"] as Vector2) + sin_ * 0.5 + sdir * (float(stair["run"]) - 0.3)
	var head: Vector2 = (stair["start"] as Vector2) + sin_ * (float(stair["width"]) + 0.6) + sdir * (float(stair["run"]) + 0.2)
	# In front of the stair's foot first (coming at the foot slantwise pins a body at the edge of
	# the ramp against the side wall).
	var before: Vector2 = (stair["start"] as Vector2) + sin_ * (float(stair["width"]) + 0.9) + sdir * 0.4
	for wi in poly.size():
		if wi == door:
			continue
		var wins := _upper_windows(poly, wi, h, levels)
		if wins.is_empty():
			continue
		var wa := poly[wi]
		var wd := (poly[(wi + 1) % poly.size()] - wa).normalized()
		var wout := Vector2(wd.y, -wd.x)
		var post := wa + wd * float(wins[0][0]) - wout * 1.0
		house_spots.append({"to": Vector3(post.x, floor_y + 0.1, post.y), "via": via + [Vector3(before.x, 0.1, before.y), Vector3(foot.x, 0.1, foot.y), Vector3(top_end.x, floor_y + 0.1, top_end.y), Vector3(head.x, floor_y + 0.1, head.y)]})
		break
	# On the roof (up the second flight): the middle of the roof, or beside the opening when the
	# middle is in it; a place to watch the streets from behind the parapet.
	if to_roof.is_empty():
		return
	var rdir: Vector2 = to_roof["dir"]
	var rin: Vector2 = to_roof["in"]
	var rstart: Vector2 = to_roof["start"]
	var rrun: float = to_roof["run"]
	var rw: float = to_roof["width"]
	var r_before := rstart + rin * (rw + 0.9) + rdir * 0.4
	var r_foot := rstart + rin * 0.5 + rdir * 0.1
	var r_top := rstart + rin * 0.5 + rdir * (rrun - 0.3)
	# Straight on off the top step onto the roof (a step sideways is up a ledge; the flight leaves
	# room before the parapet for this).
	var r_head := rstart + rin * 0.5 + rdir * (rrun + 0.5)
	var watch := room
	if Geometry2D.is_point_in_polygon(watch, to_roof["hole"]) or not Geometry2D.is_point_in_polygon(watch, poly):
		watch = r_head
	var up_via: Array = via + [Vector3(before.x, 0.1, before.y), Vector3(foot.x, 0.1, foot.y), Vector3(top_end.x, floor_y + 0.1, top_end.y), Vector3(head.x, floor_y + 0.1, head.y)]
	house_spots.append({"to": Vector3(watch.x, h + 0.1, watch.y), "roof": true, "via": up_via + [Vector3(r_before.x, floor_y + 0.1, r_before.y), Vector3(r_foot.x, floor_y + 0.1, r_foot.y), Vector3(r_top.x, h + 0.1, r_top.y), Vector3(r_head.x, h + 0.1, r_head.y)]})


## True when `p` stands in front of an open house's doorway (as near as the city suite allows).
func _before_a_door(p: Vector2) -> bool:
	return _door_distance(p) < 1.5


## True when `p` is within `r` metres of a street's centre line (any kind: the bots' ways follow them).
## (Through a grid of the streets' segments by STREET_CELL squares, each segment in every square
## within STREET_GRID_REACH of it: every street walked for every point took Deira's loading 14 of
## its 16 s, GulfStyle.open_ground's 5,000 points, the playtest, Dec 19. A wider `r` walks them all.)
const STREET_CELL := 16.0
const STREET_GRID_REACH := 8.0
var _line_grid := {}
var _line_grid_count := -1
func _near_street_line(p: Vector2, r: float) -> bool:
	if r > STREET_GRID_REACH:
		return _near_street_line_all(p, r)
	var streets: Array = data["streets"]
	if _line_grid_count != streets.size():
		_line_grid = _street_segments_grid(streets)
		_line_grid_count = streets.size()
	for seg: PackedVector2Array in _line_grid.get(Vector2i(floori(p.x / STREET_CELL), floori(p.y / STREET_CELL)), []):
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, seg[0], seg[1])) < r:
			return true
	return false


func _near_street_line_all(p: Vector2, r: float) -> bool:
	for st: Dictionary in data["streets"]:
		var pts: Array = st["pts"]
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) < r:
				return true
	return false


static func _street_segments_grid(streets: Array) -> Dictionary:
	var grid := {}
	for st: Dictionary in streets:
		var pts: Array = st["pts"]
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2.ONE * STREET_GRID_REACH
			var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2.ONE * STREET_GRID_REACH
			var seg := PackedVector2Array([a, b])
			for gx in range(floori(lo.x / STREET_CELL), floori(hi.x / STREET_CELL) + 1):
				for gz in range(floori(lo.y / STREET_CELL), floori(hi.y / STREET_CELL) + 1):
					# (A long segment's bounds cover squares it does not come near: those kept out.)
					var cell := Rect2(Vector2(gx, gz) * STREET_CELL, Vector2.ONE * STREET_CELL).grow(STREET_GRID_REACH)
					if not _segment_meets_rect(a, b, cell):
						continue
					(grid.get_or_add(Vector2i(gx, gz), []) as Array).append(seg)
	return grid


static func _segment_meets_rect(a: Vector2, b: Vector2, r: Rect2) -> bool:
	if r.has_point(a) or r.has_point(b):
		return true
	var c := [r.position, r.position + Vector2(r.size.x, 0.0), r.end, r.position + Vector2(0.0, r.size.y)]
	for k in 4:
		if Geometry2D.segment_intersects_segment(a, b, c[k], c[(k + 1) % 4]) != null:
			return true
	return false


## How far a canopy's post keeps from a street's centre line.
const POST_CLEAR := 1.5
## Where the canopies' posts stand.
var canopy_posts: PackedVector2Array = []
## A canopy's posts: metres apart along its edges, and their width.
const CANOPY_POST := 5.0
const POST_SIZE := 0.3
const LANDMARK_STREET := 30.0
const LANDMARK_NEAR := 55.0
const LANDMARK_FAR := 110.0
const LANDMARK_WALK := 150.0
var _landmark: Dictionary = {}
var _landmark_done := false
## Which of the district's landmarks a match is fought at (0: the first, as ranked by landmark();
## the war mode's chapters take them in turn, WarCampaign). Past the last: the last found.
var landmark_index := 0
## The landmarks found so far, in rank order (landmark() stops once it has landmark_index + 1).
var _landmarks: Array = []
## How tall a nameless block must be to stand as a modern district's landmark (m).
const TOWER_LANDMARK := 24.0
## ... or how big a nameless block's footprint (m²), where there is no tower.
const COMPOUND_LANDMARK := 900.0


## The district's landmark to fight over (the owner's control points: a seat of government, a
## fort, a palace, a caravanserai or a souq), as {"pos": a spot to hold, "ar": name, "en": name,
## "spawns": [team 0's street points, team 1's]}: a named fort inside the fighting area first, else
## a named palace / fort / khan / souq by its name, nearest the fighting's middle. Never a mosque,
## church, school or hospital (no fighting there). The spot is the reachable ground point nearest it
## (a street point, or the ground before its gate, a fort's on its square). Only a landmark with
## streets round it counts: a street point within LANDMARK_STREET metres of its middle or a doorway
## of it the bots can reach (Masmak's middle is 37 m from a street), and at least three on each side
## LANDMARK_NEAR..LANDMARK_FAR metres off for the teams to start from (Abu Dhabi's Qasr Al Hosn,
## alone in its square with no street within 110 m, does not). {} when the district has none.
func landmark() -> Dictionary:
	if _landmark_done or waypoints.is_empty():
		return _landmark
	_landmark_done = true
	var lim := play_half()
	var found: Array = []
	for b: Dictionary in data["buildings"]:
		var ar := String(b.get("name_ar", "")).replace("\u200f", "").strip_edges()
		var en := String(b.get("name", ""))
		# A modern district with no named landmark (the owner's Al-Olaya, Al-Hamra, their
		# businesses' names left out): its tall blocks, nameless, as "the tower", ranked last.
		if ar == "" and en == "":
			if String(b["kind"]) not in ["house", "commercial", "tower"]:
				continue
			if float(b["height"]) >= TOWER_LANDMARK:
				ar = "البرج"
				en = "The tower"
			# (Al-Hamra has no tall block: its biggest compound, by its footprint.)
			elif _area(_poly(b["poly"])) >= COMPOUND_LANDMARK:
				ar = "المجمّع"
				en = "The compound"
			else:
				continue
		var kind := String(b["kind"])
		var all_names := (ar + " " + en).to_lower()
		if kind in ["mosque", "worship"] or _never_fought_in(all_names):
			continue
		var c := _centroid(_poly(b["poly"]))
		if absf(c.x - _play_centre.x) > lim.x - 6.0 or absf(c.y - _play_centre.y) > lim.y - 6.0:
			continue
		# (A named historic house or museum after those: Historic Jeddah's landmarks are its
		# merchants' houses, Naseef, Matbouli, Baeshen; ranked after forts and palaces, so the
		# other cities keep theirs.)
		var rank := 0 if kind == "fort" else (1 if _landmark_name(all_names) else (2 if _landmark_house(all_names) else 9))
		if en == "The tower":
			rank = 5
		elif en == "The compound":
			rank = 6
		if rank < 9:
			found.append([rank * 1000.0 + c.distance_to(_play_centre), c, ar if ar != "" else en, en if en != "" else ar, _poly(b["poly"])])
	found.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	var nameless: Array = []
	for f: Array in found:
		var c: Vector2 = f[1]
		var street := INF
		var spot := Vector2.INF
		for w in waypoints:
			var q := Vector2(w.x, w.z)
			street = minf(street, q.distance_to(c))
			if spot == Vector2.INF or q.distance_to(c) < spot.distance_to(c):
				spot = q
		# A doorway of it the bots can reach (a fort's gate on its square) will do too: the zone is
		# out in front of it, its radius taking in the gateway. (It was the courtyard: one 2 m gate
		# in, a choke point to camp, and bots coming round the fort took over 90 s to get in.)
		var at_door := false
		var poly: PackedVector2Array = f[4]
		for hs: Dictionary in house_spots:
			var t: Vector3 = hs["to"]
			if t.y > 1.0 or not Geometry2D.is_point_in_polygon(Vector2(t.x, t.z), poly):
				continue
			for v: Vector3 in hs["via"]:
				var q := Vector2(v.x, v.z)
				if not Geometry2D.is_point_in_polygon(q, poly) and inside_depth(q) == 0.0 and q.distance_to(c) < spot.distance_to(c):
					spot = q
					at_door = true
		# (A nameless tower or compound is a big block: from its walls, not its middle, 30-40 m
		# from the street for Al-Olaya's.)
		if float(f[0]) >= 5000.0:
			for w in waypoints:
				var q := Vector2(w.x, w.z)
				if not Geometry2D.is_point_in_polygon(q, poly):
					var near := Geometry2D.get_closest_point_to_segment(q, poly[0], poly[1])
					for k in poly.size():
						var e := Geometry2D.get_closest_point_to_segment(q, poly[k], poly[(k + 1) % poly.size()])
						if e.distance_to(q) < near.distance_to(q):
							near = e
					if near.distance_to(q) < street:
						street = near.distance_to(q)
		if street > LANDMARK_STREET and not at_door:
			continue
		var sides := landmark_sides(spot)
		var balanced := (sides[0] as Array).size() >= 3 and (sides[1] as Array).size() >= 3
		# No even split by the walk (Masmak, on the district's south edge: nothing south of it,
		# and the streets north-east of the fort 170 m and more round it to the gate): each team on
		# its side along the district's longer side, as the crow flies.
		if not balanced:
			sides = landmark_sides_straight(spot)
		if (sides[0] as Array).size() >= 3 and (sides[1] as Array).size() >= 3:
			# (Two landmarks closer than LANDMARK_APART are one fight: the next chapter goes elsewhere.)
			var apart := true
			for l: Dictionary in _landmarks:
				if (l["pos"] as Vector2).distance_to(spot) < LANDMARK_APART:
					apart = false
			if not apart:
				continue
			var mark := {"pos": spot, "ar": f[2], "en": f[3], "spawns": sides, "balanced": balanced}
			# (A later chapter's nameless tower or compound waits behind the named squares and
			# streets: "The tower" five times over tells the player nothing.)
			if float(f[0]) >= 5000.0 and not _landmarks.is_empty() and landmark_index > 0:
				nameless.append(mark)
				continue
			_landmarks.append(mark)
			if _landmarks.size() > landmark_index:
				break
	# The war's later chapters on a district with fewer named landmarks than chapters (Riyadh has
	# Masmak alone): its named squares and streets, nearest the fighting's middle first, each
	# LANDMARK_APART from the others and with teams' starts round it. (Chapter 1, and every
	# other mode, keep the landmark above.)
	# (A small or thin district, Dubai's Al Fahidi: the same again with the places closer, at
	# LANDMARK_APART_SHORT.)
	for apart_m: float in [LANDMARK_APART, LANDMARK_APART_SHORT]:
		if landmark_index > 0 and _landmarks.size() <= landmark_index:
			_street_landmarks(lim, apart_m)
		for mark: Dictionary in nameless:
			if _landmarks.size() > landmark_index or _landmarks.has(mark):
				continue
			var apart := true
			for l: Dictionary in _landmarks:
				apart = apart and (l["pos"] as Vector2).distance_to(mark["pos"]) >= apart_m
			if apart:
				_landmarks.append(mark)
	if not _landmarks.is_empty():
		_landmark = _landmarks[mini(landmark_index, _landmarks.size() - 1)]
	return _landmark


## landmark()'s fallback for the war's chapters: named squares, then named streets, as fights.
func _street_landmarks(lim: Vector2, apart_m: float) -> void:
	var cands: Array = []
	var seen := {}
	for st: Dictionary in data["streets"]:
		var en := String(st.get("name", "")).strip_edges()
		var ar := String(st.get("name_ar", "")).replace("\u200f", "").strip_edges()
		if (en == "" and ar == "") or seen.has(en + ar) or _never_fought_in((ar + " " + en).to_lower()):
			continue
		# (A name that is mostly a number, Baghdad's "114-20", names no place a player knows.)
		var letters := 0
		for ch in ar + en:
			letters += 1 if ch.to_upper() != ch.to_lower() or ch.unicode_at(0) >= 0x0621 and ch.unicode_at(0) <= 0x064A else 0
		var arabic := ar != "" and ar.unicode_at(0) >= 0x0600
		if letters < 4 or (not arabic and (ar + en).strip_edges().left(1).is_valid_int()):
			continue
		seen[en + ar] = true
		var pts: Array = st["pts"]
		var mid := Vector2(pts[pts.size() / 2][0], pts[pts.size() / 2][1])
		if absf(mid.x - _play_centre.x) > lim.x - 20.0 or absf(mid.y - _play_centre.y) > lim.y - 20.0:
			continue
		var square := (ar + " " + en).to_lower().contains("ساحة") or en.to_lower().contains("square") or ar.contains("ميدان")
		if ar == "":
			ar = en
		elif not square and not (ar.begins_with("شارع") or ar.begins_with("طريق")) and ar.unicode_at(0) >= 0x0600:
			ar = "شارع " + ar
		cands.append([(0.0 if square else 1000.0) + mid.distance_to(_play_centre), mid, ar, en if en != "" else ar])
	cands.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	for f: Array in cands:
		var c: Vector2 = f[1]
		var spot := Vector2.INF
		for w in waypoints:
			var q := Vector2(w.x, w.z)
			if spot == Vector2.INF or q.distance_to(c) < spot.distance_to(c):
				spot = q
		if spot == Vector2.INF or spot.distance_to(c) > LANDMARK_STREET:
			continue
		var apart := true
		for l: Dictionary in _landmarks:
			apart = apart and (l["pos"] as Vector2).distance_to(spot) >= apart_m
		if not apart:
			continue
		var sides := landmark_sides(spot)
		var balanced := (sides[0] as Array).size() >= 3 and (sides[1] as Array).size() >= 3
		if not balanced:
			sides = landmark_sides_straight(spot)
		if (sides[0] as Array).size() < 3 or (sides[1] as Array).size() < 3:
			continue
		_landmarks.append({"pos": spot, "ar": f[2], "en": f[3], "spawns": sides, "balanced": balanced})
		if _landmarks.size() > landmark_index:
			return


## How far apart two landmarks of the war's chapters stand at least (metres).
const LANDMARK_APART := 120.0
## ... and on a district too small for five that far apart.
const LANDMARK_APART_SHORT := 75.0


## Each team's spawns for a landmark at `p`: [[team 0's], [team 1's]] street points. Every one is
## more than LANDMARK_NEAR metres off and at most LANDMARK_WALK metres' walk away along the streets
## (as the crow flies, 55-110 m off, a team starting behind Masmak walked round the fort to its
## gate, about 200 m, and came a minute late). The two teams stand on opposite sides of a line
## through it, the line turned (in 16 steps) to make the two teams' average walk the most alike.
## Empty sides when there is no such line with three points a side.
func landmark_sides(p: Vector2) -> Array:
	var goal := Vector3(p.x, 0.1, p.y)
	var pts: Array = []
	for w in waypoints:
		var d := Vector2(w.x, w.z).distance_to(p)
		if d > LANDMARK_NEAR and d < LANDMARK_WALK:
			var walk := walk_length(w, goal)
			if walk < LANDMARK_WALK:
				pts.append([w, walk])
	var best: Array = [[], []]
	var best_gap := INF
	for k in 16:
		var dir := Vector2.from_angle(k * PI / 16.0)
		var sides: Array = [[], []]
		var walks := [0.0, 0.0]
		for e: Array in pts:
			var w: Vector3 = e[0]
			var along := dir.dot(Vector2(w.x, w.z) - p)
			if absf(along) > LANDMARK_NEAR * 0.5:
				var t := 0 if along < 0.0 else 1
				sides[t].append(w)
				walks[t] += e[1]
		if (sides[0] as Array).size() < 3 or (sides[1] as Array).size() < 3:
			continue
		var gap := absf(walks[0] / sides[0].size() - walks[1] / sides[1].size())
		if gap < best_gap:
			best_gap = gap
			best = sides
	return best


## Each team's spawns for a landmark at `p` where no split keeps every walk under LANDMARK_WALK
## (Masmak): street points LANDMARK_NEAR..LANDMARK_FAR metres off as the crow flies, the two teams
## either side of a line through it turned (in 16 steps) to make their average walks the most
## alike, the shorter of two such the better. (Split along the district's longer side, Masmak's
## teams walked 265 and 219 m on average, and the bots were late now and then.)
func landmark_sides_straight(p: Vector2) -> Array:
	var goal := Vector3(p.x, 0.1, p.y)
	var pts: Array = []
	for w in waypoints:
		var d := Vector2(w.x, w.z).distance_to(p)
		if d > LANDMARK_NEAR and d < LANDMARK_FAR:
			pts.append([w, walk_length(w, goal)])
	var best: Array = [[], []]
	var best_score := INF
	for k in 16:
		var dir := Vector2.from_angle(k * PI / 16.0)
		var sides: Array = [[], []]
		var walks := [0.0, 0.0]
		for e: Array in pts:
			var w: Vector3 = e[0]
			var along := dir.dot(Vector2(w.x, w.z) - p)
			if absf(along) > LANDMARK_NEAR * 0.5:
				var t := 0 if along < 0.0 else 1
				sides[t].append(w)
				walks[t] += e[1]
		if (sides[0] as Array).size() < 3 or (sides[1] as Array).size() < 3:
			continue
		var m0: float = walks[0] / sides[0].size()
		var m1: float = walks[1] / sides[1].size()
		var score := absf(m0 - m1) + maxf(m0, m1) * 0.25
		if score < best_score:
			best_score = score
			best = sides
	return best


## Metres along `route` from `a` to `b`.
func walk_length(a: Vector3, b: Vector3) -> float:
	var total := 0.0
	var at := a
	for q: Vector3 in route(a, b):
		total += Vector2(q.x - at.x, q.z - at.z).length()
		at = q
	return total


static func _never_fought_in(names: String) -> bool:
	# (And a government's own houses: a ministry, a council, an embassy, the Arab League.)
	for word in ["مسجد", "جامع", "كنيسة", "مدرسة", "مستشفى", "جامعة", "mosque", "church", "school", "hospital", "university", "masjid",
			"مصلى", "كاتدرائية", "cathedral", "وزارة", "ministry", "مجلس", "council", "سفارة", "embassy", "league", "شرطة", "police"]:
		if names.contains(word):
			return true
	return false


static func _landmark_name(names: String) -> bool:
	for word in ["قصر", "قلعة", "حصن", "خان", "وكالة", "سوق", "قشلة", "سراي", "palace", "fort", "citadel", "khan", "souq", "market", "qishla", "saray"]:
		if names.contains(word):
			return true
	return false


static func _landmark_house(names: String) -> bool:
	for word in ["بيت", "متحف", "رباط", "house", "museum", "ribat"]:
		if names.contains(word):
			return true
	return false


## True when the straight walk from `a` to `b` touches no building (sampled every half metre).
func clear_walk(a: Vector3, b: Vector3) -> bool:
	var n := ceili(Vector2(b.x - a.x, b.z - a.z).length() / 0.5)
	for k in n + 1:
		var q := a.lerp(b, float(k) / maxf(n, 1))
		if _in_building(Vector2(q.x, q.z)):
			return false
	return true


## The ground-floor rooms of the open houses that can be reached from the streets, as [room,
## the way in from the street graph (house_spots' "via": ending outside the doorway and inside
## it)]: where townspeople take shelter from gunfire. In a big house the room is 2.5 m in from
## the doorway, not its middle (a long block's can be 70 m in).
func shelters() -> Array:
	var out: Array = []
	for hs: Dictionary in house_spots:
		if hs.get("room", false):
			var via: Array = hs["via"]
			var room: Vector3 = hs["to"]
			var inside: Vector3 = via[-1]
			if room.distance_to(inside) > 8.0:
				room = inside + (inside - (via[-2] as Vector3)).normalized() * 2.5
			out.append([room, via])
	return out


## Only the house places whose doorway can be reached from the street graph: the graph's node
## nearest the door must be within 25 m with no building on the straight line to it (a route ends
## with that line).
## The street points tried for a house whose nearest one has no clear line to its door, nearest
## first (all those within 150 m were, 66 each in Cairo, most for houses with none).
const WAY_TRIES := 60


func _keep_reachable_house_spots() -> void:
	var kept: Array = []
	if _graph.get_point_count() == 0:
		house_spots = kept
		return
	for hs: Dictionary in house_spots:
		var door_out: Vector3 = (hs["via"] as Array)[0]
		var b := Vector2(door_out.x, door_out.z)
		var node := _graph.get_point_position(_graph.get_closest_point(door_out))
		if _clear_line(Vector2(node.x, node.z), b, 25.0):
			kept.append(hs)
			continue
		# The nearest street point is behind a building (a fort's gate on an open square, say):
		# the nearest one with a clear line within 150 m (across an open square), walked to first.
		# (Nearest first, stopping at the first clear one: testing every node's line took Cairo 2 s.)
		var near: Array = []
		for id in _graph.get_point_ids():
			var q := _graph.get_point_position(id)
			var dq := Vector2(q.x, q.z).distance_to(b)
			if dq < 150.0:
				near.append([dq, q])
		near.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
		var best := Vector3.INF
		for cand: Array in near.slice(0, WAY_TRIES):
			var q: Vector3 = cand[1]
			if _clear_line(Vector2(q.x, q.z), b, 150.0):
				best = q
				break
		if best != Vector3.INF:
			hs["via"] = [best] + (hs["via"] as Array)
			kept.append(hs)
	house_spots = kept


## True when the straight line from `a` to `b` is at most `longest` metres and crosses no
## footprint, nor a thing by a wall or a parked car in the way (sampled every half metre): in Amman a
## crate against a wall stood on a 30 m line across a courtyard to a door, and a walker stuck there.
func _clear_line(a: Vector2, b: Vector2, longest: float) -> bool:
	var d := a.distance_to(b)
	if d >= longest:
		return false
	# Every 2 m first, through the footprints only: most lines tried cross a block, and that was
	# found four times sooner (Cairo's houses' ways took 25 s, most of its loading).
	var k := 1.0
	while k < d:
		if _in_building(a.lerp(b, k / d)):
			return false
		k += 2.0
	k = 0.5
	while k < d:
		var p := a.lerp(b, k / d)
		if _in_building(p) or _by_a_prop(p, 0.75) or _in_a_car(p, 0.4):
			return false
		k += 0.5
	return true


## A thing by a wall (or a palm, a lamp) within `r` of `p`.
func _by_a_prop(p: Vector2, r: float) -> bool:
	for q: Vector2 in _props_grid.get(Vector2i(floori(p.x / 4.0), floori(p.y / 4.0)), []):
		if q.distance_to(p) < r:
			return true
	return false


## Whether the straight way from `a` to `b` stays inside `poly` (looked at every 0.4 m).
static func _way_inside(a: Vector2, b: Vector2, poly: PackedVector2Array) -> bool:
	var n := maxi(int(a.distance_to(b) / 0.4), 1)
	for k in n + 1:
		if not Geometry2D.is_point_in_polygon(a.lerp(b, float(k) / n), poly):
			return false
	return true


## A point well inside a footprint (a metre from every wall).
## Where things lie in a house's ground-floor room: its place, and one more for every
## LOOT_PER_AREA m² of floor (up to LOOT_PER_HOUSE in all), halfway from the place to a corner,
## a metre or more off the walls (the cushions stand along them) and reached straight from it.
static func _loot_places(room: Vector2, poly: PackedVector2Array) -> PackedVector3Array:
	var places := PackedVector3Array([Vector3(room.x, 0.1, room.y)])
	var more := mini(int(absf(_area(poly)) / LOOT_PER_AREA), LOOT_PER_HOUSE - 1)
	for i in poly.size():
		if places.size() > more:
			break
		var at := room.lerp(poly[i], 0.5)
		if Geometry2D.is_point_in_polygon(at, poly) and _room_inside(at, poly) and _way_inside(room, at, poly):
			places.append(Vector3(at.x, 0.1, at.y))
	return places


static func _room_inside(p: Vector2, poly: PackedVector2Array) -> bool:
	for i in poly.size():
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % poly.size()])) < 1.0:
			return false
	return true


## A flat polygon at height y, facing up or down, coloured `col`; into `faces` for collision.
## (A counter-clockwise outline's triangles in their own order are seen from above, as _extrude's
## roof: `up` had them the other way, so an open house's roof was seen only from inside it and its
## ceiling only from the floor above. Measured: tools/normals_probe.gd.)
func _flat(st: SurfaceTool, faces: PackedVector3Array, poly: PackedVector2Array, y: float, up: bool, col: Color) -> void:
	var tris := Geometry2D.triangulate_polygon(poly)
	for k in range(0, tris.size(), 3):
		var t := [poly[tris[k]], poly[tris[k + 1]], poly[tris[k + 2]]] if up else [poly[tris[k]], poly[tris[k + 2]], poly[tris[k + 1]]]
		var tri := PackedVector3Array([Vector3(t[0].x, y, t[0].y), Vector3(t[1].x, y, t[1].y), Vector3(t[2].x, y, t[2].y)])
		faces.append_array(tri)
		if st:
			for v in tri:
				st.set_color(col)
				st.set_normal(Vector3.UP if up else Vector3.DOWN)
				st.add_vertex(v)


## Where a two-storey open house's stair goes (empty when it has none): {"start" (foot, against
## the wall across from the door), "dir" (up the run), "in" (into the room), "run", "width",
## "hole" (the opening in the floor above, from the wall out, over the stair's upper part)}.
func _stair_for(poly: PackedVector2Array, h: float, door: int, wall := -1) -> Dictionary:
	if poly.size() != 4 or h < 6.4:
		return {}
	var j := (door + 2) % 4 if wall < 0 else wall
	var a := poly[j]
	var b := poly[(j + 1) % 4]
	var edge := a.distance_to(b)
	if edge < 5.2:
		return {}
	var dir := (b - a) / edge
	var inward := Vector2(-dir.y, dir.x)
	# 0.8 m clear of the corner, so a body can stand at the foot (0.4 m pinned one against the
	# side wall).
	var run := minf(edge - 1.2, 4.4)
	if wall >= 0:
		# The flight to the roof leaves 1.2 m before the far wall to step off onto the roof (the
		# parapet stands there), and is not made steeper than 4 m of run for its climb.
		run = minf(edge - 2.0, 4.4)
		if run < 4.0:
			return {}
		# Not from a sharp corner: the wall beside the foot leans over it, and nobody gets onto
		# the first step (a slanting house of the Casbah of Algiers: the route to its roof ended
		# on the floor below, 0.85 m from the foot).
		if (poly[(j + 3) % 4] - a).normalized().dot(dir) > 0.25:
			return {}
	var width := 1.0
	var start := a + dir * 0.8 + inward * 0.05
	# Head room: open from where the stair is 1.9 m under the ceiling to its top, where the floor
	# above begins (no gap to step over).
	var h0 := run * 0.35
	var h1 := run
	var hole := PackedVector2Array([start + dir * h0 - inward * 0.3, start + dir * h1 - inward * 0.3,
		start + dir * h1 + inward * (width + 0.1), start + dir * h0 + inward * (width + 0.1)])
	if Geometry2D.is_polygon_clockwise(hole):
		hole.reverse()
	# No stair where another footprint reaches into its run or the space in front of it.
	var area := PackedVector2Array([start - dir * 0.3, start + dir * run, start + dir * run + inward * (width + 1.2), start - dir * 0.3 + inward * (width + 1.2)])
	var c := _centroid(poly)
	if wall >= 0:
		# Upstairs (the flight to the roof): kept clear of the ground floor's stair and its hole.
		var first := _stair_for(poly, h, door)
		if first.is_empty():
			return {}
		var first_area := PackedVector2Array([first["start"] - first["dir"] * 0.3, first["start"] + first["dir"] * first["run"],
			first["start"] + first["dir"] * first["run"] + first["in"] * (first["width"] + 1.2), first["start"] - first["dir"] * 0.3 + first["in"] * (first["width"] + 1.2)])
		for piece in Geometry2D.intersect_polygons(area, first_area):
			if absf(_area(piece)) > 0.01:
				return {}
		return {"start": start, "dir": dir, "in": inward, "run": run, "width": width, "hole": hole}
	for e: Array in _near(start + dir * run * 0.5):
		var other: PackedVector2Array = e[1]
		if _centroid(other).distance_to(c) < 0.01:
			continue
		for piece in Geometry2D.intersect_polygons(area, other):
			if absf(_area(piece)) > 0.05:
				return {}
	return {"start": start, "dir": dir, "in": inward, "run": run, "width": width, "hole": hole}


## The stair: 17 steps drawn (their treads, risers and open side), and a solid ramp under them
## for walking, as the town's houses have.
func _stair_steps(st: SurfaceTool, faces: PackedVector3Array, s: Dictionary, rise_to: float, base := 0.0) -> void:
	var start: Vector2 = s["start"]
	var dir: Vector2 = s["dir"]
	var inward: Vector2 = s["in"]
	var run: float = s["run"]
	var w: float = s["width"]
	var steps := 17
	var none := PackedVector3Array()
	var col := Color(0.92, 0.9, 0.86, 0.0)
	for k in steps:
		var t0 := run * k / steps
		var t1 := run * (k + 1) / steps
		var y := base + (rise_to - base) * (k + 1) / steps
		var y_prev := base + (rise_to - base) * k / steps
		var a := start + dir * t0
		var b := start + dir * t1
		var ai := a + inward * w
		var bi := b + inward * w
		if st:
			# Tread, riser, and the side towards the room.
			_quad(st, none, Vector3(a.x, y, a.y), Vector3(ai.x, y, ai.y), Vector3(bi.x, y, bi.y), Vector3(b.x, y, b.y), col)
			_quad(st, none, Vector3(ai.x, y_prev, ai.y), Vector3(a.x, y_prev, a.y), Vector3(a.x, y, a.y), Vector3(ai.x, y, ai.y), col)
			_quad(st, none, Vector3(ai.x, base, ai.y), Vector3(bi.x, base, bi.y), Vector3(bi.x, y, bi.y), Vector3(ai.x, y, ai.y), col)
	# The ramp starts below the ground, so it rises out of the floor with no edge (an edge level
	# with the floor stops a body coming at it from the side, as a wall would).
	var sink := 0.35
	var foot := start - dir * sink
	var foot_y := base - (rise_to - base) * sink / run
	var head := start + dir * run
	var ramp := PackedVector3Array([Vector3(foot.x, foot_y, foot.y), Vector3(head.x, rise_to, head.y), Vector3(foot.x + inward.x * w, foot_y, foot.y + inward.y * w),
		Vector3(foot.x + inward.x * w, foot_y, foot.y + inward.y * w), Vector3(head.x, rise_to, head.y), Vector3(head.x + inward.x * w, rise_to, head.y + inward.y * w)])
	faces.append_array(ramp)
	if base > 0.0:
		roof_stairs.append(s.merged({"top": rise_to, "base": base}))
		return
	upper_floors += 1
	stairs.append(s.merged({"top": rise_to}))


## A face's vertex colour: white (the plain wall) becomes the building's tint, an inside face
## (alpha 0) keeps alpha 0 with the tint; any other colour is left alone.
func _tinted(col: Color) -> Color:
	if col == Color.WHITE:
		return _tint
	if col.a == 0.0 and col.r == 1.0 and col.g == 1.0 and col.b == 1.0:
		return Color(_tint.r, _tint.g, _tint.b, 0.0)
	return col


## Houses' heights a little different from one another (the owner: a little colour and height
## difference per building). OpenStreetMap gives most houses only a number of floors, so most came
## out the same: 230 of Riyadh's 289 houses were 7.6 m, every roofline level. Each gets -0.5 to
## +0.7 m by its place (the same on every machine), its floors kept. Done once on the data, so the
## look, the collision and everything else reading heights agree.
const HEIGHT_VARY := Vector2(-0.5, 0.7)
func _vary_heights() -> void:
	for b: Dictionary in data["buildings"]:
		if b["kind"] != "house" or b.get("varied", false):
			continue
		var pts: Array = b["poly"]
		var c := Vector2.ZERO
		for q: Array in pts:
			c += Vector2(float(q[0]), float(q[1]))
		c /= maxf(pts.size(), 1)
		var t := float(posmod(hash(Vector2i(roundi(c.x * 3.0), roundi(c.y * 3.0))), 1000)) / 1000.0
		b["height"] = float(b["height"]) + lerpf(HEIGHT_VARY.x, HEIGHT_VARY.y, t)
		b["varied"] = true


## Each building's own tint, by place: lighter or darker and warmer or cooler in the old cities
## (widened 2026-10-29 at the owner's word: a little colour difference per building), from white
## through cream to grey in modern Abu Dhabi.
func _building_tint(c: Vector2) -> Color:
	var h := hash(Vector2i(roundi(c.x), roundi(c.y)))
	var v := float(h % 1000) / 1000.0
	var w := float((h / 1000) % 1000) / 1000.0
	if String(data.get("style", "")) == "gulf_modern":
		return Color(1, 1, 1).lerp(Color(0.95, 0.88, 0.74), w * 0.8).darkened(v * 0.28)
	if String(data.get("style", "")) == "hijazi":
		return HijaziStyle.house_tint(h)
	return Color(1.0 + 0.08 * (w - 0.5), 1.0, 1.0 - 0.14 * (w - 0.5)).darkened(0.2 * v)


## One triangle with its own flat normal (the same handedness as _quad). Godot shows a triangle from
## the side away from (b - a) x (c - a) (its own PlaneMesh, BoxMesh and CylinderMesh are all wound
## so), and the normal goes on that side: it was on the other (as _quad's, below).
func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	var n := (c - a).cross(b - a).normalized()
	var tc := _tinted(col)
	for v in [a, b, c]:
		st.set_color(tc)
		st.set_normal(n)
		st.add_vertex(v)


## The side _quad's face is seen from (not normalized): its two triangles' own, so that a quad with
## two corners in one (a fan's piece, a cone's) still has it.
static func quad_seen(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3) -> Vector3:
	return (p1 - p0).cross(p2 - p0) + (p2 - p0).cross(p3 - p0)


func _quad(st: SurfaceTool, faces: PackedVector3Array, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, col := Color.WHITE) -> void:
	var tri := PackedVector3Array([p0, p2, p1, p0, p3, p2])
	faces.append_array(tri)
	if st:
		# Flat: each face its own normal (smoothing across a wall's edge rounds the buildings), on
		# the side the face is seen from, (p1 - p0) x (p3 - p0). (It was on the other: every wall,
		# minaret and dome was lit as if it faced inwards, the walls towards the sun left to the
		# sky's light alone and the walls away from it in their own shadow. Measured 2026-11-22
		# against Godot's own meshes: tools/normals_probe.gd.)
		var n := quad_seen(p0, p1, p2, p3).normalized()
		var c := _tinted(col)
		for v in tri:
			st.set_color(c)
			st.set_normal(n)
			st.add_vertex(v)


## A dome over the middle of a mosque's roof and a minaret at the corner furthest from it.
func _mosque_top(st: SurfaceTool, poly: PackedVector2Array, h: float) -> void:
	var c := _centroid(poly)
	var r := clampf(sqrt(absf(_area(poly))) * 0.28, 2.0, 9.0)
	var segs := 16
	# The dome stands on a drum a fifth of its radius tall, and carries a small finial (none in
	# the towns whose mosques are flat-roofed).
	var drum := r * 0.35
	if not String(data.get("style", "")) in FLAT_MOSQUES:
		_ring_wall(st, c, r, r, h, h + drum, segs, 0.0, Color.WHITE, true)
		_dome(st, c, r, h + drum)
		_proxy_ring(c, r * 0.8, h, h + drum + r * 0.6, 8)
	# The minaret at the corner furthest from the dome, its faces square to the walls there.
	var fi := 0
	for i in poly.size():
		if poly[i].distance_to(c) > poly[fi].distance_to(c):
			fi = i
	var m := poly[fi].lerp(c, 0.12)
	var along := poly[(fi + 1) % poly.size()] - poly[fi]
	var top := h + maxf(14.0, h * 1.6)
	_minaret(st, m, atan2(along.y, along.x), top, minaret_kind(city, String(data.get("style", ""))))
	_proxy_ring(m, 1.3, 0.0, top, 8)


## Each town's minaret in its own tradition (the owner's pictures, Nov 16: every town's minaret was the
## same round shaft with one balcony and a cone, Baghdad's and Tripoli's alike): Riyadh's square Najdi
## tower narrowing up, with its slits, triangles and toothed top; Cairo's Mamluk tiers (square, eight
## sides, round) on corbelled balconies under a pavilion and a bulb; the Levant's square shaft with a
## balcony under a wooden hood and an eight-sided lantern under a lead cone; the Maghreb's square tower
## with blind arches, a tile band, merlons and a domed lantern with its three balls; the Ottoman pencil
## (Tripoli's old town, Jeddah), eight-sided with two balconies and a tall lead cone; Baghdad's round
## shaft banded with tiles under a tiled bulb; the Gulf's round shaft with its balcony, as before.
const MINARET_BY_STYLE := {"najdi": "najdi", "cairene": "mamluk", "damascene": "levant", "maghrebi": "maghrebi",
	"hijazi": "ottoman", "baghdadi": "baghdadi"}
## (Tripoli's minarets are Ottoman, eight-sided pencils, not the Maghreb's square towers.)
const MINARET_BY_CITY := {"tripoli": "ottoman"}
const MINARET_DARK := Color(0.1, 0.08, 0.07)
const MINARET_LEAD := Color(0.55, 0.58, 0.6)
const MINARET_TURQUOISE := Color(0.32, 0.72, 0.74)
const MINARET_GREEN := Color(0.3, 0.6, 0.45)
const MINARET_WOOD := Color(0.42, 0.3, 0.2)
## An onion bulb's outline: (radius, height) as shares of its radius and height, from its foot.
const BULB := [Vector2(0.72, 0.0), Vector2(1.0, 0.2), Vector2(1.06, 0.42), Vector2(0.92, 0.64), Vector2(0.58, 0.83), Vector2(0.22, 0.96), Vector2(0.0, 1.04)]
## A small dome's: a half sphere.
const CUPOLA := [Vector2(1.0, 0.0), Vector2(0.92, 0.38), Vector2(0.71, 0.71), Vector2(0.38, 0.92), Vector2(0.0, 1.0)]


static func minaret_kind(city_name: String, style: String) -> String:
	return String(MINARET_BY_CITY.get(city_name, MINARET_BY_STYLE.get(style, "round")))


## The turn that puts a `sides`-sided shaft's faces square to a wall running at `wall` radians.
static func minaret_phase(wall: float, sides: int) -> float:
	return wall + PI * 0.5 - PI / sides


## A minaret of `kind` standing at `at`, its shaft's top at `top` (the cap and finial above it).
func _minaret(st: SurfaceTool, at: Vector2, wall: float, top: float, kind: String) -> void:
	var q4 := minaret_phase(wall, 4)
	var q8 := minaret_phase(wall, 8)
	match kind:
		"najdi":
			# Mud brick narrowing from 2.8 m a side to 1.9, slits up it, a row of triangles under a
			# band, the toothed top.
			_ring_wall(st, at, 2.0, 1.35, 0.0, top - 0.6, 4, q4)
			for y: float in [top * 0.3, top * 0.52, top * 0.72]:
				_shaft_openings(st, at, 4, q4, lerpf(2.0, 1.35, y / (top - 0.6)), y, 0.16, 0.7, false, MINARET_DARK, 2, int(y) % 2)
			var tr := lerpf(2.0, 1.35, (top - 1.7) / (top - 0.6))
			for j in 4:
				var a := q4 + TAU * (j + 0.5) / 4.0
				var n2 := Vector2(cos(a), sin(a))
				var n3 := Vector3(n2.x, 0.0, n2.y)
				var d3 := n3.cross(Vector3.UP)
				var fc := at + n2 * (tr * cos(PI / 4.0) + 0.05)
				for k in 3:
					var b := Vector3(fc.x, top - 1.7, fc.y) + d3 * (k - 1) * 0.42
					_tri_facing(st, b - d3 * 0.14, b + d3 * 0.14, b + Vector3.UP * 0.36, n3, MINARET_DARK)
			_ring_wall(st, at, 1.35, 1.55, top - 0.6, top - 0.45, 4, q4)
			_ring_wall(st, at, 1.55, 1.55, top - 0.45, top, 4, q4)
			_ring_cap(st, at, 1.55, top, true, 4, q4)
			var sq := PackedVector2Array()
			for j in 4:
				sq.append(at + Vector2.from_angle(q4 + TAU * j / 4.0) * 1.5)
			_crenellate(st, sq, top)
		"mamluk":
			# A square foot, an eight-sided shaft, a balcony, a round shaft, a balcony, a pavilion
			# of eight posts round a dark core, and the bulb.
			var y1 := top * 0.34
			var y2 := top * 0.62
			var y3 := top * 0.84
			_ring_wall(st, at, 1.95, 1.95, 0.0, y1, 4, q4)
			_ring_wall(st, at, 1.95, 2.1, y1 - 0.35, y1 - 0.2, 4, q4)
			_ring_wall(st, at, 2.1, 2.1, y1 - 0.2, y1, 4, q4)
			_ring_cap(st, at, 2.1, y1, true, 4, q4)
			_ring_wall(st, at, 1.45, 1.4, y1, y2, 8, q8)
			_shaft_openings(st, at, 8, q8, 1.42, lerpf(y1, y2, 0.45), 0.4, 1.0, true, MINARET_DARK, 2, 0)
			_minaret_balcony(st, at, 8, q8, 1.4, 1.95, y2)
			_ring_wall(st, at, 1.05, 1.0, y2 + 0.22, y3, 12, 0.0, Color.WHITE, true)
			_minaret_balcony(st, at, 12, 0.0, 1.0, 1.5, y3)
			for j in 8:
				var post := at + Vector2.from_angle(TAU * (j + 0.5) / 8.0) * 0.78
				_ring_wall(st, post, 0.11, 0.11, y3 + 0.22, top - 0.3, 4)
			_ring_wall(st, at, 0.5, 0.5, y3 + 0.22, top - 0.3, 8, 0.0, MINARET_DARK)
			_ring_wall(st, at, 0.95, 0.95, top - 0.3, top, 12, 0.0, Color.WHITE, true)
			_ring_cap(st, at, 0.95, top - 0.3, false, 12)
			_revolve(st, at, BULB, 0.9, 2.4, top, 12, Color.WHITE)
			_finial(st, Vector3(at.x, top + 2.4 * 1.04, at.y), 0.35)
		"levant":
			# A square shaft with pointed slits, a balcony under a wooden hood round an eight-sided
			# lantern, a lip and a lead cone.
			var yb := top * 0.74
			_ring_wall(st, at, 1.8, 1.75, 0.0, yb, 4, q4)
			for y: float in [top * 0.3, top * 0.52]:
				_shaft_openings(st, at, 4, q4, 1.77, y, 0.3, 0.9, true, MINARET_DARK, 1, 0)
			_minaret_balcony(st, at, 4, q4, 1.75, 2.35, yb)
			_ring_wall(st, at, 1.15, 1.1, yb + 0.22, top, 8, q8)
			_shaft_openings(st, at, 8, q8, 1.12, yb + 1.3, 0.45, 1.2, true, MINARET_DARK, 2, 0)
			var hood := minf(yb + 3.0, top - 0.4)
			_ring_wall(st, at, 2.55, 1.15, hood, hood + 0.55, 4, q4, MINARET_WOOD)
			_ring_cap(st, at, 2.55, hood, false, 4, q4, MINARET_WOOD.darkened(0.3))
			_ring_wall(st, at, 1.1, 1.3, top - 0.15, top, 8, q8)
			_ring_cap(st, at, 1.3, top - 0.15, false, 8, q8)
			_ring_wall(st, at, 1.3, 0.0, top, top + 3.2, 8, q8, MINARET_LEAD)
			_finial(st, Vector3(at.x, top + 3.2, at.y), 0.35)
		"maghrebi":
			# A broad square tower: blind arches and small windows, a band of green tiles, merlons
			# round its top, a square lantern with arched openings, a small dome and three balls.
			var yt := top * 0.8
			var half := 2.4 * cos(PI / 4.0)
			_ring_wall(st, at, 2.4, 2.4, 0.0, yt, 4, q4)
			_shaft_openings(st, at, 4, q4, 2.4, yt * 0.45, 0.55, 2.6, true, Color(0.62, 0.58, 0.54), 1, 0)
			_shaft_openings(st, at, 4, q4, 2.4, yt * 0.22, 0.2, 0.6, false, MINARET_DARK, 1, 0)
			_ring_wall(st, at, 2.45, 2.45, yt - 1.5, yt - 0.7, 4, q4, MINARET_GREEN)
			_ring_cap(st, at, 2.45, yt - 1.5, false, 4, q4, MINARET_GREEN.darkened(0.3))
			_ring_cap(st, at, 2.45, yt - 0.7, true, 4, q4, MINARET_GREEN)
			_ring_cap(st, at, 2.4, yt, true, 4, q4)
			for j in 4:
				var a := q4 + TAU * (j + 0.5) / 4.0
				var n2 := Vector2(cos(a), sin(a))
				var n3 := Vector3(n2.x, 0.0, n2.y)
				var d3 := n3.cross(Vector3.UP)
				var fc := at + n2 * half
				for k in 3:
					var base := Vector3(fc.x, yt, fc.y) + d3 * (k - 1) * 1.05 - n3 * 0.15
					_merlon(st, base + Vector3.UP * 0.225, d3, n3, 0.25, 0.225, 0.15, Color.WHITE)
					_merlon(st, base + Vector3.UP * 0.575, d3, n3, 0.13, 0.125, 0.15, Color.WHITE)
			_ring_wall(st, at, 1.1, 1.1, yt, top, 4, q4)
			_shaft_openings(st, at, 4, q4, 1.1, yt + 0.5, 0.45, (top - yt) - 1.4, true, MINARET_DARK, 1, 0)
			_ring_wall(st, at, 1.1, 1.25, top, top + 0.2, 4, q4)
			_ring_cap(st, at, 1.25, top + 0.2, true, 4, q4)
			_revolve(st, at, CUPOLA, 0.75, 0.75, top + 0.2, 8, Color.WHITE)
			_jamour(st, Vector3(at.x, top + 0.95, at.y))
		"ottoman":
			# An eight-sided foot and its chamfer, the slender shaft, two balconies, a lip and a
			# tall lead cone.
			var yf := top * 0.14
			_ring_wall(st, at, 1.6, 1.6, 0.0, yf, 8, q8)
			_ring_wall(st, at, 1.6, 1.2, yf, yf + 0.6, 8, q8)
			_ring_wall(st, at, 1.2, 1.15, yf + 0.6, top, 8, q8)
			_shaft_openings(st, at, 8, q8, 1.18, top * 0.35, 0.16, 0.7, false, MINARET_DARK, 4, 1)
			_minaret_balcony(st, at, 8, q8, 1.17, 1.72, top * 0.58)
			_minaret_balcony(st, at, 8, q8, 1.15, 1.65, top * 0.84)
			_ring_wall(st, at, 1.15, 1.32, top - 0.12, top, 8, q8)
			_ring_cap(st, at, 1.32, top - 0.12, false, 8, q8)
			_ring_wall(st, at, 1.32, 0.0, top, top + 5.5, 8, q8, MINARET_LEAD)
			_finial(st, Vector3(at.x, top + 5.5, at.y), 0.35)
		"baghdadi":
			# A round brick shaft with two bands of tiles, a corbelled balcony, a tiled upper shaft
			# and a tiled bulb.
			var yb := top * 0.72
			_ring_wall(st, at, 1.45, 1.3, 0.0, yb, 16, 0.0, Color.WHITE, true)
			for y: float in [top * 0.32, top * 0.52]:
				var r := lerpf(1.45, 1.3, y / yb) + 0.03
				_ring_wall(st, at, r, r, y, y + 0.7, 16, 0.0, MINARET_TURQUOISE, true)
			_minaret_balcony(st, at, 16, 0.0, 1.3, 1.9, yb)
			_ring_wall(st, at, 1.0, 0.95, yb + 0.22, top, 16, 0.0, MINARET_TURQUOISE, true)
			_revolve(st, at, BULB, 1.0, 2.5, top, 16, MINARET_TURQUOISE)
			_finial(st, Vector3(at.x, top + 2.5 * 1.04, at.y), 0.35)
		_:
			# The Gulf's: a round shaft to two thirds of its height, a corbelled balcony, a narrower
			# upper shaft, a pointed cap and a finial.
			var mr := 1.3
			var balcony := top * 0.68
			_ring_wall(st, at, mr, mr * 0.95, 0.0, balcony, 16, 0.0, Color.WHITE, true)
			_minaret_balcony(st, at, 16, 0.0, mr * 0.95, mr + 0.6, balcony)
			_ring_wall(st, at, mr * 0.75, mr * 0.7, balcony + 0.22, top, 16, 0.0, Color.WHITE, true)
			_ring_wall(st, at, mr * 0.7, 0.0, top, top + 3.0, 16, 0.0, Color.WHITE, true)
			_finial(st, Vector3(at.x, top + 3.0, at.y), 0.35)


## A minaret's balcony at height `y` round a shaft of `sides` (turned by `phase`, radius `r`):
## corbelled out from the shaft in two steps under it (where the muqarnas are), its floor's edge, its
## floor, and a parapet round it.
func _minaret_balcony(st: SurfaceTool, at: Vector2, sides: int, phase: float, r: float, ro: float, y: float) -> void:
	var mid := lerpf(r, ro, 0.55)
	var is_round := sides >= 12
	_ring_wall(st, at, r, mid, y - 0.9, y - 0.5, sides, phase, Color.WHITE, is_round)
	_ring_wall(st, at, mid, mid, y - 0.5, y - 0.35, sides, phase, Color.WHITE, is_round)
	_ring_wall(st, at, mid, ro, y - 0.35, y, sides, phase, Color.WHITE, is_round)
	_ring_wall(st, at, ro, ro, y, y + 0.22, sides, phase, Color.WHITE, is_round)
	_ring_cap(st, at, ro, y + 0.22, true, sides, phase)
	_ring_wall(st, at, ro - 0.06, ro - 0.06, y + 0.22, y + 1.05, sides, phase, Color.WHITE, is_round)


## Openings on the faces of a `sides`-sided shaft (turned by `phase`; `r` its corners' radius at
## the opening's foot): `w` wide, from `y` up `hh`, with a pointed head when `pointed`; on every
## `every`-th face from face `first`.
func _shaft_openings(st: SurfaceTool, at: Vector2, sides: int, phase: float, r: float, y: float, w: float, hh: float, pointed: bool, col: Color, every := 1, first := 0) -> void:
	for j in range(first, sides, every):
		var a := phase + TAU * (j + 0.5) / sides
		var n2 := Vector2(cos(a), sin(a))
		var n3 := Vector3(n2.x, 0.0, n2.y)
		var c2 := at + n2 * (r * cos(PI / sides) + 0.05)
		_face(st, Vector3(c2.x, y + hh * 0.5, c2.y), n3, Vector3.UP, w * 0.5, hh * 0.5, col)
		if pointed:
			var d3 := n3.cross(Vector3.UP)
			var t := Vector3(c2.x, y + hh, c2.y)
			_tri_facing(st, t - d3 * w * 0.5, t + d3 * w * 0.5, t + Vector3.UP * w * 0.62, n3, col)


## A round shape turned from an outline of (radius, height) shares, `r` and `hgt` at full, standing
## at height `y`; smooth, each point of the outline lit by the mean of the two sides meeting there
## (a point on the axis straight up or down), or by `normals` when given (one per point).
func _revolve(st: SurfaceTool, at: Vector2, outline: Array, r: float, hgt: float, y: float, segs: int, col: Color, normals: Array = []) -> void:
	var pts: Array[Vector2] = []
	for o: Vector2 in outline:
		pts.append(Vector2(o.x * r, y + o.y * hgt))
	var side: Array[Vector2] = []
	for k in pts.size() - 1:
		side.append(ring_profile_normal(pts[k].x, pts[k + 1].x, pts[k].y, pts[k + 1].y))
	var at_point: Array[Vector2] = []
	for k in pts.size():
		if normals.size() == pts.size():
			at_point.append(normals[k])
		elif pts[k].x < 1e-5:
			var other := pts[k - 1] if k > 0 else pts[1]
			at_point.append(Vector2(0.0, 1.0 if pts[k].y >= other.y else -1.0))
		elif k == 0:
			at_point.append(side[0])
		elif k == pts.size() - 1:
			at_point.append(side[k - 1])
		else:
			at_point.append((side[k - 1] + side[k]).normalized())
	for k in pts.size() - 1:
		_ring_wall_n(st, at, pts[k].x, pts[k + 1].x, pts[k].y, pts[k + 1].y, segs, at_point[k], at_point[k + 1], 0.0, col)


## The Maghreb's jamour: a rod with three balls getting smaller up it.
func _jamour(st: SurfaceTool, at: Vector3) -> void:
	var c := Vector2(at.x, at.z)
	_ring_wall(st, c, 0.05, 0.04, at.y, at.y + 1.45, 6)
	for b: Vector2 in [Vector2(0.4, 0.2), Vector2(0.85, 0.15), Vector2(1.2, 0.1)]:
		_revolve(st, c, [Vector2(0.0, -1.0), Vector2(1.0, 0.0), Vector2(0.0, 1.0)], b.y, b.y, at.y + b.x, 6, Color(0.85, 0.72, 0.35))


## A round wall from y0 to y1, radius r0 at the foot to r1 at the top, facing out.
## (`segs` corners, the first at `phase` radians round from +x; a polygon's corner sits on the circle.)
## `smooth`: lit as the round thing it stands for, each corner's normal straight out from the axis
## (tilted with the taper), not each face flat: a dome or a round minaret of 16 faces read as 16
## flat boards once the light came from the right side (Nov 22). Squares and octagons stay flat.
func _ring_wall(st: SurfaceTool, at: Vector2, r0: float, r1: float, y0: float, y1: float, segs: int, phase := 0.0, col := Color.WHITE, smooth := false) -> void:
	if smooth:
		var n := ring_profile_normal(r0, r1, y0, y1)
		_ring_wall_n(st, at, r0, r1, y0, y1, segs, n, n, phase, col)
		return
	for j in segs:
		var b0 := phase + TAU * j / segs
		var b1 := phase + TAU * (j + 1) / segs
		var p0 := Vector3(at.x + cos(b1) * r0, y0, at.y + sin(b1) * r0)
		var p1 := Vector3(at.x + cos(b0) * r0, y0, at.y + sin(b0) * r0)
		var p2 := Vector3(at.x + cos(b0) * r1, y1, at.y + sin(b0) * r1)
		var p3 := Vector3(at.x + cos(b1) * r1, y1, at.y + sin(b1) * r1)
		_quad(st, PackedVector3Array(), p0, p1, p2, p3, col)


## A round wall's normal in its outline: (out from the axis, up), square to the side from (r0, y0)
## to (r1, y1).
static func ring_profile_normal(r0: float, r1: float, y0: float, y1: float) -> Vector2:
	return Vector2(y1 - y0, r0 - r1).normalized()


## A round wall with its normals given in the outline at its foot (`nb`) and top (`nt`), each
## (out from the axis, up), turned round to each corner: smooth across the corners (and, with
## the next ring's normals the same where they meet, across the rings).
func _ring_wall_n(st: SurfaceTool, at: Vector2, r0: float, r1: float, y0: float, y1: float, segs: int, nb: Vector2, nt: Vector2, phase := 0.0, col := Color.WHITE) -> void:
	var c := _tinted(col)
	for j in segs:
		var b0 := phase + TAU * j / segs
		var b1 := phase + TAU * (j + 1) / segs
		var p0 := Vector3(at.x + cos(b1) * r0, y0, at.y + sin(b1) * r0)
		var p1 := Vector3(at.x + cos(b0) * r0, y0, at.y + sin(b0) * r0)
		var p2 := Vector3(at.x + cos(b0) * r1, y1, at.y + sin(b0) * r1)
		var p3 := Vector3(at.x + cos(b1) * r1, y1, at.y + sin(b1) * r1)
		var n0 := Vector3(cos(b1) * nb.x, nb.y, sin(b1) * nb.x)
		var n1 := Vector3(cos(b0) * nb.x, nb.y, sin(b0) * nb.x)
		var n2 := Vector3(cos(b0) * nt.x, nt.y, sin(b0) * nt.x)
		var n3 := Vector3(cos(b1) * nt.x, nt.y, sin(b1) * nt.x)
		# (As _quad's triangles: p0, p2, p1 and p0, p3, p2.)
		for k: int in [0, 2, 1, 0, 3, 2]:
			st.set_color(c)
			st.set_normal([n0, n1, n2, n3][k])
			st.add_vertex([p0, p1, p2, p3][k])


## A flat disc of radius r at height y, facing up (or down); `segs` and `phase` as _ring_wall's.
func _ring_cap(st: SurfaceTool, at: Vector2, r: float, y: float, up: bool, segs := 16, phase := 0.0, col := Color.WHITE) -> void:
	for j in segs:
		var b0 := phase + TAU * j / segs
		var b1 := phase + TAU * (j + 1) / segs
		var a := Vector3(at.x, y, at.y)
		var p := Vector3(at.x + cos(b0) * r, y, at.y + sin(b0) * r)
		var q := Vector3(at.x + cos(b1) * r, y, at.y + sin(b1) * r)
		# (Measured: a, q, p is seen from below; `up` was drawn upside down, and the balcony's
		# floor seen from above was its underside a quarter metre lower.)
		if up:
			_tri(st, a, p, q, col)
		else:
			_tri(st, a, q, p, col)


## A finial: a short rod with a ball, standing at `at`.
func _finial(st: SurfaceTool, at: Vector3, size: float) -> void:
	_ring_wall(st, Vector2(at.x, at.z), size * 0.12, size * 0.12, at.y, at.y + size * 1.6, 6)
	_ring_wall(st, Vector2(at.x, at.z), size * 0.45, size * 0.45, at.y + size * 0.6, at.y + size * 1.1, 8)


## Windows and a door on each building, by the district's style: [window width, height, sill
## above the floor, spacing along the wall]. Najdi windows are small and high; Gulf ones have
## shutters; Cairo and Damascus are taller; modern towers get bands of glass.
const WINDOWS := {
	"najdi": [0.7, 0.8, 1.5, 3.6], "gulf": [0.9, 1.3, 0.9, 3.2], "cairene": [1.0, 1.7, 0.8, 3.0],
	"damascene": [0.9, 1.5, 0.9, 3.2], "gulf_modern": [2.6, 2.0, 0.6, 3.0], "hijazi": [0.9, 1.6, 0.8, 3.0],
	"baghdadi": [0.9, 1.5, 0.9, 3.2], "maghrebi": [0.8, 1.2, 1.2, 3.4],
}
## Where every other upper-floor window is a wooden bay standing out from the wall: Cairo's and
## Damascus's mashrabiyas, Baghdad's shanasheel.
const BAY_STYLES := ["cairene", "damascene", "baghdadi"]
## The old cities: paved lanes, asphalt only on the main roads, no pavements on the lanes.
const OLD_STYLES := ["najdi", "cairene", "damascene", "gulf", "hijazi", "baghdadi", "maghrebi"]
## Baghdad's shanasheel: dark varnished wood, or painted turquoise or blue.
const SHANASHEEL_COLOURS := [Color(0.28, 0.18, 0.1, PART_WOOD), Color(0.24, 0.16, 0.1, PART_WOOD), Color(0.14, 0.36, 0.38, PART_PAINT), Color(0.18, 0.26, 0.42, PART_PAINT)]


## Windows with a light behind them: dark glass by day, a warm glow when set_night is on.
func _lit_material() -> ShaderMaterial:
	if _lit_windows == null:
		_lit_windows = ShaderMaterial.new()
		_lit_windows.shader = load("res://scenes/maps/lit_windows.gdshader")
		_lit_windows.set_shader_parameter("night", 1.0 if night else 0.0)
	return _lit_windows


## A wet night's lamplight on the streets (wet_glow.gdshader; the owner, Nov 23, after GTA 6: neon
## and street lights in the wet asphalt): under each lamp a streak on the street as long as its light
## is seen reflected from the eye, `wet` strong; none by day or dry (Range, from the time of day).
## Client only. (The renderer here has no reflections of its own but the sky's.)
var _lamp_feet: Array[Transform3D] = []
var _wet_glow: ShaderMaterial
var wet_glows := 0
func set_wet(w: float, at_night: bool) -> void:
	var strength := w if at_night else 0.0
	if _wet_glow == null:
		if strength <= 0.0 or server_only or _lamp_feet.is_empty():
			return
		var quad := QuadMesh.new()
		quad.size = Vector2(1.0, 1.0)
		quad.orientation = PlaneMesh.FACE_Y
		# (Drawn from the lamp's foot towards the eye, up to 45 m: its bounds as big, so a streak
		# whose lamp is off the side of the view is still drawn.)
		quad.custom_aabb = AABB(Vector3(-46.0, -1.0, -46.0), Vector3(92.0, 2.0, 92.0))
		_wet_glow = ShaderMaterial.new()
		_wet_glow.shader = load("res://scenes/maps/wet_glow.gdshader")
		quad.material = _wet_glow
		var before := get_child_count()
		_instances(quad, _lamp_feet, 160.0, false)
		for i in range(before, get_child_count()):
			(get_child(i) as Node).name = "WetGlow_%d" % (i - before)
		wet_glows = _lamp_feet.size()
	_wet_glow.set_shader_parameter("strength", strength)


## Reuse the night batches across tier changes. Hide dry batches to avoid transparent draws.
func set_high_sheen(w: float, high: bool) -> void:
	set_wet(w, true)
	if _wet_glow == null:
		return
	var path := "res://scenes/maps/wet_glow_high.gdshader" if high else "res://scenes/maps/wet_glow.gdshader"
	_wet_glow.shader = load(path)
	_wet_glow.set_shader_parameter("strength", w)
	for child in get_children():
		if child is MultiMeshInstance3D and child.name.begins_with("WetGlow_"):
			child.visible = w > 0.0


## Night: lamp heads and a quarter of the windows glow, and lamps throw a pool of light on the
## street; by day all of it is off.
const RiyadhCity = preload("res://scenes/maps/styles/riyadh_city.gd")
const NightShops = preload("res://scenes/maps/night_shops.gd")
var _night_shops: NightShops


func _refresh_shop_quality() -> void:
	if _night_shops != null:
		var high := _gfx_level() >= Quality.HIGH
		_night_shops.set_high(high)
		if city == "riyadh" and (high or _lit_windows != null):
			_lit_material().set_shader_parameter("energy", 1.95 if high else 1.1)


func _prepare_night_shops() -> void:
	if server_only or city not in NightShops.ROADS or _night_shops != null or not is_inside_tree():
		return
	if DisplayServer.get_name() == "headless":
		return
	_night_shops = NightShops.new()
	_night_shops.visible = false
	add_child(_night_shops)
	if city == "riyadh":
		_night_shops.batha_lamps = _lamp_feet
	_night_shops.build(RiyadhCity.lift_neon(self, NightShops.fronts(data, city)) if city == "riyadh" else NightShops.fronts(data, city), false)
	var settings := get_node_or_null("/root/Settings")
	if settings and settings.has_signal("changed"):
		settings.connect("changed", _refresh_shop_quality)
	_refresh_shop_quality()


var _night_props: NightProps
var _props_at_night := false
func set_night(on: bool) -> void:
	night = on
	if on:
		_light_the_night()
	if _night_shops:
		_night_shops.visible = on
	if _lit_windows:
		_lit_windows.set_shader_parameter("night", 1.0 if on else 0.0)
	if _openings:
		_openings.set_shader_parameter("night", 1.0 if on else 0.0)
	OwnWares.set_night(on)
	for m in _sky_mats:
		m.set_shader_parameter("night", 1.0 if on else 0.0)
	# (The street's own lamps and lanterns: their glass is lit by their glare, _hang_glows, so one can be
	# broken. The styles' own lanterns still glow by this.)
	if _lamp_glow:
		_lamp_glow.emission_enabled = on
	for pool in _pools:
		pool.visible = on
	NightLight.show(night_map, night_rect, on)
	# (The street's plain things take the lamps' and signs' light too.)
	if on == _props_at_night:
		return
	_props_at_night = on
	if not on:
		if _night_props:
			_night_props.put_back(true)
	elif _night_props:
		_night_props.again()
	elif not server_only and not "props" in _perf_off():
		_night_props = NightProps.new()
		_night_props.light(self)


## The parts of the openings by their vertex colour's alpha (openings.gdshader): wood (its grain),
## painted wood (worn through to the wood), glass (the sky in it, a room and a curtain behind it),
## and anything else (alpha 1) as it was.
const PART_WOOD := 0.75
const PART_PAINT := 0.5
const PART_GLASS := 0.25
## A whole-leaf painted door panel (openings.gdshader samples najdi_door_planks by the UV carried in
## the vertex colour's red and green), and the window shutters' painted pair (najdi_shutter, PART_SHUTTER).
## Only the styles with those scans use them (the painting is Najdi); the rest keep the plain planks.
const PART_DOOR := 0.4
const PART_SHUTTER := 0.44
## Our own fittings on the walls (openings.gdshader, make_details.py): the face's place on its tile in
## the vertex colour's red and green, which tile (DETAIL_*, a fifteenth each) in its blue.
const PART_DETAIL := 0.92
const DETAILS := "res://assets/models/own/details/details.png"
const DETAIL_AC := 0
const DETAIL_AC_SIDE := 1
const DETAIL_AWNING := 2
## The awnings' cloths: [ground, stripe], sun-faded.
const AWNINGS := [[Color(0.62, 0.16, 0.13), Color(0.90, 0.86, 0.76)], [Color(0.16, 0.34, 0.27), Color(0.88, 0.85, 0.74)], [Color(0.17, 0.30, 0.50), Color(0.90, 0.88, 0.80)],
	[Color(0.74, 0.52, 0.20), Color(0.90, 0.84, 0.70)], [Color(0.56, 0.50, 0.40), Color(0.56, 0.50, 0.40)], [Color(0.50, 0.19, 0.15), Color(0.50, 0.19, 0.15)],
	[Color(0.24, 0.36, 0.30), Color(0.24, 0.36, 0.30)], [Color(0.80, 0.74, 0.62), Color(0.62, 0.42, 0.28)]]
const DOOR_PANEL_STYLES := ["najdi"]


## A window's glass colour (the glass part's alpha) and its own number (0..15, from `wh`), which the
## shader reads from its UV's whole part (_opening's `uv_shift`) to give it its own curtain.
static func _glass_of(glass: Color) -> Color:
	return Color(glass.r, glass.g, glass.b, PART_GLASS)


static func _window_number(wh: int) -> float:
	return float(posmod(wh / 5, 16))


## Settings.perf_off here (measuring on a device), none when there are no settings.
func _perf_off() -> PackedStringArray:
	var settings: Node = get_tree().root.get_node_or_null("Settings") if is_inside_tree() else null
	return settings.perf_off if settings else PackedStringArray()


func _gfx_level() -> int:
	var settings: Node = get_tree().root.get_node_or_null("Settings") if is_inside_tree() else null
	return clampi(int(settings.graphics) if settings else 1, 0, 3)


func _openings_material() -> ShaderMaterial:
	if _openings == null:
		_openings = ShaderMaterial.new()
		_openings.shader = load("res://scenes/maps/openings.gdshader")
		for map: String in ["diff", "rough"]:
			var path := MobileRes.pick(MapKit.TEXTURES % ["old_planks_02", "old_planks_02", map, "2k"])
			if ResourceLoader.exists(path):
				_openings.set_shader_parameter("wood_tex" if map == "diff" else "wood_rough", load(path))
		_openings.set_shader_parameter("noise_tex", MapKit.wear_noise())
		if ResourceLoader.exists(DETAILS):
			var ground := PackedColorArray()
			var stripe := PackedColorArray()
			for k in 12:
				ground.append(AWNINGS[k % AWNINGS.size()][0])
				stripe.append(AWNINGS[k % AWNINGS.size()][1])
			_openings.set_shader_parameter("details", load(DETAILS))
			_openings.set_shader_parameter("awning_a", ground)
			_openings.set_shader_parameter("awning_b", stripe)
			_openings.set_shader_parameter("own_details", 1.0)
		# (Our own shops behind the ground floors' glass; the half-size sheet on low.)
		var rooms := SHOP_ROOMS if _gfx_level() > 0 else SHOP_ROOMS.replace("_2k", "_1k")
		if ResourceLoader.exists(rooms):
			_openings.set_shader_parameter("shop_rooms", load(rooms))
			_openings.set_shader_parameter("own_rooms", 1.0)
			_openings.set_shader_parameter("shop_depth", load(OwnWares.ROOMS_DEPTH))
			_openings.set_shader_parameter("shop_steps", OwnWares.LOOK if _gfx_level() > 0 else OwnWares.LOOK_LOW)
			_openings.set_shader_parameter("shop_near", OwnWares.NEAR if _gfx_level() > 0 else OwnWares.NEAR_LOW)
			_shop_rooms_on = true
		# The Najdi towns' house doors: their own painted panel (the door branch of the shader).
		if String(data.get("style", "")) in DOOR_PANEL_STYLES:
			for set_name: String in ["najdi_door_planks", "najdi_shutter"]:
				var prefix := "door" if set_name == "najdi_door_planks" else "shutter"
				for map: String in ["diff", "rough", "ao"]:
					var dpath := MobileRes.pick(MapKit.TEXTURES % [set_name, set_name, map, "2k"])
					if ResourceLoader.exists(dpath):
						var suffix := "tex" if map == "diff" else map
						_openings.set_shader_parameter("%s_%s" % [prefix, suffix], load(dpath))
		# Tripoli's and Algiers' louvred shutters (styles/maghrebi.gd).
		if String(data.get("style", "")) == "maghrebi":
			MaghrebiStyle.shutter_textures(_openings)
		_openings.set_shader_parameter("night", 1.0 if night else 0.0)
		# (Bur Dubai's and Deira's shop glass on every street: the rooms behind lit at 0.6 read as
		# bright white empty houses seen from the street, the owner, Dec 13. styles/gulf.gd.)
		if String(data.get("style", "")) == "gulf":
			_openings.set_shader_parameter("inside_light", GulfStyle.INSIDE_LIGHT)
			_openings.set_shader_parameter("shop_goods", 1.0)
		# (Baghdad's Al-Rasheed and Mutanabbi Street: shelves of goods behind the shops' glass, not
		# bare rooms; BaghdadiStyle.raised_shutters.)
		# (And everywhere else: the modern cities' shop glass showed bare dark rooms, empty shops
		# down Olaya, Talaat Harb, Foch and Amman's streets, the QA look review, Dec 21. Ground
		# floor panes over 2 m only, openings.gdshader.)
		# (Three in four: the rest curtained or bare as before, for a street of different shops.)
		else:
			# (Every one with our own rooms: sixteen different shops, no two next door the same.)
			_openings.set_shader_parameter("shop_goods", 1.0 if _shop_rooms_on else 0.75)
	return _openings


## Dark openings a hand's width in front of the walls: a window per floor every few metres along
## each wall long enough, none on walls against a neighbour (they cannot be seen), and a door
## on the longest wall. Vertex colours: window glass and shutters, door wood.
func _facade(st: SurfaceTool, poly: PackedVector2Array, h: float, levels: int, kind: String, open_door := false, open_upper := false, door := -1, lit: SurfaceTool = null, glass_st: SurfaceTool = null) -> void:
	if glass_st == null:
		glass_st = st
	var w: Array = WINDOWS.get(String(data.get("style", "najdi")), WINDOWS["najdi"])
	var floors := clampi(levels, 1, 40)
	var floor_h := h / floors if kind != "mosque" else h
	var longest := 0
	var longest_len := 0.0
	var n := poly.size()
	for i in n:
		var len_i := poly[i].distance_to(poly[(i + 1) % n])
		if len_i > longest_len:
			longest_len = len_i
			longest = i
	# An open house's doorway may be on another wall (see door_edge).
	if door >= 0:
		longest = door
	var style := String(data.get("style", ""))
	var glass := Color(0.09, 0.08, 0.07) if style != "gulf_modern" else Color(0.18, 0.24, 0.28)
	# (A square nobody comes near on the low tier: PLAIN_OUTSIDE.)
	var far_off := st.has_meta("plain")
	var plain_from := 0.0 if far_off else PLAIN_FROM
	# (A modern tower's open lobbies, _lobby_tower: nothing drawn across them, and its way in is theirs.)
	var lob_spans: Array = _lobby_spans.get(_lobby_key(poly), []) if style == "gulf_modern" and not _lobby_spans.is_empty() else []
	# The Maghreb's shutters in the house's own paint, its door's (_door_leaf's pick, by its middle).
	var house_paint := -1
	if style == "maghrebi":
		var dm := (poly[longest] + poly[(longest + 1) % n]) * 0.5
		house_paint = posmod(hash(Vector2i(roundi(dm.x * 3.0), roundi(dm.y * 3.0))), MAGHREBI_SHUTTERS.size())
	for i in n:
		var a := poly[i]
		var b := poly[(i + 1) % n]
		var edge := b.distance_to(a)
		if edge < 2.2:
			continue
		var dir := (b - a) / edge
		var out := Vector2(dir.y, -dir.x)
		var mid := (a + b) * 0.5
		if _in_building(mid + out * 1.2):
			continue
		var edge_spans := _lobby_spans_on(lob_spans, i) if not lob_spans.is_empty() else []
		# A mosque's wall is its own (_mosque_wall): it had a house's small windows along its foot.
		if kind == "mosque":
			_mosque_wall(st, a, dir, out, edge, h, style, i == longest)
			continue
		var count := floori((edge - 1.0) / float(w[3]))
		# (How far this wall stands out from the first floor up, Tripoli and Algiers: its windows with it;
		# not a wall whose upstairs windows are open through it.)
		var jut := MaghrebiStyle.jut_at(self, a, b) if style == "maghrebi" and (not open_upper or i == longest) else 0.0
		if jut > 0.0:
			MaghrebiStyle.kbou(st, a, dir, out, edge, floor_h, jut)
		# Modern blocks of three floors or more: shops on the ground floor (see _shopfront).
		var shops := (style == "gulf_modern" and floors >= 3 and kind != "mosque" and floor_h > 3.2 and GulfStyle.modern_shops_at(self, poly)) \
			or (style == "cairene" and CaireneStyle.shops(self, floors, kind, floor_h)) \
			or (style == "damascene" and DamasceneStyle.shops(self, floors, kind, floor_h)) \
			or (style == "gulf" and GulfStyle.shops(self, poly, floors, kind, floor_h)) \
			or (style == "baghdadi" and BaghdadiStyle.shops(self, poly, floors, kind, floor_h)) \
			or (style == "maghrebi" and MaghrebiStyle.shops(self, poly, kind, floor_h))
		# (Al-Batha's rows of shops stand before their walls, riyadh_city.gd: no window behind them.)
		var riyadh_row: bool = style == "najdi" and RiyadhCity.shop_wall(self, a, b)
		if shops and style == "maghrebi":
			MaghrebiStyle.shopfront(self, st, a, dir, out, edge, floor_h, i == longest and not open_door)
		elif shops:
			_shopfront(st, a, dir, out, edge, floor_h, i == longest and not open_door and lob_spans.is_empty(), glass_st, edge_spans)
		# (A mural, posters, tiles, a rug on a house's bare wall: OwnFronts.wall.)
		var painted := OwnFronts.wall(self, st, poly, i, dir, out, edge, floor_h, i == longest, float(w[3])) \
			if kind in ["house", "commercial"] and not shops and not riyadh_row and style != "gulf_modern" else []
		for f in floors:
			if (shops or riyadh_row) and f == 0:
				continue
			var y0: float = f * floor_h + float(w[2])
			if y0 + float(w[1]) > h - 0.3:
				break
			for k in count:
				var t := (k + 0.5) / count * edge
				if i == longest and f == 0 and absf(t - edge * 0.5) < 1.6:
					continue
				if f == 0 and not painted.is_empty() and t > float(painted[0]) - float(w[0]) * 0.5 - 0.15 and t < float(painted[1]) + float(w[0]) * 0.5 + 0.15:
					continue
				if f == 0 and not edge_spans.is_empty() and _in_spans(edge_spans, t, float(w[0]) * 0.5 + 0.3):
					continue
				# None where the house next door stands against this part of the wall up past the
				# window's foot: a wall half against a neighbour had its windows and bays all along it,
				# the bays standing into the neighbour and out through its roof (in Cairo about 20
				# thousand faces looked into another building: tools/normals_probe.gd).
				if beside_height(a + dir * t, out) > y0 - 0.3:
					continue
				# Damascus, Amman and Beirut each their own (scenes/maps/styles/damascene.gd): Beirut's
				# triple arches, no wooden bays in Amman or Beirut.
				var levant := DamasceneStyle.facade_window(self, st, glass_st, a, dir, out, edge, t, k, count, f, floors, floor_h, y0, h) \
					if style == "damascene" else DamasceneStyle.KEEP
				if levant == DamasceneStyle.DRAWN:
					continue
				# Cairo and Damascus: every other upper-floor window is a mashrabiya, a wooden
				# lattice bay standing out from the wall.
				if style in BAY_STYLES and f >= 1 and k % 2 == 0 and floors >= 2 and CaireneStyle.bays(self) and levant != DamasceneStyle.PLAIN:
					if style == "baghdadi":
						var sb := posmod(hash(Vector2i(roundi(poly[0].x), roundi(poly[0].y))), SHANASHEEL_COLOURS.size())
						_mashrabiya(st, a + dir * t, dir, out, y0 - 0.3, minf(floor_h - 0.4, 2.2), SHANASHEEL_COLOURS[sb], 1.6, far_off)
					else:
						_mashrabiya(st, a + dir * t, dir, out, y0 - 0.3, minf(floor_h - 0.4, 2.2), BAY_WOOD, 1.5, far_off)
					continue
				# Jeddah: the rawasheen, wide wooden bays up two floors at a time, each house's
				# painted its own colour (brown, green, teal, blue), on the floors above the ground.
				if style == "hijazi" and f >= 1 and floors >= 2 and not kind in HijaziStyle.SACRED_KINDS \
						and HijaziStyle.bay(self, st, i == longest, f, k, a + dir * t, dir, out, y0, floor_h, h, poly):
					continue
				# An open upstairs window is a real hole in the wall (see _extrude_open): nothing drawn.
				# (But its surround, the leaves folded back on the wall: it was a bare square of light.)
				if open_upper and f == 1 and i != longest:
					OwnFronts.open_window(st, a + dir * t, out, float(w[0]), y0, float(w[1]), hash(Vector2i(roundi(poly[0].x), roundi(poly[0].y))))
					continue
				# About one window in four has a light behind it (it glows at night only).
				var wp := a + dir * t + (out * jut if f >= 1 else Vector2.ZERO)
				var wh := hash(Vector3i(roundi((a.x + dir.x * t) * 4.0), f, roundi((a.y + dir.y * t) * 4.0)))
				# (Not on the ground floor: its shops are shut at night, and their lit panels next to
				# the camera read as flat cream boards.)
				var lit_here := posmod(wh, 4) == 0 and f > 0
				# How bright this room is (the lit windows' shader reads it from the alpha).
				var lit_glass := Color(glass.r, glass.g, glass.b, 0.45 + float(posmod(wh / 4, 100)) / 180.0)
				if lit_here and lit:
					_opening(lit, wp, dir, out, float(w[0]), y0, float(w[1]), lit_glass, true)
				else:
					_opening(glass_st, wp, dir, out, float(w[0]), y0, float(w[1]), _glass_of(glass), glass_st != st, _window_number(wh))
				# (Jeddah's frames near only, with its rawasheen's work: HijaziStyle.work_tool.)
				var frame_st: SurfaceTool = HijaziStyle.work_tool(self, wp, st) if style == "hijazi" else st
				if _plain_high and y0 >= plain_from:
					_window_frame_flat(st, wp, dir, out, float(w[0]), y0, float(w[1]), style)
					if style != "gulf_modern":
						_window_dress(st, wp, dir, out, float(w[0]), y0, float(w[1]), style, wh, lit_here and lit != null, house_paint, true)
				else:
					_window_frame(frame_st, wp, dir, out, float(w[0]), y0, float(w[1]), style)
					_window_dress(st, wp, dir, out, float(w[0]), y0, float(w[1]), style, wh, lit_here and lit != null, house_paint)
				# (Downtown Cairo's and Khartoum's own: styles/cairene.gd.)
				if style == "cairene" and CaireneStyle.window_extra(self, st, wp, dir, out, float(w[0]), y0, float(w[1]), f, floor_h, wh):
					continue
				# (Beirut's and Amman's own: styles/damascene.gd.)
				if style == "damascene" and DamasceneStyle.window_extra(self, st, wp, dir, out, float(w[0]), y0, float(w[1]), f, floor_h, wh):
					continue
				# (Tripoli's and Algiers' own: styles/maghrebi.gd.)
				if style == "maghrebi" and MaghrebiStyle.window_extra(self, st, poly, kind, wp, dir, out, float(w[0]), y0, f, floor_h, wh):
					continue
				# Balconies: a slab out under the window with a low wall round it, on upper floors of
				# the newer quarters (Cairo's, Amman's and Damascus's flats; Gulf towers fewer).
				if f >= 1 and style in BALCONY_SHARE and posmod(wh / 13, BALCONY_SHARE[style]) == 0 and floor_h >= 2.8:
					_balcony(st, wp, dir, out, float(w[0]) + 0.6, f * floor_h)
				# A split air conditioner's outdoor unit under about one window in three (Gulf, Cairo, Baghdad
				# and Levant walls are dotted with them).
				if f >= 1 and not far_off and style in AC_STYLES and posmod(wh / 7, 3) == 0 and not (f == 1 and not edge_spans.is_empty() and _in_spans(edge_spans, t, 0.6)):
					_ac_unit(st, wp + dir * (float(w[0]) * 0.25), dir, out, y0 - AC_SIZE.y - 0.05)
		if style == "hijazi":
			HijaziStyle.wall(self, st, a, dir, out, edge, h, floors, floor_h, kind)
		if style == "cairene":
			CaireneStyle.wall_extra(self, st, a, dir, out, edge, h, floors, floor_h, kind, shops)
		if style == "damascene":
			DamasceneStyle.wall_extra(self, st, a, dir, out, edge, h, floors, floor_h, kind, shops)
		# (A drainpipe where one house of a long block meets the next, HousePaint.cuts, on two in three.)
		if _pipes and kind in ["house", "commercial"] and h > 4.0:
			var pipe_from := (minf(floor_h - 0.25, 3.2) + 0.5) if shops else 0.0
			for t in HousePaint.cuts(a, b):
				var pc := a + dir * t
				if posmod(hash(Vector2i(roundi(pc.x), roundi(pc.y))), 3) > 0 and beside_height(pc, out) < 0.5:
					HousePaint.pipe(self, st, pc, dir, out, pipe_from, h)
		if style == "maghrebi":
			MaghrebiStyle.wall_extra(self, st, a, dir, out, edge, h, kind, i == longest and kind != "mosque", jut, floor_h)
		if i == longest and kind != "mosque" and not open_door and lob_spans.is_empty() \
				and not (style == "hijazi" and HijaziStyle.door(self, st, a + dir * (edge * 0.5), dir, out, edge, h, kind)):
			_wood_door(st, a + dir * (edge * 0.5), dir, out, 1.3, 2.3)
		if i == longest and open_door:
			_door_leaf(st, mid, dir, out)
		# Najdi: a row of small triangular vents under the roof.
		if String(data.get("style", "")) == "najdi":
			var vents := floori(edge / 0.9)
			for k in vents:
				var t := (k + 0.5) / vents * edge
				var c := a + dir * t + out * 0.03
				var y := h - 0.75
				if beside_height(a + dir * t, out) > y - 0.1:
					continue
				var l := c - dir * 0.17
				var r := c + dir * 0.17
				for v: Vector3 in [Vector3(l.x, y, l.y), Vector3(r.x, y, r.y), Vector3(c.x, y + 0.36, c.y)]:
					st.set_color(Color(0.1, 0.08, 0.07))
					st.set_normal(Vector3(out.x, 0, out.y))
					st.add_vertex(v)
			_najdi_wood(st, a, dir, out, edge, h, floors, floor_h, kind)
			if kind in ["house", "commercial"] and RiyadhCity.gypsum(poly):
				RiyadhCity.gypsum_wall(self, st, a, dir, out, edge, h, floors, floor_h, w, count, i == longest, riyadh_row, painted, open_upper)


## Ground-floor shops on a modern block's walls on the street: glass fronts in bays SHOP_BAY wide (the
## wall between them stands for the frames), from the pavement to under a sign band in the shop's
## colour; the bay where the door is left to the door. (The owner, Nov 1: "develop the buildings";
## Olaya's ground floors were the same window grid as the floors above.)
const SHOP_BAY := 4.2
const SHOP_ROOMS := "res://assets/models/own/shops/shop_rooms_2k.jpg"
const SHOP_GLASS := Color(0.12, 0.17, 0.2)
const SHOP_COLOURS := [Color(0.62, 0.12, 0.1), Color(0.1, 0.32, 0.55), Color(0.12, 0.42, 0.24), Color(0.85, 0.62, 0.12),
	Color(0.92, 0.9, 0.86), Color(0.3, 0.16, 0.42), Color(0.08, 0.08, 0.09)]
func _shopfront(st: SurfaceTool, a: Vector2, dir: Vector2, out: Vector2, edge: float, floor_h: float, with_door: bool, glass_st: SurfaceTool = null, lobby_spans: Array = []) -> void:
	if glass_st == null:
		glass_st = st
	var bays := maxi(1, floori((edge - 0.6) / SHOP_BAY))
	var glass_top := minf(2.9, floor_h - 0.75)
	for k in bays:
		var t := (k + 0.5) / bays * edge
		if with_door and absf(t - edge * 0.5) < SHOP_BAY * 0.5 + 0.4:
			continue
		# (Not across a lobby's open front, _lobby_tower.)
		if not lobby_spans.is_empty() and _in_spans(lobby_spans, t, edge / bays * 0.5):
			continue
		var at := a + dir * t
		var width := edge / bays - 0.35
		var hb := posmod(hash(Vector2i(roundi(at.x * 3.0), roundi(at.y * 3.0))), SHOP_COLOURS.size())
		_opening(glass_st, at, dir, out, width, 0.12, glass_top - 0.12, _glass_of(SHOP_GLASS), glass_st != st, _window_number(posmod(hash(Vector2i(roundi(at.x * 2.0), roundi(at.y * 2.0) + 5)), 9973)))
		_opening(st, at, dir, out, width, glass_top + 0.18, 0.6, SHOP_COLOURS[hb])


## The shop signs (SIGN_DIR's pictures) over about half the modern ground-floor shops' bays, on their
## coloured bands (as _shopfront lays the bays out), in the fighting area: into `by_sign`.
var shop_signs_hung := 0
var _shop_rooms_on := false
## Shops shut: a metal roller shutter down over SHUT_SHARE % of the ground-floor shops' bays in the
## fighting area (Poly Haven's Rollershutter Window 01 and Door, CC0, their clean ones; stretched to
## the bay), as a street in a city at war has them; [model's file, its width and height (m)].
const SHUT_SHARE := 40
const SHUTTERS := [["res://assets/models/rollershutter_window_01/rollershutter_window_01_lite.res", Vector2(2.1, 1.85)],
	["res://assets/models/rollershutter_door/rollershutter_door_lite.res", Vector2(1.08, 2.4)]]
var shop_shutters_down := 0
## The town that remembers (DistrictMemory): every shop bay a shutter can come down over,
## [model, its place, its quarter, its number 0-99]; how many in a hundred are shut by the
## quarter's mood (all where it has turned hostile, few where it is at peace).
var shutter_bays: Array = []
## (One multimesh a model and SHUTTER_CELL square, drawn to SHUTTER_RANGE from its middle: one a
## model over the whole fighting area was drawn whole whenever any of it was in view, every
## shutter in the district, 540 thousand triangles a frame in Deira, 240 thousand in Bur Dubai,
## the owner's stutter there, Dec 13.) Vector3i(model, cell x, cell z) -> MultiMesh.
const SHUTTER_CELL := 128.0
const SHUTTER_RANGE := 150.0
var _shutter_mm: Dictionary = {}


static func _shutter_key(model: int, at: Vector3) -> Vector3i:
	return Vector3i(model, floori(at.x / SHUTTER_CELL), floori(at.z / SHUTTER_CELL))
const SHUT_BY_MOOD := {"hostile": 100, "wary": 70, "calm": SHUT_SHARE, "friendly": 12}


## Brings shutters down or up over the shops by each quarter's mood (`mood_of`: Callable(quarter:
## Vector2i) -> String; none: every quarter calm). The shut ones are the multimeshes' first
## instances, the rest not drawn. Returns how many are down.
var _shutter_mood := Callable()
func set_shutters(mood_of := Callable()) -> int:
	_shutter_mood = mood_of
	var lists := {}
	shop_shutters_down = 0
	for b: Array in shutter_bays:
		# (None over a building the shelling brought down: it stood alone at the heap's foot, QA.)
		if b.size() > 4 and (fallen.has(int(b[4])) or _falling.has(int(b[4]))):
			continue
		var mood: String = mood_of.call(b[2]) if mood_of.is_valid() else "calm"
		if int(b[3]) < int(SHUT_BY_MOOD.get(mood, SHUT_SHARE)):
			(lists.get_or_add(_shutter_key(b[0], (b[1] as Transform3D).origin), []) as Array).append(b[1])
			shop_shutters_down += 1
	for key: Vector3i in _shutter_mm:
		var mm: MultiMesh = _shutter_mm[key]
		var list: Array = lists.get(key, [])
		for i in list.size():
			mm.set_instance_transform(i, list[i])
		mm.visible_instance_count = list.size()
	return shop_shutters_down


func _shopfront_signs(by_sign: Dictionary) -> void:
	shop_signs_hung = 0
	shop_shutters_down = 0
	shutter_bays.clear()
	# (Tripoli's and Algiers' shops: styles/maghrebi.gd.)
	if String(data.get("style", "")) == "maghrebi":
		shop_signs_hung = MaghrebiStyle.shop_signs(self, by_sign)
		return
	# (And Dubai's and Deira's shop streets: styles/gulf.gd shop_building.)
	var gulf := String(data.get("style", "")) == "gulf"
	# (Baghdad's Al-Rasheed: its shutters here, its signs on the arcades, BaghdadiStyle.rasheed.)
	var baghdad := String(data.get("style", "")) == "baghdadi"
	if String(data.get("style", "")) == "cairene" and OwnWares.signs_ready():
		shop_signs_hung = CaireneStyle.shop_signs(self, by_sign)
		return
	if String(data.get("style", "")) != "gulf_modern" and not gulf and not baghdad:
		return
	var own_signs := OwnWares.signs_ready()
	var area := Rect2(_play_centre - play_half(), play_half() * 2.0)
	var texs := {}
	for b: Dictionary in data["buildings"]:
		var kind := String(b["kind"])
		var h: float = b["height"]
		var floors := clampi(int(b["levels"]), 1, 40)
		var floor_h := h / floors
		if baghdad:
			if floors < 2 or floor_h < 2.9 or not BaghdadiStyle.shop_building(self, b):
				continue
		elif gulf:
			if floor_h < 2.9 or not GulfStyle.shop_building(self, b):
				continue
		elif kind == "mosque" or floors < 3 or floor_h <= 3.2 or not GulfStyle.modern_shops(b):
			continue
		var poly := _poly(b["poly"])
		if poly.size() < 3:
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
		var glass_top := minf(2.9, floor_h - 0.75)
		var lob_spans: Array = _lobby_spans.get(_lobby_key(poly), [])
		for i in n:
			var a := poly[i]
			var bb := poly[(i + 1) % n]
			var edge := bb.distance_to(a)
			if edge < 2.2:
				continue
			var dir := (bb - a) / edge
			var out := Vector2(dir.y, -dir.x)
			var mid := (a + bb) * 0.5
			if not area.has_point(mid) or _in_building(mid + out * 1.2):
				continue
			var bays := maxi(1, floori((edge - 0.6) / SHOP_BAY))
			for k in bays:
				var t := (k + 0.5) / bays * edge
				if i == longest and absf(t - edge * 0.5) < SHOP_BAY * 0.5 + 0.4 and lob_spans.is_empty():
					continue
				if not lob_spans.is_empty() and _in_spans(_lobby_spans_on(lob_spans, i), t, edge / bays * 0.5):
					continue
				var at2 := a + dir * t
				var shut_h := posmod(hash(Vector2i(roundi(at2.x * 7.0), roundi(at2.y * 7.0))), 100)
				var model := shut_h % 2
				var size: Vector2 = SHUTTERS[model][1]
				# Its slats a little in front of the glass, its box over the top of the bay.
				var sb := Basis(Vector3.UP, atan2(out.x, out.y)) * Basis.from_scale(Vector3((edge / bays - 0.35) / size.x, (glass_top - 0.12) / size.y, 1.0))
				shutter_bays.append([model, Transform3D(sb, Vector3(at2.x + out.x * 0.06, 0.12, at2.y + out.y * 0.06)), DistrictMemory.cell_of(Vector3(at2.x, 0.0, at2.y)), shut_h, fall_of(b)])
				var hh := posmod(hash(Vector2i(roundi(at2.x * 5.0), roundi(at2.y * 5.0))), 1000)
				if hh % 2 != 0 or baghdad:
					continue
				var pick := hh / 2 % SIGNS + 1
				var aspect := 0.0
				# (Bur Dubai and Deira: their own signs, GulfStyle.SIGN_ATLAS.)
				if gulf:
					pick = hh / 2 % GulfStyle.SIGN_UV.size() + 1
					aspect = GulfStyle.SIGN_ASPECT
					# (The one that says what stands behind the glass.)
					var says: int = OwnWares.GULF_SIGNS[OwnWares.room_at(at2)] if own_signs else pick - 1
					if says < 0:
						continue
					pick = says + 1
				elif own_signs:
					pick = OwnWares.sign_of(OwnWares.room_at(at2), hh / 2) + 1
					aspect = OwnWares.SIGN_ASPECT
				else:
					# (Each picture loaded once: a load() a sign took 3 ms, 3 s over Dubai's 1100 bays.)
					if not texs.has(pick):
						texs[pick] = load(SIGN_DIR % pick)
					var tex: Texture2D = texs[pick]
					aspect = float(tex.get_width()) / tex.get_height()
				var height := 0.8
				var width := minf(height * aspect, edge / bays - 0.6)
				height = width / aspect
				var at := Vector3(at2.x + out.x * 0.07, glass_top + 0.18 + 0.3, at2.y + out.y * 0.07)
				var basis := Basis(Vector3.UP, atan2(out.x, out.y)) * Basis.from_scale(Vector3(width, height, 1.0))
				by_sign.get_or_add(pick, []).append(Transform3D(basis, at))
				shop_signs_hung += 1
	if not server_only:
		# One multimesh a model and square over every bay it could cover, drawn near only;
		# set_shutters says which are down.
		_shutter_mm.clear()
		var counts := {}
		for b: Array in shutter_bays:
			var key := _shutter_key(b[0], (b[1] as Transform3D).origin)
			counts[key] = int(counts.get(key, 0)) + 1
		var meshes := {}
		for key: Vector3i in counts:
			var path: String = SHUTTERS[key.x][0]
			if not ResourceLoader.exists(path):
				continue
			if not meshes.has(path):
				meshes[path] = load(path)
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = meshes[path]
			mm.instance_count = counts[key]
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.visibility_range_end = SHUTTER_RANGE
			# (Down flat over the bay, a few centimetres off the wall: no shadow worth a draw call in
			# each cascade, 12 of Deira's lane view's.)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			# (Drawn from the square's middle at the ground, not from wherever its shut ones are.)
			mi.custom_aabb = AABB(Vector3(key.y * SHUTTER_CELL, 0.0, key.z * SHUTTER_CELL), Vector3(SHUTTER_CELL, 4.0, SHUTTER_CELL)).grow(3.0)
			_shutter_mm[key] = mm
		if baghdad:
			BaghdadiStyle.raised_shutters(self)
	set_shutters()


## Balconies by style: one window in N has one.
const BALCONY_SHARE := {"cairene": 3, "damascene": 3, "gulf_modern": 5, "baghdadi": 4}
const BALCONY_OUT := 0.9
const BALCONY_WALL := 0.95


## A balcony at a floor's level `y` under a window at `at`: a slab BALCONY_OUT out from the wall and
## `width` wide, a low solid wall BALCONY_WALL high round its three open sides. Drawn only.
func _balcony(st: SurfaceTool, at: Vector2, dir: Vector2, out: Vector2, width: float, y: float) -> void:
	var o3 := Vector3(out.x, 0.0, out.y)
	var d3 := Vector3(dir.x, 0.0, dir.y)
	var base := Vector3(at.x, y, at.y) + o3 * (0.03 + BALCONY_OUT * 0.5)
	var slab := Color(0.64, 0.6, 0.54)
	var wall := Color(0.7, 0.64, 0.56)
	var hw := width * 0.5
	var ho := BALCONY_OUT * 0.5
	# The slab: top, underside and its front edge.
	_face(st, base + Vector3.UP * 0.15, Vector3.UP, o3, hw, ho, slab)
	_face(st, base, Vector3.DOWN, o3, hw, ho, slab.darkened(0.25))
	_face(st, base + o3 * ho + Vector3.UP * 0.075, o3, Vector3.UP, hw, 0.075, slab.darkened(0.1))
	# (Three in four with a welded railing of our own on a low kerb, washing and pots on some: OwnFronts.)
	var fronts := OwnFronts.tool_of(st)
	var bh := posmod(hash(Vector3i(roundi(at.x * 4.0), roundi(y * 2.0), roundi(at.y * 4.0))), 99991)
	if fronts != null and bh % 4 > 0 and String(data.get("style", "")) != "gulf_modern":
		_face(st, base + o3 * ho + Vector3.UP * 0.25, o3, Vector3.UP, hw, 0.10, wall)
		for side: float in [-1.0, 1.0]:
			_face(st, base + d3 * side * hw + Vector3.UP * 0.175, d3 * side, Vector3.UP, ho, 0.175, wall.darkened(0.06))
		OwnFronts.railing(fronts, OwnFronts.Tile.RAIL_STEEL, Vector3(at.x, 0.0, at.y) + o3 * 0.03, o3, width, BALCONY_OUT - 0.03, y + 0.35,
			OwnFronts.STEEL_PAINTS[(bh / 7) % OwnFronts.STEEL_PAINTS.size()], 0.0, bh, 0.80)
		return
	# The low wall: front, its two ends, and the inside of the front.
	var wy := 0.15 + BALCONY_WALL * 0.5
	_face(st, base + o3 * ho + Vector3.UP * wy, o3, Vector3.UP, hw, BALCONY_WALL * 0.5, wall)
	_face(st, base + o3 * (ho - 0.06) + Vector3.UP * wy, -o3, Vector3.UP, hw, BALCONY_WALL * 0.5, wall.darkened(0.15))
	for side: float in [-1.0, 1.0]:
		_face(st, base + d3 * side * hw + Vector3.UP * wy, d3 * side, Vector3.UP, ho, BALCONY_WALL * 0.5, wall.darkened(0.06))
	# A top rail.
	_face(st, base + o3 * (ho - 0.03) + Vector3.UP * (0.15 + BALCONY_WALL + 0.02), Vector3.UP, o3, hw, 0.05, wall.lightened(0.05))


## A split air conditioner's outdoor unit on a wall, its bottom at `y`: a box AC_SIZE (width, height,
## depth), off-white, its fan grille darker on the right of its face.
const AC_STYLES := ["gulf_modern", "gulf", "cairene", "baghdadi", "damascene"]
const AC_SIZE := Vector3(0.85, 0.58, 0.28)
const AC_BODY := Color(0.86, 0.86, 0.83)
const AC_GRILLE := Color(0.42, 0.43, 0.43)
func _ac_unit(st: SurfaceTool, at: Vector2, dir: Vector2, out: Vector2, y: float) -> void:
	var o3 := Vector3(out.x, 0.0, out.y)
	var d3 := Vector3(dir.x, 0.0, dir.y)
	var c := Vector3(at.x, y + AC_SIZE.y * 0.5, at.y) + o3 * (0.03 + AC_SIZE.z * 0.5)
	# (Its front and sides from our own sheet: the fan behind its guard, vents, dust.)
	var hx := AC_SIZE.x * 0.5
	var hy := AC_SIZE.y * 0.5
	var hz := AC_SIZE.z * 0.5
	var across := o3.cross(Vector3.UP)
	_detail_quad(st, [c + o3 * hz - across * hx + Vector3.UP * hy, c + o3 * hz + across * hx + Vector3.UP * hy, c + o3 * hz + across * hx - Vector3.UP * hy, c + o3 * hz - across * hx - Vector3.UP * hy], o3, DETAIL_AC)
	for side: float in [-1.0, 1.0]:
		var e := c + d3 * side * hx
		_detail_quad(st, [e - o3 * hz + Vector3.UP * hy, e + o3 * hz + Vector3.UP * hy, e + o3 * hz - Vector3.UP * hy, e - o3 * hz - Vector3.UP * hy], d3 * side, DETAIL_AC_SIDE)
	_face(st, c + Vector3.UP * AC_SIZE.y * 0.5, Vector3.UP, o3, AC_SIZE.x * 0.5, AC_SIZE.z * 0.5, AC_BODY)
	_face(st, c - Vector3.UP * AC_SIZE.y * 0.5, Vector3.DOWN, o3, AC_SIZE.x * 0.5, AC_SIZE.z * 0.5, AC_BODY.darkened(0.2))


## A face of our own details' sheet (PART_DETAIL): its corners top left, top right, bottom right,
## bottom left as seen from the side `n` points to, showing tile `which`.
static func _detail_quad(st: SurfaceTool, q: Array, n: Vector3, which: int) -> void:
	var uv := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	var order := [0, 1, 2, 0, 2, 3]
	# (Godot's front faces wind clockwise.)
	if ((q[1] as Vector3) - (q[0] as Vector3)).cross((q[2] as Vector3) - (q[0] as Vector3)).dot(n) > 0.0:
		order = [0, 2, 1, 0, 3, 2]
	for k: int in order:
		st.set_normal(n)
		st.set_color(Color(uv[k].x, uv[k].y, which / 15.0, PART_DETAIL))
		st.add_vertex(q[k])


## Najdi wall wood: the ends of the roof (and floor) beams standing out in a row under the roof
## line and each floor, every NAJDI_BEAM_GAP metres, and wooden rain spouts (marazim) out over the
## street at the top of the wall, every NAJDI_SPOUT_GAP metres (the owner: the long walls looked
## plain; old Riyadh's houses have both).
const NAJDI_BEAM_GAP := 1.2
const NAJDI_SPOUT_GAP := 5.0
const NAJDI_WOOD := Color(0.38, 0.27, 0.17, PART_WOOD)
func _najdi_wood(st: SurfaceTool, a: Vector2, dir: Vector2, out: Vector2, edge: float, h: float, floors: int, floor_h: float, kind: String) -> void:
	if kind in ["mosque", "roof"] or h < 2.8:
		return
	var d3 := Vector3(dir.x, 0, dir.y)
	var o3 := Vector3(out.x, 0, out.y)
	var rows: Array[float] = [h - 1.05]
	for f in range(1, floors):
		rows.append(f * floor_h - 0.12)
	for y in rows:
		var beams := floori((edge - 0.6) / NAJDI_BEAM_GAP)
		for k in beams:
			var c := a + dir * ((k + 0.5) / beams * edge)
			if beside_height(c, out) > y - 0.1:
				continue
			_obox(st, Vector3(c.x, y, c.y) + o3 * 0.14, d3, o3, Vector3(0.06, 0.06, 0.14), NAJDI_WOOD, _plain_high)
	var spouts := floori(edge / NAJDI_SPOUT_GAP)
	for k in spouts:
		var c := a + dir * ((k + 0.5) / spouts * edge)
		if beside_height(c, out) > h - 0.65:
			continue
		_obox(st, Vector3(c.x, h - 0.55, c.y) + o3 * 0.38, d3, o3, Vector3(0.08, 0.07, 0.38), Color(NAJDI_WOOD.r * 1.25, NAJDI_WOOD.g * 1.25, NAJDI_WOOD.b * 1.25, NAJDI_WOOD.a))


## A box `half` in size (along the wall, up, out from it) centred at `c`, standing out of a wall:
## five faces, its back against the wall left out. (It had all six: in Riyadh the beam ends' and
## spouts' backs, seen only from inside the wall, were 125 thousand triangles of the district's
## 1.6 million. Counted: tools/normals_probe.gd.)
## `lean` (the low tier's beam ends, _plain_high): the same five faces on its eight corners shared,
## each corner's normal the mean of its faces' (eight vertices where they were twenty; a box a hand
## across, the rounded shading is not seen). Riyadh's beam ends were about four million of the low
## tier's eight and a half million window-and-door vertices (tools/cost_probe.gd --wow-cost-vram,
## Dec 16); their end and underside alone read as thin sticks from along the street.
static func _obox(st: SurfaceTool, c: Vector3, along: Vector3, out: Vector3, half: Vector3, col: Color, lean := false) -> void:
	var up := Vector3.UP
	# [normal, half along it, the face's up, half along that]; its right is normal x up (as the
	# openings are wound: front faces clockwise).
	var faces: Array = [[out, half.z, up, half.y], [along, half.x, up, half.y],
			[-along, half.x, up, half.y], [up, half.y, out, half.z], [-up, half.y, out, half.z]]
	for f: Array in faces:
		var n: Vector3 = f[0]
		var u: Vector3 = f[2]
		var r := n.cross(u)
		var re := absf(r.dot(along)) * half.x + absf(r.dot(up)) * half.y + absf(r.dot(out)) * half.z
		var cf := c + n * float(f[1])
		var ue: float = f[3]
		var p0 := cf - r * re - u * ue
		var p1 := cf + r * re - u * ue
		var p2 := cf + r * re + u * ue
		var p3 := cf - r * re + u * ue
		for v: Vector3 in [p0, p1, p2, p0, p2, p3]:
			st.set_color(col)
			if lean:
				# (The corner by its side of the centre, its position made the same for each face.)
				var sa := signf((v - c).dot(along))
				var su := signf((v - c).dot(up))
				var so := signf((v - c).dot(out))
				st.set_normal((along * sa + up * su + (out if so > 0.0 else Vector3.ZERO)).normalized())
				st.add_vertex(c + along * sa * half.x + up * su * half.y + out * so * half.z)
			else:
				st.set_normal(n)
				st.add_vertex(v)


## A fort's defences: round towers tapering up at its four outermost corners (the corners of
## its bounding box, moved onto the nearest footprint corner), standing 3 m over the walls, and
## crenellations along the walls' tops (Najdi triangles, or square merlons elsewhere).
func _fort(st: SurfaceTool, faces: PackedVector3Array, poly: PackedVector2Array, h: float) -> void:
	var box := Rect2(poly[0], Vector2.ZERO)
	for p in poly:
		box = box.expand(p)
	var corners := [box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)]
	var r := clampf(minf(box.size.x, box.size.y) * 0.09, 1.8, 4.0)
	for corner: Vector2 in corners:
		var nearest := poly[0]
		for p in poly:
			if p.distance_to(corner) < nearest.distance_to(corner):
				nearest = p
		_round_tower(st, faces, nearest, r, r * 0.82, h + 3.0)
	if String(data.get("style", "")) in ["najdi", "gulf"]:
		_crenellate(st, poly, h + PARAPET)
	else:
		var n := poly.size()
		for i in n:
			var a := poly[i]
			var b := poly[(i + 1) % n]
			var e := a.distance_to(b)
			var d := (b - a) / maxf(e, 0.001)
			for k in floori(e / 1.6):
				var c := a + d * ((k + 0.5) / floori(e / 1.6) * e)
				var sq := PackedVector2Array([c - d * 0.4 - d.orthogonal() * 0.3, c + d * 0.4 - d.orthogonal() * 0.3, c + d * 0.4 + d.orthogonal() * 0.3, c - d * 0.4 + d.orthogonal() * 0.3])
				if Geometry2D.is_polygon_clockwise(sq):
					sq.reverse()
				_extrude(st, PackedVector3Array(), sq, h + PARAPET, h + PARAPET + 0.7, false)


## A Najdi mud-brick fort drawn as it stands (Al Masmak in Riyadh is the one in the data): when the
## footprint is long straight walls between round corner towers (OpenStreetMap draws the towers'
## circles into the outline), battered curtain walls FORT_WALL thick round an open courtyard, the
## gate in the wall facing west (2.6 x 3.4 m, one leaf of the door standing open), round tapering
## corner towers higher than the walls, a square watchtower (mirbaa) inside against the wall across
## from the gate, low rooms along one inner wall, triangular crenellations and rows of small
## triangular vents. False (nothing built) when the footprint is not of that shape.
func _walled_fort(st: SurfaceTool, faces: PackedVector3Array, poly: PackedVector2Array, h: float) -> bool:
	var n := poly.size()
	var long := _fort_walls(poly)
	if long.size() != 4:
		return false
	# Each tower: the outline's points between one long wall's end and the next one's start.
	var towers: Array = []
	for k in 4:
		var from := (long[k] + 1) % n
		var to := long[(k + 1) % 4]
		var pts := PackedVector2Array()
		var i := from
		while true:
			pts.append(poly[i])
			if i == to:
				break
			i = (i + 1) % n
		var c := Vector2.ZERO
		for q in pts:
			c += q / pts.size()
		var r := 0.0
		for q in pts:
			r += q.distance_to(c) / pts.size()
		towers.append([c, clampf(r, 2.2, 4.0)])
	var wall_h := minf(h, 9.5)
	# The gate: in the long wall facing furthest west.
	var gate_k := 0
	var west := -INF
	for k in 4:
		var a := poly[long[k]]
		var b := poly[(long[k] + 1) % n]
		var d := (b - a).normalized()
		var out := Vector2(d.y, -d.x)
		if -out.x > west:
			west = -out.x
			gate_k = k
	var limed := String(data.get("style", "")) == "gulf_modern"
	var mud := Color(0.93, 0.86, 0.76) if not limed else GulfStyle.FORT_LIME
	var dark := Color(0.16, 0.12, 0.09)
	var fc := _centroid(poly)
	for k in 4:
		# From one tower's centre to the next, along the footprint's wall.
		var a: Vector2 = towers[(k + 3) % 4][0]
		var b: Vector2 = towers[k][0]
		var a0 := poly[long[k]]
		var b0 := poly[(long[k] + 1) % n]
		var d := (b0 - a0).normalized()
		var out := Vector2(d.y, -d.x)
		# The outer face on the footprint's line, the inner one FORT_WALL in; the outer face leans
		# in towards the top (mud walls are battered).
		var p0 := a0 - d * 1.0
		var p1 := b0 + d * 1.0
		var pieces: Array = [[0.0, 1.0, 0.0, wall_h]]
		if k == gate_k:
			var e := p0.distance_to(p1)
			var g0 := 0.5 - 1.3 / e
			var g1 := 0.5 + 1.3 / e
			pieces = [[0.0, g0, 0.0, wall_h], [g1, 1.0, 0.0, wall_h], [g0, g1, 3.4, wall_h]]
		for pc: Array in pieces:
			var s0: Vector2 = p0.lerp(p1, pc[0])
			var s1: Vector2 = p0.lerp(p1, pc[1])
			var y0: float = pc[2]
			var y1: float = pc[3]
			var lean := 0.35 * y1 / wall_h
			var lean0 := 0.35 * y0 / wall_h
			var o0b := s0 - out * lean0
			var o1b := s1 - out * lean0
			var o0t := s0 - out * lean
			var o1t := s1 - out * lean
			var i0 := s0 - out * FORT_WALL
			var i1 := s1 - out * FORT_WALL
			# Outside, inside, top, and the cut ends (at the gate), each asking for the side it is
			# seen from. (They were wound by `out`, which points into the fort on Riyadh's: the wall's
			# top was seen only from below, open from the air and the towers, Nov 22.)
			var o3 := Vector3(out.x, 0.0, out.y)
			var mid := (s0 + s1) * 0.5
			if o3.dot(Vector3(mid.x - fc.x, 0.0, mid.y - fc.y)) < 0.0:
				o3 = -o3
			var d3 := Vector3(d.x, 0.0, d.y)
			_quad_facing(st, faces, Vector3(o0b.x, y0, o0b.y), Vector3(o1b.x, y0, o1b.y), Vector3(o1t.x, y1, o1t.y), Vector3(o0t.x, y1, o0t.y), o3, mud)
			_quad_facing(st, faces, Vector3(i1.x, y0, i1.y), Vector3(i0.x, y0, i0.y), Vector3(i0.x, y1, i0.y), Vector3(i1.x, y1, i1.y), -o3, mud)
			_quad_facing(st, faces, Vector3(o0t.x, y1, o0t.y), Vector3(o1t.x, y1, o1t.y), Vector3(i1.x, y1, i1.y), Vector3(i0.x, y1, i0.y), Vector3.UP, mud)
			if y0 > 0.0:
				_quad_facing(st, faces, Vector3(i0.x, y0, i0.y), Vector3(i1.x, y0, i1.y), Vector3(o1b.x, y0, o1b.y), Vector3(o0b.x, y0, o0b.y), Vector3.DOWN, mud)
			if y0 == 0.0:
				_fort_shapes.append([PackedVector2Array([s0, s1, i1, i0]), y1])
			if k == gate_k:
				_quad_facing(st, faces, Vector3(o0b.x, y0, o0b.y), Vector3(o0t.x, y1, o0t.y), Vector3(i0.x, y1, i0.y), Vector3(i0.x, y0, i0.y), -d3, mud)
				_quad_facing(st, faces, Vector3(i1.x, y0, i1.y), Vector3(i1.x, y1, i1.y), Vector3(o1t.x, y1, o1t.y), Vector3(o1b.x, y0, o1b.y), d3, mud)
		if st:
			# Crenellations along the outer top, a row of small triangular vents under them and
			# narrow slits half way up.
			var top_l := p0 - out * 0.35
			var top_r := p1 - out * 0.35
			_crenellate(st, PackedVector2Array([top_l, top_r]), wall_h)
			var e2 := p0.distance_to(p1)
			for j in floori(e2 / 1.5):
				var t := (j + 0.5) / floori(e2 / 1.5)
				var v := p0.lerp(p1, t)
				if k == gate_k and absf(t - 0.5) * e2 < 2.4:
					continue
				# (Najd's triangular vents; the Gulf's coral forts have none, only the slits.)
				if limed:
					if j % 3 == 1:
						_opening(st, v + out * (0.03 - 0.35 * 0.5), d, out, 0.22, wall_h * 0.45, 0.9, dark)
					continue
				var vo := v + out * (0.03 - 0.35 * (wall_h - 1.2) / wall_h)
				var l := vo - d * 0.18
				var r := vo + d * 0.18
				_tri(st, Vector3(l.x, wall_h - 1.4, l.y), Vector3(r.x, wall_h - 1.4, r.y), Vector3(vo.x, wall_h - 1.0, vo.y), dark)
				if j % 3 == 1:
					var so := v + out * (0.03 - 0.35 * 0.5)
					_opening(st, so, d, out, 0.22, wall_h * 0.45, 0.9, dark)
	# The gate's door: a heavy palm-wood leaf swung half open into the courtyard.
	var ga := poly[long[gate_k]]
	var gb := poly[(long[gate_k] + 1) % n]
	var gd := (gb - ga).normalized()
	var gout := Vector2(gd.y, -gd.x)
	var gmid := (ga - gd * 1.0).lerp(gb + gd * 1.0, 0.5)
	fort_gates.append([gmid, gout])
	if st:
		_door_leaf_at(st, gmid - gd * 1.3 - gout * (FORT_WALL - 0.1), (-gout).rotated(deg_to_rad(-35.0)), 1.3, 3.3, Color(0.3, 0.2, 0.11), gd)
	for t: Array in towers:
		_round_tower(st, faces, t[0], float(t[1]) + 0.3, float(t[1]) * 0.85, wall_h + 4.5)
		var ring := PackedVector2Array()
		for j in 16:
			ring.append((t[0] as Vector2) + Vector2.from_angle(TAU * j / 16.0) * (float(t[1]) + 0.3))
		_fort_shapes.append([ring, wall_h + 4.5])
	# The watchtower across from the gate, inside against the wall.
	var oa := poly[long[(gate_k + 2) % 4]]
	var ob := poly[(long[(gate_k + 2) % 4] + 1) % n]
	var od := (ob - oa).normalized()
	var oin := -Vector2(od.y, -od.x)
	var m := oa.lerp(ob, 0.5) + oin * (FORT_WALL + 3.0)
	# (Qasr Al Hosn grew round its first round watchtower, about 1760, the oldest building in Abu
	# Dhabi: a round tower standing over the walls, and the inner palace's two floors by it.)
	if limed:
		m = oa.lerp(ob, 0.5) + oin * (FORT_WALL + 5.0)
		_round_tower(st, faces, m, 5.0, 4.3, wall_h + 9.0)
		var wring := PackedVector2Array()
		for j in 16:
			wring.append(m + Vector2.from_angle(TAU * j / 16.0) * 5.0)
		_fort_shapes.append([wring, wall_h + 9.0])
		if st:
			for f in 3:
				var y := wall_h + 1.0 + f * 2.6
				for i in 4:
					var rad := Vector2.from_angle(TAU * (i + 0.5 * f) / 4.0)
					_opening(st, m + rad * (5.0 - 0.7 * y / (wall_h + 9.0)), rad.orthogonal(), rad, 0.35, y, 0.9, dark)
	var half_sq := 5.0 if limed else 3.0
	var sq := PackedVector2Array([m - od * half_sq - oin * half_sq, m + od * half_sq - oin * half_sq, m + od * half_sq + oin * half_sq, m - od * half_sq + oin * half_sq])
	if Geometry2D.is_polygon_clockwise(sq):
		sq.reverse()
	if not limed:
		_extrude(st, faces, sq, 0.0, wall_h + 8.0, false)
		_fort_shapes.append([sq, wall_h + 8.0])
	if st and not limed:
		_crenellate(st, sq, wall_h + 8.0)
		for f in 3:
			for i in 4:
				var a2 := sq[i]
				var b2 := sq[(i + 1) % 4]
				var d2 := (b2 - a2).normalized()
				_opening(st, a2.lerp(b2, 0.5), d2, Vector2(d2.y, -d2.x), 0.35, wall_h + 1.5 + f * 2.2, 0.8, dark)
	# Low rooms along the inner wall to the gate's left, with openings onto the courtyard.
	var la := poly[long[(gate_k + 1) % 4]]
	var lb := poly[(long[(gate_k + 1) % 4] + 1) % n]
	var ld := (lb - la).normalized()
	var lin := -Vector2(ld.y, -ld.x)
	var r0 := la.lerp(lb, 0.2) + lin * FORT_WALL
	var r1 := la.lerp(lb, 0.8) + lin * FORT_WALL
	# (Qasr Al Hosn's inner palace: two floors, deeper, crenellated, by its old tower.)
	var room_d := 7.0 if limed else 4.0
	var room_h := 7.2 if limed else 3.6
	var rooms := PackedVector2Array([r0, r1, r1 + lin * room_d, r0 + lin * room_d])
	if Geometry2D.is_polygon_clockwise(rooms):
		rooms.reverse()
	_extrude(st, faces, rooms, 0.0, room_h, true)
	_fort_shapes.append([rooms, room_h + PARAPET])
	if st and limed:
		_crenellate(st, rooms, room_h + PARAPET)
	# Places in the courtyard for bots (see house_spots): just inside the gate, the middle, and in
	# front of the rooms; reached from the street through the gate.
	var gate_out := gmid + gout * 1.5
	var gate_in := gmid - gout * (FORT_WALL + 1.2)
	var yard := _centroid(poly)
	for spot: Vector2 in [gmid - gout * (FORT_WALL + 5.0) + gd * 4.0, yard, yard.lerp(r0.lerp(r1, 0.5) + lin * (room_d + 2.0), 0.7)]:
		if Geometry2D.is_point_in_polygon(spot, sq) or Geometry2D.is_point_in_polygon(spot, rooms) or not Geometry2D.is_point_in_polygon(spot, poly):
			continue
		house_spots.append({"to": Vector3(spot.x, 0.1, spot.y), "via": [Vector3(gate_out.x, 0.1, gate_out.y), Vector3(gate_in.x, 0.1, gate_in.y)]})
	if st:
		var e3 := r0.distance_to(r1)
		for j in floori(e3 / 3.0):
			_opening(st, r0.lerp(r1, (j + 0.5) / floori(e3 / 3.0)) + lin * room_d, ld, -lin, 1.1, 0.0, 2.2, dark)
			if limed:
				_opening(st, r0.lerp(r1, (j + 0.5) / floori(e3 / 3.0)) + lin * room_d, ld, -lin, 0.9, 4.1, 1.6, dark)
	return true


## The direction of Mecca (degrees clockwise from north) from each style's city.
const QIBLA := {"damascene": 167.0, "cairene": 136.0, "najdi": 245.0, "gulf": 255.0, "gulf_modern": 255.0, "hijazi": 103.0, "baghdadi": 200.0, "maghrebi": 109.0}

## A great mosque is built on its footprint's rectangle (see _great_rect): the footprint in the
## data becomes that rectangle before anything else uses it, so streets, spawns, routes and the
## minimap all see the walls where they are built.
func _square_great_mosques() -> void:
	for b: Dictionary in data["buildings"]:
		if String(b["kind"]) != "mosque":
			continue
		var rect := _great_rect(_poly(b["poly"]))
		if rect.is_empty():
			continue
		var arr: Array = []
		for q in rect:
			arr.append([q.x, q.y])
		b["poly"] = arr


## The rectangle along a footprint's longest wall that holds it, when the footprint is 6000 m² or
## more and fills 80% of it (a great courtyard mosque's outline); empty otherwise.
static func _great_rect(poly: PackedVector2Array) -> PackedVector2Array:
	var area := absf(_area(poly))
	if area < 6000.0:
		return PackedVector2Array()
	var li := _longest_edge(poly)
	var ax := (poly[(li + 1) % poly.size()] - poly[li]).normalized()
	var ay := ax.orthogonal()
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for q in poly:
		var l := Vector2(q.dot(ax), q.dot(ay))
		lo = lo.min(l)
		hi = hi.max(l)
	if area < 0.8 * (hi.x - lo.x) * (hi.y - lo.y):
		return PackedVector2Array()
	var rect := PackedVector2Array([ax * lo.x + ay * lo.y, ax * hi.x + ay * lo.y, ax * hi.x + ay * hi.y, ax * lo.x + ay * hi.y])
	if Geometry2D.is_polygon_clockwise(rect):
		rect.reverse()
	return rect


## A great courtyard mosque drawn as it stands (the Umayyad Mosque in Damascus): a footprint of
## 6000 m² or more that nearly fills its rectangle gets 12 m outer walls round an open courtyard;
## the prayer hall along the wall towards Mecca under a gabled roof, cut by a higher transept in
## the middle carrying an octagonal drum and dome; two-storey arcades on the courtyard's other
## three sides; a small domed treasury on columns in the courtyard; three minarets (the middle of
## the wall across from the prayer hall, and both ends of the prayer hall's wall). Closed like
## every mosque (no gate: no fighting in mosques). False (nothing built) for other footprints.
func _great_mosque(st: SurfaceTool, faces: PackedVector3Array, poly: PackedVector2Array) -> bool:
	var rect := _great_rect(poly)
	if rect.is_empty():
		return false
	# The side towards Mecca: the wall whose outward normal is nearest its direction.
	var b := deg_to_rad(float(data.get("qibla", QIBLA.get(String(data.get("style", "")), 180.0))))
	var qv := Vector2(sin(b), -cos(b))
	var qk := 0
	var best := -INF
	for k in 4:
		var d := (rect[(k + 1) % 4] - rect[k]).normalized()
		var dotq := Vector2(d.y, -d.x).dot(qv)
		if dotq > best:
			best = dotq
			qk = k
	# Local frame: u along the qibla wall from its first corner, v inwards from it.
	var o := rect[qk]
	var ue := (rect[(qk + 1) % 4] - o)
	var L := ue.length()
	var u := ue / L
	var v := -Vector2(u.y, -u.x)
	var D := (rect[(qk + 2) % 4] - rect[(qk + 1) % 4]).length()
	var at := func(pu: float, pv: float) -> Vector2: return o + u * pu + v * pv
	var box := func(u0: float, v0: float, u1: float, v1: float) -> PackedVector2Array:
		var bx := PackedVector2Array([at.call(u0, v0), at.call(u1, v0), at.call(u1, v1), at.call(u0, v1)])
		if Geometry2D.is_polygon_clockwise(bx):
			bx.reverse()
		return bx
	var wall_h := 12.0
	var t := 1.5
	var dark := Color(0.14, 0.11, 0.09)
	# Outer walls, solid; inside faces too (the courtyard can be seen into from above).
	for k in 4:
		var a := rect[k]
		var c2 := rect[(k + 1) % 4]
		var d := (c2 - a).normalized()
		var inn := -Vector2(d.y, -d.x)
		var strip := PackedVector2Array([a, c2, c2 + inn * t, a + inn * t])
		if Geometry2D.is_polygon_clockwise(strip):
			strip.reverse()
		_extrude(st, faces, strip, 0.0, wall_h, false)
		_fort_shapes.append([strip, wall_h])
		if st:
			_crenellate(st, PackedVector2Array([a, c2]), wall_h)
	# Arcades along the three courtyard sides: a roofed gallery 8 m deep, arches on its face.
	var hall_d := D * 0.37
	var g := 8.0
	var arcades := [box.call(t, D - t - g, L - t, D - t), box.call(t, hall_d, t + g, D - t - g), box.call(L - t - g, hall_d, L - t, D - t - g)]
	for ar: PackedVector2Array in arcades:
		_extrude(st, faces, ar, 0.0, 9.0, false)
		_fort_shapes.append([ar, 9.0])
	if st:
		# Their arches facing the courtyard: lower and upper rows.
		var faces_in := [[at.call(t + g, D - t - g), at.call(L - t - g, D - t - g)], [at.call(t + g, hall_d), at.call(t + g, D - t - g)], [at.call(L - t - g, D - t - g), at.call(L - t - g, hall_d)]]
		for fe: Array in faces_in:
			var p0: Vector2 = fe[0]
			var p1: Vector2 = fe[1]
			var e := p0.distance_to(p1)
			var dd := (p1 - p0) / e
			var nrm := Vector2(dd.y, -dd.x)
			# Facing the courtyard's middle.
			var mid := (p0 + p1) * 0.5
			if nrm.dot(at.call(L * 0.5, (hall_d + D) * 0.5) - mid) < 0.0:
				nrm = -nrm
			for j in floori(e / 4.5):
				var c3 := p0 + dd * ((j + 0.5) * e / floori(e / 4.5))
				_opening(st, c3, dd, nrm, 2.6, 0.0, 4.6, dark)
				_opening(st, c3, dd, nrm, 1.4, 5.6, 2.4, dark)
	# The prayer hall: walls to 14 m, a gabled roof to 18 m (ridge along the qibla wall).
	var hall: PackedVector2Array = box.call(t, t, L - t, hall_d)
	_extrude(st, faces, hall, 0.0, 14.0, false)
	_fort_shapes.append([hall, 18.0])
	_gable(st, faces, at.call(t, t), at.call(L - t, t), at.call(L - t, hall_d), at.call(t, hall_d), 14.0, 18.0)
	# The transept across the middle: higher, gabled the other way, its courtyard face with a
	# great arch, and the dome on an octagonal drum over its middle.
	var tw := 8.0
	var tr: PackedVector2Array = box.call(L * 0.5 - tw, t, L * 0.5 + tw, hall_d + 2.0)
	_extrude(st, faces, tr, 0.0, 20.0, false)
	_fort_shapes.append([tr, 26.0])
	_gable(st, faces, at.call(L * 0.5 - tw, hall_d + 2.0), at.call(L * 0.5 - tw, t), at.call(L * 0.5 + tw, t), at.call(L * 0.5 + tw, hall_d + 2.0), 20.0, 26.0)
	if st:
		var front: Vector2 = at.call(L * 0.5, hall_d + 2.0)
		_opening(st, front, u, v, 7.0, 2.0, 13.0, dark)
	var dc: Vector2 = at.call(L * 0.5, hall_d * 0.45)
	if st:
		_ring_wall(st, dc, 6.5, 6.5, 22.0, 28.0, 8)
		# (Damascus's in lead: DamasceneStyle.LEAD_DOME.)
		_dome(st, dc, 6.5, 28.0, DamasceneStyle.LEAD_DOME if String(data.get("style", "")) == "damascene" else Color.WHITE)
		for j in 8:
			var ang := TAU * (j + 0.5) / 8.0
			var wp := dc + Vector2(cos(ang), sin(ang)) * 6.5
			_opening(st, wp, Vector2(-sin(ang), cos(ang)), Vector2(cos(ang), sin(ang)), 1.1, 24.0, 2.6, dark)
	# The treasury: a small octagonal room on eight columns in the courtyard's west half.
	var tc: Vector2 = at.call(L * 0.25, (hall_d + D - t - g) * 0.5)
	great_yards.append(at.call(L * 0.6, (hall_d + D - t - g) * 0.5))
	great_minarets.append(at.call(L - 3.0, 3.0))
	if st:
		for j in 8:
			var ang := TAU * j / 8.0
			_ring_wall(st, tc + Vector2(cos(ang), sin(ang)) * 2.3, 0.3, 0.3, 0.0, 5.0, 6)
		_ring_wall(st, tc, 2.8, 2.8, 5.0, 8.0, 8)
		_ring_cap(st, tc, 2.8, 5.0, false)
		# The drum's top round the dome (the dome is narrower: from above the drum was open).
		_ring_cap(st, tc, 2.8, 8.0, true, 8)
		_dome(st, tc, 2.2, 8.0)
	# Minarets: the middle of the far wall (square), and both ends of the qibla wall (square with
	# a spire to the east, round to the west).
	_square_minaret(st, faces, at.call(L * 0.5, D - t * 0.5), 2.4, 32.0)
	_square_minaret(st, faces, at.call(L - 3.0, 3.0), 2.6, 44.0)
	var west_m: Vector2 = at.call(3.0, 3.0)
	# (Their proxies: the square ones as eight-sided, as wide as they are across their corners' mean.)
	for mn: Array in [[at.call(L * 0.5, D - t * 0.5), 2.4 * 1.2, 32.0], [at.call(L - 3.0, 3.0), 2.6 * 1.2, 44.0], [west_m, 2.2, 30.0]]:
		_proxy_ring(mn[0], mn[1], 0.0, mn[2], 8)
	if st:
		_ring_wall(st, west_m, 2.2, 2.0, 0.0, 30.0, 12, 0.0, Color.WHITE, true)
		_ring_wall(st, west_m, 2.7, 2.7, 30.0, 30.4, 12, 0.0, Color.WHITE, true)
		_ring_cap(st, west_m, 2.7, 30.4, true)
		_ring_wall(st, west_m, 1.5, 1.4, 30.4, 37.0, 12, 0.0, Color.WHITE, true)
		# (Its cone was wound to be seen from inside: from outside its far side showed.)
		_ring_wall(st, west_m, 1.4, 0.0, 37.0, 40.0, 12, 0.0, Color.WHITE, true)
		_finial(st, Vector3(west_m.x, 40.0, west_m.y), 0.4)
	_extrude(null, faces, _circle(west_m, 2.2, 8), 0.0, 30.0, false)
	_fort_shapes.append([_circle(west_m, 2.7, 12), 37.0])
	return true


## A gabled roof over the rectangle a-b-c-d (a-b and d-c its long sides, the ridge half way
## between them), eaves at y0 and ridge at y1; solid.
func _gable(st: SurfaceTool, faces: PackedVector3Array, a: Vector2, b: Vector2, c: Vector2, d: Vector2, y0: float, y1: float) -> void:
	var m0 := (a + d) * 0.5
	var m1 := (b + c) * 0.5
	var A := Vector3(a.x, y0, a.y)
	var B := Vector3(b.x, y0, b.y)
	var C := Vector3(c.x, y0, c.y)
	var Dv := Vector3(d.x, y0, d.y)
	var R0 := Vector3(m0.x, y1, m0.y)
	var R1 := Vector3(m1.x, y1, m1.y)
	for quad: Array in [[A, B, R1, R0], [C, Dv, R0, R1]]:
		_quad(st, faces, quad[0], quad[1], quad[2], quad[3], Color(0.72, 0.74, 0.76))
		_quad(st, faces, quad[1], quad[0], quad[3], quad[2], Color(0.72, 0.74, 0.76))
	if st:
		_tri(st, A, R0, Dv, Color.WHITE)
		_tri(st, A, Dv, R0, Color.WHITE)
		_tri(st, B, C, R1, Color.WHITE)
		_tri(st, B, R1, C, Color.WHITE)
	faces.append_array(PackedVector3Array([A, R0, Dv, B, C, R1]))


## A dome of radius r standing on a circle at height y, with a finial: a half sphere of 6 rings of
## 16, lit smooth (each point's normal from the sphere's middle).
const DOME_RINGS := 6
func _dome(st: SurfaceTool, c: Vector2, r: float, y: float, col := Color.WHITE) -> void:
	var outline: Array[Vector2] = []
	for i in DOME_RINGS + 1:
		var a := PI * 0.5 * i / DOME_RINGS
		outline.append(Vector2(cos(a), sin(a)))
	_revolve(st, c, outline, r, r, y, 16, col, outline)
	_finial(st, Vector3(c.x, y + r, c.y), 0.5)


## A square minaret `half` metres from its middle to each side: the shaft to 80% of `top`, a
## balcony slab, a narrower lantern and a pointed spire; the shaft solid.
func _square_minaret(st: SurfaceTool, faces: PackedVector3Array, at: Vector2, half: float, top: float) -> void:
	var sq := PackedVector2Array([at + Vector2(-half, -half), at + Vector2(half, -half), at + Vector2(half, half), at + Vector2(-half, half)])
	if Geometry2D.is_polygon_clockwise(sq):
		sq.reverse()
	var shaft := top * 0.8
	_extrude(st, faces, sq, 0.0, shaft, false)
	_fort_shapes.append([sq, top])
	if not st:
		return
	var wide := PackedVector2Array([at + Vector2(-half - 0.6, -half - 0.6), at + Vector2(half + 0.6, -half - 0.6), at + Vector2(half + 0.6, half + 0.6), at + Vector2(-half - 0.6, half + 0.6)])
	if Geometry2D.is_polygon_clockwise(wide):
		wide.reverse()
	_extrude(st, PackedVector3Array(), wide, shaft, shaft + 0.4, false)
	_crenellate(st, wide, shaft + 0.4)
	var inner := half * 0.65
	var lantern := PackedVector2Array([at + Vector2(-inner, -inner), at + Vector2(inner, -inner), at + Vector2(inner, inner), at + Vector2(-inner, inner)])
	if Geometry2D.is_polygon_clockwise(lantern):
		lantern.reverse()
	_extrude(st, PackedVector3Array(), lantern, shaft + 0.4, top - 2.5, false)
	for i in 4:
		var p := lantern[i]
		var q := lantern[(i + 1) % 4]
		# (Seen from outside: wound q, p it was seen from inside the spire.)
		_tri_facing(st, Vector3(q.x, top - 2.5, q.y), Vector3(p.x, top - 2.5, p.y), Vector3(at.x, top + 1.5, at.y),
			((Vector3(q.x - at.x, 0.0, q.y - at.y) + Vector3(p.x - at.x, 0.0, p.y - at.y)).normalized() * 4.0 + Vector3.UP * inner).normalized(), _tint)
		var dd := (q - p).normalized()
		_opening(st, (p + q) * 0.5, dd, Vector2(dd.y, -dd.x), 0.7, shaft + 1.4, 1.8, Color(0.14, 0.11, 0.09))
	_finial(st, Vector3(at.x, top + 1.5, at.y), 0.35)


## A regular polygon of `n` corners round `c`, counter-clockwise.
static func _circle(c: Vector2, r: float, n: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for j in n:
		out.append(c + Vector2.from_angle(TAU * j / n) * r)
	if Geometry2D.is_polygon_clockwise(out):
		out.reverse()
	return out


## The outline's long straight walls (over 15 m), by their first corner's index.
static func _fort_walls(poly: PackedVector2Array) -> Array[int]:
	var long: Array[int] = []
	for i in poly.size():
		if poly[i].distance_to(poly[(i + 1) % poly.size()]) > 15.0:
			long.append(i)
	return long


## A door leaf standing on its own: hinged at `hinge`, running `width` along `along` (a unit
## vector), `height` tall: a slab of planks (_door_slab), its dressed face towards `show` (a
## direction in the ground plane; zero: either).
func _door_leaf_at(st: SurfaceTool, hinge: Vector2, along: Vector2, width: float, height: float, col: Color, show := Vector2.ZERO) -> void:
	_door_slab(st, hinge, along, width, height, col, show)


## A swung door's leaf as a thing, not a sheet (the owner's phone, Nov 16: the open houses' doors
## were one flat dark face): LEAF_T thick with its top and free edge, upright planks with dark
## seams on both faces, two cross battens on the back, an iron ring on the front, and the old
## towns' dress on the front: Najdi painted bands of diamonds (red, indigo, ochre on white), the
## Maghreb's iron studs round the edge and across the middle. `show`: where the front faces.
const LEAF_T := 0.05
const NAJDI_PAINT := [Color(0.62, 0.16, 0.1), Color(0.16, 0.24, 0.48), Color(0.82, 0.62, 0.2)]
func _door_slab(st: SurfaceTool, hinge: Vector2, along: Vector2, width: float, height: float, col: Color, show := Vector2.ZERO) -> void:
	var a3 := Vector3(along.x, 0.0, along.y).normalized()
	var n3 := Vector3(-along.y, 0.0, along.x).normalized()
	if show != Vector2.ZERO and n3.dot(Vector3(show.x, 0.0, show.y)) < 0.0:
		n3 = -n3
	var base := Vector3(hinge.x, 0.02, hinge.y)
	var at := func(x: float, y: float, z: float) -> Vector3:
		return base + a3 * x + Vector3.UP * y + n3 * z
	var hw := width * 0.5
	var hh := (height - 0.02) * 0.5
	var ht := LEAF_T * 0.5
	_slab_box(st, at.call(hw, hh, 0.0), a3, n3, hw, hh, ht, col)
	var seam := col.darkened(0.5)
	var planks := maxi(roundi(width / 0.24), 3)
	for k in range(1, planks):
		for side: float in [1.0, -1.0]:
			_face(st, at.call(width * k / planks, hh, side * (ht + 0.004)), n3 * side, Vector3.UP, 0.011, hh - 0.01, seam)
	# The back: two battens across.
	for y: float in [0.45, height - 0.55]:
		_slab_box(st, at.call(hw, y, -ht - 0.0125), a3, n3, hw - 0.06, 0.05, 0.0125, col.darkened(0.25))
	# The front: the ring, and the town's dress.
	var iron := Color(0.12, 0.11, 0.1)
	_slab_box(st, at.call(width * 0.78, 1.05, ht + 0.01), a3, n3, 0.045, 0.045, 0.01, iron)
	var style := String(data.get("style", ""))
	if style == "najdi":
		for band: Vector2 in [Vector2(height * 0.66, 0.15), Vector2(height * 0.3, 0.11)]:
			_face(st, at.call(hw, band.x, ht + 0.005), n3, Vector3.UP, hw - 0.08, band.y, Color(0.88, 0.84, 0.72))
			var r := band.y * 0.8
			var count := floori((width - 0.16) / (r * 2.0))
			var tilt := Vector3.UP.rotated(n3, PI * 0.25)
			for k in count:
				var x := hw - (count - 1) * r + k * r * 2.0
				_face(st, at.call(x, band.x, ht + 0.01), n3, tilt, r * 0.68, r * 0.68, NAJDI_PAINT[k % NAJDI_PAINT.size()])
	elif style == "maghrebi":
		# (Each stud its face only: a box each was some 450 triangles a door.)
		var stud := func(x: float, y: float) -> void:
			_face(st, at.call(x, y, ht + 0.008), n3, Vector3.UP, 0.016, 0.016, iron)
		var across := maxi(floori((width - 0.16) / 0.17), 2)
		for k in across + 1:
			var x := 0.08 + (width - 0.16) * k / across
			for y: float in [0.12, height * 0.5, height - 0.12]:
				stud.call(x, y)
		var up := maxi(floori((height - 0.24) / 0.2), 2)
		for k in range(1, up):
			var y := 0.12 + (height - 0.24) * k / up
			stud.call(0.08, y)
			stud.call(width - 0.08, y)


## A box drawn whole (six faces): centred at `c`, `along` and `n` its two level axes (unit, at
## right angles), half sizes along them `half_w` and `half_t`, upright `half_h`.
func _slab_box(st: SurfaceTool, c: Vector3, along: Vector3, n: Vector3, half_w: float, half_h: float, half_t: float, col: Color) -> void:
	for side: float in [1.0, -1.0]:
		_face(st, c + n * half_t * side, n * side, Vector3.UP, half_w, half_h, col)
		_face(st, c + along * half_w * side, along * side, Vector3.UP, half_t, half_h, col.darkened(0.1))
		_face(st, c + Vector3.UP * half_h * side, Vector3.UP * side, along, half_t, half_w, col.lightened(0.06) if side > 0.0 else col.darkened(0.3))


## A round tower from the ground up to `top`, radius r0 at the foot narrowing to r1, with a
## flat roof and a ring of crenellations; solid for collision.
func _round_tower(st: SurfaceTool, faces: PackedVector3Array, at: Vector2, r0: float, r1: float, top: float) -> void:
	var segs := 14
	var ring := PackedVector2Array()
	for j in segs:
		var a0 := TAU * j / segs
		var a1 := TAU * (j + 1) / segs
		var b0 := Vector3(at.x + cos(a0) * r0, 0.0, at.y + sin(a0) * r0)
		var b1 := Vector3(at.x + cos(a1) * r0, 0.0, at.y + sin(a1) * r0)
		var t0 := Vector3(at.x + cos(a0) * r1, top, at.y + sin(a0) * r1)
		var t1 := Vector3(at.x + cos(a1) * r1, top, at.y + sin(a1) * r1)
		faces.append_array(PackedVector3Array([b1, t0, b0, b1, t1, t0]))
		ring.append(Vector2(t0.x, t0.z))
	# Lit round (a tower of 14 faces read as 14 boards), the same triangles.
	if st:
		_ring_wall(st, at, r0, r1, 0.0, top, segs, 0.0, Color.WHITE, true)
	if Geometry2D.is_polygon_clockwise(ring):
		ring.reverse()
	var tris := Geometry2D.triangulate_polygon(ring)
	for k in range(0, tris.size(), 3):
		# (In the outline's own order, seen from above as the roofs are: it was the other way, the
		# tower's top seen only from inside it.)
		var cap := [Vector3(ring[tris[k]].x, top, ring[tris[k]].y), Vector3(ring[tris[k + 1]].x, top, ring[tris[k + 1]].y), Vector3(ring[tris[k + 2]].x, top, ring[tris[k + 2]].y)]
		faces.append_array(PackedVector3Array(cap))
		if st:
			_tri(st, cap[0], cap[1], cap[2], Color.WHITE)
	if st:
		_crenellate(st, ring, top)


## A Gulf wind tower (barjeel): a square tower on the roof at the footprint's first corner,
## open on all four sides in tall slots near the top, capped by a slab.
func _wind_tower(st: SurfaceTool, faces: PackedVector3Array, poly: PackedVector2Array, h: float) -> void:
	var c := _centroid(poly)
	var at := poly[0].lerp(c, 0.25)
	var half := 1.3
	var top := h + 5.0
	var sq := PackedVector2Array([at + Vector2(-half, -half), at + Vector2(half, -half), at + Vector2(half, half), at + Vector2(-half, half)])
	if Geometry2D.is_polygon_clockwise(sq):
		sq.reverse()
	_extrude(st, faces, sq, h, top, false)
	# The cap overhangs a little.
	var cap := PackedVector2Array([at + Vector2(-half - 0.2, -half - 0.2), at + Vector2(half + 0.2, -half - 0.2), at + Vector2(half + 0.2, half + 0.2), at + Vector2(-half - 0.2, half + 0.2)])
	if Geometry2D.is_polygon_clockwise(cap):
		cap.reverse()
	_extrude(st, faces, cap, top, top + 0.35, false)
	_towers.append([at, half, top])


## A mashrabiya: a closed wooden bay `height` tall standing 0.45 m out from the wall, its face a
## dark lattice (a darker panel inside a wooden frame).
## Jeddah's rawasheen colours: dark wood, green, teal, blue.
const ROSHAN_COLOURS := [Color(0.36, 0.24, 0.14, PART_WOOD), Color(0.2, 0.33, 0.24, PART_PAINT), Color(0.16, 0.36, 0.38, PART_PAINT), Color(0.2, 0.28, 0.42, PART_PAINT)]
var bays: Array = []
var _bays_lock := Mutex.new()


const BAY_WOOD := Color(0.36, 0.24, 0.14, PART_WOOD)
## (`plain`: without its rails, slats and brackets, a few centimetres each; PLAIN_OUTSIDE.)
func _mashrabiya(st: SurfaceTool, at: Vector2, dir: Vector2, out: Vector2, y0: float, height: float, wood := BAY_WOOD, width := 1.5, plain := false) -> void:
	var depth := 0.45
	# (Where the bays are, for the pictures: the facades are drawn on worker threads.)
	_bays_lock.lock()
	bays.append([at, out])
	_bays_lock.unlock()
	# Front, then the two sides and the top and bottom of the bay.
	_opening(st, at + out * depth, dir, out, width, y0, height, wood)
	# Its front worked as the real ones are (it was one dark panel on a plain box): three shuttered
	# lights between mullions, a slatted apron under them, a fascia over them standing a little
	# proud, and two brackets carrying it from the wall.
	var dark := Color(0.13, 0.09, 0.06)
	var pale := wood.lightened(0.18)
	var lights := 3
	var light_w := (width - 0.3) / lights
	for k in lights:
		var mid := at + dir * (-(width - 0.3) * 0.5 + light_w * (k + 0.5))
		_opening(st, mid + out * (depth + 0.01), dir, out, light_w - 0.07, y0 + 0.78, height - 1.1, dark)
		if plain:
			continue
		# A shutter's rails across each light.
		for rail: float in [0.33, 0.66]:
			_opening(st, mid + out * (depth + 0.02), dir, out, light_w - 0.07, y0 + 0.78 + (height - 1.1) * rail, 0.03, wood)
	for slat in (0 if plain else 5):
		_opening(st, at + out * (depth + 0.01), dir, out, width - 0.3, y0 + 0.16 + slat * 0.11, 0.05, pale if slat % 2 == 0 else dark)
	_opening(st, at + out * (depth + 0.05), dir, out, width + 0.12, y0 + height - 0.16, 0.2, wood.darkened(0.25))
	for side: float in ([] if plain else [-1.0, 1.0]):
		var foot := at + dir * side * width * 0.36
		for face: float in [-1.0, 1.0]:
			var facing_b := dir * face
			_opening(st, foot + facing_b * 0.04 + out * depth * 0.4, Vector2(-facing_b.y, facing_b.x), facing_b, depth * 0.8, y0 - 0.32, 0.32, wood.darkened(0.2))
		_opening(st, foot + out * depth * 0.8, dir, out, 0.08, y0 - 0.32, 0.32, wood.darkened(0.2))
	for side: float in [-1.0, 1.0]:
		var edge := at + dir * side * width * 0.5
		# A side faces along the wall; _opening wants the direction its width runs, with the
		# facing on its right as for a wall.
		var facing := dir * side
		_opening(st, edge + out * depth * 0.5, Vector2(-facing.y, facing.x), facing, depth, y0, height, wood)
	for y: float in [y0, y0 + height]:
		var l := at - dir * width * 0.5
		var r := at + dir * width * 0.5
		var lf := l + out * depth
		var rf := r + out * depth
		var up := 1.0 if y > y0 else -1.0
		var verts := [Vector3(l.x, y, l.y), Vector3(rf.x, y, rf.y), Vector3(r.x, y, r.y), Vector3(l.x, y, l.y), Vector3(lf.x, y, lf.y), Vector3(rf.x, y, rf.y)]
		# Turned by the side each is seen from (its top from above, its bottom from below), whichever
		# way `dir` runs along the wall: with `dir` the other way the top was seen only from below.
		if ((verts[2] as Vector3) - verts[0]).cross((verts[1] as Vector3) - verts[0]).y * up < 0.0:
			verts.reverse()
		for v: Vector3 in verts:
			st.set_color(wood)
			st.set_normal(Vector3(0, up, 0))
			st.add_vertex(v)


## The slots of a wind tower: two tall dark openings near the top of each face.
func _tower_slots(st: SurfaceTool, t: Array) -> void:
	var at: Vector2 = t[0]
	var half: float = t[1]
	var top: float = t[2]
	for f: Vector2 in [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)]:
		var along := Vector2(-f.y, f.x)
		for k: float in [-0.45, 0.45]:
			_opening(st, at + f * half + along * k, along, f, 0.42, top - 2.6, 2.2, Color(0.08, 0.07, 0.06))


## Najdi crenellations: triangular teeth standing on the parapet all round, facing both ways.
func _crenellate(st: SurfaceTool, poly: PackedVector2Array, top: float) -> void:
	var n := poly.size()
	for i in n:
		var a := poly[i]
		var b := poly[(i + 1) % n]
		var edge := a.distance_to(b)
		if edge < 1.0:
			continue
		var dir := (b - a) / edge
		var teeth := floori(edge / 0.9)
		for k in teeth:
			var t := (k + 0.5) / teeth * edge
			var c := a + dir * t
			var l := c - dir * 0.28
			var r := c + dir * 0.28
			var tip := Vector3(c.x, top + 0.55, c.y)
			_tri(st, Vector3(l.x, top, l.y), Vector3(r.x, top, r.y), tip, Color.WHITE)
			_tri(st, Vector3(r.x, top, r.y), Vector3(l.x, top, l.y), tip, Color.WHITE)


## A mosque's wall (the owner's phone, Nov 16: Riyadh's and Cairo's mosques were high bare walls
## with a row of a house's small windows at their foot, "like a prison"): tall pointed-arch windows
## along it, each in a recessed arched panel with a stone surround, a sill and a grille; on the
## longest wall a tall arched portal with its double door; a cornice under the top, and cresting
## along it: stepped merlons, or the Najdi triangles. Drawn only (the wall is solid as before).
const MOSQUE_BAY := 3.4
## Towns whose mosques are flat-roofed, with no dome and no arches: Najd's mud-brick mosques (Riyadh's)
## and old Jeddah's (their minarets alone stand over the roofs).
const FLAT_MOSQUES := ["najdi", "hijazi"]
const MOSQUE_TRIM := {"najdi": Color(0.78, 0.66, 0.5), "cairene": Color(0.86, 0.8, 0.68), "damascene": Color(0.9, 0.88, 0.82),
	"maghrebi": Color(0.85, 0.83, 0.79), "baghdadi": Color(0.8, 0.68, 0.5)}
func _mosque_wall(st: SurfaceTool, a: Vector2, dir: Vector2, out: Vector2, edge: float, h: float, style: String, portal: bool) -> void:
	if h < 4.0 or edge < 3.0:
		return
	var trim: Color = MOSQUE_TRIM.get(style, Color(0.85, 0.8, 0.7))
	var o3 := Vector3(out.x, 0.0, out.y)
	var d3 := Vector3(dir.x, 0.0, dir.y)
	var door_here := portal and edge >= 7.0 and h >= 5.5
	# The windows: a pointed arch 1 m wide, the sill at 1.4 m, as tall as the wall allows under the
	# cornice; along the wall every MOSQUE_BAY, none by the portal.
	var spring := minf(1.4 + 2.4, h - 1.0 - 0.75)
	if style in FLAT_MOSQUES:
		# Riyadh's and old Jeddah's mosques have no arches: plain walls with small square windows
		# in wooden frames, a row of triangular vents high up (Najdi), and a plain wooden door.
		var count := maxi(floori((edge - 1.0) / 2.6), 1)
		for k in count:
			var t := (k + 0.5) / count * edge
			if door_here and absf(t - edge * 0.5) < 1.8:
				continue
			var w2 := a + dir * t
			_opening(st, w2, dir, out, 0.6, 1.7, 0.75, Color(0.08, 0.07, 0.06))
			_window_frame(st, w2, dir, out, 0.6, 1.7, 0.75, style)
			if style == "najdi" and h > 5.0:
				var vc := Vector3(w2.x, h - 1.55, w2.y) + o3 * 0.03
				for j: float in [-0.45, 0.0, 0.45]:
					var b3 := vc + d3 * j
					_tri_facing(st, b3 - d3 * 0.15, b3 + d3 * 0.15, b3 + Vector3.UP * 0.32, o3, Color(0.1, 0.08, 0.07))
		if door_here:
			_wood_door(st, a + dir * (edge * 0.5), dir, out, 1.8, 2.6)
		spring = 0.0
	if spring > 2.2:
		var count := maxi(floori((edge - 1.0) / MOSQUE_BAY), 1)
		for k in count:
			var t := (k + 0.5) / count * edge
			if door_here and absf(t - edge * 0.5) < 2.4:
				continue
			_arched_opening(st, a + dir * t, d3, o3, 0.5, 1.4, spring, trim, false)
	if door_here and not style in FLAT_MOSQUES:
		_arched_opening(st, a + dir * (edge * 0.5), d3, o3, 1.05, 0.0, minf(3.4, h - 2.4), trim, true)
	# The cornice: a band standing out under the top, lit on its face, dark under.
	var mid := a + dir * (edge * 0.5)
	var cy := h - 0.45
	var cc := Vector3(mid.x, cy, mid.y) + o3 * 0.07
	_face(st, cc + o3 * 0.07, o3, Vector3.UP, edge * 0.5, 0.11, trim)
	_face(st, cc - Vector3.UP * 0.11, Vector3.DOWN, d3, 0.07, edge * 0.5, trim.darkened(0.45))
	_face(st, cc + Vector3.UP * 0.11, Vector3.UP, d3, 0.07, edge * 0.5, trim.lightened(0.05))
	# The cresting along the top.
	var teeth := floori(edge / 0.95)
	for k in teeth:
		var c2 := a + dir * ((k + 0.5) / teeth * edge)
		var base := Vector3(c2.x, h, c2.y) - o3 * 0.15
		if style == "najdi":
			for side: float in [1.0, -1.0]:
				_tri_facing(st, base - d3 * 0.28 + o3 * 0.15 * side, base + d3 * 0.28 + o3 * 0.15 * side, base + Vector3.UP * 0.6 + o3 * 0.15 * side, o3 * side, trim)
		else:
			_merlon(st, base + Vector3.UP * 0.225, d3, o3, 0.25, 0.225, 0.15, trim)
			_merlon(st, base + Vector3.UP * 0.575, d3, o3, 0.13, 0.125, 0.15, trim)


## A pointed (two-centred) arch's edge for half-span `r`, springing at height `spring` from the wall
## point `at`: the points from the left springing up to the apex and down to the right (2 * ARCH_SEGS
## + 1), each as (along the wall, up), the apex 1.27 r over the springing line.
const ARCH_SEGS := 6
static func pointed_arch(r: float) -> PackedVector2Array:
	var e := 0.3 * r
	var big := r + e
	var top := acos(-e / big)
	var pts := PackedVector2Array()
	for k in ARCH_SEGS + 1:
		var th := lerpf(PI, top, float(k) / ARCH_SEGS)
		pts.append(Vector2(e + big * cos(th), big * sin(th)))
	for k in range(ARCH_SEGS - 1, -1, -1):
		pts.append(Vector2(-pts[k].x, pts[k].y))
	return pts


## An arched window (or, `door`, a portal down to the ground with a double door) of half-width `r`
## at wall point `at`, from `sill` to the springing at `spring`: a recessed panel round it, the dark
## glass (or the door and the dark arch over it), a stone surround and sill, a grille over the glass.
func _arched_opening(st: SurfaceTool, at: Vector2, d3: Vector3, o3: Vector3, r: float, sill: float, spring: float, trim: Color, door: bool) -> void:
	var base := Vector3(at.x, 0.0, at.y)
	var p := func(x: float, y: float, z: float) -> Vector3:
		return base + d3 * x + Vector3.UP * y + o3 * z
	var panel := trim.darkened(0.42)
	var glass := Color(0.08, 0.07, 0.06)
	var pr := r + 0.32
	var low := maxf(sill - 0.5, 0.0)
	# The panel: a rectangle up to the springing and its pointed head.
	_face(st, p.call(0.0, (low + spring) * 0.5, 0.04), o3, Vector3.UP, pr, (spring - low) * 0.5, panel)
	_arch_fan(st, p, pointed_arch(pr), spring, 0.04, o3, panel)
	# The opening.
	_face(st, p.call(0.0, (sill + spring) * 0.5, 0.05), o3, Vector3.UP, r, (spring - sill) * 0.5, glass)
	_arch_fan(st, p, pointed_arch(r), spring, 0.05, o3, glass)
	if door:
		# The double door: two leaves of planks under the arch, a dark seam between them.
		for side: float in [-1.0, 1.0]:
			_face(st, p.call(side * r * 0.5, (spring - 0.05) * 0.5, 0.055), o3, Vector3.UP, r * 0.5 - 0.02, (spring - 0.05) * 0.5, DOOR_WOOD.darkened(0.05 if side > 0.0 else 0.15))
			for y: float in [0.6, spring - 0.7]:
				_face(st, p.call(side * r * 0.5, y, 0.065), o3, Vector3.UP, r * 0.5 - 0.06, 0.05, DOOR_WOOD.darkened(0.35))
	else:
		# The grille: two upright bars and three across.
		var grille := Color(0.28, 0.24, 0.19)
		for x: float in [-r / 3.0, r / 3.0]:
			_face(st, p.call(x, (sill + spring + r) * 0.5, 0.06), o3, Vector3.UP, 0.016, (spring + r - sill) * 0.5, grille)
		for k in 3:
			var y := lerpf(sill, spring, (k + 1) / 4.0)
			_face(st, p.call(0.0, y, 0.062), o3, Vector3.UP, r, 0.016, grille)
		# The sill.
		_merlon(st, p.call(0.0, sill - 0.05, 0.08), d3, o3, r + 0.16, 0.05, 0.08, trim)
	# The surround: jambs and the arch's ring.
	var band := 0.13
	for side: float in [-1.0, 1.0]:
		_face(st, p.call(side * (r + band * 0.5), (sill + spring) * 0.5, 0.07), o3, Vector3.UP, band * 0.5, (spring - sill) * 0.5, trim)
	var inner := pointed_arch(r)
	var outer := pointed_arch(r + band)
	for k in inner.size() - 1:
		var i0: Vector3 = p.call(inner[k].x, spring + inner[k].y, 0.07)
		var i1: Vector3 = p.call(inner[k + 1].x, spring + inner[k + 1].y, 0.07)
		var q0: Vector3 = p.call(outer[k].x, spring + outer[k].y, 0.07)
		var q1: Vector3 = p.call(outer[k + 1].x, spring + outer[k + 1].y, 0.07)
		_tri_facing(st, i0, q0, q1, o3, trim)
		_tri_facing(st, i0, q1, i1, o3, trim)


## A pointed arch's head filled: triangles from the middle of its springing line to its edge.
func _arch_fan(st: SurfaceTool, p: Callable, pts: PackedVector2Array, spring: float, z: float, o3: Vector3, col: Color) -> void:
	var c: Vector3 = p.call(0.0, spring, z)
	for k in pts.size() - 1:
		_tri_facing(st, c, p.call(pts[k].x, spring + pts[k].y, z), p.call(pts[k + 1].x, spring + pts[k + 1].y, z), o3, col)


## A triangle seen from the side `n` points to (wound as _face's, its normal `n`).
func _tri_facing(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, col: Color) -> void:
	if (b - a).cross(c - a).dot(n) > 0.0:
		var t := b
		b = c
		c = t
	for v: Vector3 in [a, b, c]:
		st.set_color(col)
		st.set_normal(n)
		st.add_vertex(v)


## A small block on a wall, seen from outside: its face, top and two ends (its back and foot hidden
## against the wall), `along` and `n` its level axes, half sizes `hw` along, `hh` up, `ht` out.
func _merlon(st: SurfaceTool, c: Vector3, along: Vector3, n: Vector3, hw: float, hh: float, ht: float, col: Color) -> void:
	_face(st, c + n * ht, n, Vector3.UP, hw, hh, col)
	_face(st, c + Vector3.UP * hh, Vector3.UP, along, ht, hw, col.lightened(0.06))
	for side: float in [1.0, -1.0]:
		_face(st, c + along * hw * side, along * side, Vector3.UP, ht, hh, col.darkened(0.12))


## An open house's door: its wooden leaf swung back inside against the wall, and a pale frame round
## the doorway, so a house that can be entered shows it from the street (a shut house has a
## dark door drawn on its wall). Drawn only: the leaf lies along the inside of the wall.
func _door_leaf(st: SurfaceTool, mid: Vector2, dir: Vector2, out: Vector2) -> void:
	var wood := DOOR_WOOD
	# The Maghreb's doors painted, as their frames (_door_frame: the same pick).
	if String(data.get("style", "")) == "maghrebi":
		wood = MAGHREBI_SHUTTERS[posmod(hash(Vector2i(roundi(mid.x * 3.0), roundi(mid.y * 3.0))), MAGHREBI_SHUTTERS.size())]
	var hinge := mid - dir * 0.6 - out * (0.06 + LEAF_T * 0.5)
	# Swung 100 degrees in: from the hinge, mostly inwards and a little back along the wall; its
	# front (the street's side when shut) now faces across the doorway, seen from the street.
	var leaf := (-out).rotated(deg_to_rad(10.0))
	# (In the fighting area the door swings: _hang_doors draws its leaf.)
	if not SWINGING_DOORS:
		_door_slab(st, hinge, leaf, 1.15, 2.25, wood, dir)
	_door_frame(st, mid, dir, out, 1.2, 2.3)


## Wood for doors: the leaves and frames (old towns' doors are dark, weathered timber).
const DOOR_WOOD := Color(0.36, 0.24, 0.13, PART_WOOD)
const DOOR_FRAME := Color(0.27, 0.18, 0.1, PART_WOOD)


## The swinging doors: a leaf on its hinge in each open house's doorway, shut, with a collision box
## (layer 1: it stops people, bots and bullets) that turns with it. The leaf drawn in the facade
## swung back inside (_door_leaf) is left out: this one is drawn instead (one multimesh).
const SWING_LEAF := Vector3(1.12, 2.24, 0.07)
const SWINGING_DOORS := true
## How far an open door stands swung in (from shut, about the hinge, into the house).
const SWING_OPEN := deg_to_rad(100.0)
func _hang_doors() -> void:
	for spec: Array in _doors_to_hang:
		var mid: Vector2 = spec[0]
		var dir: Vector2 = spec[1]
		var hinge := mid - dir * 0.56
		var pivot := Node3D.new()
		pivot.position = Vector3(hinge.x, 0.0, hinge.y)
		var base_yaw := atan2(-dir.y, dir.x)
		pivot.rotation.y = base_yaw
		add_child(pivot)
		var body := StaticBody3D.new()
		body.set_meta("surface", RangeFx.Surface.WOOD)
		pivot.add_child(body)
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = SWING_LEAF
		col.shape = box
		col.position = Vector3(SWING_LEAF.x * 0.5, SWING_LEAF.y * 0.5 + 0.02, 0.0)
		body.add_child(col)
		var i := doors_list.size()
		doors_list.append({"pivot": pivot, "open": false, "base_yaw": base_yaw, "mid": Vector3(mid.x, 0.0, mid.y)})
		var cell := Vector2i(floori(mid.x / DOOR_CELL), floori(mid.y / DOOR_CELL))
		(_door_cells.get_or_add(cell, []) as Array).append(i)
	_doors_to_hang.clear()
	if server_only or doors_list.is_empty():
		return
	var leaf := _swing_mesh()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = leaf
	mm.instance_count = doors_list.size()
	_door_leaves = MultiMeshInstance3D.new()
	_door_leaves.multimesh = mm
	_door_leaves.material_override = _swing_material()
	if OwnFronts.ready() and not String(data.get("style", "")) in DOOR_PANEL_STYLES:
		# (Each in its house's paint.)
		mm.instance_count = 0
		mm.use_colors = true
		mm.instance_count = doors_list.size()
		for i in doors_list.size():
			var m3: Vector3 = doors_list[i]["mid"]
			mm.set_instance_color(i, OwnFronts.door_look(self, Vector2(m3.x, m3.z))[1])
	_door_leaves.visibility_range_end = 140.0
	add_child(_door_leaves)
	for i in doors_list.size():
		_show_swing(i, (doors_list[i]["pivot"] as Node3D).rotation.y)


## A leaf: a slab SWING_LEAF in size about its middle, each broad face carrying the whole
## picture (a box's faces each get a sixth of it), its edges a sliver of it.
static func _swing_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := SWING_LEAF * 0.5
	# [normal, right, up, half sizes along them, uv rect]
	var faces := [
		[Vector3.BACK, Vector3.RIGHT, Vector3.UP, Vector2(h.x, h.y), h.z, Rect2(0, 0, 1, 1)],
		[Vector3.FORWARD, Vector3.LEFT, Vector3.UP, Vector2(h.x, h.y), h.z, Rect2(0, 0, 1, 1)],
		[Vector3.RIGHT, Vector3.FORWARD, Vector3.UP, Vector2(h.z, h.y), h.x, Rect2(0, 0, 0.05, 1)],
		[Vector3.LEFT, Vector3.BACK, Vector3.UP, Vector2(h.z, h.y), h.x, Rect2(0, 0, 0.05, 1)],
		[Vector3.UP, Vector3.RIGHT, Vector3.FORWARD, Vector2(h.x, h.z), h.y, Rect2(0, 0, 1, 0.03)],
		[Vector3.DOWN, Vector3.RIGHT, Vector3.BACK, Vector2(h.x, h.z), h.y, Rect2(0, 0, 1, 0.03)],
	]
	for f: Array in faces:
		var n: Vector3 = f[0]
		var r: Vector3 = f[1]
		var u: Vector3 = f[2]
		var hs: Vector2 = f[3]
		var c: Vector3 = n * float(f[4])
		var uv: Rect2 = f[5]
		var corners := [
			[c - r * hs.x - u * hs.y, Vector2(uv.position.x, uv.end.y)],
			[c + r * hs.x - u * hs.y, uv.end],
			[c + r * hs.x + u * hs.y, Vector2(uv.end.x, uv.position.y)],
			[c - r * hs.x + u * hs.y, uv.position],
		]
		for k: int in [0, 2, 1, 0, 3, 2]:
			st.set_normal(n)
			st.set_uv(corners[k][1])
			st.add_vertex(corners[k][0])
	st.generate_tangents()
	return st.commit()


## The leaves' wood: the Najdi towns' painted door panel, elsewhere old planks.
func _swing_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.roughness = 0.85
	# (Both faces drawn whatever the winding: a leaf is seen from the street and from the room.)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if OwnFronts.ready() and not String(data.get("style", "")) in DOOR_PANEL_STYLES:
		# (One picture for all of them, the first door's: a city's doors are of a kind.)
		var m0: Vector3 = doors_list[0]["mid"]
		var r := OwnFronts.rect(OwnFronts.door_look(self, Vector2(m0.x, m0.z))[0])
		m.albedo_texture = load(MobileRes.pick(OwnFronts.SHEET))
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.uv1_scale = Vector3(r.size.x, r.size.y, 1.0)
		m.uv1_offset = Vector3(r.position.x, r.position.y, 0.0)
		return m
	var set_name := "najdi_door_planks" if String(data.get("style", "")) in DOOR_PANEL_STYLES else "old_planks_02"
	var path := MobileRes.pick(MapKit.TEXTURES % [set_name, set_name, "diff", "2k"])
	if ResourceLoader.exists(path):
		m.albedo_texture = load(path)
		m.albedo_color = Color(1, 1, 1) if set_name == "najdi_door_planks" else Color(0.72, 0.56, 0.42)
	else:
		m.albedo_color = Color(DOOR_WOOD.r, DOOR_WOOD.g, DOOR_WOOD.b)
	return m


func _show_swing(i: int, yaw: float) -> void:
	if _door_leaves == null:
		return
	var at := Transform3D(Basis(Vector3.UP, yaw), (doors_list[i]["pivot"] as Node3D).position)
	_door_leaves.multimesh.set_instance_transform(i, at * Transform3D(Basis.IDENTITY, Vector3(SWING_LEAF.x * 0.5, SWING_LEAF.y * 0.5 + 0.02, 0.0)))


## Opens or shuts door `i` (TownMap.set_door's call): the collision turns at once, `animate`
## swings the drawn leaf there.
func set_door(i: int, open: bool, animate := false) -> void:
	if i < 0 or i >= doors_list.size():
		return
	var door: Dictionary = doors_list[i]
	door["open"] = open
	var pivot: Node3D = door["pivot"]
	var target: float = float(door["base_yaw"]) - (SWING_OPEN if open else 0.0)
	var from := pivot.rotation.y
	pivot.rotation.y = target
	if animate and _door_leaves:
		var tw := pivot.create_tween()
		tw.tween_method(func(y: float) -> void: _show_swing(i, y), from, target, 0.35).set_trans(Tween.TRANS_SINE)
	else:
		_show_swing(i, target)


## The door whose doorway is nearest `at` within `reach` metres (-1: none).
func door_near(at: Vector3, reach: float) -> int:
	var best := -1
	var best_d := reach
	var c := Vector2i(floori(at.x / DOOR_CELL), floori(at.z / DOOR_CELL))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for i: int in _door_cells.get(c + Vector2i(dx, dz), []):
				var mid: Vector3 = doors_list[i]["mid"]
				if doors_list[i].get("down", false):
					continue
				var dd := Vector2(mid.x - at.x, mid.z - at.z).length()
				if dd < best_d and absf(mid.y - at.y) < 1.5:
					best = i
					best_d = dd
	return best


## The middle of door `i`'s doorway (on the ground).
func door_middle(i: int) -> Vector3:
	return doors_list[i]["mid"]


## A doorway's wooden frame: jambs and a head standing DOOR_DEPTH out with their inside faces, and
## the lintel beam over it running past both sides, as Najdi doors have (the owner asked for wooden
## doors; the frame was a cream strip on the wall).
const DOOR_DEPTH := 0.14
func _door_frame(st: SurfaceTool, mid: Vector2, dir: Vector2, out: Vector2, width: float, height: float) -> void:
	var f := 0.12
	var d := DOOR_DEPTH
	# Tripoli's and Algiers' old towns: the frame painted green or blue, each door its own, and a
	# painted arch over it (the Maghreb's doorways; it was the Najdi brown beam on white walls).
	var painted := String(data.get("style", "")) == "maghrebi"
	var frame_col := DOOR_FRAME
	var beam_col := DOOR_WOOD
	if painted:
		frame_col = MAGHREBI_SHUTTERS[posmod(hash(Vector2i(roundi(mid.x * 3.0), roundi(mid.y * 3.0))), MAGHREBI_SHUTTERS.size())]
		beam_col = frame_col.lightened(0.1)
	var c := mid + out * d
	_opening_at(st, c - dir * (width * 0.5 + f * 0.5), dir, out, f, 0.0, height, frame_col)
	_opening_at(st, c + dir * (width * 0.5 + f * 0.5), dir, out, f, 0.0, height, frame_col)
	var d3 := Vector3(dir.x, 0, dir.y)
	var o3 := Vector3(out.x, 0, out.y)
	var hw := width * 0.5
	var hh := height * 0.5
	var inner := Vector3(mid.x, hh, mid.y) + o3 * d * 0.5
	var shade := frame_col.darkened(0.3)
	_face(st, inner - d3 * hw, d3, Vector3.UP, d * 0.5, hh, shade)
	_face(st, inner + d3 * hw, -d3, Vector3.UP, d * 0.5, hh, shade)
	_face(st, inner - d3 * (hw + f), -d3, Vector3.UP, d * 0.5, hh, frame_col)
	_face(st, inner + d3 * (hw + f), d3, Vector3.UP, d * 0.5, hh, frame_col)
	# The lintel: a beam 0.2 m deep over the opening, 0.3 m past it each side, standing out a
	# little further than the jambs.
	var beam := Vector3(mid.x, height + 0.1, mid.y) + o3 * (d + 0.04) * 0.5
	var bw := hw + f + 0.3
	var bd := (d + 0.04) * 0.5
	_face(st, beam + o3 * bd, o3, Vector3.UP, bw, 0.1, beam_col)
	_face(st, beam - Vector3.UP * 0.1, Vector3.DOWN, d3, bd, bw, shade)
	_face(st, beam + Vector3.UP * 0.1, Vector3.UP, d3, bd, bw, beam_col.lightened(0.1))
	_face(st, beam - d3 * bw, -d3, Vector3.UP, bd, 0.1, frame_col)
	_face(st, beam + d3 * bw, d3, Vector3.UP, bd, 0.1, frame_col)
	if painted:
		# The arch: a painted band round a lime-white field, flat on the wall over the beam.
		var none := PackedVector3Array()
		var base := Vector3(mid.x, height + 0.2, mid.y) + o3 * 0.035
		var r := hw + f
		var segs := 10
		for k in segs:
			var a0 := PI * k / segs
			var a1 := PI * (k + 1) / segs
			var p0 := base + d3 * cos(a0) * r + Vector3.UP * sin(a0) * r * 0.82
			var p1 := base + d3 * cos(a1) * r + Vector3.UP * sin(a1) * r * 0.82
			var q0 := base + (p0 - base) * 0.76
			var q1 := base + (p1 - base) * 0.76
			_quad_facing(st, none, q0, p0, p1, q1, o3, frame_col)
			_quad_facing(st, none, base, q0, q1, base, o3, Color(0.86, 0.84, 0.8))


## A shut wooden door in its frame: upright planks in two tones with dark seams, two cross
## battens and an iron ring, set back in the doorway.
func _wood_door(st: SurfaceTool, mid: Vector2, dir: Vector2, out: Vector2, width: float, height: float) -> void:
	if not String(data.get("style", "")) in DOOR_PANEL_STYLES and OwnFronts.door(self, st, mid, dir, out, width, height, "mosque" if width > 1.7 else "house"):
		_door_frame(st, mid, dir, out, width, height)
		return
	if String(data.get("style", "")) in DOOR_PANEL_STYLES:
		# The whole leaf as one painted panel (najdi_door_planks): its boards, the hand-painted
		# ochre and white triangles, and the iron studs come from the scan, not a flat brown.
		_door_leaf_panel(st, mid, dir, out, width, height)
	else:
		var planks := 5
		var pw := width / planks
		for k in planks:
			var at := mid + dir * (-width * 0.5 + pw * (k + 0.5)) + out * 0.03
			var tone := DOOR_WOOD if k % 2 == 0 else DOOR_WOOD.darkened(0.12)
			_opening_at(st, at, dir, out, pw - 0.02, 0.0, height, tone)
			if k > 0:
				_opening_at(st, mid + dir * (-width * 0.5 + pw * k) + out * 0.025, dir, out, 0.025, 0.0, height, DOOR_WOOD.darkened(0.5))
		# Two cross battens (the scanned panel carries its own boards, so only the plain door gets them).
		for y: float in [0.45, height - 0.55]:
			_opening_at(st, mid + out * 0.05, dir, out, width - 0.1, y, 0.1, DOOR_WOOD.darkened(0.25))
	# The iron ring (a knocker the flat scan has not), standing out from the leaf.
	_opening_at(st, mid + dir * (width * 0.28) + out * 0.06, dir, out, 0.09, 1.05, 0.09, Color(0.12, 0.11, 0.1))
	_door_frame(st, mid, dir, out, width, height)


## The whole leaf of a Najdi house door as one quad carrying the painted panel (najdi_door_planks):
## the door's own UV rides in the vertex colour (u across in red, v down in green), so the facade
## mesh keeps no UVs of its own (it has none, to save memory in the big cities). openings.gdshader
## samples the panel for the part PART_DOOR; v is 1 at the sill and 0 at the lintel (the scan's top).
func _door_leaf_panel(st: SurfaceTool, mid: Vector2, dir: Vector2, out: Vector2, width: float, height: float) -> void:
	if dir.y * out.x - dir.x * out.y < 0.0:
		dir = -dir
	var c := mid + out * 0.03
	var l := c - dir * width * 0.5
	var r := c + dir * width * 0.5
	var n3 := Vector3(out.x, 0, out.y)
	var vs := [Vector3(l.x, 0.0, l.y), Vector3(r.x, 0.0, r.y), Vector3(r.x, height, r.y),
			Vector3(l.x, 0.0, l.y), Vector3(r.x, height, r.y), Vector3(l.x, height, l.y)]
	var uvs := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 1), Vector2(1, 0), Vector2(0, 0)]
	for k in 6:
		st.set_color(Color(uvs[k].x, uvs[k].y, 0.0, PART_DOOR))
		st.set_normal(n3)
		st.add_vertex(vs[k])


## One leaf of a painted Najdi window shutter as a quad carrying its half of the najdi_shutter scan:
## u runs u0..u1 across the pair, v 1 at the sill up to 0 at the head, the UV in the vertex colour
## (openings.gdshader, part PART_SHUTTER). On a wall seen from the other end the leaves' halves swap
## with the geometry, so the panel still reads left to right.
func _shutter_leaf_panel(st: SurfaceTool, c: Vector2, dir: Vector2, out: Vector2, width: float, y0: float, height: float, u0: float, u1: float) -> void:
	if dir.y * out.x - dir.x * out.y < 0.0:
		dir = -dir
		var tmp := u0
		u0 = u1
		u1 = tmp
	var l := c - dir * width * 0.5
	var r := c + dir * width * 0.5
	var n3 := Vector3(out.x, 0, out.y)
	var vs := [Vector3(l.x, y0, l.y), Vector3(r.x, y0, r.y), Vector3(r.x, y0 + height, r.y),
			Vector3(l.x, y0, l.y), Vector3(r.x, y0 + height, r.y), Vector3(l.x, y0 + height, l.y)]
	var us := [u0, u1, u1, u0, u1, u0]
	var vv := [1.0, 1.0, 0.0, 1.0, 0.0, 0.0]
	for k in 6:
		st.set_color(Color(us[k], vv[k], 0.0, PART_SHUTTER))
		st.set_normal(n3)
		st.add_vertex(vs[k])


## A window's frame: four strips round the opening, standing a little further out than the glass,
## wooden in the old towns (painted dark wood) and aluminium in modern Abu Dhabi, with a ledge
## under it that catches the light.
## How far a window's surround stands out from the wall: the glass sits back in it, so the window
## reads as set into the wall and the sun leaves a shadow in it (the owner: the windows were flat
## squares painted on the walls; he asked for recessed ones).
const WINDOW_DEPTH := 0.16
## Old towns' windows mostly shut with wooden shutters (two leaves of planks), the rest glazed with a
## cross of mullions (the owner, Nov 9: houses' texture weak; every window was a black hole): the
## styles that have them, the share shut, and the shutters' paints (weathered wood, dark green,
## turquoise).
const SHUTTER_STYLES := ["najdi", "hijazi", "damascene", "cairene", "gulf", "baghdadi", "maghrebi"]
const SHUTTER_SHARE := 2
const SHUTTER_COLOURS := [Color(0.36, 0.25, 0.15, PART_WOOD), Color(0.3, 0.21, 0.13, PART_WOOD), Color(0.18, 0.3, 0.22, PART_PAINT), Color(0.17, 0.36, 0.38, PART_PAINT)]
## Tripoli's old city: doors and shutters painted green or blue against the whitewash.
const MAGHREBI_SHUTTERS := [Color(0.12, 0.34, 0.22, PART_PAINT), Color(0.15, 0.3, 0.52, PART_PAINT), Color(0.14, 0.4, 0.42, PART_PAINT), Color(0.1, 0.27, 0.18, PART_PAINT)]


## What is in a window: shut wooden shutters on SHUTTER_SHARE of three in the old styles (not a lit
## one), else mullions across the glass. Just in front of the glass, inside the frame.
func _window_dress(st: SurfaceTool, at: Vector2, dir: Vector2, out: Vector2, width: float, y0: float, height: float, style: String, wh: int, lit_here: bool, house_paint := -1, plain := false) -> void:
	if st == null:
		return
	var face := at + out * 0.05
	# (Tripoli's and Algiers' louvred shutters in the house's paint: styles/maghrebi.gd.)
	if style == "maghrebi" and not lit_here and MaghrebiStyle.shutters(st, face, dir, out, width, y0, height, house_paint, wh):
		return
	if style in SHUTTER_STYLES and not lit_here and posmod(wh / 7, 3) < SHUTTER_SHARE:
		var leaf := width * 0.5
		if style in DOOR_PANEL_STYLES:
			# The scanned shutter pair (najdi_shutter) laid once across the two leaves: the left leaf
			# the panel's left half, the right its right half (the carving and painting in the scan).
			for side: float in [-1.0, 1.0]:
				var c := face + dir * side * leaf * 0.5
				var u0 := 0.0 if side < 0.0 else 0.5
				_shutter_leaf_panel(st, c, dir, out, leaf - 0.02, y0 + 0.01, height - 0.02, u0, u0 + 0.5)
			return
		var paints: Array = MAGHREBI_SHUTTERS if style == "maghrebi" else SHUTTER_COLOURS
		var paint: Color = paints[posmod(wh / 31, paints.size())]
		for side: float in [-1.0, 1.0]:
			var c := face + dir * side * leaf * 0.5
			_opening_at(st, c, dir, out, leaf - 0.02, y0 + 0.01, height - 0.02, paint)
			# Planks: three darker joins down each leaf, and a rail across its middle (not high up on
			# the low tier, _plain_high: a pixel or two from the street).
			if plain:
				continue
			for k in 3:
				var x := (float(k) + 1.0) / 4.0 - 0.5
				_opening_at(st, c + dir * x * leaf + out * 0.005, dir, out, 0.015, y0 + 0.02, height - 0.04, paint.darkened(0.35))
			_opening_at(st, c + out * 0.006, dir, out, leaf - 0.06, y0 + height * 0.5 - 0.03, 0.06, paint.darkened(0.15))
		return
	var bar := Color(0.62, 0.64, 0.66) if style == "gulf_modern" else Color(0.3, 0.2, 0.12, PART_WOOD)
	_opening_at(st, face, dir, out, 0.04, y0, height, bar)
	_opening_at(st, face, dir, out, width, y0 + height * 0.62, 0.04, bar)
const LEDGE := Color(0.55, 0.5, 0.43)
func _window_frame(st: SurfaceTool, at: Vector2, dir: Vector2, out: Vector2, width: float, y0: float, height: float, style: String) -> void:
	var col := Color(0.62, 0.64, 0.66) if style == "gulf_modern" else Color(0.32, 0.21, 0.12, PART_WOOD)
	# The inside of the surround a little darker than its face (in its own shade).
	var reveal := col.darkened(0.25)
	var f := 0.09
	var d := WINDOW_DEPTH
	var c := at + out * d
	var l := c - dir * (width * 0.5 + f * 0.5)
	var r := c + dir * (width * 0.5 + f * 0.5)
	# The surround's face.
	_opening_at(st, l, dir, out, f, y0 - f, height + f * 2.0, col)
	_opening_at(st, r, dir, out, f, y0 - f, height + f * 2.0, col)
	_opening_at(st, c, dir, out, width + f * 2.0, y0 + height, f, col)
	_opening_at(st, c, dir, out, width + f * 2.0, y0 - f, f, col)
	# Its depth: inside (the reveals, the head and the sill, from the glass out to the face) and
	# outside (its edges against the wall).
	var d3 := Vector3(dir.x, 0, dir.y)
	var o3 := Vector3(out.x, 0, out.y)
	var mid := Vector3(at.x, y0 + height * 0.5, at.y) + o3 * (d + 0.03) * 0.5
	var deep := (d - 0.03) * 0.5
	var hw := width * 0.5
	var hh := height * 0.5
	_face(st, mid - d3 * hw, d3, Vector3.UP, deep, hh, reveal)
	_face(st, mid + d3 * hw, -d3, Vector3.UP, deep, hh, reveal)
	_face(st, mid + Vector3.UP * hh, Vector3.DOWN, d3, deep, hw, reveal)
	_face(st, mid - Vector3.UP * hh, Vector3.UP, d3, deep, hw, reveal.lightened(0.15))
	var edge := Vector3(at.x, y0 + height * 0.5, at.y) + o3 * d * 0.5
	_face(st, edge - d3 * (hw + f), -d3, Vector3.UP, d * 0.5, hh + f, col)
	_face(st, edge + d3 * (hw + f), d3, Vector3.UP, d * 0.5, hh + f, col)
	_face(st, edge + Vector3.UP * (hh + f), Vector3.UP, d3, d * 0.5, hw + f, col)
	_face(st, edge - Vector3.UP * (hh + f), Vector3.DOWN, d3, d * 0.5, hw + f, col)
	# The ledge under it: its top face, standing out past the surround.
	var lo := at - dir * (width * 0.5 + 0.12)
	var ro := at + dir * (width * 0.5 + 0.12)
	var y := y0 - f
	var sill := d + 0.08
	# (Worn stone, with an edge 6 cm thick: a bare sheet the colour of lime, it was a thin white line
	# under every window however far off.)
	var ledge := LEDGE if style != "gulf_modern" else col
	_face(st, Vector3(at.x, y - 0.03, at.y) + o3 * sill, o3, Vector3.UP, width * 0.5 + 0.12, 0.03, ledge.darkened(0.12))
	for v: Vector3 in [Vector3(lo.x, y, lo.y), Vector3(ro.x + out.x * sill, y, ro.y + out.y * sill), Vector3(ro.x, y, ro.y),
			Vector3(lo.x, y, lo.y), Vector3(lo.x + out.x * sill, y, lo.y + out.y * sill), Vector3(ro.x + out.x * sill, y, ro.y + out.y * sill)]:
		st.set_color(ledge)
		st.set_normal(Vector3.UP)
		st.add_vertex(v)


## _window_frame's surround as four flat strips on the wall just over the glass, and its sill's top
## (the low tier's windows high up: _plain_high). Ten triangles where the frame was twenty-six.
func _window_frame_flat(st: SurfaceTool, at: Vector2, dir: Vector2, out: Vector2, width: float, y0: float, height: float, style := "gulf_modern") -> void:
	var col := Color(0.62, 0.64, 0.66) if style == "gulf_modern" else Color(0.32, 0.21, 0.12, PART_WOOD)
	var ledge := col if style == "gulf_modern" else LEDGE
	var f := 0.09
	var c := at + out * 0.035
	_opening_at(st, c - dir * (width * 0.5 + f * 0.5), dir, out, f, y0 - f, height + f * 2.0, col)
	_opening_at(st, c + dir * (width * 0.5 + f * 0.5), dir, out, f, y0 - f, height + f * 2.0, col)
	_opening_at(st, c, dir, out, width + f * 2.0, y0 + height, f, col)
	_opening_at(st, c, dir, out, width + f * 2.0, y0 - f, f, col)
	var lo := at - dir * (width * 0.5 + 0.12)
	var ro := at + dir * (width * 0.5 + 0.12)
	var y := y0 - f
	var sill := 0.14
	for v: Vector3 in [Vector3(lo.x, y, lo.y), Vector3(ro.x + out.x * sill, y, ro.y + out.y * sill), Vector3(ro.x, y, ro.y),
			Vector3(lo.x, y, lo.y), Vector3(lo.x + out.x * sill, y, lo.y + out.y * sill), Vector3(ro.x + out.x * sill, y, ro.y + out.y * sill)]:
		st.set_color(ledge)
		st.set_normal(Vector3.UP)
		st.add_vertex(v)


## A rectangle facing `n`, centred at `centre`: `half_u` along `u`, `half_r` along n x u (across it).
func _face(st: SurfaceTool, centre: Vector3, n: Vector3, u: Vector3, half_r: float, half_u: float, col: Color) -> void:
	# Wound to face `n` (as _opening_at's: across = n x u).
	var across := n.cross(u).normalized() * half_r
	var up := u.normalized() * half_u
	var p := centre - across - up
	for v: Vector3 in [p, p + across * 2.0, p + across * 2.0 + up * 2.0, p, p + across * 2.0 + up * 2.0, p + up * 2.0]:
		st.set_color(col)
		st.set_normal(n)
		st.add_vertex(v)


## An upright rectangle facing `out`, centred at `c` (already set out from the wall).
func _opening_at(st: SurfaceTool, c: Vector2, dir: Vector2, out: Vector2, width: float, y0: float, height: float, col: Color, with_uv := false, uv_shift := 0.0) -> void:
	# Seen from (dir.y, -dir.x); with `dir` the other way round from `out` it is taken from the
	# other end (the great mosques' arch over the transept was seen only from inside it).
	if dir.y * out.x - dir.x * out.y < 0.0:
		dir = -dir
	var l := c - dir * width * 0.5
	var r := c + dir * width * 0.5
	var n3 := Vector3(out.x, 0, out.y)
	# (UVs across the opening only for the lit windows' glow, which are a mesh of their own: a
	# mesh's vertices must all have them or none.)
	var uvs := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 1), Vector2(1, 0), Vector2(0, 0)]
	var vs := [Vector3(l.x, y0, l.y), Vector3(r.x, y0, r.y), Vector3(r.x, y0 + height, r.y),
			Vector3(l.x, y0, l.y), Vector3(r.x, y0 + height, r.y), Vector3(l.x, y0 + height, l.y)]
	for k in 6:
		st.set_color(col)
		st.set_normal(n3)
		if with_uv:
			st.set_uv(uvs[k] + Vector2(uv_shift, 0.0))
			# Its size in metres: the room the glass shader draws behind it is made to fit.
			st.set_uv2(Vector2(width, height))
		st.add_vertex(vs[k])


## One opening: a rectangle `width` x `height` from `y0` up, centred at `at` on the wall.
func _opening(st: SurfaceTool, at: Vector2, dir: Vector2, out: Vector2, width: float, y0: float, height: float, col: Color, with_uv := false, uv_shift := 0.0) -> void:
	_opening_at(st, at + out * 0.03, dir, out, width, y0, height, col, with_uv, uv_shift)


# --- Walls, streets, water ------------------------------------------------------

## City walls: thick bands along their lines, crenellated; gates are gaps already in the data.
func _walls() -> void:
	_tint = Color.WHITE
	var mats := _style_materials()
	var st: SurfaceTool = null
	if not server_only:
		st = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_material(mats["stone"])
	var faces := PackedVector3Array()
	for w: Dictionary in data["walls"]:
		var pts: Array = w["pts"]
		var h: float = w["height"]
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			if a.distance_to(b) < 0.2:
				continue
			var side := (b - a).normalized().orthogonal() * 1.0
			var quad := PackedVector2Array([a - side, b - side, b + side, a + side])
			_extrude(st, faces, quad, 0.0, h, false)
	if faces.is_empty():
		return
	var body := StaticBody3D.new()
	body.set_meta("surface", 2)
	add_child(body)
	var shape := CollisionShape3D.new()
	var trimesh := ConcavePolygonShape3D.new()
	trimesh.set_faces(faces)
	# Solid from both sides: a wall or roof wound the other way must still stop people and rays.
	trimesh.backface_collision = true
	shape.shape = trimesh
	body.add_child(shape)
	if st:
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		add_child(mi)


## Streets as flat strips at their real widths, a few centimetres over the ground: paving for
## main and pedestrian streets, packed earth for lanes in the old styles.
## One side vector at an inner point of a street, shared by the pieces on both sides. The old
## rectangular pieces overlap at every bend; from the plane those coplanar triangles fight and
## leave a saw-tooth through Al-Hamra's roads. A capped miter closes the bend without an overlap.
static func street_join_side(pts: Array, at: int, half: float) -> Vector2:
	var p := Vector2(pts[at][0], pts[at][1])
	var before_v := p - Vector2(pts[at - 1][0], pts[at - 1][1])
	var after_v := Vector2(pts[at + 1][0], pts[at + 1][1]) - p
	if before_v.length_squared() < 0.0025:
		return after_v.normalized().orthogonal() * half
	if after_v.length_squared() < 0.0025:
		return before_v.normalized().orthogonal() * half
	var n0 := before_v.normalized().orthogonal()
	var n1 := after_v.normalized().orthogonal()
	var sum := n0 + n1
	if sum.length_squared() < 0.0001:
		return n1 * half
	var miter := sum.normalized()
	var projection := absf(miter.dot(n1))
	if projection < 0.1:
		return n1 * half
	return miter * minf(half / projection, half * 2.0)


static func street_quad(pts: Array, i: int, half: float, joined: bool) -> Array:
	var a := Vector2(pts[i][0], pts[i][1])
	var b := Vector2(pts[i + 1][0], pts[i + 1][1])
	var direction := (b - a).normalized()
	var side_a := direction.orthogonal() * half
	var side_b := side_a
	if joined and i > 0:
		side_a = street_join_side(pts, i, half)
	else:
		a -= direction * half * 0.5
	if joined and i + 1 < pts.size() - 1:
		side_b = street_join_side(pts, i + 1, half)
	else:
		b += direction * half * 0.5
	return [a - side_a, b - side_b, b + side_b, a + side_a]


func _streets() -> void:
	# Paving with sand in its joints and patches; roads with oil stains and a little sand.
	var paved_tint := Color(0.85, 0.8, 0.72)
	if String(data.get("style", "")) == "baghdadi":
		paved_tint = BaghdadiStyle.paving_tint(paved_tint)
	var pk := float(PAVING_BRIGHT.get(paving_set(), 1.0))
	paved_tint = Color(paved_tint.r * pk, paved_tint.g * pk, paved_tint.b * pk)
	var paved := MapKit.ground(paving_set(), 2.0 * PAVING_SCALE[paving_set()], "1k", paved_tint, 0.55, 0.35, Color(0.32, 0.29, 0.26), 1.0)
	# Real asphalt (Poly Haven aerial_asphalt_01, CC0: a 30 m scan shown at 8 m for its grain).
	var road := MapKit.ground("aerial_asphalt_01", 8.0, "2k", ROAD_TINT, 0.25, 0.3, Color(0.12, 0.11, 0.1))
	if String(data.get("style", "")) == "cairene":
		# (Old Cairo's worn stone lanes, Downtown's and Khartoum's dustier roads: styles/cairene.gd.)
		paved = CaireneStyle.paving(self, paved)
		road = CaireneStyle.road(self, road)
	if String(data.get("style", "")) == "hijazi":
		paved = HijaziStyle.paving()
	# (Riyadh's asphalt and sidewalks on Medium and up: env/riyadh/riyadh_look.gd.)
	if RiyadhLook.on(self, _gfx_level()):
		paved = RiyadhLook.paving(paved, _gfx_level())
		road = RiyadhLook.road(road, _gfx_level())
	var marks := StandardMaterial3D.new()
	marks.albedo_color = Color(0.86, 0.85, 0.8)
	marks.roughness = 0.6
	var tools := {}
	var joined := _gfx_level() >= 2
	for s: Dictionary in data["streets"]:
		# Main roads are asphalt in every city (Al Batha, Al Azhar Street); lanes and pedestrian
		# streets are paved in the old cities.
		var mat: Material = road if _asphalt(s) else paved
		var pts: Array = s["pts"]
		var half: float = float(s["width"]) * 0.5
		var y := 0.03 if mat == road else 0.025
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			if a.distance_to(b) < 0.05:
				continue
			var key := "%d_%d_%d" % [floori(a.x / STREET_CHUNK), floori(a.y / STREET_CHUNK), mat.get_instance_id()]
			var st: SurfaceTool = tools.get(key)
			if st == null:
				st = SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				st.set_material(mat)
				tools[key] = st
			# Low and Medium keep their established geometry. High and Ultra share one miter at the
			# pieces' common point, removing their coplanar overlap when seen from the plane.
			var q := street_quad(pts, i, half, joined)
			for k: int in [0, 2, 1, 0, 3, 2]:
				st.set_normal(Vector3.UP)
				st.add_vertex(Vector3(q[k].x, y, q[k].y))
			# A dashed white centre line on wide asphalt roads: 3 m dashes every 6 m.
			if mat == road and half * 2.0 >= 9.0:
				var mkey := key + "_m"
				var sm: SurfaceTool = tools.get(mkey)
				if sm == null:
					sm = SurfaceTool.new()
					sm.begin(Mesh.PRIMITIVE_TRIANGLES)
					sm.set_material(marks)
					tools[mkey] = sm
				var d := a.distance_to(b)
				var dir := (b - a) / d
				var w := dir.orthogonal() * 0.08
				var t := 1.0
				while t + 3.0 < d:
					var m0 := a + dir * t
					var m1 := a + dir * (t + 3.0)
					var mq := [m0 - w, m1 - w, m1 + w, m0 + w]
					for k: int in [0, 2, 1, 0, 3, 2]:
						sm.set_normal(Vector3.UP)
						sm.add_vertex(Vector3(mq[k].x, y + 0.006, mq[k].y))
					t += 6.0
	for key: String in tools:
		var mi := MeshInstance3D.new()
		mi.mesh = (tools[key] as SurfaceTool).commit()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


## Pavements along the asphalt streets (not motorways): a kerb CURB_H high and a paved walk up to
## SIDEWALK_W wide on each side, narrower where a building stands closer, none where another street
## crosses or a building stands at the kerb. Main streets' kerbs painted black and yellow by the metre,
## as in Riyadh and the Gulf; the others plain concrete. Walked on over a short ramp each side (no
## step in the movement): the owner, Nov 1, "develop the roads".
const SIDEWALK_W := 2.0
const CURB_H := 0.14
const CURB_RAMP := 0.3
const SIDEWALK_PIECE := 3.0
const CURB_TOP := 0.18
const CURB_GREY := Color(0.72, 0.71, 0.68)
const CURB_BLACK := Color(0.1, 0.1, 0.1)
const CURB_YELLOW := Color(0.86, 0.68, 0.12)
## The Maghreb's are painted black and white (Tripoli, Algiers).
const CURB_WHITE := Color(0.9, 0.9, 0.87)
var _curb_light := CURB_YELLOW
## Pieces of pavement laid (for the tests).
var sidewalk_pieces: Array = []
var _street_segs: Array = []
var _street_grid := {}


## Whether a street is asphalt (as _streets draws it), and whether it gets pavements.
func _asphalt(s: Dictionary) -> bool:
	var kind: String = s["kind"]
	var old := String(data.get("style", "")) in OLD_STYLES and not CaireneStyle.modern_streets(self)
	var main := kind.trim_suffix("_link") in ["motorway", "trunk", "primary", "secondary", "tertiary"]
	if DamasceneStyle.covered(self, s):
		return false
	var lane := kind in ["pedestrian", "footway", "steps", "living_street", "path"]
	return main or (not old and not lane)


## Every street's segments ([a, b, half width, street index]) in a grid of GRID-metre cells.
func _index_streets() -> void:
	if not _street_segs.is_empty():
		return
	var si := -1
	for s: Dictionary in data["streets"]:
		si += 1
		var pts: Array = s["pts"]
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			if a.distance_to(b) < 0.05:
				continue
			var k := _street_segs.size()
			var half := float(s["width"]) * 0.5
			_street_segs.append([a, b, half, si])
			var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2.ONE * half
			var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2.ONE * half
			for gx in range(floori(lo.x / GRID), floori(hi.x / GRID) + 1):
				for gy in range(floori(lo.y / GRID), floori(hi.y / GRID) + 1):
					var key := Vector2i(gx, gy)
					if not _street_grid.has(key):
						_street_grid[key] = []
					(_street_grid[key] as Array).append(k)


## Whether `p` is on a street's surface (past each end too, as _streets draws them), other than
## segment `skip`.
func _on_street(p: Vector2, skip := -1) -> bool:
	for k: int in _street_grid.get(Vector2i(floori(p.x / GRID), floori(p.y / GRID)), []):
		if k == skip:
			continue
		var e: Array = _street_segs[k]
		var a: Vector2 = e[0]
		var b: Vector2 = e[1]
		var half: float = e[2]
		var along := (b - a).normalized() * half * 0.5
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, a - along, b + along)) < half + 0.2:
			return true
	return false


func _sidewalks() -> void:
	_index_streets()
	_tint = Color.WHITE
	var paving: Material = null
	var kerb: StandardMaterial3D = null
	if not server_only:
		# (Downtown Cairo's and Khartoum's own: styles/cairene.gd.)
		paving = CaireneStyle.sidewalk(self) if String(data.get("style", "")) == "cairene" else null
		if paving == null:
			var walk_tint := Color(0.93, 0.9, 0.84)
			if String(data.get("style", "")) == "baghdadi":
				walk_tint = BaghdadiStyle.paving_tint(walk_tint)
			paving = MapKit.ground(paving_set(), 1.2 * PAVING_SCALE[paving_set()], "1k", walk_tint, 0.3, 0.2, Color(0.32, 0.29, 0.26), 1.0)
		kerb = StandardMaterial3D.new()
		kerb.vertex_color_use_as_albedo = true
		kerb.vertex_color_is_srgb = true
		kerb.roughness = 0.85
		# (Seen from either side: the kerb's faces are thin and turned by _quad_facing.)
		kerb.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Only where people can go (the fighting area, a little past its barriers): a 14 cm kerb is not
	# seen from further, and the whole of Olaya's came to 370 thousand triangles. In CHUNK squares,
	# each drawn only when in view.
	var area := Rect2(_play_centre - play_half(), play_half() * 2.0).grow(40.0)
	_curb_light = CURB_WHITE if String(data.get("style", "")) == "maghrebi" else CURB_YELLOW
	var chunks := {}
	var faces := PackedVector3Array()
	var none := PackedVector3Array()
	var k := -1
	for e: Array in _street_segs:
		k += 1
		var s: Dictionary = data["streets"][e[3]]
		var kind: String = s["kind"]
		# (Tripoli's corniche, a trunk road, walked along: its kerbs too, black and white.)
		var maghrebi_trunk := kind == "trunk" and String(data.get("style", "")) == "maghrebi"
		if not _asphalt(s) or kind.begins_with("motorway") or (kind.begins_with("trunk") and not maghrebi_trunk) or kind.ends_with("_link"):
			continue
		var painted := kind in ["primary", "secondary"] or maghrebi_trunk
		var a: Vector2 = e[0]
		var b: Vector2 = e[1]
		if not area.has_point((a + b) * 0.5):
			continue
		var top: SurfaceTool = null
		var curb: SurfaceTool = null
		if paving:
			var key := Vector2i(floori(a.x / FLAT_CHUNK), floori(a.y / FLAT_CHUNK))
			if not chunks.has(key):
				var pair := [SurfaceTool.new(), SurfaceTool.new()]
				(pair[0] as SurfaceTool).begin(Mesh.PRIMITIVE_TRIANGLES)
				(pair[0] as SurfaceTool).set_material(paving)
				(pair[1] as SurfaceTool).begin(Mesh.PRIMITIVE_TRIANGLES)
				(pair[1] as SurfaceTool).set_material(kerb)
				chunks[key] = pair
			top = chunks[key][0]
			curb = chunks[key][1]
		var half: float = e[2]
		var d := b.distance_to(a)
		var dir := (b - a) / d
		for side: float in [-1.0, 1.0]:
			var out := dir.orthogonal() * side
			var t := 0.0
			while t < d - 0.5:
				var t1 := minf(t + SIDEWALK_PIECE, d)
				var mid := a + dir * ((t + t1) * 0.5)
				# As wide as the room to the nearest building allows, down to a metre.
				var w := 0.0
				for try_w: float in [SIDEWALK_W, 1.5, 1.0]:
					var ok := true
					for f: float in [0.15, 0.5, 0.9]:
						var q := mid + out * (half + try_w * f)
						if _in_building(q) or _on_street(q, k):
							ok = false
							break
					for end_t: float in [t + 0.2, t1 - 0.2]:
						var q := a + dir * end_t + out * (half + try_w * 0.5)
						if _in_building(q) or _on_street(q, k):
							ok = false
					if ok:
						w = try_w
						break
				if w > 0.0:
					_sidewalk_piece(top, curb, faces, none, a + dir * t, a + dir * t1, out, half, w, painted, t)
				t = t1
	if faces.is_empty():
		return
	var body := StaticBody3D.new()
	body.set_meta("surface", 0)
	add_child(body)
	var shape := CollisionShape3D.new()
	var trimesh := ConcavePolygonShape3D.new()
	trimesh.set_faces(faces)
	trimesh.backface_collision = true
	shape.shape = trimesh
	body.add_child(shape)
	for key: Vector2i in chunks:
		for st: SurfaceTool in chunks[key]:
			var mi := MeshInstance3D.new()
			mi.mesh = st.commit()
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)


## Zebra crossings on the asphalt streets where three or more ways meet in the fighting area: white
## bars across each way just back from the junction (clear of the street crossing it), CROSSING_DEPTH
## deep, a bar every CROSSING_BAR * 2 across the road. Painted on, nothing to walk over.
const CROSSING_DEPTH := 3.0
const CROSSING_BAR := 0.5
## Crossings painted (for the tests): [centre, along the way].
var crossings: Array = []
const STOP_LINE := 0.4
const STOP_GAP := 1.0
var stop_lines := 0


func _crossings() -> void:
	_index_streets()
	stop_lines = 0
	var area := Rect2(_play_centre - play_half(), play_half() * 2.0).grow(40.0)
	# The ways out of each junction: every segment end, keyed by its point (to the decimetre).
	var ends := {}
	var k := -1
	for e: Array in _street_segs:
		k += 1
		var a: Vector2 = e[0]
		var b: Vector2 = e[1]
		for pair: Array in [[a, b], [b, a]]:
			var at: Vector2 = pair[0]
			var key := Vector2i(roundi(at.x * 10.0), roundi(at.y * 10.0))
			if not ends.has(key):
				ends[key] = []
			(ends[key] as Array).append([k, at, ((pair[1] as Vector2) - at).normalized(), (pair[1] as Vector2).distance_to(at)])
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.9, 0.9, 0.86)
	paint.roughness = 0.7
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(paint)
	for key: Vector2i in ends:
		var arms: Array = ends[key]
		if arms.size() < 3:
			continue
		var centre: Vector2 = arms[0][1]
		if not area.has_point(centre):
			continue
		# Back from the middle past the widest street crossing it.
		var widest := 0.0
		for arm: Array in arms:
			widest = maxf(widest, float(_street_segs[arm[0]][2]))
		for arm: Array in arms:
			var e: Array = _street_segs[arm[0]]
			var s: Dictionary = data["streets"][e[3]]
			if not _asphalt(s) or String(s["kind"]).begins_with("motorway") or String(s["kind"]).ends_with("_link"):
				continue
			var half: float = e[2]
			var dir: Vector2 = arm[2]
			var back := widest + 1.0
			if float(arm[3]) < back + CROSSING_DEPTH + 2.0:
				continue
			var mid := centre + dir * (back + CROSSING_DEPTH * 0.5)
			var across := dir.orthogonal()
			# (Not across a building standing on the street, as one does in Dubai's map.)
			if _in_building(mid) or _in_building(mid + across * (half - 0.5)) or _in_building(mid - across * (half - 0.5)):
				continue
			crossings.append([mid, dir])
			var x := -half + 0.4
			while x + CROSSING_BAR <= half - 0.4:
				var p0 := mid + across * x - dir * CROSSING_DEPTH * 0.5
				var p1 := mid + across * (x + CROSSING_BAR) - dir * CROSSING_DEPTH * 0.5
				var p2 := p1 + dir * CROSSING_DEPTH
				var p3 := p0 + dir * CROSSING_DEPTH
				var y := 0.04
				# (Wound as _streets' centre line, which faces up: through _quad_facing the bars
				# showed their backs and came out dark.)
				for q: Vector2 in [p0, p2, p3, p0, p1, p2]:
					st.set_normal(Vector3.UP)
					st.add_vertex(Vector3(q.x, y, q.y))
				x += CROSSING_BAR * 2.0
			# The stop line before it, across the lanes coming in (traffic keeps right: coming in,
			# along -dir, the right-hand side is +across), STOP_LINE wide, STOP_GAP before the bars.
			var s0 := mid + dir * (CROSSING_DEPTH * 0.5 + STOP_GAP)
			var q0 := s0 + across * 0.15
			var q1 := s0 + across * (half - 0.4)
			var q2 := q1 + dir * STOP_LINE
			var q3 := q0 + dir * STOP_LINE
			for q: Vector2 in [q0, q2, q3, q0, q1, q2]:
				st.set_normal(Vector3.UP)
				st.add_vertex(Vector3(q.x, 0.04, q.y))
			stop_lines += 1
	if crossings.is_empty() or server_only:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## On flat roofs (not the old Najdi and Hijazi mud houses): water tanks, as on nearly every roof from
## Riyadh to Cairo, white, black, blue or cream, on a low stand, and here and there a satellite dish.
## Tanks are cover on a roof (a box collision round each); dishes are drawn only. Near the fighting
## area only (ROOF_PROPS_REACH past it), clear of the parapet and of a roof stair's head.
const ROOF_PROPS_REACH := 120.0
const TANK_COLOURS := [Color(0.92, 0.92, 0.9), Color(0.16, 0.16, 0.17), Color(0.22, 0.4, 0.62), Color(0.86, 0.82, 0.72)]
const TANK_STAND := 0.3
## Tanks set on roofs (for the tests): [centre on the roof (Vector3), radius, height].
var roof_tanks: Array = []


## Old Maghrebi towns: arches thrown across the narrow lanes from house to house, bracing the
## walls against each other (the lanes were bare gaps between white boxes). One wherever two
## houses of two floors or more face each other ARCH_GAP metres apart, no nearer than ARCH_APART
## to the next. Drawn only: it springs above a jumping head (ARCH_SPRING) and nothing stands on it.
const ARCH_GAP := Vector2(1.4, 4.6)
const ARCH_APART := 9.0
const ARCH_SPRING := 2.5
const ARCH_RISE := 0.7
const ARCH_TOP := 3.9
const ARCH_THICK := 0.55
const ARCH_REACH := 90.0
var alley_arches: Array = []
## ... and which way each one's lane runs.
var alley_arch_dirs: Array = []


func _alley_arches() -> void:
	alley_arches.clear()
	alley_arch_dirs.clear()
	_tint = Color.WHITE
	var area := Rect2(_play_centre - play_half(), play_half() * 2.0).grow(ARCH_REACH)
	# (Where they are is worked out on a server too, for the checks; drawn on clients only.)
	var st: SurfaceTool = null
	if not server_only:
		st = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_material(_style_materials()["wall"])
	var none := PackedVector3Array()
	for b: Dictionary in data["buildings"]:
		if String(b["kind"]) != "house" and String(b["kind"]) != "building" and String(b["kind"]) != "shop":
			continue
		if float(b["height"]) < ARCH_TOP + 0.6:
			continue
		var poly := _poly(b["poly"])
		if poly.size() < 3 or not area.has_point(poly[0]):
			continue
		for i in poly.size():
			var a := poly[i]
			var c := poly[(i + 1) % poly.size()]
			var length := a.distance_to(c)
			if length < 2.5:
				continue
			var dir := (c - a) / length
			var out := Vector2(dir.y, -dir.x)
			var m := a.lerp(c, 0.35 + float(hash(Vector2i(roundi(a.x * 7.0), roundi(a.y * 7.0))) % 30) / 100.0)
			if Geometry2D.is_point_in_polygon(m + out * 0.3, poly):
				out = -out
			if _in_building(m + out * 0.6):
				continue
			var gap := 0.0
			var reach := ARCH_GAP.x
			while reach <= ARCH_GAP.y:
				if _in_building(m + out * reach):
					gap = reach
					break
				reach += 0.15
			if gap == 0.0:
				continue
			# Both ends of its thickness on both walls, and the other house tall enough.
			var ok := true
			for side: float in [-1.0, 1.0]:
				var e := m + dir * side * ARCH_THICK * 0.5
				if _in_building(e + out * (gap - 0.4)) or not _in_building(e + out * (gap + 0.25)) or not Geometry2D.is_point_in_polygon(e - out * 0.25, poly):
					ok = false
			if not ok or _height_at(m + out * (gap + 0.25)) < ARCH_TOP + 0.6:
				continue
			var mid := m + out * gap * 0.5
			# (Nor where a third footprint reaches into the lane: one in Tripoli's medina stood inside it.)
			if _in_building(mid):
				continue
			var far := true
			for other: Vector2 in alley_arches:
				if other.distance_to(mid) < ARCH_APART:
					far = false
					break
			if not far:
				continue
			alley_arches.append(mid)
			alley_arch_dirs.append(dir)
			_arch(st, none, m - out * 0.06, m + out * (gap + 0.06), dir)
	if alley_arches.is_empty() or st == null:
		return
	var mi := MeshInstance3D.new()
	# (No visibility range: it is taken from the middle of the mesh, which is the whole town's
	# arches in one, so they were hidden everywhere but by the middle. 25 thousand triangles.)
	mi.mesh = st.commit()
	add_child(mi)


## The height of the building standing at `p` (0: none).
func _height_at(p: Vector2) -> float:
	for e: Array in _near(p):
		if Geometry2D.is_point_in_polygon(p, e[1]):
			return float((e[2] as Dictionary)["height"])
	return 0.0


## How high another building stands against a wall at its point `p`, `out` its outward side (0: open):
## a window, a bay or a beam end is not drawn where it would be inside it.
func beside_height(p: Vector2, out: Vector2) -> float:
	return _height_at(p + out * 0.6)


## One arch from wall to wall (`from`, `to` on the ground plan), `along` the lane: a flat-topped
## slab with a round underside, a little wider at the top course.
func _arch(st: SurfaceTool, faces: PackedVector3Array, from: Vector2, to: Vector2, along: Vector2) -> void:
	var half := along * ARCH_THICK * 0.5
	var steps := 10
	var up := Vector3.UP
	var a3 := Vector3(along.x, 0.0, along.y)
	for k in steps:
		var t0 := float(k) / steps
		var t1 := float(k + 1) / steps
		var p0 := from.lerp(to, t0)
		var p1 := from.lerp(to, t1)
		var y0 := ARCH_SPRING + ARCH_RISE * sqrt(maxf(1.0 - pow(2.0 * t0 - 1.0, 2.0), 0.0))
		var y1 := ARCH_SPRING + ARCH_RISE * sqrt(maxf(1.0 - pow(2.0 * t1 - 1.0, 2.0), 0.0))
		for sgn: float in [-1.0, 1.0]:
			var h2 := half * sgn
			_quad_facing(st, faces, Vector3(p0.x + h2.x, y0, p0.y + h2.y), Vector3(p1.x + h2.x, y1, p1.y + h2.y),
				Vector3(p1.x + h2.x, ARCH_TOP, p1.y + h2.y), Vector3(p0.x + h2.x, ARCH_TOP, p0.y + h2.y), a3 * sgn)
		_quad_facing(st, faces, Vector3(p0.x - half.x, y0, p0.y - half.y), Vector3(p1.x - half.x, y1, p1.y - half.y),
			Vector3(p1.x + half.x, y1, p1.y + half.y), Vector3(p0.x + half.x, y0, p0.y + half.y), -up, Color(0.86, 0.86, 0.86))
	_quad_facing(st, faces, Vector3(from.x - half.x, ARCH_TOP, from.y - half.y), Vector3(to.x - half.x, ARCH_TOP, to.y - half.y),
		Vector3(to.x + half.x, ARCH_TOP, to.y + half.y), Vector3(from.x + half.x, ARCH_TOP, from.y + half.y), up)


## How far off the roof props (tanks, stair rooms, dishes) are drawn by graphics level, from their
## CHUNK cell's centre-ish (the range is to the mesh's box); their shadows from medium up.
const ROOF_PROPS_FAR := [260.0, 360.0, 480.0, 600.0]
func _roof_props() -> void:
	roof_tanks.clear()
	stair_rooms.clear()
	var style := String(data.get("style", ""))
	if style in ["najdi", "hijazi"]:
		return
	_tint = Color.WHITE
	var area := Rect2(_play_centre - play_half(), play_half() * 2.0).grow(ROOF_PROPS_REACH)
	# One mesh per CHUNK cell (was one for the whole city, with shadows: drawn whole in every
	# shadow cascade wherever one stood); each drawn to ROOF_PROPS_FAR by graphics level.
	var tools := {}
	# (Drawn as the plain vertex-coloured StandardMaterial3D they were, roughness 0.6, both sides;
	# brought down with the building they stand on when the shelling drops it: roof_props.gdshader.)
	var m: ShaderMaterial = null
	if not server_only:
		m = ShaderMaterial.new()
		m.shader = HijaziStyle.ROOF_PROPS_SHADER
		m.set_shader_parameter("roughness", 0.6)
	# Kept clear: a roof stair's head, and the places and ways the bots use on roofs.
	var heads: Array = []
	for rs: Dictionary in roof_stairs:
		heads.append((rs["start"] as Vector2) + (rs["dir"] as Vector2) * float(rs["run"]))
	for hs: Dictionary in house_spots:
		if not hs.get("roof", false):
			continue
		for q: Vector3 in [hs["to"]] + Array(hs["via"]):
			if q.y > 1.0:
				heads.append(Vector2(q.x, q.z))
	var faces := PackedVector3Array()
	# (Each building's share of the props' collision, [its number, from, to]: what stands on its roof
	# goes with it when the shelling brings it down, add_carried.)
	var shares: Array = []
	for b: Dictionary in data["buildings"]:
		if not shares.is_empty() and int(shares[shares.size() - 1][2]) < 0:
			shares[shares.size() - 1][2] = faces.size()
		if String(b["kind"]) not in ["house", "commercial"] or b.get("tiled", false):
			continue
		var h: float = b["height"]
		if h < 4.0:
			continue
		var poly := _poly(b["poly"])
		if poly.size() < 3:
			continue
		var c := Vector2.ZERO
		for q in poly:
			c += q
		c /= poly.size()
		if not area.has_point(c):
			continue
		# (Not on a footprint another one covers: the maps have a few buildings twice, a little
		# apart, the other's roof over this one's.)
		if _under_another(c, b):
			continue
		var foot := absf(_area(poly))
		var hh := posmod(hash(Vector2i(roundi(c.x * 7.0), roundi(c.y * 7.0))), 100000)
		var st: SurfaceTool = null
		if m:
			var cell := Vector2i(floori(c.x / CHUNK), floori(c.y / CHUNK))
			if not tools.has(cell):
				var t := SurfaceTool.new()
				t.begin(Mesh.PRIMITIVE_TRIANGLES)
				t.set_material(m)
				t.set_custom_format(0, SurfaceTool.CUSTOM_R_FLOAT)
				tools[cell] = [t, 0]
			st = tools[cell][0]
			st.set_custom(0, Color(float(fall_of(b) + 1), 0.0, 0.0, 0.0))
		shares.append([fall_of(b), faces.size(), -1])
		# A quarter of the roofs have none; bigger roofs more (up to four).
		if foot < 30.0:
			continue
		var want := clampi(int(foot / 140.0) + 1, 1, 4)
		var placed: Array[Vector2] = []
		var reach := sqrt(foot) * 0.45
		# Blocks of three floors or more: the stair's room on the roof, by the longest wall.
		if int(b["levels"]) >= 3 and foot >= 60.0:
			var room := _stair_room_spot(poly, heads, b)
			if not room.is_empty():
				_stair_room(st, faces, room[0], room[1], h)
				placed.append(room[0])
				placed.append(room[0] + (room[1] as Vector2) * 1.2)
				placed.append(room[0] - (room[1] as Vector2) * 1.2)
				# (And in front of its door.)
				var al: Vector2 = room[1]
				placed.append((room[0] as Vector2) + Vector2(-al.y, al.x) * (STAIR_ROOM.z * 0.5 + 0.9))
		# (A quarter of the roofs have no tank.)
		var tanks_here := 0 if hh % 4 == 0 else want
		var start := placed.size()
		for k in tanks_here * 6:
			if placed.size() - start >= tanks_here:
				break
			var ang := float(posmod(hh * 7 + k * 131, 360)) * PI / 180.0
			var rad := reach * float(posmod(hh / 7 + k * 53, 100)) / 100.0
			var at := c + Vector2.from_angle(ang) * rad
			# (Not where another building's footprint overlaps this roof: under its upper floors.)
			if not _well_inside(at, poly, 1.4) or _under_another(at, b) or GulfStyle.in_court(b, at, 1.0):
				continue
			var clear := true
			for p0 in placed:
				if p0.distance_to(at) < 2.0:
					clear = false
			for hd: Vector2 in heads:
				if hd.distance_to(at) < 3.0:
					clear = false
			if not clear:
				continue
			placed.append(at)
			var u := float(posmod(hh + k * 17, 100)) / 100.0
			var r := 0.5 + 0.3 * u
			var tall := 1.0 + 0.5 * u
			_water_tank(st, faces, at, h, r, tall, TANK_COLOURS[posmod(hh / 3 + k, TANK_COLOURS.size())])
		if st and posmod(hh / 11, 3) == 0:
			var dish_at := c + Vector2.from_angle(float(posmod(hh, 360)) * PI / 180.0) * reach * 0.6
			if _well_inside(dish_at, poly, 1.0) and not GulfStyle.in_court(b, dish_at, 1.0):
				_dish(st, dish_at, h)
	if not shares.is_empty() and int(shares[shares.size() - 1][2]) < 0:
		shares[shares.size() - 1][2] = faces.size()
	if not faces.is_empty():
		var body := StaticBody3D.new()
		body.set_meta("surface", 1)
		add_child(body)
		var shape := CollisionShape3D.new()
		var trimesh := ConcavePolygonShape3D.new()
		trimesh.set_faces(faces)
		trimesh.backface_collision = true
		shape.shape = trimesh
		body.add_child(shape)
		add_carried(shape, faces, shares)
	if tools.is_empty() or (roof_tanks.is_empty() and stair_rooms.is_empty()):
		return
	var settings: Node = get_tree().root.get_node_or_null("Settings") if is_inside_tree() else null
	var level := clampi(int(settings.graphics) if settings else 1, 0, 3)
	for cell: Vector2i in tools:
		var mesh: ArrayMesh = (tools[cell][0] as SurfaceTool).commit(null, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
		if mesh.get_surface_count() == 0:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.name = "RoofProps_%d_%d" % [cell.x, cell.y]
		mi.visibility_range_end = GulfStyle.ROOF_PROPS_FAR[level] if String(data.get("style", "")) == "gulf" else ROOF_PROPS_FAR[level]
		mi.visibility_range_end_margin = 10.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		if level == 0:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


## The stair's room on a roof: STAIR_ROOM (along, across, high), its long side by the roof's longest
## wall, a door facing into the roof. [centre, along] or [] when it does not fit clear of the parapet
## and of `keep_clear`.
const STAIR_ROOM := Vector3(3.2, 2.6, 2.5)
## Rooms set on roofs (for the tests): [centre on the roof (Vector3), along (Vector2)].
var stair_rooms: Array = []
func _stair_room_spot(poly: PackedVector2Array, keep_clear: Array, own: Dictionary) -> Array:
	var n := poly.size()
	var longest := 0
	var longest_len := 0.0
	for i in n:
		var len_i := poly[i].distance_to(poly[(i + 1) % n])
		if len_i > longest_len:
			longest_len = len_i
			longest = i
	if longest_len < STAIR_ROOM.x + 1.5:
		return []
	var a := poly[longest]
	var along := (poly[(longest + 1) % n] - a) / longest_len
	var inward := Vector2(-along.y, along.x)
	if not Geometry2D.is_point_in_polygon(a + along * longest_len * 0.5 + inward * 1.0, poly):
		# (From the far end, so `inward` stays (-along.y, along.x), as _stair_room and the tests
		# take it: turned alone, the door faced the wall.)
		a = poly[(longest + 1) % n]
		along = -along
		inward = -inward
	for f: float in [0.3, 0.7, 0.5]:
		var c := a + along * longest_len * f + inward * (STAIR_ROOM.z * 0.5 + 0.9)
		var ok := true
		for corner: Vector2 in [c + along * STAIR_ROOM.x * 0.5 + inward * STAIR_ROOM.z * 0.5, c - along * STAIR_ROOM.x * 0.5 + inward * STAIR_ROOM.z * 0.5,
				c + along * STAIR_ROOM.x * 0.5 - inward * STAIR_ROOM.z * 0.5, c - along * STAIR_ROOM.x * 0.5 - inward * STAIR_ROOM.z * 0.5]:
			if not _well_inside(corner, poly, 0.6) or _under_another(corner, own):
				ok = false
		for q: Vector2 in keep_clear:
			if q.distance_to(c) < 3.5:
				ok = false
		# Room to stand at its door, on this roof.
		var door := c + inward * (STAIR_ROOM.z * 0.5 + 0.6)
		if not _well_inside(door, poly, 0.6) or _under_another(door, own):
			ok = false
		if ok and not _under_another(c, own):
			return [c, along]
	return []


## The stair's room: plastered walls, a flat roof slab, a metal door on the side facing into the roof
## (away from the wall it stands by); a box into `faces`.
func _stair_room(st: SurfaceTool, faces: PackedVector3Array, c: Vector2, along: Vector2, y: float) -> void:
	stair_rooms.append([Vector3(c.x, y, c.y), along])
	var inward := Vector2(-along.y, along.x)
	var hx := STAIR_ROOM.x * 0.5
	var hz := STAIR_ROOM.z * 0.5
	var top := y + STAIR_ROOM.y
	var q := [c - along * hx - inward * hz, c + along * hx - inward * hz, c + along * hx + inward * hz, c - along * hx + inward * hz]
	for i in 4:
		var a2: Vector2 = q[i]
		var b2: Vector2 = q[(i + 1) % 4]
		faces.append_array(PackedVector3Array([Vector3(a2.x, y, a2.y), Vector3(b2.x, y, b2.y), Vector3(b2.x, top, b2.y), Vector3(a2.x, y, a2.y), Vector3(b2.x, top, b2.y), Vector3(a2.x, top, a2.y)]))
	faces.append_array(PackedVector3Array([Vector3(q[0].x, top, q[0].y), Vector3(q[1].x, top, q[1].y), Vector3(q[2].x, top, q[2].y),
		Vector3(q[0].x, top, q[0].y), Vector3(q[2].x, top, q[2].y), Vector3(q[3].x, top, q[3].y)]))
	if st == null:
		return
	var wall := _building_tint(c) * Color(0.86, 0.82, 0.74)
	wall.a = 1.0
	var mid_y := y + STAIR_ROOM.y * 0.5
	var c3 := Vector3(c.x, mid_y, c.y)
	var al3 := Vector3(along.x, 0.0, along.y)
	var in3 := Vector3(inward.x, 0.0, inward.y)
	_face(st, c3 + in3 * hz, in3, Vector3.UP, hx, STAIR_ROOM.y * 0.5, wall)
	_face(st, c3 - in3 * hz, -in3, Vector3.UP, hx, STAIR_ROOM.y * 0.5, wall.darkened(0.08))
	_face(st, c3 + al3 * hx, al3, Vector3.UP, hz, STAIR_ROOM.y * 0.5, wall.darkened(0.04))
	_face(st, c3 - al3 * hx, -al3, Vector3.UP, hz, STAIR_ROOM.y * 0.5, wall.darkened(0.04))
	# The slab, a little wider than the walls.
	_face(st, Vector3(c.x, top + 0.12, c.y), Vector3.UP, al3, hz + 0.12, hx + 0.12, wall.lightened(0.05))
	for side: Array in [[in3, hz + 0.12, hx + 0.12], [-in3, hz + 0.12, hx + 0.12], [al3, hx + 0.12, hz + 0.12], [-al3, hx + 0.12, hz + 0.12]]:
		var nrm: Vector3 = side[0]
		_face(st, Vector3(c.x, top + 0.06, c.y) + nrm * float(side[1]), nrm, Vector3.UP, float(side[2]), 0.06, wall.darkened(0.12))
	# The door, into the roof.
	_face(st, Vector3(c.x, y + 1.05, c.y) + in3 * (hz + 0.02), in3, Vector3.UP, 0.48, 1.05, Color(0.24, 0.27, 0.28))


## Whether a building other than `own` (its record in the data, told apart by identity: some are
## mapped twice, corner for corner, the other's roof a little over this one's) holds `p`.
func _under_another(p: Vector2, own: Dictionary) -> bool:
	for e: Array in _near(p):
		if is_same(e[2], own):
			continue
		if (e[0] as Rect2).grow(0.5).has_point(p) and Geometry2D.is_point_in_polygon(p, e[1]):
			return true
	return false


## Whether `p` is inside `poly`, at least `margin` from every wall.
func _well_inside(p: Vector2, poly: PackedVector2Array, margin: float) -> bool:
	if not Geometry2D.is_point_in_polygon(p, poly):
		return false
	for i in poly.size():
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % poly.size()])) < margin:
			return false
	return true


## A cylinder tank of radius `r` and height `tall` on a dark stand TANK_STAND high, on a roof at `y`;
## a box round it into `faces`.
func _water_tank(st: SurfaceTool, faces: PackedVector3Array, at: Vector2, y: float, r: float, tall: float, col: Color) -> void:
	roof_tanks.append([Vector3(at.x, y, at.y), r, TANK_STAND + tall])
	var top := y + TANK_STAND + tall
	# The collision: a box as wide as the tank, up to its top.
	var q := [at + Vector2(-r, -r), at + Vector2(r, -r), at + Vector2(r, r), at + Vector2(-r, r)]
	for i in 4:
		var a2: Vector2 = q[i]
		var b2: Vector2 = q[(i + 1) % 4]
		var w := PackedVector3Array([Vector3(a2.x, y, a2.y), Vector3(b2.x, y, b2.y), Vector3(b2.x, top, b2.y), Vector3(a2.x, y, a2.y), Vector3(b2.x, top, b2.y), Vector3(a2.x, top, a2.y)])
		faces.append_array(w)
	faces.append_array(PackedVector3Array([Vector3(q[0].x, top, q[0].y), Vector3(q[1].x, top, q[1].y), Vector3(q[2].x, top, q[2].y),
		Vector3(q[0].x, top, q[0].y), Vector3(q[2].x, top, q[2].y), Vector3(q[3].x, top, q[3].y)]))
	if st == null:
		return
	var stand := Color(0.3, 0.3, 0.31)
	var segs := 12
	for j in segs:
		var b0 := TAU * j / segs
		var b1 := TAU * (j + 1) / segs
		for band: Array in [[y, y + TANK_STAND, r * 0.85, stand], [y + TANK_STAND, top, r, col]]:
			var p0 := Vector3(at.x + cos(b1) * band[2], band[0], at.y + sin(b1) * band[2])
			var p1 := Vector3(at.x + cos(b0) * band[2], band[0], at.y + sin(b0) * band[2])
			var p2 := Vector3(at.x + cos(b0) * band[2], band[1], at.y + sin(b0) * band[2])
			var p3 := Vector3(at.x + cos(b1) * band[2], band[1], at.y + sin(b1) * band[2])
			_quad(st, PackedVector3Array(), p0, p1, p2, p3, band[3])
		var ctr := Vector3(at.x, top, at.y)
		_tri(st, ctr, Vector3(at.x + cos(b1) * r, top, at.y + sin(b1) * r), Vector3(at.x + cos(b0) * r, top, at.y + sin(b0) * r), col.darkened(0.08))
	# The lid.
	_face(st, Vector3(at.x, top + 0.04, at.y), Vector3.UP, Vector3.FORWARD, r * 0.35, r * 0.35, col.darkened(0.25))


## A satellite dish on a short pole on a roof at `y`, turned up to the south (the Arabsat and Nilesat
## satellites over the Arab world are to the south).
func _dish(st: SurfaceTool, at: Vector2, y: float) -> void:
	var pole := Color(0.45, 0.45, 0.46)
	_face(st, Vector3(at.x, y + 0.45, at.y), Vector3.RIGHT, Vector3.UP, 0.03, 0.45, pole)
	_face(st, Vector3(at.x, y + 0.45, at.y), Vector3.FORWARD, Vector3.UP, 0.03, 0.45, pole)
	var n := Vector3(0.0, 0.7, 0.71).normalized()
	var c := Vector3(at.x, y + 1.0, at.y)
	var u := n.cross(Vector3.RIGHT).normalized()
	var v := n.cross(u).normalized()
	var segs := 12
	for j in segs:
		var a0 := TAU * j / segs
		var a1 := TAU * (j + 1) / segs
		var p := c + (u * cos(a0) + v * sin(a0)) * 0.45
		var q := c + (u * cos(a1) + v * sin(a1)) * 0.45
		_tri(st, c - n * 0.08, p, q, Color(0.88, 0.88, 0.86))


## Road lines on the asphalt streets in the fighting area (painted on, drawn only): a solid white
## edge line EDGE_IN inside each kerb on streets LINED_WIDE or wider, and on streets LANES_WIDE or
## wider dashed lane lines halfway out from the middle (the centre's dashes are _streets'). In
## LINE_PIECE lengths, left out where another street crosses.
const EDGE_IN := 0.35
const LINE_W := 0.12
const LINED_WIDE := 7.0
const LANES_WIDE := 14.0
const LINE_PIECE := 2.0
## Pieces of line painted (for the tests).
var lane_pieces := 0


func _lane_lines() -> void:
	_index_streets()
	lane_pieces = 0
	var area := Rect2(_play_centre - play_half(), play_half() * 2.0).grow(40.0)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.88, 0.88, 0.84)
	paint.roughness = 0.7
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(paint)
	var k := -1
	for e: Array in _street_segs:
		k += 1
		var s: Dictionary = data["streets"][e[3]]
		var half: float = e[2]
		if not _asphalt(s) or half * 2.0 < LINED_WIDE or String(s["kind"]).ends_with("_link"):
			continue
		var a: Vector2 = e[0]
		var b: Vector2 = e[1]
		if not area.has_point((a + b) * 0.5):
			continue
		var d := a.distance_to(b)
		var dir := (b - a) / d
		var across := dir.orthogonal()
		var offsets: Array = [[half - EDGE_IN, false], [-(half - EDGE_IN), false]]
		if half * 2.0 >= LANES_WIDE:
			offsets.append([half * 0.5, true])
			offsets.append([-half * 0.5, true])
		for o: Array in offsets:
			var off: float = o[0]
			var dashed: bool = o[1]
			var t := 0.5
			while t < d - 0.5:
				var t1 := minf(t + (3.0 if dashed else LINE_PIECE), d - 0.5)
				var mid := a + dir * ((t + t1) * 0.5) + across * off
				if not _on_street(mid, k) and not _in_building(mid):
					var p0 := a + dir * t + across * (off - LINE_W * 0.5)
					var p1 := p0 + across * LINE_W
					var p3 := a + dir * t1 + across * (off - LINE_W * 0.5)
					var p2 := p3 + across * LINE_W
					# (Wound as the zebra crossing's bars, which face up.)
					for q: Vector2 in [p0, p2, p3, p0, p1, p2]:
						st.set_normal(Vector3.UP)
						st.add_vertex(Vector3(q.x, 0.038, q.y))
					lane_pieces += 1
				t = t1 + (3.0 if dashed else 0.0)
	if lane_pieces == 0:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## A quad turned to face `want`. (_quad's triangles show their front where (p1 - p0) x (p3 - p0)
## points: the zebra crossing's bars, turned the other way, came out dark.)
## (On Nov 16 the parapets' coping and the lanes' arches were turned to ask for the side away from
## the one they are seen from, the arches having shown on the phone only after that. Their mesh had
## also been hidden by its visibility range then, fixed in the same step, and the doors' frames
## asking for their own side were seen right: measured against Godot's own meshes on Nov 22
## (tools/normals_probe.gd), the face is seen from `want`. Both ask for their own side again.)
func _quad_facing(st: SurfaceTool, faces: PackedVector3Array, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, want: Vector3, col := Color.WHITE) -> void:
	if quad_seen(p0, p1, p2, p3).dot(want) < 0.0:
		_quad(st, faces, p0, p3, p2, p1, col)
	else:
		_quad(st, faces, p0, p1, p2, p3, col)


## One piece of pavement from `a` to `b` along a street, on the side `out` points to.
func _sidewalk_piece(top: SurfaceTool, curb: SurfaceTool, faces: PackedVector3Array, none: PackedVector3Array, a: Vector2, b: Vector2, out: Vector2, half: float, w: float, painted: bool, t0: float) -> void:
	sidewalk_pieces.append([a, b, out, half, w])
	var y0 := 0.03
	var v := func(p: Vector2, y: float) -> Vector3: return Vector3(p.x, y, p.y)
	var i0 := a + out * half
	var i1 := b + out * half
	var o0 := a + out * (half + w)
	var o1 := b + out * (half + w)
	# What is walked on: a ramp up from the road, the top, a ramp down beyond.
	var r0 := a + out * (half - CURB_RAMP)
	var r1 := b + out * (half - CURB_RAMP)
	var q0 := a + out * (half + w + CURB_RAMP)
	var q1 := b + out * (half + w + CURB_RAMP)
	var up3 := Vector3.UP
	_quad_facing(null, faces, v.call(r0, 0.0), v.call(r1, 0.0), v.call(i1, CURB_H), v.call(i0, CURB_H), up3)
	_quad_facing(null, faces, v.call(i0, CURB_H), v.call(i1, CURB_H), v.call(o1, CURB_H), v.call(o0, CURB_H), up3)
	_quad_facing(null, faces, v.call(o0, CURB_H), v.call(o1, CURB_H), v.call(q1, 0.0), v.call(q0, 0.0), up3)
	if top == null:
		return
	# Seen: the paving, the kerb's face to the road and its top (painted by the metre on main
	# streets), and the pavement's outer edge.
	var c0 := a + out * (half + CURB_TOP)
	var c1 := b + out * (half + CURB_TOP)
	_quad_facing(top, none, v.call(c0, CURB_H), v.call(c1, CURB_H), v.call(o1, CURB_H), v.call(o0, CURB_H), up3)
	var road3 := Vector3(-out.x, 0.0, -out.y)
	var run := a.distance_to(b)
	var dir := (b - a) / maxf(run, 0.001)
	var m := 0.0
	while m < run - 0.01:
		var m1 := minf(m + 1.0, run)
		var col := CURB_GREY
		if painted:
			col = _curb_light if int(floor(t0 + m + 0.001)) % 2 == 0 else CURB_BLACK
		var e0 := i0 + dir * m
		var e1 := i0 + dir * m1
		var f0 := c0 + dir * m
		var f1 := c0 + dir * m1
		_quad_facing(curb, none, v.call(e0, y0), v.call(e1, y0), v.call(e1, CURB_H), v.call(e0, CURB_H), road3, col)
		_quad_facing(curb, none, v.call(e0, CURB_H), v.call(e1, CURB_H), v.call(f1, CURB_H), v.call(f0, CURB_H), up3, col)
		m = m1
	_quad_facing(curb, none, v.call(o0, y0), v.call(o1, y0), v.call(o1, CURB_H), v.call(o0, CURB_H), Vector3(out.x, 0.0, out.y), CURB_GREY)


func _water() -> void:
	# (The city's own water shader: depth by the distance to the bank, scenes/world/city_water.gdshader.)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://scenes/world/city_water.gdshader")
	mat.set_shader_parameter("ripples", FX.water_material().get_shader_parameter("ripples"))
	if String(data.get("style", "")) == "baghdadi":
		BaghdadiStyle.tigris(mat)
	# (The Mediterranean's blue: styles/maghrebi.gd.)
	elif String(data.get("style", "")) == "maghrebi":
		MaghrebiStyle.sea(mat)
	# Open water (no street over it) is lifted with distance so it shows from afar on a phone too
	# (water.gdshader's `lift`); water a bridge crosses stays flat under the bridge's road.
	var open_mat: Material = mat.duplicate()
	(open_mat as ShaderMaterial).set_shader_parameter("lift", 0.0015)
	# On a phone the rippling water's shader drew nothing at all (the owner's phone, Nov 16: no sea
	# in Tripoli, no river in Baghdad, and no error in its log): a plain still water there, a hand
	# above the ground.
	var plain := OS.has_feature("mobile")
	if plain:
		var still := StandardMaterial3D.new()
		still.albedo_color = Color(0.1, 0.27, 0.33)
		still.roughness = 0.3
		still.metallic_specular = 0.4
		still.emission_enabled = true
		still.emission = Color(0.05, 0.16, 0.2)
		still.cull_mode = BaseMaterial3D.CULL_DISABLED
		if String(data.get("style", "")) == "baghdadi":
			BaghdadiStyle.tigris(still)
		elif String(data.get("style", "")) == "maghrebi":
			MaghrebiStyle.sea(still)
		open_mat = still
	# Each sea's sides along the district's edge: [a, b, surface height, material] (_sea_gaps).
	var sea_runs: Array = []
	for w: Dictionary in data["water"]:
		var poly := _water_ring(w)
		if poly.size() < 3:
			continue
		# (One way round only: a shape drawn the other way faced down and was not seen at all,
		# Tripoli's lake by the castle.)
		if Geometry2D.is_polygon_clockwise(poly):
			poly.reverse()
		# (A bridge is a street with several of its points over the water; one point of a
		# footpath on a quay is not.)
		var over := 0
		for s: Dictionary in data["streets"]:
			for q: Array in s["pts"]:
				if Geometry2D.is_point_in_polygon(Vector2(float(q[0]), float(q[1])), poly):
					over += 1
		var bridged := over >= 3
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var body_mat: Material = open_mat if plain or not bridged else mat
		if not plain:
			# Its own copy with this water's depth map.
			body_mat = body_mat.duplicate()
			_shore_cpu = _shore_depth(body_mat as ShaderMaterial, poly, bridged)
		st.set_material(body_mat)
		var water_y := 0.1 if plain else WATER_BASE_Y
		# Open water (not on a phone): the deep part is raised to WATER_DEEP_Y so a swimmer
		# lying on the bed (eye 0.42 m up) has the surface at his chest; the polygon is drawn once
		# per level and the shader keeps each level only where the distance to the bank puts it
		# (city_water.gdshader `rise`), a ramp of steps from the bank. One surface, one draw call.
		var raised := not plain
		var tris := Geometry2D.triangulate_polygon(poly)
		var verts := PackedVector2Array()
		for idx: int in tris:
			verts.append(poly[idx])
		if raised:
			_raised_water.append([_ring_box(poly), poly, _bridge_segments(poly) if bridged else []])
			var bm := body_mat as ShaderMaterial
			bm.set_shader_parameter("base_y", WATER_BASE_Y)
			bm.set_shader_parameter("rise", WATER_RISE)
			bm.set_shader_parameter("ramp", WATER_RAMP)
			# Fine triangles near the bank, where the surface climbs (the shader sets each vertex's
			# height from the depth map); large ones in deep water, where it is flat.
			verts = _tessellate_shore(verts, _shore_cpu)
		for k in range(0, verts.size(), 3):
			# (In the outline's own order, seen from above as the roofs are: the other way round
			# it was seen only from below, and the rippling shader, drawing one side, showed no
			# water from above at all: the phone's missing sea of Nov 16, put down then to the
			# shader. Measured: tools/normals_probe.gd.)
			for j in 3:
				st.set_normal(Vector3.UP)
				st.set_color(Color.WHITE)
				st.add_vertex(Vector3(verts[k + j].x, water_y + (WATER_RISE if raised else 0.0), verts[k + j].y))
		# The sea goes on past the district's edge to the horizon (it ended at the box: a blue
		# corner in a desert, from the air or from a roof). Each side of its shape that lies along
		# the edge is carried SEA_OUT metres out, rising a little so the desert drawn round the
		# district does not show through it far off.
		if w.get("sea", false):
			for i in poly.size():
				var a := poly[i]
				var b := poly[(i + 1) % poly.size()]
				if not (_on_edge(a) and _on_edge(b)):
					continue
				sea_runs.append([a, b, water_y + (WATER_RISE if raised else 0.0), body_mat])
				var ao := a + _edge_out(a) * SEA_OUT
				var bo := b + _edge_out(b) * SEA_OUT
				# (Each of the two triangles once, wound to be seen from above: they were drawn both
				# ways round, the lower one wasted.)
				var top_y := water_y + (WATER_RISE if raised else 0.0)
				var a3 := Vector3(a.x, top_y, a.y)
				var b3 := Vector3(b.x, top_y, b.y)
				var ao3 := Vector3(ao.x, SEA_FAR_Y, ao.y)
				var bo3 := Vector3(bo.x, SEA_FAR_Y, bo.y)
				for tri: Array in [[a3, ao3, bo3], [a3, bo3, b3]]:
					if (tri[2] - tri[0]).cross(tri[1] - tri[0]).y < 0.0:
						tri = [tri[0], tri[2], tri[1]]
					for v: Vector3 in tri:
						st.set_normal(Vector3.UP)
						st.set_color(Color.BLACK)
						st.add_vertex(v)
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		add_child(mi)
	_sea_gaps(sea_runs)


## The sea past the district's edge between two seas that meet one side of it with land between
## (Tripoli: the medina's north tip reaches the edge between the harbour and the western sea, and
## each sea carried out only its own sides, so a strip of desert 500 m wide ran 2.5 km out to sea
## from the plane, 2026-12-13). Where the city round the district (_sky_data's grid) has next to
## nothing built in the SEA_GAP_LOOK metres past such a gap, the gap is sea too, carried out as the
## seas' own sides are. Without the city's grid (a server, a district standing alone) nothing.
const SEA_GAP_LOOK := 300.0
const SEA_GAP_BUILT := 0.25
## A gap this narrow or less is a mole or pier reaching the edge (Algiers' port: three on its east
## side, each a 4 km line of sand across the sea from the plane): sea past it whatever is built there.
const SEA_GAP_PIER := 200.0
var sea_gaps_filled := 0
func _sea_gaps(runs: Array) -> void:
	if runs.is_empty() or _sky_data.is_empty():
		return
	# Per side of the box (0 west, 1 east, 2 north, 3 south): [from, to, height, material] along it.
	var by_side := [[], [], [], []]
	for r: Array in runs:
		var a: Vector2 = r[0]
		var b: Vector2 = r[1]
		for side in 4:
			var on_a := _on_side(a, side)
			if on_a and _on_side(b, side):
				var ta := a.y if side < 2 else a.x
				var tb := b.y if side < 2 else b.x
				by_side[side].append([minf(ta, tb), maxf(ta, tb), r[2], r[3]])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mat: Material = null
	for side in 4:
		var list: Array = by_side[side]
		list.sort_custom(func(p: Array, q: Array) -> bool: return p[0] < q[0])
		for k in range(1, list.size()):
			var g0 := float(list[k - 1][1])
			var g1 := float(list[k][0])
			if g1 - g0 < 1.0 or (g1 - g0 > SEA_GAP_PIER and _built_past(side, g0, g1) >= SEA_GAP_BUILT):
				continue
			var out := [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)][side] as Vector2
			var at := func(t: float) -> Vector2:
				return Vector2(-_half.x if side == 0 else _half.x, t) if side < 2 \
					else Vector2(t, -_half.y if side == 2 else _half.y)
			# (A little into the seas on either side: edge to edge, a hairline of sand showed
			# down each join from the plane.)
			var a: Vector2 = at.call(g0 - 2.0)
			var b: Vector2 = at.call(g1 + 2.0)
			var y := minf(float(list[k - 1][2]), float(list[k][2]))
			var a3 := Vector3(a.x, y, a.y)
			var b3 := Vector3(b.x, y, b.y)
			var ao := a + out * SEA_OUT
			var bo := b + out * SEA_OUT
			var ao3 := Vector3(ao.x, SEA_FAR_Y, ao.y)
			var bo3 := Vector3(bo.x, SEA_FAR_Y, bo.y)
			for tri: Array in [[a3, ao3, bo3], [a3, bo3, b3]]:
				if (tri[2] - tri[0]).cross(tri[1] - tri[0]).y < 0.0:
					tri = [tri[0], tri[2], tri[1]]
				for v: Vector3 in tri:
					st.set_normal(Vector3.UP)
					st.set_color(Color.BLACK)
					st.add_vertex(v)
			if mat == null:
				mat = list[k - 1][3]
			sea_gaps_filled += 1
	if mat == null:
		return
	st.set_material(mat)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## Whether `p` lies on one side of the district's box (0 west, 1 east, 2 north, 3 south).
func _on_side(p: Vector2, side: int) -> bool:
	match side:
		0: return absf(p.x + _half.x) < 0.5
		1: return absf(p.x - _half.x) < 0.5
		2: return absf(p.y + _half.y) < 0.5
		_: return absf(p.y - _half.y) < 0.5


## The share of the city grid's squares just past one side of the box, from `t0` to `t1` along it
## and SEA_GAP_LOOK out, that have buildings (SKY_MIN_BUILT or more).
func _built_past(side: int, t0: float, t1: float) -> float:
	var cell := float(_sky_data["cell"])
	var origin := Vector2(_sky_data["origin"][0], _sky_data["origin"][1])
	var cols := int(_sky_data["cols"])
	var rows := int(_sky_data["rows"])
	var built: Array = _sky_data["built"]
	var seen := 0
	var with := 0
	var t := t0 + cell * 0.5
	while t < t1:
		var d := cell * 0.5
		while d < SEA_GAP_LOOK:
			var p := Vector2(-_half.x - d, t) if side == 0 else (Vector2(_half.x + d, t) if side == 1 \
				else (Vector2(t, -_half.y - d) if side == 2 else Vector2(t, _half.y + d)))
			var c := floori((p.x - origin.x) / cell)
			var r := floori((p.y - origin.y) / cell)
			if c >= 0 and r >= 0 and c < cols and r < rows:
				seen += 1
				if float(built[r * cols + c]) >= SKY_MIN_BUILT:
					with += 1
			d += cell
		t += cell
	return 1.0 if seen == 0 else float(with) / float(seen)


## How far from the bank (metres) the water is as deep as it gets, and the size of a texel of the
## depth map (metres; larger for a long river, which is held to SHORE_MAX texels across).
const SHORE_REACH := 24.0
const SHORE_TEXEL := 2.0
const SHORE_MAX := 256


## Gives a water's material its depth map: each place's distance to the bank (the outline's sides
## that are not the district's edge, where the sea goes on), over the fighting area and 60 m round
## it, found by marking the bank's texels and spreading the distance out in two passes (a chamfer
## transform), stored as an R8 picture of 0..SHORE_REACH metres.
func _shore_depth(mat: ShaderMaterial, poly: PackedVector2Array, streets := false) -> Dictionary:
	var lo := poly[0]
	var hi := poly[0]
	for q in poly:
		lo = Vector2(minf(lo.x, q.x), minf(lo.y, q.y))
		hi = Vector2(maxf(hi.x, q.x), maxf(hi.y, q.y))
	var area_lo := _play_centre - play_half() - Vector2(60, 60)
	var area_hi := _play_centre + play_half() + Vector2(60, 60)
	lo = lo.max(area_lo) - Vector2(SHORE_REACH, SHORE_REACH)
	hi = hi.min(area_hi) + Vector2(SHORE_REACH, SHORE_REACH)
	var size := hi - lo
	if size.x <= 4.0 or size.y <= 4.0:
		return {}
	var texel := maxf(SHORE_TEXEL, maxf(size.x, size.y) / float(SHORE_MAX))
	var w := int(ceil(size.x / texel))
	var h := int(ceil(size.y / texel))
	var far := 1.0e9
	var dist := PackedFloat32Array()
	dist.resize(w * h)
	dist.fill(far)
	var marked := 0
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		if _on_edge(a) and _on_edge(b):
			continue
		var steps := maxi(1, int(ceil(a.distance_to(b) / (texel * 0.5))))
		for k in steps + 1:
			var q := a.lerp(b, float(k) / float(steps))
			var cx := int((q.x - lo.x) / texel)
			var cy := int((q.y - lo.y) / texel)
			if cx >= 0 and cx < w and cy >= 0 and cy < h:
				dist[cy * w + cx] = 0.0
				marked += 1
	if marked == 0:
		return {}
	_chamfer(dist, w, h)
	# Where a street crosses the water (a bridge or a footway): its distance too, from its edge and a
	# margin, so the raised surface comes down to the road's level there (G channel).
	var sdist := PackedFloat32Array()
	sdist.resize(w * h)
	sdist.fill(far)
	if streets:
		for seg: Array in _bridge_segments(poly):
			var a: Vector2 = seg[0]
			var b: Vector2 = seg[1]
			var reach := int(ceil(float(seg[2]) / texel))
			var steps := maxi(1, int(ceil(a.distance_to(b) / (texel * 0.5))))
			for k in steps + 1:
				var q := a.lerp(b, float(k) / float(steps))
				var cx := int((q.x - lo.x) / texel)
				var cy := int((q.y - lo.y) / texel)
				for oy in range(-reach, reach + 1):
					for ox in range(-reach, reach + 1):
						var px := cx + ox
						var py := cy + oy
						if px >= 0 and px < w and py >= 0 and py < h and ox * ox + oy * oy <= reach * reach:
							sdist[py * w + px] = 0.0
		_chamfer(sdist, w, h)
	var bytes := PackedByteArray()
	bytes.resize(w * h * 2)
	for i in w * h:
		bytes[i * 2] = clampi(roundi(dist[i] * texel / SHORE_REACH * 255.0), 0, 255)
		bytes[i * 2 + 1] = clampi(roundi(sdist[i] * texel / SHORE_REACH * 255.0), 0, 255)
	mat.set_shader_parameter("shore_tex", ImageTexture.create_from_image(Image.create_from_data(w, h, false, Image.FORMAT_RG8, bytes)))
	mat.set_shader_parameter("shore_rect", Vector4(lo.x, lo.y, w * texel, h * texel))
	mat.set_shader_parameter("shore_reach", SHORE_REACH)
	return {"lo": lo, "texel": texel, "w": w, "h": h, "dist": dist, "sdist": sdist}


## A chamfer transform: each cell's distance (in cells) to the nearest marked (0) cell, in two passes.
static func _chamfer(dist: PackedFloat32Array, w: int, h: int) -> void:
	var diag := 1.4142 
	for y in h:
		for x in w:
			var i := y * w + x
			var v := dist[i]
			if x > 0:
				v = minf(v, dist[i - 1] + 1.0)
			if y > 0:
				v = minf(v, dist[i - w] + 1.0)
				if x > 0:
					v = minf(v, dist[i - w - 1] + diag)
				if x < w - 1:
					v = minf(v, dist[i - w + 1] + diag)
			dist[i] = v
	for y in range(h - 1, -1, -1):
		for x in range(w - 1, -1, -1):
			var i := y * w + x
			var v := dist[i]
			if x < w - 1:
				v = minf(v, dist[i + 1] + 1.0)
			if y < h - 1:
				v = minf(v, dist[i + w] + 1.0)
				if x < w - 1:
					v = minf(v, dist[i + w + 1] + diag)
				if x > 0:
					v = minf(v, dist[i + w - 1] + diag)
			dist[i] = v


## The street segments over a water's outline, as [from, to, reach]: reach is half the street's width
## and a metre and a half more, how far from the centre line the raised surface is brought down.
func _bridge_segments(poly: PackedVector2Array) -> Array:
	var out: Array = []
	for st: Dictionary in data["streets"]:
		var pts: Array = st["pts"]
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			if Geometry2D.is_point_in_polygon(a, poly) or Geometry2D.is_point_in_polygon(b, poly) or Geometry2D.is_point_in_polygon((a + b) * 0.5, poly):
				out.append([a, b, float(st["width"]) * 0.5 + 1.5])
	return out


## Cuts a water's triangles (a flat list of points, three to a triangle) finer where the surface
## climbs from the bank or comes down to a bridge: halving the longest side until no side is over
## SHORE_CUT metres within WATER_RAMP + a margin of the bank, from the depth arrays `cpu`
## (_shore_depth). Triangles outside the map's depth picture are left whole (flat, deep).
const SHORE_CUT := 2.5
const SHORE_CAP := 80000
func _tessellate_shore(tri: PackedVector2Array, cpu: Dictionary) -> PackedVector2Array:
	if cpu.is_empty():
		return tri
	var lo: Vector2 = cpu["lo"]
	var texel: float = cpu["texel"]
	var w: int = cpu["w"]
	var h: int = cpu["h"]
	var rect := Rect2(lo, Vector2(w, h) * texel)
	var dist: PackedFloat32Array = cpu["dist"]
	var sdist: PackedFloat32Array = cpu["sdist"]
	var out := PackedVector2Array()
	var stack: Array = []
	for k in range(tri.size() - 3, -1, -3):
		stack.append([tri[k], tri[k + 1], tri[k + 2]])
	var made := 0
	while not stack.is_empty():
		var t: Array = stack.pop_back()
		var a: Vector2 = t[0]
		var b: Vector2 = t[1]
		var c: Vector2 = t[2]
		var lo_t := a.min(b).min(c)
		var hi_t := a.max(b).max(c)
		var split := false
		if made < SHORE_CAP and Rect2(lo_t, hi_t - lo_t).intersects(rect):
			var e := [a.distance_to(b), b.distance_to(c), c.distance_to(a)]
			var longest := maxf(e[0], maxf(e[1], e[2]))
			if longest > SHORE_CUT:
				var mid := (a + b + c) / 3.0
				var r := maxf(mid.distance_to(a), maxf(mid.distance_to(b), mid.distance_to(c)))
				var cell := (mid.clamp(rect.position, rect.end - Vector2.ONE * 0.01) - lo) / texel
				var i := clampi(int(cell.y), 0, h - 1) * w + clampi(int(cell.x), 0, w - 1)
				var d := minf(dist[i], sdist[i]) * texel
				split = d - r < WATER_RAMP + 2.0
		if not split:
			out.append(a)
			out.append(b)
			out.append(c)
			made += 1
			continue
		# Halve the longest side (the new point m): two triangles, the winding kept.
		var ab := a.distance_squared_to(b)
		var bc := b.distance_squared_to(c)
		var ca := c.distance_squared_to(a)
		if ab >= bc and ab >= ca:
			var m := (a + b) * 0.5
			stack.append([m, b, c])
			stack.append([a, m, c])
		elif bc >= ca:
			var m := (b + c) * 0.5
			stack.append([a, m, c])
			stack.append([a, b, m])
		else:
			var m := (c + a) * 0.5
			stack.append([a, b, m])
			stack.append([m, b, c])
	return out


## As far as the ground round the district (SKY_GROUND): from the plane the sea stopped 2.5 km out
## and a band of desert showed past it under the haze (Tripoli, 2026-12-13).
const SEA_OUT := SKY_GROUND
const SEA_FAR_Y := 6.0


## Whether a point of the map's data lies on the district's edge (within half a metre).
func _on_edge(p: Vector2) -> bool:
	return absf(absf(p.x) - _half.x) < 0.5 or absf(absf(p.y) - _half.y) < 0.5


## Which way is out of the district from a point on its edge (a corner: both ways).
func _edge_out(p: Vector2) -> Vector2:
	var out := Vector2.ZERO
	if absf(absf(p.x) - _half.x) < 0.5:
		out.x = signf(p.x)
	if absf(absf(p.y) - _half.y) < 0.5:
		out.y = signf(p.y)
	return out


# --- Palms and lamps -------------------------------------------------------------

## Palms and street lamps along the wide streets, on both sides a little past the kerb, every
## 15 m (palms and lamps taking turns), where the spot is clear of buildings: more palms in Riyadh
## and the Gulf, few in old Cairo and Damascus. All palms are one multimesh, all lamps another;
## trunks and poles are solid.
func _street_props() -> void:
	_tint = Color.WHITE
	var style := String(data.get("style", ""))
	var palm_share := {"najdi": 0.6, "gulf": 0.6, "gulf_modern": 0.5, "cairene": 0.25, "damascene": 0.15, "hijazi": 0.3, "baghdadi": 0.5, "maghrebi": 0.35}.get(style, 0.4) as float
	if style == "cairene":
		palm_share = CaireneStyle.palm_share(self, palm_share)
	var palms: Array[Transform3D] = []
	var lamps: Array[Transform3D] = []
	var body := StaticBody3D.new()
	body.set_meta("surface", 2)
	add_child(body)
	var k := 0
	for st: Dictionary in data["streets"]:
		if float(st["width"]) < 9.0 or String(st["kind"]) in ["footway", "path", "steps"]:
			continue
		var pts: Array = st["pts"]
		var no_palm := (style == "baghdadi" and BaghdadiStyle.no_palms(st)) or DamasceneStyle.covered(self, st)
		var carry := 7.0
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var d := a.distance_to(b)
			if d < 0.5:
				continue
			var dir := (b - a) / d
			var side := Vector2(dir.y, -dir.x) * (float(st["width"]) * 0.5 + 1.2)
			var t := carry
			while t < d:
				for sgn: float in [-1.0, 1.0]:
					var spot := a + dir * t + side * sgn
					if absf(spot.x) > _half.x or absf(spot.y) > _half.y or _in_building(spot) or _in_building(spot + side.normalized() * 0.8 * sgn):
						continue
					if _by_a_door(spot):
						continue
					k += 1
					var h := hash(Vector2i(roundi(spot.x * 10.0), roundi(spot.y * 10.0)))
					# (No palm grows on a bridge over the river: a lamp there. They stood on Baghdad's.)
					var is_palm := float(h % 100) / 100.0 < palm_share and not _in_water(spot) and not no_palm
					var basis := Basis(Vector3.UP, float(h % 628) / 100.0)
					if is_palm:
						basis = basis.scaled(Vector3.ONE * (0.85 + float((h / 7) % 30) / 100.0))
						palms.append(Transform3D(basis, Vector3(spot.x, 0, spot.y)))
						palm_spots.append(spot)
					else:
						# Lamps face the street.
						var face := atan2(-sgn * side.x, -sgn * side.y)
						lamps.append(Transform3D(Basis(Vector3.UP, face), Vector3(spot.x, 0, spot.y)))
						lamp_spots.append(spot)
					_prop_spots.append(spot)
					# Indexed by 4 m cell, with its neighbours, for _room_for_body.
					for gx in range(-1, 2):
						for gz in range(-1, 2):
							var key := Vector2i(floori(spot.x / 4.0) + gx, floori(spot.y / 4.0) + gz)
							if not _props_grid.has(key):
								_props_grid[key] = []
							(_props_grid[key] as Array).append(spot)
					var col := CollisionShape3D.new()
					var cyl := CylinderShape3D.new()
					cyl.radius = 0.28 if is_palm else 0.1
					cyl.height = 6.0
					col.shape = cyl
					col.position = Vector3(spot.x, 3.0, spot.y)
					body.add_child(col)
				t += 15.0
			carry = t - d
	props = {"palms": palms.size(), "lamps": lamps.size()}
	# (Their light on the street and the walls: _light_the_night. On the server too: who stands in it.)
	for x in lamps:
		_lamp_feet.append(Transform3D(Basis.IDENTITY, x * Vector3(0, 0.0, -1.35)))
		_lamp_turns.append(x.basis)
	if server_only:
		return
	# (With any a style laid out before, in the same multimeshes: styles/gulf_plaza.gd.)
	var more: Array = get_meta("more_palms", [])
	for x: Transform3D in more:
		palms.append(x)
	# (Tripoli's and Algiers' squares plant young palms later, in styles/maghrebi.gd seafront: drawn
	# there with these, in the same multimeshes.)
	if String(data.get("style", "")) == "maghrebi" and not MaghrebiStyle._old_palms:
		set_meta("palms_pending", palms)
	else:
		_draw_palms(palms)
	_instances(_lamp_mesh(), lamps, 160.0)


## The district's lamps by night (NightLight): the picture of their light, the lanterns by the
## houses' doors, and the glare about each lamp. All off by day (set_night), but the lanterns
## hang there.
var night_map: ImageTexture
var night_rect := Vector4.ZERO
var lanterns: Array = []
## The district's neon (Neon.build).
var neon := {}
## Every light that can be broken, and the quarters' power (CityLights), from the first night on.
var lights: CityLights
## Which way each lamp's arm turns (with _lamp_feet; `_turns` with `lights`).
var _lamp_turns: Array[Basis] = []
var _turns: Array[Basis] = []
func _hang_the_lanterns() -> void:
	var area := _lit_area()
	_faces = NightLight.walls(self, area)
	var lamps := PackedVector2Array()
	for x in _lamp_feet:
		if area.has_point(Vector2(x.origin.x, x.origin.z)):
			lamps.append(Vector2(x.origin.x, x.origin.z))
	lanterns = NightLight.door_spots(self, _faces, lamps)
	havens = Havens.choose(_faces, Rect2(_play_centre - play_half(), play_half() * 2.0).grow(-10.0), _takes_a_door, _comes_to_a_street)
	radios = Radios.choose(_faces, Rect2(_play_centre - play_half(), play_half() * 2.0).grow(-6.0), _takes_a_radio)
	# (A guest house has its own lantern.)
	lanterns = lanterns.filter(func(l: Array) -> bool: return not _by_a_haven(l[0], 2.6))
	if server_only:
		return
	if not havens.houses.is_empty():
		_haven_view = HavenView.new()
		add_child(_haven_view)
		_haven_view.build(havens)
	if not radios.places.is_empty():
		radio_view = RadioView.new()
		add_child(radio_view)
		radio_view.build(radios)
	var hung: Array[Transform3D] = []
	for l: Array in lanterns:
		var out: Vector2 = l[1]
		hung.append(Transform3D(Basis(Vector3.UP, atan2(-out.x, -out.y)), Vector3(l[0].x, NightLight.LANTERN_Y, l[0].y)))
	_instances(NightLight.lantern_mesh(), hung, NightLight.LANTERN_FAR, false)


## The pigeons of the fighting area (Flocks): on the paving of its lanes, on the pavements by its roads. Worked
## out the first time they are asked for: not by night, nor in a mode without them.
var _flocks: Flocks
func has_flocks() -> bool:
	return _flocks != null


func flocks() -> Flocks:
	if _flocks:
		return _flocks
	var area := Rect2(_play_centre - play_half(), play_half() * 2.0).grow(-8.0)
	var spots: Array = []
	for s: Dictionary in data["streets"]:
		var half := float(s["width"]) * 0.5
		var hard := _asphalt(s)
		if DamasceneStyle.covered(self, s) or (not hard and half < 2.5) or String(s["kind"]).begins_with("motorway"):
			continue
		var pts := _poly(s["pts"])
		for i in pts.size() - 1:
			var way := pts[i + 1] - pts[i]
			var n := floori(way.length() / 7.0)
			var side := Vector2(way.y, -way.x).normalized()
			for k in n:
				var p := pts[i] + way * ((k + 0.5) / n)
				for sgn: float in ([-1.0, 1.0] if hard else [0.0]):
					var at := p + side * sgn * (half + Flocks.SPREAD + 0.6)
					if area.has_point(at):
						var own := float(posmod(hash(Vector2i(roundi(at.x * 4.0), roundi(at.y * 4.0))), 100)) / 100.0
						spots.append([at, own + (0.0 if hard else 0.6 + minf(half, 6.0) * 0.1)])
	var roofs: Array = []
	for b: Dictionary in data["buildings"]:
		var poly := _poly(b["poly"])
		if poly.is_empty():
			continue
		var box := Rect2(poly[0], Vector2.ZERO)
		for q in poly:
			box = box.expand(q)
		if box.grow(20.0).intersects(area):
			roofs.append([box, float(b["height"]), String(b["kind"]) == "roof"])
	_flocks = Flocks.choose(spots, func(at: Vector2) -> float: return _roof_over_a_flock(at, roofs))
	return _flocks


## The highest roof under the wheel of a flock at `at`, or INF where one cannot feed: its ground not clear, or
## a canopy over it.
func _roof_over_a_flock(at: Vector2, roofs: Array) -> float:
	if in_no_combat(Vector3(at.x, 0.0, at.y)) or _in_a_car(at, 2.5):
		return INF
	for k in 9:
		var q := at + (Vector2.from_angle(TAU * k / 8.0) * (Flocks.SPREAD + 0.5) if k < 8 else Vector2.ZERO)
		if _in_building(q) or _in_water(q):
			return INF
	var high := 0.0
	var reach := Flocks.WHEEL + 3.0
	for r: Array in roofs:
		var box: Rect2 = r[0]
		var off := Vector2(maxf(maxf(box.position.x - at.x, at.x - box.end.x), 0.0), maxf(maxf(box.position.y - at.y, at.y - box.end.y), 0.0))
		if off.length_squared() < reach * reach:
			if r[2] and off.length() < 6.0:
				return INF
			high = maxf(high, r[1])
	return high


## The old radios on their shelves by the houses' doors (Radios), and how they are seen and heard.
var radios := Radios.new()
var radio_view: RadioView
## Whether one may hang on a wall at `at`, which faces `out`: open pavement before it, no other doorway, no guest
## house's door and no shrine's ground there.
func _takes_a_radio(at: Vector2, out: Vector2) -> bool:
	var before := at + out * 0.9
	return not (_in_building(before) or _in_water(before) or _door_distance(before) < 1.5 or _by_a_haven(at, 4.0) \
		or in_no_combat(Vector3(before.x, 0.0, before.y)) or _in_a_car(before, 0.6))


## The houses that take a guest in (Havens), and how they are drawn.
var havens := Havens.new()
var _haven_view: HavenView
## Whether a guest house's door may be at `at` on a wall facing `out`: open ground before it by a
## street, no doorway, water, parked car or canopy post there, and no shrine's ground.
func _takes_a_door(at: Vector2, out: Vector2) -> bool:
	var before := at + out * 1.0
	if _by_a_door(before) or _in_water(before) or _in_water(at + out * 3.0) or not _near_street_line(before, 16.0):
		return false
	if in_no_combat(Vector3(before.x, 0.0, before.y)) or _in_a_car(before, 1.4) or _in_a_car(at + out * 2.0, 1.0):
		return false
	for post: Vector2 in canopy_posts:
		if post.distance_to(before) < 1.2:
			return false
	return not _in_building(at + out * 0.5) and not _in_building(at + out * 1.4)


## Whether one can walk from `from` to a street within some 25 m (a lane between houses may be shut at
## both ends): the open ground searched metre by metre, towards the nearest street first.
func _comes_to_a_street(from: Vector2) -> bool:
	var start := Vector2i(from.floor())
	var seen := {start: true}
	var open: Array[Vector2i] = [start]
	while not open.is_empty() and seen.size() < 900:
		var c: Vector2i = open.pop_front()
		var mid := Vector2(c) + Vector2(0.5, 0.5)
		if _near_street_line(mid, 2.0):
			return true
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n := c + d
			if seen.has(n):
				continue
			seen[n] = true
			var at := Vector2(n) + Vector2(0.5, 0.5)
			if at.distance_to(from) < 26.0 and not _near_building(at, 0.35) and not _in_building(at):
				open.append(n)
	return false


## Whether `at` is within `r` of a guest house's door, either one.
func _by_a_haven(at: Vector2, r: float) -> bool:
	for h: Array in havens.houses:
		if at.distance_to(h[0][0]) < r or at.distance_to(h[1][0]) < r:
			return true
	return false


## A guest house's lantern lit (the house open to a guest) or out, on the street too by night.
func show_haven(i: int) -> void:
	if _haven_view:
		_haven_view.show_open(i, havens.used[i] == 0)
		if lights:
			_paint_the_night()


func show_havens() -> void:
	for i in havens.houses.size():
		if _haven_view:
			_haven_view.show_open(i, havens.used[i] == 0)
	if _haven_view and lights:
		_paint_the_night()


## Whether guest house `i` has been brought down.
func haven_down(i: int) -> bool:
	var id := fall_at((havens.houses[i][0][0] as Vector2) - (havens.houses[i][0][1] as Vector2) * 0.6)
	return id >= 0 and (fallen.has(id) or _falling.has(id))


## The houses' walls over open ground (NightLight.walls).
var _faces: Array = []
func _lit_area() -> Rect2:
	return Rect2(_play_centre - play_half(), play_half() * 2.0).grow(NightLight.MARGIN)


## The first night here: the lights and the quarters' power boxes, and drawn, the neon, the glare about
## each lamp, and the picture of all their light. (Made then, not as the map is built: a match by day
## loads no slower for it.)
func _light_the_night() -> void:
	if lights:
		return
	var area := _lit_area()
	lights = CityLights.new()
	lights.centre = _play_centre
	# [where its light falls, the way it faces (zero: all round), its colour, its number in `lights` (-1:
	# no bullet puts it out)] each, for NightLight.paint.
	_sources = []
	_turns.clear()
	for k in _lamp_feet.size():
		var x := _lamp_feet[k]
		if area.has_point(Vector2(x.origin.x, x.origin.z)):
			_turns.append(_lamp_turns[k] if k < _lamp_turns.size() else Basis.IDENTITY)
			_sources.append([Vector2(x.origin.x, x.origin.z), Vector2.ZERO, NightLight.STREET, lights.spots.size()])
			lights.add(x.origin + Vector3(0, 5.75, 0), CityLights.STREET)
	for l: Array in lanterns:
		_sources.append([l[0] + l[1] * 0.5, l[1], NightLight.LANTERN_COLOUR, lights.spots.size()])
		lights.add(Vector3(l[0].x + l[1].x * 0.28, NightLight.LANTERN_Y + 0.02, l[0].y + l[1].y * 0.28), CityLights.LANTERN)
	# (A guest house's lantern is a flame: no quarter's power puts it out, no bullet either.)
	for i in havens.houses.size():
		var step := havens.step_of(i, 0, 0.5)
		_sources.append([step, havens.houses[i][0][1], NightLight.LANTERN_COLOUR * 0.7, -2 - i])
	var plain := _faces.filter(func(w: Dictionary) -> bool: return not _by_a_haven(w["at"], 4.0))
	neon = Neon.build(self, area, plain)
	for g: Array in neon["lights"]:
		var c: Color = g[2]
		lights.add_glow(g[0], clampf(maxf(c.r, maxf(c.g, c.b)), 0.0, 1.0))
		_sources.append([g[0], g[1], c, -1])
	lights.boxes = NightLight.box_spots(self, plain, lights)
	if server_only:
		return
	# (The shops' lit signs throw some of their light on the pavement.)
	for sp: Array in sign_spots:
		_sources.append([Vector2((sp[0] as Vector3).x, (sp[0] as Vector3).z) + (sp[1] as Vector2) * 0.6, sp[1], NightLight.LANTERN_COLOUR, -1])
	var before := get_child_count()
	_hang_glows()
	var tubes := Neon.material()
	for m: Array in neon["meshes"]:
		var mi := MeshInstance3D.new()
		mi.mesh = m[0]
		mi.material_override = tubes
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = m[1]
		mi.name = "Neon"
		add_child(mi)
	# Bulbs wound round some of the street palms, a street's in one colour.
	var wound: Array = [[] as Array[Transform3D], [] as Array[Transform3D]]
	for at in palm_spots:
		if not area.has_point(at) or hash(Vector2i(roundi(at.x * 3.0), roundi(at.y * 3.0))) % 3 == 0 or absi(roundi(at.x * 7.0) + roundi(at.y * 5.0)) % 5 > 2:
			continue
		var blue := absi(hash(Vector2i((at / 70.0).floor()))) % 2
		(wound[blue] as Array[Transform3D]).append(Transform3D(Basis.from_scale(Vector3(0.8, 3.3, 0.8)), Vector3(at.x, 0.25, at.y)))
		_sources.append([at, Vector2.ZERO, (Neon.WARM if blue == 0 else Neon.COLOURS[0]) * 0.55, -1])
	for k in 2:
		var sleeve := Neon.sleeve_mesh(Neon.WARM if k == 0 else Neon.COLOURS[0])
		sleeve.surface_set_material(0, tubes)
		_instances(sleeve, wound[k], 110.0, false)
	for i in range(before, get_child_count()):
		_pools.append(get_child(i) as GeometryInstance3D)
	for q in 4:
		_boxes_shown.append(null)
		if not (lights.boxes[q] as Array).is_empty():
			_boxes_shown[q] = NightLight.box_model(lights.boxes[q])
			add_child(_boxes_shown[q])
	_paint_the_night()


var _sources: Array = []
var _boxes_shown: Array = []
## Each light's glare: [its multimesh, its number there, its place], by its number in `lights`.
var _glows: Array = []
const GLOW_CELL := 90.0
func _hang_glows() -> void:
	_glows.clear()
	_glows.resize(lights.spots.size())
	var cells := {}
	for i in lights.spots.size():
		var at := lights.spots[i]
		var key := Vector3i(floori(at.x / GLOW_CELL), floori(at.z / GLOW_CELL), lights.kinds[i])
		cells.get_or_add(key, []).append(i)
	var meshes := [NightLight.halo_mesh(3.0, Vector3(0.32, 0.13, 0.52), _gfx_level() >= 1), NightLight.halo_mesh(1.5, Vector3(0.15, 0.22, 0.15))]
	for key: Vector3i in cells:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = meshes[key.z]
		mm.instance_count = (cells[key] as Array).size()
		var mid := Vector3((key.x + 0.5) * GLOW_CELL, 0, (key.y + 0.5) * GLOW_CELL)
		for n in mm.instance_count:
			var i: int = cells[key][n]
			var turn: Basis = _turns[i] if key.z == CityLights.STREET else Basis.IDENTITY
			var x := Transform3D(turn, lights.spots[i] - mid)
			mm.set_instance_transform(n, x)
			_glows[i] = [mm, n, x]
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.position = mid
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = (160.0 if key.z == CityLights.STREET else NightLight.LANTERN_FAR) + GLOW_CELL * 0.71
		mi.name = "Glow"
		add_child(mi)


## The picture of the lights painted anew on another thread, taken up when it is done (_process), or
## now, waiting for it, out of the scene. Asked for again meanwhile: once more after.
var _paint_task := -1
var _paint_again := false
var _painted: Array = []
var _night_bytes := PackedByteArray()
func _paint_the_night() -> void:
	if server_only:
		return
	if _paint_task >= 0:
		_paint_again = true
		return
	var area := _lit_area()
	var lit := _sources.filter(_burns)
	# (Ahead of the facades' tasks, which fill the pool for seconds as a city loads.)
	_paint_task = WorkerThreadPool.add_task(func() -> void: _painted = NightLight.paint(area, lit), true)
	if not is_inside_tree():
		_night_painted()


func _night_painted() -> void:
	WorkerThreadPool.wait_for_task_completion(_paint_task)
	_paint_task = -1
	if night_map:
		night_map.update(_painted[0])
	else:
		night_map = ImageTexture.create_from_image(_painted[0])
	night_rect = _painted[1]
	_night_bytes = _painted[2]
	_painted = []
	NightLight.show(night_map, night_rect, night)
	if _paint_again:
		_paint_again = false
		_paint_the_night()


## Whether a light of _sources is lit now.
func _burns(s: Array) -> bool:
	var i: int = s[3]
	if i <= -2:
		return havens.used[-2 - i] == 0
	return lights.power[lights.quarter_of(s[0])] and (i < 0 or lights.broken[i] == 0)


## Light `i` is out (or whole again): its glare, and the light on the street round it.
func show_light(i: int) -> void:
	if server_only or i >= _glows.size() or _glows[i] == null:
		return
	var g: Array = _glows[i]
	(g[0] as MultiMesh).set_instance_transform(g[1], g[2] if lights.is_lit(i) else Transform3D(Basis.from_scale(Vector3.ZERO), (g[2] as Transform3D).origin))


## The street round these lights painted again: at once for a lamp or two (the piece of the picture they
## light), on the thread for more.
func repaint_lights(which: PackedInt32Array) -> void:
	if server_only or night_map == null or _paint_task >= 0 or which.size() > 3:
		_paint_the_night()
		return
	for i in which:
		var at := Vector2(lights.spots[i].x, lights.spots[i].z)
		var reach: float = CityLights.REACH[lights.kinds[i]]
		var near := _sources.filter(func(s: Array) -> bool:
			return (s[0] as Vector2).distance_to(at) < reach + NightLight.LAMP_REACH + 2.0 and _burns(s))
		NightLight.repaint(_night_bytes, night_map, night_rect, at, reach, near)


## Every light as `lights` has it (a quarter's power, a new match, one who has just joined).
func show_lights() -> void:
	if server_only or lights == null:
		return
	for i in _glows.size():
		show_light(i)
	for q in _boxes_shown.size():
		if _boxes_shown[q]:
			NightLight.show_box(_boxes_shown[q], lights.power[q])
	RenderingServer.global_shader_parameter_set(&"night_power", Vector4(1.0 if lights.power[0] else 0.0, 1.0 if lights.power[1] else 0.0,
		1.0 if lights.power[2] else 0.0, 1.0 if lights.power[3] else 0.0))
	_paint_the_night()



## One multimesh per CHUNK square (so what is off screen is not drawn), none past `far` metres.
## Dry grass tufts on the open ground (vacant lots, yards, verges, the desert past the houses, as
## in the phone shooters' cities): not on a street (half its width plus a metre), not within half
## a metre of a building nor in front of a doorway, in patches (a value noise), thinner in the
## old paved cities. Seen only (no collision: it hides nobody from the server), so clients only;
## fewer tufts on lower graphics settings. Returns where they stand.
func _grass() -> Array[Transform3D]:
	var xforms := _unpaved(_grass_points(_grass_density()))
	_grass_draw(xforms)
	return xforms


## The tufts not on a paved square (GulfStyle.fahidi's slabs, known only once it is built: the
## points are worked out on a worker thread before).
func _unpaved(xforms: Array[Transform3D]) -> Array[Transform3D]:
	var paved: Dictionary = get_meta("paved_tiles", {})
	if paved.is_empty():
		return xforms
	var kept: Array[Transform3D] = []
	for xf in xforms:
		if not paved.has(Vector2i(floori(xf.origin.x / GulfStyle.PAVE_STEP), floori(xf.origin.z / GulfStyle.PAVE_STEP))):
			kept.append(xf)
	return kept


## How much of the open ground grows grass in a style of old city (the tufts' share of it).
static func grass_share(style: String) -> float:
	return {"najdi": 0.55, "cairene": 0.3, "damascene": 0.45, "gulf": 0.5, "gulf_modern": 0.4, "hijazi": 0.25, "baghdadi": 0.35, "maghrebi": 0.3}.get(style, 0.4) as float


## The noise that patches the grass (thick where it is high), from the city's name: the same here,
## on the server and on every client.
static func grass_noise(city_name: String) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = hash(city_name) & 0xffff
	noise.frequency = 0.045
	return noise


## Where the drawn grass is thick enough to be a lawn underfoot (PROJECT_NOTES.md "Surfaces": grass 0.95 /
## 1.00): the tuft chance (the noise x 1.6 + 0.35, see _grass_points) times the style's share of
## it is at least GRASS_LAWN, about one tuft to four square metres. Uses the noise and the style
## only (not the graphics level's density, nor the tufts' dice), so it is the same on every
## machine whatever its settings.
const GRASS_LAWN := 0.28

## The ground underfoot for the movement rules and the footsteps (RoadGrid): streets by kind,
## mapped grounds (data["grounds"]), the shallows, and the grass patches. Built once.
func ground_grid() -> RoadGrid:
	return RoadGrid.from_map(data, _half, in_wade_band, grass_noise(city), GRASS_LAWN / grass_share(String(data.get("style", ""))))


## How thick the grass grows at this graphics level (0: none).
func _grass_density() -> float:
	# (The Settings autoload looked up when built, not named: a test that names CityMap compiles
	# this script before the autoloads exist, and the name broke the whole script there.)
	var settings: Node = get_tree().root.get_node_or_null("Settings") if is_inside_tree() else null
	if settings and "grass" in settings.perf_off:
		return 0.0
	return [0.35, 0.65, 1.0, 1.0][clampi(int(settings.graphics) if settings else 1, 0, 3)] as float


## Where the tufts stand. Reads the map only (no nodes): build runs it on a worker thread while the
## rest of the district is built (a second and more of a big area's loading, on its own).
func _grass_points(density: float) -> Array[Transform3D]:
	var share := grass_share(String(data.get("style", "")))
	# Street segments by 10 m cell, to test a point against the near ones only.
	var cells := {}
	for s: Dictionary in data["streets"]:
		var pts: Array = s["pts"]
		var half: float = float(s["width"]) * 0.5 + 1.0
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var lo := Vector2i(floori((minf(a.x, b.x) - half) / 10.0), floori((minf(a.y, b.y) - half) / 10.0))
			var hi := Vector2i(floori((maxf(a.x, b.x) + half) / 10.0), floori((maxf(a.y, b.y) + half) / 10.0))
			for cx in range(lo.x, hi.x + 1):
				for cy in range(lo.y, hi.y + 1):
					var key := Vector2i(cx, cy)
					if not cells.has(key):
						cells[key] = []
					(cells[key] as Array).append([a, b, half])
	var paved := paved_areas
	var noise := grass_noise(city)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(city + "grass")
	var parks := _mapped_grass() if _paved_ground else []
	# Where the fighting is and 40 m round it (the rest of the district is seen from afar, where
	# tufts are not drawn anyway).
	var lo := (_play_centre - play_half() - Vector2(40, 40)).max(-_half - Vector2(15, 15))
	var hi := (_play_centre + play_half() + Vector2(40, 40)).min(_half + Vector2(15, 15))
	var area := (hi.x - lo.x) * (hi.y - lo.y)
	var tries := int(area * 0.9 * share * density)
	var xforms: Array[Transform3D] = []
	for i in tries:
		var p := Vector2(rng.randf_range(lo.x, hi.x), rng.randf_range(lo.y, hi.y))
		# Patches: thick where the noise is high, none where it is low.
		if rng.randf() > clampf(noise.get_noise_2dv(p) * 1.6 + 0.35, 0.0, 1.0):
			continue
		if _in_building(p) or _near_building(p, 0.5) or _by_a_door(p) or _in_water(p):
			continue
		# (On paved ground only weeds in the joints along the walls, and the mapped parks: tufts
		# stood out in the middle of Damascus's and Tripoli's paved squares, 2026-12-14.)
		if _paved_ground and not _near_building(p, PAVED_GRASS_WALL) and not _in_mapped_grass(p, parks):
			continue
		# (Nor through a paved square's slabs or a car park's asphalt: MaghrebiStyle.plazas.)
		var on_paving := false
		for e: Array in paved:
			if (e[0] as Rect2).has_point(p) and Geometry2D.is_point_in_polygon(p, e[1]):
				on_paving = true
				break
		if on_paving:
			continue
		var on_street := false
		for seg: Array in cells.get(Vector2i(floori(p.x / 10.0), floori(p.y / 10.0)), []):
			if Geometry2D.get_closest_point_to_segment(p, seg[0], seg[1]).distance_to(p) < seg[2]:
				on_street = true
				break
		if on_street:
			continue
		# Knee-high clumps (the tuft mesh is 0.45 m tall), a few up to the thigh.
		var sc := rng.randf_range(1.0, 1.9)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc * rng.randf_range(0.9, 1.5), sc))
		xforms.append(Transform3D(b, Vector3(p.x, -0.02, p.y)))
	return xforms


## The mapped parks and greens (data["grounds"], kind "grass"): [PackedVector2Array, Rect2] each.
func _mapped_grass() -> Array:
	var out := []
	for gd: Dictionary in data.get("grounds", []):
		if String(gd.get("kind", "")) != "grass":
			continue
		var poly := PackedVector2Array()
		for q: Array in gd["poly"]:
			poly.append(Vector2(q[0], q[1]))
		if poly.size() < 3:
			continue
		var box := Rect2(poly[0], Vector2.ZERO)
		for q in poly:
			box = box.expand(q)
		out.append([poly, box])
	return out


static func _in_mapped_grass(p: Vector2, parks: Array) -> bool:
	for park: Array in parks:
		if (park[1] as Rect2).has_point(p) and Geometry2D.is_point_in_polygon(p, park[0]):
			return true
	return false


func _grass_draw(xforms: Array[Transform3D]) -> void:
	grass_tufts = xforms.size()
	var settings: Node = get_tree().root.get_node_or_null("Settings") if is_inside_tree() else null
	var tuft := MapKit._tuft_mesh(hash(city) & 0xff)
	# (Damascus, older and greener, a little more so.)
	var damascene := String(data.get("style", "")) == "damascene"
	var tint := Color(0.7, 0.8, 0.64) if damascene else Color(0.78, 0.76, 0.7)
	(tuft.surface_get_material(0) as ShaderMaterial).set_shader_parameter("tint", tint)
	# In GRASS_CELL cells, each shown within GRASS_FAR of the view by the graphics level (in 100 m
	# chunks, a chunk showed or hid whole by its middle: tufts 120 m off were drawn, ones beside the
	# player could be hidden).
	var level := clampi(int(settings.graphics) if settings else 1, 0, 3)
	_instances(tuft, xforms, GRASS_FAR[level], false, 0.35, grass_colours(xforms, hash(city), damascene), GRASS_CELL)


## Each plant's kind (its alpha, MapKit.plant_alpha) and its own shade, by where it is (the same
## every run): dry grass the most, saltbush and camel-thorn in stands of their own (they seed where
## they stand), a few green rushes, more of them in a `green` city; some bleached pale, some dark and
## dead. (The owner, Nov 27, "the game is weak": every tuft was the one yellow, a field of copies.)
static func grass_colours(xforms: Array[Transform3D], seed_: int, green := false) -> Array[Color]:
	var out: Array[Color] = []
	var rng := RandomNumberGenerator.new()
	var stands := FastNoiseLite.new()
	stands.seed = seed_ & 0xffff
	stands.frequency = 0.07
	for xf in xforms:
		rng.seed = hash(Vector2i(roundi(xf.origin.x * 10.0), roundi(xf.origin.z * 10.0))) ^ seed_
		var pick := rng.randf()
		var shade := rng.randf_range(0.82, 1.12)
		var stand := stands.get_noise_2d(xf.origin.x, xf.origin.z)
		var kind := MapKit.Plant.GRASS
		if pick < (0.3 if green else 0.07):
			kind = MapKit.Plant.RUSH
		elif rng.randf() < 0.18 + absf(stand) * 1.6:
			kind = MapKit.Plant.SALTBUSH if stand > 0.0 else MapKit.Plant.THORN
		var c := Color(1.0, 1.0, 1.0)
		pick = rng.randf()
		if pick < 0.2:
			c = Color(0.88, 0.96, 0.86)
		elif pick < 0.34:
			c = Color(1.18, 1.12, 1.02)
		elif pick < 0.44:
			c = Color(0.8, 0.7, 0.62)
		out.append(Color(c.r * shade, c.g * shade, c.b * shade, MapKit.plant_alpha(kind)))
	return out


## The name of the place at `p`, as the phone shooters name it under the minimap: a named
## landmark (a mosque, a fort, a souq, a palace...) when `p` is in it or within 8 m of it, else the
## named street whose middle is nearest within its half width plus 6 m, else "". Arabic or English
## (in English the Arabic one when there is no other; in Arabic a place with no name in Arabic is
## passed over for the next, "شارع Rue Mecheri" stood among Arabic words, Dec 25); a bare Riyadh street name gets "شارع" before it.
func place_name(p: Vector2, arabic: bool) -> String:
	if _place_cells.is_empty():
		_index_places()
	var best := ""
	var best_d := INF
	var key := Vector2i(floori(p.x / 20.0), floori(p.y / 20.0))
	for e: Array in _place_cells.get(key, []):
		if arabic and e[4] == "":
			continue
		var d: float
		if e[0] == "b":
			var poly: PackedVector2Array = e[1]
			d = 0.0 if Geometry2D.is_point_in_polygon(p, poly) else _edge_distance(p, poly)
			if d > 8.0:
				continue
			d -= 100.0
		else:
			d = Geometry2D.get_closest_point_to_segment(p, e[1], e[2]).distance_to(p)
			if d > float(e[3]) + 6.0:
				continue
		if d < best_d:
			best_d = d
			var ar: String = e[4]
			var en: String = e[5]
			best = ar if arabic or en == "" else en
	return best.replace("\u200f", "").strip_edges()


## Named landmarks and street segments by 20 m cell (with a margin), for place_name.
var _place_cells := {}


func _index_places() -> void:
	_place_cells = {"_": []}
	var add := func(lo: Vector2, hi: Vector2, entry: Array) -> void:
		for cx in range(floori(lo.x / 20.0), floori(hi.x / 20.0) + 1):
			for cy in range(floori(lo.y / 20.0), floori(hi.y / 20.0) + 1):
				var k := Vector2i(cx, cy)
				if not _place_cells.has(k):
					_place_cells[k] = []
				(_place_cells[k] as Array).append(entry)
	for b: Dictionary in data["buildings"]:
		var ar := arabic_or_none(String(b.get("name_ar", "")))
		var en := String(b.get("name", ""))
		if ar == "":
			ar = arabic_or_none(en)
		if ar == "" and en == "":
			continue
		var poly := _poly(b["poly"])
		var r := Rect2(poly[0], Vector2.ZERO)
		for q in poly:
			r = r.expand(q)
		add.call(r.position - Vector2(8, 8), r.end + Vector2(8, 8), ["b", poly, null, 0.0, ar, en])
	for s: Dictionary in data["streets"]:
		var ar := arabic_or_none(String(s.get("name_ar", "")))
		var en := String(s.get("name", ""))
		if ar == "":
			ar = arabic_or_none(en)
		if ar == "" and en == "":
			continue
		# Riyadh's street names come bare ("الثميري"): as on its signs, "شارع الثميري".
		if ar != "" and not (ar.begins_with("شارع") or ar.begins_with("سوق") or ar.begins_with("طريق") or ar.begins_with("حارة") or ar.begins_with("ممر") or ar.begins_with("ساحة") or ar.begins_with("ميدان")):
			ar = "شارع " + ar
		var half: float = float(s["width"]) * 0.5
		var pts: Array = s["pts"]
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var c := Vector2(pts[i + 1][0], pts[i + 1][1])
			var m := Vector2(half + 6.0, half + 6.0)
			add.call(a.min(c) - m, a.max(c) + m, ["s", a, c, half, ar, en])


## `name` when it has a letter of Arabic in it, else "".
static func arabic_or_none(name: String) -> String:
	for i in name.length():
		var c := name.unicode_at(i)
		if c >= 0x0621 and c <= 0x064A:
			return name
	return ""


static func _edge_distance(p: Vector2, poly: PackedVector2Array) -> float:
	var best := INF
	for i in poly.size():
		best = minf(best, Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % poly.size()]).distance_to(p))
	return best


## True when a building's wall is within `r` of `p` (outside it).
func _near_building(p: Vector2, r: float) -> bool:
	for k in 8:
		var q := p + Vector2.from_angle(k * TAU / 8.0) * r
		if _in_building(q):
			return true
	return false


## `vary`: each instance's colour darkened or warmed by up to this share (from its position), so a
## row of palms or a field of tufts is not one copy over and over.
## `colours`: each instance's colour, given (overrides `vary`).
const LOW_CELL_FROM := 150.0
## The squares `_instances` draws in for a cell of `cell` metres reaching `far`: (square, reach).
func _squares_for(cell: float, far: float, near := 0.0) -> Vector2:
	if cell == CHUNK and String(data.get("style", "")) in ["gulf_modern", "gulf"]:
		return Vector2(MODERN_CHUNK, far)
	# (On the low tier what is drawn far (palms, lamps, trees: LOW_CELL_FROM on) in squares twice as
	# wide, each reaching as much further as its middle moved off (as the grown cities' palms): a
	# Cairo view after the jump drew some 90 batches of palms and street things, Dec 15.)
	if cell == CHUNK and far >= LOW_CELL_FROM and near <= 0.0 and _gfx_level() == 0:
		return Vector2(CHUNK * 2.0, far + CHUNK * 0.7)
	return Vector2(cell, far)


func _instances(mesh: Mesh, xforms: Array[Transform3D], far: float, shadows := true, vary := 0.0, colours: Array[Color] = [], cell := CHUNK, near := 0.0, shadow_only := false) -> void:
	# (The modern Gulf cities, 2.2 km across with palms and lamps down every big road: in 100 m
	# squares a street view drew 80 batches of palms alone. In MODERN_CHUNK squares, a few. Bur
	# Dubai's and Deira's palm-lined streets the same: 51 draw calls of palm trunks in one view.)
	var squares := _squares_for(cell, far, near)
	cell = squares.x
	far = squares.y
	var chunks := {}
	var tints := {}
	for i in xforms.size():
		var x := xforms[i]
		var key := Vector2i(floori(x.origin.x / cell), floori(x.origin.z / cell))
		if not chunks.has(key):
			chunks[key] = []
			tints[key] = []
		(chunks[key] as Array).append(x)
		if i < colours.size():
			(tints[key] as Array).append(colours[i])
	for key: Vector2i in chunks:
		var list: Array = chunks[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = vary > 0.0 or not colours.is_empty()
		mm.mesh = mesh
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i])
			if not colours.is_empty():
				mm.set_instance_color(i, (tints[key] as Array)[i])
			elif vary > 0.0:
				var o: Vector3 = (list[i] as Transform3D).origin
				var h := hash(Vector2i(roundi(o.x * 7.0), roundi(o.z * 7.0)))
				var dark := float(h % 100) / 100.0 * vary
				var warm := float((h / 100) % 100) / 100.0 * vary * 0.6
				mm.set_instance_color(i, Color(1.0 - dark + warm * 0.3, 1.0 - dark, 1.0 - dark - warm))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.visibility_range_end = far
		mi.visibility_range_begin = near
		if not shadows:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif shadow_only:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		add_child(mi)


## The street palms as the date palm models (tools/assets/blender/make_props.py): the tall one
## and the leaning one with dates, chosen by each palm's place (the same on every machine). With
## the models missing, the drawn palm (_palm_mesh) stands in.
## On the phones' tiers a square of palms is the palms themselves while its middle is within
## PALM_CARDS_FROM plus its half-diagonal of the eye (no palm nearer than PALM_CARDS_FROM is ever a
## picture), and their pictures (PalmImpostor) past it.
const PALM_CARDS_FROM := 60.0
func _draw_palms(palms: Array[Transform3D]) -> void:
	var models: Array[Mesh] = [MapKit.palm("date_palm_01"), MapKit.palm("date_palm_02")]
	if models.has(null):
		_instances(_palm_mesh(), palms, 250.0, true, 0.22)
		return
	var sets: Array = [[] as Array[Transform3D], [] as Array[Transform3D]]
	for x in palms:
		var h := hash(Vector2i(roundi(x.origin.x * 3.0), roundi(x.origin.z * 3.0)))
		(sets[1 if h % 3 == 0 else 0] as Array[Transform3D]).append(x)
	# (Tripoli's and Algiers' squares look a long way across the town, past palms in 100 m squares of
	# five materials each: 42 batches of palms from Martyrs' Square. In 200 m squares, drawn to 300 m.)
	# (A grown city may draw them in bigger squares, data "palm_cell": fewer draws down its long
	# avenues; each square then reaches further, as its range is measured to its middle.)
	var maghrebi := String(data.get("style", "")) == "maghrebi"
	var cell := float(data.get("palm_cell", CHUNK * 2.0 if maghrebi else CHUNK))
	var reach := 300.0 if maghrebi else 250.0 + (cell - CHUNK) * 0.7
	# On the phones' tiers the far squares as pictures: one draw call a square for both models,
	# against 3 or 4 a model (the owner's video of GTA 6's far trees, Dec 15). The same squares
	# either way, each shown one way at a time: never more draws than the palms themselves.
	# Resolve the tier at runtime: command-line tests load CityMap before autoloads.
	if _gfx_level() <= load("res://env/quality.gd").MEDIUM and PalmImpostor.ready() and "palm_cards" not in _perf_off():
		var squares := _squares_for(cell, reach)
		var switch := PALM_CARDS_FROM + squares.x * 0.71
		if switch < squares.y:
			var cards: Array = []
			for k in 2:
				_instances(models[k], sets[k], switch, true, 0.0, [] as Array[Color], squares.x)
				for x: Transform3D in sets[k]:
					cards.append([x, k])
			PalmImpostor.draw(self, cards, squares.x, squares.y, switch)
			return
	for k in 2:
		_instances(models[k], sets[k], reach, true, 0.0, [] as Array[Color], cell)


## A date palm about 7 m tall. The trunk narrows upwards and leans a little, wrapped in a bark of
## old leaf bases (a texture of our own, drawn here). The crown has 18 green fronds arching out
## and down, a few of them standing up young in the middle. Each frond is a stem with leaflets
## either side, folded up in a V, cut out of a drawn texture (alpha scissor) and yellow-green at
## the base, dark green at the tip. Under them hangs a skirt of 7 dead brown fronds. The colours
## are vertex colours, so _instances can vary each palm a little.
static func _palm_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trunk := StandardMaterial3D.new()
	trunk.vertex_color_use_as_albedo = true
	trunk.vertex_color_is_srgb = true
	trunk.roughness = 0.95
	# The cut frond bases of a date palm's trunk (palm_trunk_bark, Gemini, made tiling by
	# tools/assets/make_pbr_set.py; docs/ASSETS.md), its relief from the normal map; the drawn
	# lattice where the set is missing. The UVs go twice round the trunk and repeat every 0.9 m up.
	var bark := MobileRes.pick(MapKit.TEXTURES % ["palm_trunk_bark", "palm_trunk_bark", "diff", "1k"])
	if ResourceLoader.exists(bark):
		trunk.albedo_texture = load(bark)
		trunk.normal_enabled = true
		trunk.normal_texture = load(MobileRes.pick(MapKit.TEXTURES % ["palm_trunk_bark", "palm_trunk_bark", "nor_gl", "1k"]))
		trunk.roughness_texture = load(MobileRes.pick(MapKit.TEXTURES % ["palm_trunk_bark", "palm_trunk_bark", "rough", "1k"]))
		trunk.roughness = 1.0
	else:
		trunk.albedo_texture = _bark_texture()
	st.set_material(trunk)
	var segs := 10
	var rings := 14
	var top := 6.8
	for r in rings:
		var y0 := top * r / rings
		var y1 := top * (r + 1) / rings
		var r0 := lerpf(0.32, 0.2, float(r) / rings)
		var r1 := lerpf(0.32, 0.2, float(r + 1) / rings)
		var lean0 := Vector3(0.04 * y0 * y0 / top, 0, 0)
		var lean1 := Vector3(0.04 * y1 * y1 / top, 0, 0)
		for j in segs:
			var a0 := TAU * j / segs
			var a1 := TAU * (j + 1) / segs
			var p0 := lean0 + Vector3(cos(a0) * r0, y0, sin(a0) * r0)
			var p1 := lean0 + Vector3(cos(a1) * r0, y0, sin(a1) * r0)
			var p2 := lean1 + Vector3(cos(a1) * r1, y1, sin(a1) * r1)
			var p3 := lean1 + Vector3(cos(a0) * r1, y1, sin(a0) * r1)
			var u0 := float(j) / segs * 2.0
			var u1 := float(j + 1) / segs * 2.0
			var v0 := y0 / 0.9
			var v1 := y1 / 0.9
			var quad := [[p0, Vector2(u0, v0)], [p2, Vector2(u1, v1)], [p1, Vector2(u1, v0)], [p0, Vector2(u0, v0)], [p3, Vector2(u0, v1)], [p2, Vector2(u1, v1)]]
			for vv: Array in quad:
				var pos: Vector3 = vv[0]
				var flat := Vector3(pos.x - (lean0.x if pos.y <= y0 + 0.001 else lean1.x), 0, pos.z)
				st.set_normal((flat.normalized() + Vector3(0, 0.15, 0)).normalized())
				st.set_color(Color.WHITE.darkened(0.25 * (1.0 - float(r) / rings)))
				st.set_uv(vv[1])
				st.add_vertex(pos)
	var mesh := st.commit()
	var leaves := SurfaceTool.new()
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	var frond_mat := StandardMaterial3D.new()
	frond_mat.albedo_texture = _frond_texture()
	frond_mat.vertex_color_use_as_albedo = true
	frond_mat.vertex_color_is_srgb = true
	frond_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	frond_mat.alpha_scissor_threshold = 0.35
	frond_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	frond_mat.roughness = 0.75
	frond_mat.backlight_enabled = true
	frond_mat.backlight = Color(0.18, 0.22, 0.08)
	leaves.set_material(frond_mat)
	var crown := Vector3(0.04 * top, top, 0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	# [yaw, length, rise, droop, dead]
	var fronds: Array = []
	for f in 18:
		var young := f >= 14
		fronds.append([TAU * f / 14.0 + rng.randf_range(-0.15, 0.15) + (0.4 if young else 0.0),
			rng.randf_range(2.6, 3.4) * (0.75 if young else 1.0), 1.6 if young else rng.randf_range(0.2, 0.7),
			0.6 if young else rng.randf_range(2.0, 2.8), false])
	for f in 7:
		fronds.append([TAU * f / 7.0 + rng.randf_range(-0.3, 0.3), rng.randf_range(2.0, 2.6), -0.4, 0.3, true])
	for fr: Array in fronds:
		var yaw: float = fr[0]
		var out := Vector3(cos(yaw), 0, sin(yaw))
		var across := out.cross(Vector3.UP).normalized()
		var length: float = fr[1]
		var dead: bool = fr[4]
		var steps := 8
		var base := crown + (Vector3(0, -0.35, 0) if dead else Vector3.ZERO)
		for k2 in steps:
			var t0 := float(k2) / steps
			var t1 := float(k2 + 1) / steps
			var c0 := _frond_point(base, out, length, fr[2], fr[3], t0, dead)
			var c1 := _frond_point(base, out, length, fr[2], fr[3], t1, dead)
			# Half widths: narrow at the stem's foot and at the tip, widest a third of the way.
			var w0 := 0.55 * sin(PI * clampf(t0 * 0.9 + 0.08, 0.0, 1.0)) * (0.7 if dead else 1.0)
			var w1 := 0.55 * sin(PI * clampf(t1 * 0.9 + 0.08, 0.0, 1.0)) * (0.7 if dead else 1.0)
			# The leaflets fold up from the stem in a V (dead ones hang flat and limp).
			var fold := Vector3.UP * (0.05 if dead else 0.32)
			var col0 := _frond_colour(t0, dead)
			var col1 := _frond_colour(t1, dead)
			var along := (c1 - c0).normalized()
			for sgn: float in [-1.0, 1.0]:
				var e0 := c0 + across * w0 * sgn + fold * w0
				var e1 := c1 + across * w1 * sgn + fold * w1
				var n := along.cross(across * sgn).normalized() * sgn
				if n.y < 0.0:
					n = -n
				var u_edge := 0.5 + 0.5 * sgn
				var tri := [[c0, Vector2(0.5, t0), col0], [e1, Vector2(u_edge, t1), col1], [c1, Vector2(0.5, t1), col1],
					[c0, Vector2(0.5, t0), col0], [e0, Vector2(u_edge, t0), col0], [e1, Vector2(u_edge, t1), col1]]
				for vv: Array in tri:
					leaves.set_normal(n)
					leaves.set_color(vv[2])
					leaves.set_uv(vv[1])
					leaves.add_vertex(vv[0])
	return leaves.commit(mesh)


## A point along a frond, `t` of the way out: rising, then arching over and down.
static func _frond_point(base: Vector3, out: Vector3, length: float, rise: float, droop: float, t: float, dead: bool) -> Vector3:
	if dead:
		# Hanging down along the trunk.
		return base + out * (0.35 + 0.25 * t) + Vector3.UP * (-length * t)
	return base + out * length * t + Vector3.UP * (rise * 2.0 * t - droop * t * t)


static func _frond_colour(t: float, dead: bool) -> Color:
	if dead:
		return Color(0.62, 0.48, 0.3).lerp(Color(0.46, 0.34, 0.2), t)
	return Color(0.46, 0.52, 0.26).lerp(Color(0.2, 0.31, 0.13), smoothstep(0.0, 0.8, t))


## Bark of old leaf bases: rows of overlapping diamond scales, light and dark browns.
static func _bark_texture() -> ImageTexture:
	var w := 64
	var img := Image.create(w, w, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for y in w:
		for x in w:
			# A diamond lattice: 4 scales across, 4 rows down, every other row shifted.
			var row := y / 16
			var fx := fposmod(float(x) / 16.0 + (0.5 if row % 2 == 1 else 0.0), 1.0)
			var fy := float(y % 16) / 16.0
			var edge := absf(fx - 0.5) * 2.0 + fy
			var shade := 0.55 + 0.35 * clampf(1.0 - edge * 0.8, 0.0, 1.0) + rng.randf_range(-0.05, 0.05)
			var dark := 1.0 if edge < 1.15 else 0.55
			img.set_pixel(x, y, Color(0.5 * shade * dark, 0.38 * shade * dark, 0.26 * shade * dark, 1.0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## A frond seen flat, base at the top: a pale stem down the middle (u 0.5) and leaflets either
## side slanting towards the tip, broad with thin gaps between them (thin leaflets with wide gaps
## vanished in the far mipmaps: the palms down a street stood as bare poles); transparent
## elsewhere. White and grey (the vertex colour gives the green).
static func _frond_texture() -> ImageTexture:
	var w := 64
	var hgt := 256
	var img := Image.create(w, hgt, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 23
	for y in hgt:
		for dx in range(-1, 2):
			img.set_pixel(w / 2 + dx, y, Color(0.95, 0.92, 0.78, 1.0))
	var y := 4
	while y < hgt - 4:
		for sgn: int in [-1, 1]:
			var shade := rng.randf_range(0.75, 1.0)
			# Each leaflet: from the stem out to the edge, running 18 px towards the tip.
			for s in 32:
				var px := w / 2 + sgn * (2 + s)
				var py := y + int(float(s) * 0.55)
				if px < 0 or px >= w or py >= hgt:
					break
				var thick := 5 if s < 20 else (3 if s < 27 else 2)
				for k in thick:
					if py + k < hgt:
						img.set_pixel(px, py + k, Color(shade, shade, shade, 1.0))
		y += rng.randi_range(5, 6)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## A street lamp: a 6 m pole, an arm reaching 1.4 m over the street and a lamp head.
static func _lamp_mesh() -> ArrayMesh:
	# (One surface: the pole and arm, and the head that glows at night, by where their UVs fall in
	# a picture two pixels wide (_lamp_material). As two surfaces each square of lamps was two draws
	# and two again in each shadow split: 14 in a Batha street view, Dec 16.)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(dark_lamp_material())
	var box := func(c: Vector3, size: Vector3, u: float) -> void:
		var h := size * 0.5
		var faces := [[Vector3.RIGHT, Vector3.UP, Vector3.BACK], [Vector3.LEFT, Vector3.UP, Vector3.FORWARD],
			[Vector3.UP, Vector3.BACK, Vector3.RIGHT], [Vector3.DOWN, Vector3.FORWARD, Vector3.RIGHT],
			[Vector3.BACK, Vector3.UP, Vector3.LEFT], [Vector3.FORWARD, Vector3.UP, Vector3.RIGHT]]
		for f: Array in faces:
			var n: Vector3 = f[0]
			var up: Vector3 = f[1]
			var r: Vector3 = f[2]
			var o := c + n * h.abs()
			var du := up * (h * up).abs().length()
			var dr := r * (h * r).abs().length()
			for v in [o - du - dr, o + du + dr, o - du + dr, o - du - dr, o + du - dr, o + du + dr]:
				st.set_normal(n)
				st.set_uv(Vector2(u, 0.5))
				st.add_vertex(v)
	box.call(Vector3(0, 3.0, 0), Vector3(0.14, 6.0, 0.14), 0.25)
	box.call(Vector3(0, 5.9, -0.7), Vector3(0.08, 0.08, 1.4), 0.25)
	# The head: it glows at night (the shared material, see set_night).
	box.call(Vector3(0, 5.8, -1.35), Vector3(0.3, 0.16, 0.5), 0.75)
	return st.commit()


## The lamps' material for those that can be broken: the same metal and glass, never lit by itself.
static var _dark_lamp: StandardMaterial3D
static func dark_lamp_material() -> StandardMaterial3D:
	if _dark_lamp == null:
		_dark_lamp = _lamp_material().duplicate()
		_dark_lamp.emission_enabled = false
	return _dark_lamp


## The lamps' one material: left pixel the pole's grey metal, right pixel the head's pale glass,
## which alone glows (the emission picture) when set_night turns emission on.
static func _lamp_material() -> StandardMaterial3D:
	if _lamp_glow != null:
		return _lamp_glow
	var px := func(a: Color, b: Color, fmt: Image.Format) -> ImageTexture:
		var img := Image.create(2, 1, false, fmt)
		img.set_pixel(0, 0, a)
		img.set_pixel(1, 0, b)
		return ImageTexture.create_from_image(img)
	_lamp_glow = StandardMaterial3D.new()
	_lamp_glow.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_lamp_glow.albedo_texture = px.call(Color(0.32, 0.33, 0.34), Color(0.85, 0.82, 0.7), Image.FORMAT_RGB8)
	_lamp_glow.metallic = 1.0
	_lamp_glow.metallic_texture = px.call(Color(0.6, 0.6, 0.6), Color.BLACK, Image.FORMAT_L8)
	_lamp_glow.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	_lamp_glow.roughness = 1.0
	_lamp_glow.roughness_texture = px.call(Color(0.45, 0.45, 0.45), Color.WHITE, Image.FORMAT_L8)
	_lamp_glow.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	_lamp_glow.emission = Color(1.0, 0.8, 0.5)
	_lamp_glow.emission_energy_multiplier = 3.0
	_lamp_glow.emission_texture = px.call(Color.BLACK, Color.WHITE, Image.FORMAT_L8)
	# (Multiplied, not added (the default): added, the whole pole glowed.)
	_lamp_glow.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	_lamp_glow.emission_enabled = false
	return _lamp_glow


# --- Play area ------------------------------------------------------------------

## Invisible walls round the fighting area (inside the district).
func _bounds() -> void:
	var body := StaticBody3D.new()
	add_child(body)
	var p := play_half()
	var c := _play_centre
	for s: Vector4 in [Vector4(c.x, c.y - p.y, p.x * 2.0 + 2.0, 1.0), Vector4(c.x, c.y + p.y, p.x * 2.0 + 2.0, 1.0),
			Vector4(c.x - p.x, c.y, 1.0, p.y * 2.0 + 2.0), Vector4(c.x + p.x, c.y, 1.0, p.y * 2.0 + 2.0)]:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(s.z, 30.0, s.w)
		shape.shape = box
		shape.position = Vector3(s.x, 15.0, s.y)
		body.add_child(shape)


## Concrete barriers across every street where it leaves the fighting area: a row of road
## barriers (_scanned_barrier) over the street's width, so the edge reads as a cordon and not an
## invisible wall. barrier_pieces: how many are drawn (clients).
var barrier_pieces := 0
func _barriers() -> void:
	_tint = Color.WHITE
	var lim := play_half()
	var c := _play_centre
	var spots: Array = []
	for st: Dictionary in data["streets"]:
		var pts: Array = st["pts"]
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1]) - c
			var b := Vector2(pts[i + 1][0], pts[i + 1][1]) - c
			var a_in := absf(a.x) < lim.x and absf(a.y) < lim.y
			var b_in := absf(b.x) < lim.x and absf(b.y) < lim.y
			if a_in == b_in:
				continue
			var seg := _clip(a, b, lim)
			if seg.is_empty():
				continue
			var edge: Vector2 = seg[1] if a_in else seg[0]
			spots.append([edge + c, (b - a).normalized(), float(st["width"])])
	barriers = spots.size()
	for sp: Array in spots:
		barrier_spots.append([sp[0], sp[1]])
	if server_only or spots.is_empty():
		return
	# Poly Haven's scanned barriers (_scanned_barrier) side by side across the street, each turned
	# and set a little off the line by its place (laid by hand, not by a ruler).
	var barrier := _scanned_barrier()
	var length := barrier.get_aabb().size.x
	var xforms: Array[Transform3D] = []
	for sp: Array in spots:
		var at: Vector2 = sp[0]
		var along: Vector2 = sp[1]
		var across := Vector2(along.y, -along.x)
		var width: float = float(sp[2]) + 1.0
		var n := maxi(1, ceili(width / length))
		for k in n:
			var mid := at + across * ((k + 0.5) / n * width - width * 0.5)
			var h := hash(Vector2i(roundi(mid.x * 10.0), roundi(mid.y * 10.0)))
			var yaw := (float(h % 1000) / 1000.0 - 0.5) * deg_to_rad(6.0)
			var shift := (float((h / 1000) % 1000) / 1000.0 - 0.5) * 0.16
			var x := Vector3(across.x, 0.0, across.y)
			var basis := Basis(x, Vector3.UP, x.cross(Vector3.UP)).rotated(Vector3.UP, yaw)
			var p := mid + along * shift
			xforms.append(Transform3D(basis, Vector3(p.x, 0.0, p.y)))
	barrier_pieces = xforms.size()
	var settings: Node = get_tree().root.get_node_or_null("Settings") if is_inside_tree() else null
	var level := clampi(int(settings.graphics) if settings else 1, 0, 3)
	# (220 m: Bur Dubai's edge barriers were 78-174 k triangles of a street view.)
	_instances(barrier, xforms, 130.0, level >= 1)


## Points every 12 m along the streets (inside the district, clear of buildings), and each
## team's spawns at opposite ends along the district's longer side.
func _waypoints() -> void:
	var space := PackedVector3Array()
	for s: Dictionary in data["streets"]:
		if String(s["kind"]) in ["steps", "footway", "path"]:
			continue
		var pts: Array = s["pts"]
		var carry := 0.0
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var d := a.distance_to(b)
			var t := carry
			while t < d:
				var p := a.lerp(b, t / d)
				if absf(p.x - _play_centre.x) < play_half().x - 2.0 and absf(p.y - _play_centre.y) < play_half().y - 2.0 and _room_for_body(p):
					space.append(Vector3(p.x, 0.1, p.y))
				t += 12.0
			carry = t - d
	waypoints = space
	_build_lap("waypoints: street points")
	_build_graph()
	_build_lap("waypoints: graph")
	_keep_reachable_house_spots()
	_build_lap("waypoints: house ways")
	var long_x := play_half().x >= play_half().y
	var ends: Array = [[], []]
	for p in waypoints:
		var v := (p.x - _play_centre.x) / play_half().x if long_x else (p.z - _play_centre.y) / play_half().y
		if v < -0.55:
			ends[0].append(p)
		elif v > 0.55:
			ends[1].append(p)
	team_spawns = ends


## Nodes where the streets bend or meet (corners closer than a metre are one node), linked along
## each street, so a route follows the streets round the blocks.
func _build_graph() -> void:
	var ids := {}
	var add := func(p: Vector2) -> int:
		var key := Vector2i(roundi(p.x), roundi(p.y))
		if not ids.has(key):
			var id := ids.size()
			ids[key] = id
			_graph.add_point(id, Vector3(p.x, 0.1, p.y))
		return ids[key]
	# Each street segment clipped to the fighting area (a road crossing it with no corner inside
	# must still be in the graph); the cut ends become nodes at the edge.
	var lim := play_half() - Vector2.ONE
	var segs: Array[Vector2i] = []
	for s: Dictionary in data["streets"]:
		var pts: Array = s["pts"]
		for i in pts.size() - 1:
			var seg := _clip(Vector2(pts[i][0], pts[i][1]) - _play_centre, Vector2(pts[i + 1][0], pts[i + 1][1]) - _play_centre, lim)
			if seg.is_empty():
				continue
			var ia: int = add.call(seg[0] + _play_centre)
			var ib: int = add.call(seg[1] + _play_centre)
			if ia != ib:
				_graph.connect_points(ia, ib)
				segs.append(Vector2i(ia, ib))
	_build_lap("waypoints: graph streets")
	_join_streets(segs, add)
	_build_lap("waypoints: graph joins")
	_keep_biggest()
	# The bots' own copy, with the open ground's lattice added (see _open_lattice, route_open).
	_open_graph = AStar3D.new()
	for id in _graph.get_point_ids():
		_open_graph.add_point(id, _graph.get_point_position(id))
	for id in _graph.get_point_ids():
		for m in _graph.get_point_connections(id):
			if m > id:
				_open_graph.connect_points(id, m)
	var streets_graph := _graph
	_graph = _open_graph
	if LATTICE_ON:
		_open_lattice(add)
	_build_lap("waypoints: graph lattice")
	_keep_biggest()
	_graph = streets_graph


## Only the biggest connected network is used: a lane cut off at the district's edge would leave a
## route nowhere to go.
func _keep_biggest() -> void:
	var comp := {}
	var biggest := -1
	var biggest_size := 0
	for start in _graph.get_point_ids():
		if comp.has(start):
			continue
		var label := start
		var stack := [start]
		var count := 0
		comp[start] = label
		while not stack.is_empty():
			var n: int = stack.pop_back()
			count += 1
			for m in _graph.get_point_connections(n):
				if not comp.has(m):
					comp[m] = label
					stack.append(m)
		if count > biggest_size:
			biggest_size = count
			biggest = label
	for id in _graph.get_point_ids():
		_graph.set_point_disabled(id, comp[id] != biggest)


## Streets that meet on the ground without a shared corner in the map's data, joined: two that
## cross get a node where they cross, and a street that ends JOIN_GAP m or less short of another
## (a lane stopping at a square's edge, two corners a few metres apart) is linked across where
## the walk is clear. (Riyadh's real streets met in few shared corners: a bot 120 m from the
## case was sent 700 m round, and never got there.)
const JOIN_GAP := 14.0
const JOIN_CELL := 40.0
func _join_streets(segs: Array[Vector2i], add: Callable) -> void:
	var pos := func(id: int) -> Vector2:
		var v := _graph.get_point_position(id)
		return Vector2(v.x, v.z)
	var grid := {}
	for k in segs.size():
		var a: Vector2 = pos.call(segs[k].x)
		var b: Vector2 = pos.call(segs[k].y)
		var lo := Vector2i(floori((minf(a.x, b.x) - JOIN_GAP) / JOIN_CELL), floori((minf(a.y, b.y) - JOIN_GAP) / JOIN_CELL))
		var hi := Vector2i(floori((maxf(a.x, b.x) + JOIN_GAP) / JOIN_CELL), floori((maxf(a.y, b.y) + JOIN_GAP) / JOIN_CELL))
		for cx in range(lo.x, hi.x + 1):
			for cy in range(lo.y, hi.y + 1):
				var key := Vector2i(cx, cy)
				if not grid.has(key):
					grid[key] = []
				grid[key].append(k)
	# Crossings.
	var seen := {}
	for key in grid:
		var list: Array = grid[key]
		for i in list.size():
			for j in range(i + 1, list.size()):
				var p: int = list[i]
				var q: int = list[j]
				var pair := Vector2i(mini(p, q), maxi(p, q))
				if seen.has(pair):
					continue
				seen[pair] = true
				var s1 := segs[p]
				var s2 := segs[q]
				if s1.x == s2.x or s1.x == s2.y or s1.y == s2.x or s1.y == s2.y:
					continue
				var a1: Vector2 = pos.call(s1.x)
				var b1: Vector2 = pos.call(s1.y)
				var a2: Vector2 = pos.call(s2.x)
				var b2: Vector2 = pos.call(s2.y)
				var x: Variant = Geometry2D.segment_intersects_segment(a1, b1, a2, b2)
				if x == null:
					continue
				var n: int = add.call(x as Vector2)
				for e in [s1.x, s1.y, s2.x, s2.y]:
					if e != n:
						_graph.connect_points(n, e)
	# Ends short of another street.
	for id in _graph.get_point_ids():
		if _graph.get_point_connections(id).size() > 1:
			continue
		var here: Vector2 = pos.call(id)
		var key := Vector2i(floori(here.x / JOIN_CELL), floori(here.y / JOIN_CELL))
		var best := Vector2.INF
		var best_seg := -1
		for k: int in grid.get(key, []):
			var sg := segs[k]
			if sg.x == id or sg.y == id:
				continue
			var c := Geometry2D.get_closest_point_to_segment(here, pos.call(sg.x), pos.call(sg.y))
			if c.distance_to(here) < 1.0 or c.distance_to(here) > JOIN_GAP:
				continue
			if best == Vector2.INF or c.distance_to(here) < best.distance_to(here):
				if clear_walk(Vector3(here.x, 0.1, here.y), Vector3(c.x, 0.1, c.y)):
					best = c
					best_seg = k
		if best_seg < 0:
			continue
		var n: int = add.call(best)
		if n != id:
			_graph.connect_points(id, n)
		for e in [segs[best_seg].x, segs[best_seg].y]:
			if e != n:
				_graph.connect_points(n, e)
	# Across open ground (a square, a car park): street corners in sight of each other within
	# OPEN_LINK m are linked, the OPEN_NEAREST nearest of each, so a way may cut across the open
	# instead of going round it on the streets (Riyadh's Masmak square: bots on its south side
	# were sent 700 m round to its north side).
	if not OPEN_ON:
		return
	var cells := {}
	var ids := _graph.get_point_ids()
	for id in ids:
		var at: Vector2 = pos.call(id)
		var key := Vector2i(floori(at.x / OPEN_LINK), floori(at.y / OPEN_LINK))
		if not cells.has(key):
			cells[key] = []
		cells[key].append(id)
	for id in ids:
		var at: Vector2 = pos.call(id)
		var key := Vector2i(floori(at.x / OPEN_LINK), floori(at.y / OPEN_LINK))
		var near: Array = []
		for dx in [-1, 0, 1]:
			for dy in [-1, 0, 1]:
				for m: int in cells.get(key + Vector2i(dx, dy), []):
					if m == id:
						continue
					var dd := at.distance_squared_to(pos.call(m))
					if dd < OPEN_LINK * OPEN_LINK and dd > 4.0:
						near.append([dd, m])
		near.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
		var made := 0
		for pair: Array in near:
			if made >= OPEN_NEAREST:
				break
			var m: int = pair[1]
			if _graph.are_points_connected(id, m):
				made += 1
				continue
			var to: Vector2 = pos.call(m)
			if _clear_line(at, to, OPEN_LINK + 1.0):
				_graph.connect_points(id, m)
				made += 1



## Squares and open ground crossed by a lattice: a point every LATTICE m where the ground round it
## is open, linked to its neighbours and to the street corners near it in a clear line, so a way
## crosses a square instead of going round it (Riyadh's Masmak square is 80 m across, with streets
## only round its edges: bots on its south side were sent 700 m round to its north side).
const LATTICE := 16.0
const LATTICE_ON := true
func _open_lattice(add: Callable) -> void:
	var half := play_half() - Vector2(4, 4)
	var nx := floori(half.x * 2.0 / LATTICE)
	var ny := floori(half.y * 2.0 / LATTICE)
	var cell := {}
	for i in nx + 1:
		for j in ny + 1:
			var p := _play_centre - half + Vector2(i, j) * LATTICE
			var open := not _in_building(p)
			for k in 8:
				if not open:
					break
				open = not _in_building(p + Vector2.from_angle(TAU * k / 8.0) * LATTICE * 0.45)
			if open:
				cell[Vector2i(i, j)] = p
	if cell.is_empty():
		return
	var made := {}
	for key: Vector2i in cell:
		made[key] = add.call(cell[key])
		# (The streets first where they serve: across the open only where going round is long.)
		_graph.set_point_weight_scale(made[key], LATTICE_WEIGHT)
	# The street corners (and lattice points) by LATTICE cell, for the links to them below.
	var near_cells := {}
	for id in _graph.get_point_ids():
		var v := _graph.get_point_position(id)
		var c := Vector2i(floori(v.x / LATTICE), floori(v.z / LATTICE))
		if not near_cells.has(c):
			near_cells[c] = []
		near_cells[c].append(id)
	# The clear-line tests (nearly all of the lattice's time: Riyadh's took 1.7 s) run on worker
	# threads, each point's on its own, reading only the map; the links are then made here, in the
	# same order as one by one, so the graph is the same.
	_near(Vector2.ZERO)
	_in_a_car(Vector2.ZERO, 0.0)
	_lat_keys = cell.keys()
	_lat_cell = cell
	_lat_made = made
	_lat_near = near_cells
	_lat_pos = {}
	for id in _graph.get_point_ids():
		var v := _graph.get_point_position(id)
		_lat_pos[id] = Vector2(v.x, v.z)
	_lat_out = []
	_lat_out.resize(_lat_keys.size())
	var task := WorkerThreadPool.add_group_task(_lattice_tests_for, _lat_keys.size(), -1, true, "lattice")
	WorkerThreadPool.wait_for_group_task_completion(task)
	for i in _lat_keys.size():
		var key: Vector2i = _lat_keys[i]
		var ok: Array = (_lat_out[i] as Array)[0]
		for s in LATTICE_STEPS.size():
			if ok[s]:
				_graph.connect_points(made[key], made[key + LATTICE_STEPS[s]])
	# Each lattice point to the street corners within reach.
	for i in _lat_keys.size():
		var key: Vector2i = _lat_keys[i]
		var linked := 0
		for cand: Array in (_lat_out[i] as Array)[1]:
			var id: int = cand[0]
			if linked >= 4 or _graph.are_points_connected(id, made[key]):
				continue
			if cand[1]:
				_graph.connect_points(made[key], id)
				linked += 1
	_lat_keys = []
	_lat_cell = {}
	_lat_made = {}
	_lat_near = {}
	_lat_pos = {}
	_lat_out = []


const LATTICE_STEPS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]
var _lat_keys: Array = []
var _lat_cell := {}
var _lat_made := {}
var _lat_near := {}
var _lat_pos := {}
var _lat_out: Array = []


## One lattice point's tests, on a worker thread: [the 4 steps' links clear, [[street point, its
## link clear], ...] for every point near enough, in the order they are looked at].
func _lattice_tests_for(i: int) -> void:
	var key: Vector2i = _lat_keys[i]
	var p: Vector2 = _lat_cell[key]
	var ok := []
	for step: Vector2i in LATTICE_STEPS:
		ok.append(_lat_cell.has(key + step) and _wide_clear(p, _lat_cell[key + step], LATTICE * 1.5))
	var mine: int = _lat_made[key]
	var cands := []
	var c := Vector2i(floori(p.x / LATTICE), floori(p.y / LATTICE))
	for dx in [-1, 0, 1]:
		for dy in [-1, 0, 1]:
			for id: int in _lat_near.get(c + Vector2i(dx, dy), []):
				if id == mine:
					continue
				var v: Vector2 = _lat_pos[id]
				if v.distance_to(p) < LATTICE * 1.3:
					cands.append([id, _wide_clear(p, v, LATTICE * 1.4)])
	_lat_out[i] = [ok, cands]


const LATTICE_WEIGHT := 1.6
## A body's width clear along a-b: the line and its two sides LATTICE_SIDE m off it clear of
## footprints, and no market canopy's post within LATTICE_SIDE m of it (a line only clear down its
## middle passed a wall's corner a body caught on).
const LATTICE_SIDE := 0.7
func _wide_clear(a: Vector2, b: Vector2, longest: float) -> bool:
	var n := (b - a).orthogonal().normalized() * LATTICE_SIDE
	if not (_clear_line(a, b, longest) and _clear_line(a + n, b + n, longest) and _clear_line(a - n, b - n, longest)):
		return false
	for post in canopy_posts:
		if post.distance_to(Geometry2D.get_closest_point_to_segment(post, a, b)) < LATTICE_SIDE + 0.3:
			return false
	return true


const OPEN_LINK := 45.0
const OPEN_NEAREST := 6
const OPEN_ON := false
## The part of segment a-b inside the rectangle +-lim (Liang-Barsky); empty when outside.
static func _clip(a: Vector2, b: Vector2, lim: Vector2) -> Array:
	var t0 := 0.0
	var t1 := 1.0
	var d := b - a
	for k in 4:
		var p: float = [-d.x, d.x, -d.y, d.y][k]
		var q: float = [a.x + lim.x, lim.x - a.x, a.y + lim.y, lim.y - a.y][k]
		if absf(p) < 1e-9:
			if q < 0.0:
				return []
			continue
		var r := q / p
		if p < 0.0:
			t0 = maxf(t0, r)
		else:
			t1 = minf(t1, r)
		if t0 > t1:
			return []
	return [a + d * t0, a + d * t1]


## The way from `from` to `to` along the streets: the street corners to pass, then `to`.
func route(from: Vector3, to: Vector3, depth := 0) -> Array:
	if _graph.get_point_count() == 0:
		return [to]
	# (A guard: the ways in and out below call back here; never more than a few deep.)
	if depth > ROUTE_DEPTH:
		return _street_route(from, to, depth)
	# Into a house: along the streets to its door, then its own way in.
	# (Its spot, or a point on its way in past the street: the ground before a fort's gate, the
	# landmark's zone. The first house in house_spots' order, its spot before its way in.)
	for hit: Vector2i in _spot_hits(to):
		if hit.y == 0:
			continue
		var via: Array = (house_spots[hit.x] as Dictionary)["via"]
		var way: Array = route(from, via[0], depth + 1)
		way.pop_back()
		return way + (via if hit.y < 0 else via.slice(0, hit.y)) + [to]
	# Out of a house, or from the ground before a fort's gate: back out along its own way in first
	# (straight to the nearest street point went through the fort's wall, and bots and the story's
	# player stuck there).
	var hits := _spot_hits(from)
	var h := 0
	while h < hits.size():
		var hs: Dictionary = house_spots[hits[h].x]
		var via: Array = hs["via"]
		var k := -1
		# (Within half a metre, as the way in matches: 1.5 m took a street point by another
		# house's doorway for inside it, and a Cairo townsperson leaving a shelter stuck.)
		# Its spot first, else the first point on its way in past the street.
		var first_of := hits[h].x
		while h < hits.size() and hits[h].x == first_of:
			if hits[h].y < 0:
				k = via.size()
			elif hits[h].y >= 1 and k < 0:
				k = hits[h].y
			h += 1
		if k > mini(1, via.size() - 1):
			# Out to the first point past the street (outside the doorway, or before the fort's
			# gate), then on from there: its way in may start at a street point across the square,
			# 80 m the wrong way.
			var first := mini(1, via.size() - 1)
			var out_way: Array = via.slice(first, k)
			out_way.reverse()
			if out_way.is_empty() or (out_way.back() as Vector3).distance_to(via[first]) > 0.01:
				out_way.append(via[first])
			return out_way + route(via[first], to, depth + 1)
	# Inside an open house (in its footprint, not at its spot): to its room's spot first, then
	# out the same way (the story's player and bots went in after someone and stuck behind walls).
	# (Not from or to a point on a way in: its own first point can be inside a doorway, 0.6 m in,
	# and Cairo's landmark went round between the two for ever.)
	var room := _room_of(from) if not _on_a_way_in(from) else {}
	if not room.is_empty() and (room["to"] as Vector3).distance_to(from) >= 0.5:
		return [room["to"]] + route(room["to"], to, depth + 1)
	# Into one the same way: to its room's spot (through its doorway), then across to the point.
	var into := _room_of(to) if not _on_a_way_in(to) else {}
	if not into.is_empty() and (into["to"] as Vector3).distance_to(to) >= 0.5:
		return route(from, into["to"], depth + 1) + [to]
	return _street_route(from, to, depth)


## As route, also across squares and open ground (the bots' ways: see _open_lattice). Houses'
## and forts' ways in are the streets' (made before the lattice).
func route_open(from: Vector3, to: Vector3) -> Array:
	if _open_graph == null:
		return route(from, to)
	var streets_graph := _graph
	_graph = _open_graph
	var way := route(from, to)
	_graph = streets_graph
	return way


## Along the street graph from `from` to `to`, joining it where each can walk to it.
func _street_route(from: Vector3, to: Vector3, depth := 0) -> Array:
	var a := _entry(from)
	# Shut in (a fort's walled courtyard: no street point in a straight walk): to the nearest point
	# of a way in that is, and out along it.
	if a < 0 and depth <= ROUTE_DEPTH:
		# The nearest way-in point it can walk to straight: nearest first, the walk tried only
		# until one is clear (each tried in turn was 2 to 3 ms of a bot's thinking on a roof).
		# (Not where it already stands: going on from there called back here for ever.)
		var near: Array = []
		for hs: Dictionary in house_spots:
			for q: Vector3 in hs["via"]:
				var d := q.distance_to(from)
				if d > 0.5 and d < 80.0:
					near.append([d, near.size(), q])
		near.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0] or (x[0] == y[0] and x[1] < y[1]))
		var best := Vector3.INF
		for c: Array in near:
			if clear_walk(from, c[2]):
				best = c[2]
				break
		if best != Vector3.INF:
			return [best] + route(best, to, depth + 1)
		a = _graph.get_closest_point(from)
	if a < 0:
		a = _graph.get_closest_point(from)
	var b := _entry(to)
	if b < 0:
		b = _graph.get_closest_point(to)
	var path := _graph.get_point_path(a, b)
	# A point reached without a wall may sit on a bit of street cut off from the rest (Cairo's
	# route across the district came back empty): the nearest points then, as before.
	if path.is_empty() and (a != _graph.get_closest_point(from) or b != _graph.get_closest_point(to)):
		path = _graph.get_point_path(_graph.get_closest_point(from), _graph.get_closest_point(to))
	var out: Array = []
	for p in path:
		out.append(p)
	out.append(to)
	return out


## The open house (its house spot) whose footprint `p` is ROOM_DEPTH or more inside, nearest spot
## first; empty when `p` is outside, at a wall, or in a house nobody can enter.
const ROOM_DEPTH := 0.6
func _room_of(p: Vector3) -> Dictionary:
	var here := Vector2(p.x, p.z)
	# Well inside only: someone against a wall reads a few centimetres in (Cairo's townspeople
	# taking shelter were sent through walls to the nearest room).
	if inside_depth(here) < ROOM_DEPTH:
		return {}
	var own := PackedVector2Array()
	var own_box := Rect2()
	for e: Array in _near(here):
		if (e[0] as Rect2).has_point(here) and Geometry2D.is_point_in_polygon(here, e[1]):
			own = e[1]
			own_box = (e[0] as Rect2).grow(0.01)
			break
	if own.is_empty():
		return {}
	var room := {}
	# (The house's box first: the polygon test of all 700 houses' spots was 0.6 ms a route.)
	for hs: Dictionary in house_spots:
		var spot: Vector3 = hs["to"]
		var flat := Vector2(spot.x, spot.z)
		if not own_box.has_point(flat) or not Geometry2D.is_point_in_polygon(flat, own):
			continue
		if room.is_empty() or spot.distance_to(p) < (room["to"] as Vector3).distance_to(p):
			room = hs
	return room


const ROUTE_DEPTH := 4


## True when `p` is on a house's way in (its points, or its spot).
func _on_a_way_in(p: Vector3) -> bool:
	return not _spot_hits(p).is_empty()


## The houses' spots and way-in points within half a metre of `p`, as (index in house_spots, -1
## for its spot or the point's index in its "via"), by house then spot first, then way in. From a
## grid of them made on first use (and again when house_spots is another or grows): a route went
## through all 726 of Riyadh's houses' points three times, 1.5 ms a route here, and a frightened
## townsperson weighed eight routes.
var _spots_grid := {}
var _spots_grid_of: Array = []
var _spots_grid_size := -1
func _spot_hits(p: Vector3) -> Array[Vector2i]:
	if not is_same(_spots_grid_of, house_spots) or _spots_grid_size != house_spots.size():
		_spots_grid.clear()
		_spots_grid_of = house_spots
		_spots_grid_size = house_spots.size()
		for i in house_spots.size():
			var hs: Dictionary = house_spots[i]
			var pts: Array = [hs["to"]] + (hs["via"] as Array)
			for j in pts.size():
				var q: Vector3 = pts[j]
				var cell := Vector2i(floori(q.x), floori(q.z))
				if not _spots_grid.has(cell):
					_spots_grid[cell] = []
				(_spots_grid[cell] as Array).append(Vector2i(i, j - 1))
	var out: Array[Vector2i] = []
	var cx := floori(p.x)
	var cz := floori(p.z)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var list = _spots_grid.get(Vector2i(cx + dx, cz + dz))
			if list == null:
				continue
			for hit: Vector2i in list:
				var hs: Dictionary = house_spots[hit.x]
				var q: Vector3 = hs["to"] if hit.y < 0 else (hs["via"] as Array)[hit.y]
				if q.distance_to(p) < 0.5:
					out.append(hit)
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x or (a.x == b.x and a.y < b.y))
	return out


## The street point to join the graph at from `p`: the nearest one reached without walking through
## a building (the nearest of all can be behind a wall), among the ENTRY_TRIES nearest within
## ENTRY_REACH; -1 if none. Out past ENTRY_REACH from every point (open desert, far from the
## streets) the nearest, unchecked: no wall to look for that far out, and the checks cost.
const ENTRY_TRIES := 8
## (A walk is checked every half metre: a bot dropped 800 m out in the desert checked nine 800 m
## walks, about 4 ms here and 30 on a phone, a stutter each time; the answer then was the nearest
## point anyway.)
const ENTRY_REACH := 60.0
## The graph's points by ENTRY_REACH square (x, z), made once for each graph: _entry looked at
## every one of the bots' 2,300 points in script, twice for a route (4 ms of one bot's thinking in
## Baghdad, the match's worst tick). Remade if the graph has gained points.
var _entry_grids := {}
func _entry_candidates(p: Vector3) -> PackedInt64Array:
	var key := _graph.get_instance_id()
	var made: Array = _entry_grids.get(key, [])
	if made.is_empty() or int(made[0]) != _graph.get_point_count():
		var cells := {}
		for id: int in _graph.get_point_ids():
			var at := _graph.get_point_position(id)
			var c := Vector2i(floori(at.x / ENTRY_REACH), floori(at.z / ENTRY_REACH))
			if not cells.has(c):
				cells[c] = []
			(cells[c] as Array).append(id)
		for c: Vector2i in cells:
			cells[c] = PackedInt64Array(cells[c])
		made = [_graph.get_point_count(), cells]
		_entry_grids[key] = made
	var grid: Dictionary = made[1]
	var cx := floori(p.x / ENTRY_REACH)
	var cz := floori(p.z / ENTRY_REACH)
	var out := PackedInt64Array()
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var c := Vector2i(cx + dx, cz + dz)
			if grid.has(c):
				out.append_array(grid[c])
	return out


func _entry(p: Vector3) -> int:
	var nearest := _graph.get_closest_point(p)
	var nearest_at := _graph.get_point_position(nearest)
	if nearest_at.distance_to(p) > ENTRY_REACH or clear_walk(p, nearest_at):
		return nearest
	# (Only the points in use: those cut off from the main network are disabled, and one picked
	# here left Cairo's route across the district empty.)
	# (One pass keeping the nearest few, not a sort of every point: sorting the bots' 2,300-point
	# graph with a script comparison took several ms a call here.)
	var near_ids := PackedInt64Array()
	var near_d := PackedFloat32Array()
	var reach2 := ENTRY_REACH * ENTRY_REACH
	for id: int in _entry_candidates(p):
		if _graph.is_point_disabled(id):
			continue
		var d := _graph.get_point_position(id).distance_squared_to(p)
		if d > reach2 or (near_d.size() == ENTRY_TRIES and d >= near_d[ENTRY_TRIES - 1]):
			continue
		var at := near_d.size()
		while at > 0 and near_d[at - 1] > d:
			at -= 1
		near_ids.insert(at, id)
		near_d.insert(at, d)
		if near_d.size() > ENTRY_TRIES:
			near_ids.resize(ENTRY_TRIES)
			near_d.resize(ENTRY_TRIES)
	for id in near_ids:
		if clear_walk(p, _graph.get_point_position(id)):
			return id
	return -1


## How far inside a building `p` is (0 outside): the distance to the nearest wall.
func inside_depth(p: Vector2) -> float:
	if not _in_building(p):
		return 0.0
	var best := INF
	for e: Array in _near(p):
		if not (e[0] as Rect2).grow(0.5).has_point(p):
			continue
		var poly: PackedVector2Array = e[1]
		if not Geometry2D.is_point_in_polygon(p, poly):
			continue
		for i in poly.size():
			var q := Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % poly.size()])
			best = minf(best, p.distance_to(q))
	return best if best < INF else 0.0


## A body fits at `p`: outside every building and half a metre from its walls, and clear of the
## palms' and lamps' trunks (a spawn or walking point there would be stuck).
func _room_for_body(p: Vector2) -> bool:
	if _in_building(p) or _near_wall(p, p, 1.6):
		return false
	if _in_a_car(p, 0.6):
		return false
	for q: Vector2 in _props_grid.get(Vector2i(floori(p.x / 4.0), floori(p.y / 4.0)), []):
		if q.distance_squared_to(p) < 0.81:
			return false
	for e: Array in _near(p):
		if not (e[0] as Rect2).grow(0.6).has_point(p):
			continue
		var poly: PackedVector2Array = e[1]
		for i in poly.size():
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % poly.size()])) < 0.5:
				return false
	return true


## Shop signs (the owner's pictures, Arabic names of shops that do not exist: assets/ui/street/
## sign_NN.jpg) over the shut door of the house fronts on a street, as the
## old quarters' ground floors are shops (every such front in the fighting area; SIGN_SHARE 2 keeps
## one in two): centred over the door the facade draws in the middle of
## the longest wall, its width that of the door and a little more, as tall as the picture is.
## Not on an open house, nor where the front is not on a street. Drawn only (no collision).
const SIGN_SHARE := 1
const SIGN_DIR := "res://assets/ui/street/sign_%02d.jpg"
const SIGNS := 10
var signs_hung := 0
## Where each sign hangs and the way its wall faces ([Vector3, Vector2]), for tools.
var sign_spots: Array = []
func _shop_signs() -> void:
	signs_hung = 0
	sign_spots.clear()
	if server_only:
		return
	var by_sign := {}
	var gulf_signs := String(data.get("style", "")) == "gulf"
	for b: Dictionary in data["buildings"]:
		if String(b["kind"]) not in ["house", "commercial"] or OwnLandmarks.which(b) != "":
			continue
		var poly := _poly(b["poly"])
		var h: float = b["height"]
		if poly.size() < 3 or h < 3.0:
			continue
		# As the facades are drawn (their outward side is the left of each edge).
		if Geometry2D.is_polygon_clockwise(poly):
			poly.reverse()
		var n := poly.size()
		var longest := 0
		var longest_len := 0.0
		for k in n:
			var len_k := poly[k].distance_to(poly[(k + 1) % n])
			if len_k > longest_len:
				longest_len = len_k
				longest = k
		if longest_len < 3.0:
			continue
		var a := poly[longest]
		var e := poly[(longest + 1) % n] - a
		var dir := e / longest_len
		var mid := a + e * 0.5
		var out := Vector2(dir.y, -dir.x)
		# (The facade draws the door only on a wall whose outward side is this one: see _facade.)
		if Geometry2D.is_point_in_polygon(mid + out * 0.3, poly):
			continue
		if absf(mid.x - _play_centre.x) > area_half or absf(mid.y - _play_centre.y) > area_half:
			continue
		var hh := posmod(hash(Vector2i(roundi(mid.x * 10.0), roundi(mid.y * 10.0))), 1000)
		# (A house's own door between shops: the boards there are the shops', each by its goods.)
		var fl := clampi(int(b["levels"]), 1, 40)
		if OwnWares.signs_ready() and ((String(data.get("style", "")) == "maghrebi" and MaghrebiStyle.shops(self, poly, String(b["kind"]), h / fl))
				or (String(data.get("style", "")) == "cairene" and CaireneStyle.shops(self, fl, String(b["kind"]), h / fl))
				or (String(data.get("style", "")) == "damascene" and DamasceneStyle.shops(self, fl, String(b["kind"]), h / fl))):
			continue
		if hh % SIGN_SHARE != 0:
			continue
		# On a street: open ground out to 3 m; not an open house (its doorway is a real hole).
		if _in_building(mid + out * 1.2) or _in_building(mid + out * 3.0) or _by_a_door(mid + out * 1.2):
			continue
		var pick := (hh / SIGN_SHARE) % SIGNS + 1
		var aspect := 0.0
		# (Bur Dubai's and Deira's own signs: GulfStyle.SIGN_ATLAS.)
		if gulf_signs:
			pick = (hh / SIGN_SHARE) % GulfStyle.SIGN_UV.size() + 1
			aspect = GulfStyle.SIGN_ASPECT
		elif OwnWares.signs_ready():
			pick = (hh / SIGN_SHARE) % OwnWares.SIGN_COUNT + 1
			aspect = OwnWares.SIGN_ASPECT
		else:
			var tex: Texture2D = load(SIGN_DIR % pick)
			aspect = float(tex.get_width()) / tex.get_height()
		var width := minf(2.6, longest_len - 0.8)
		var height := minf(width / aspect, 1.1)
		# Over the door (2.3 m), under the roof.
		var bottom := minf(2.4, h - height - 0.15)
		if bottom < 2.32:
			continue
		# (Out past the plaster and the door's frame.)
		var at := Vector3(mid.x + out.x * 0.14, bottom + height * 0.5, mid.y + out.y * 0.14)
		var basis := Basis(Vector3.UP, atan2(out.x, out.y)) * Basis.from_scale(Vector3(width, height, 1.0))
		by_sign.get_or_add(pick, []).append(Transform3D(basis, at))
		sign_spots.append([at, out])
		signs_hung += 1
	_shopfront_signs(by_sign)
	# (No visibility range, as before: the camera's far plane ends them.)
	_atlas_signs(by_sign, 0.0, SIGN_CELL, "ShopSigns")


## The signs (SIGN_DIR's pictures by their number, 1 to SIGNS: [their places, a unit quad each]) as
## one mesh a cell `cell` metres across, every picture from the one atlas the Jeddah shops use
## (HijaziStyle.SIGN_ATLAS): a picture each was a draw call each, for each cell (Riyadh's
## Al-Batha drew 27 of them in one street view, Dec 13). Drawn to `far` metres from the cell's
## middle (0: as far as the camera sees). Named `prefix`_x_z.
const SIGN_CELL := 600.0
const SIGNS_SHADER := preload("res://scenes/maps/shop_signs.gdshader")
func _atlas_signs(by_pick: Dictionary, far: float, cell: float, prefix: String) -> void:
	var quad := QuadMesh.new()
	var arr := quad.get_mesh_arrays()
	var qv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var quv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var qi: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var tools := {}
	var counts := {}
	var gulf := String(data.get("style", "")) == "gulf"
	var uvs: Array = GulfStyle.SIGN_UV if gulf else HijaziStyle.SIGN_UV
	var own := not gulf and OwnWares.signs_ready()
	for pick: int in by_pick:
		var uv: Rect2 = OwnWares.sign_uv(pick - 1) if own else uvs[(pick - 1) % uvs.size()]
		for x: Transform3D in by_pick[pick]:
			var key := Vector2i(floori(x.origin.x / cell), floori(x.origin.z / cell))
			if not tools.has(key):
				var st0 := SurfaceTool.new()
				st0.begin(Mesh.PRIMITIVE_TRIANGLES)
				st0.set_custom_format(0, SurfaceTool.CUSTOM_R_FLOAT)
				tools[key] = st0
				counts[key] = 0
			var st: SurfaceTool = tools[key]
			var base: int = counts[key]
			var nrm := x.basis.z.normalized()
			# (The building it hangs on, behind it: it comes down with it, collapse.)
			var behind := x.origin - nrm * 0.6
			st.set_custom(0, Color(float(fall_at(Vector2(behind.x, behind.z)) + 1), 0.0, 0.0, 0.0))
			for k in qv.size():
				st.set_normal(nrm)
				st.set_uv(uv.position + quv[k] * uv.size)
				st.add_vertex(x * qv[k])
			for k in qi:
				st.add_index(base + k)
			counts[key] = base + qv.size()
	if tools.is_empty():
		return
	# (The StandardMaterial3D they were, brought down with their building: shop_signs.gdshader.)
	var m := ShaderMaterial.new()
	m.shader = SIGNS_SHADER
	m.set_shader_parameter("texture_albedo", OwnWares.signs_picture() if own else load(GulfStyle.SIGN_ATLAS if gulf else HijaziStyle.SIGN_ATLAS))
	# (Bur Dubai's and Deira's are lit boxes: a little glow of their own in the shade of the souk.)
	if gulf:
		m.set_shader_parameter("emission", Color(0.22, 0.22, 0.22))
		m.set_shader_parameter("glow", 1.0)
	for key: Vector2i in tools:
		var mi := MeshInstance3D.new()
		mi.name = "%s_%d_%d" % [prefix, key.x, key.y]
		mi.mesh = (tools[key] as SurfaceTool).commit()
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = far
		add_child(mi)


## What a lived-in street keeps by its walls (Poly Haven models, CC0): [model, weight, half size
## of its box for collision (zero: none, small enough to step past), along the wall (its long side
## turned along it), casts shadows]. By a doorway (1.3 to 3 m off): DOOR_CLUTTER instead.
const CLUTTER := [
	["wooden_crate_01", 14, Vector3(0.41, 0.17, 0.21), true, true],
	["wooden_crate_02", 8, Vector3(0.26, 0.22, 0.58), true, true],
	["old_military_crate", 8, Vector3(0.4, 0.13, 0.23), true, true],
	["Barrel_01", 9, Vector3(0.28, 0.44, 0.28), false, true],
	["barrel_03", 6, Vector3(0.32, 0.47, 0.32), false, true],
	["utility_box_01", 4, Vector3(0.26, 0.56, 0.22), true, true],
	["metal_jerrycan", 8, Vector3.ZERO, true, false],
	["trashbag", 10, Vector3.ZERO, false, false],
	["cardboard_box_01", 8, Vector3.ZERO, false, false],
	["old_tyre", 5, Vector3.ZERO, true, false],
	# (Poly Haven's, Nov 24: a souq's orange vegetable crate and a rusty bin, its lid off on the ground.)
	["plastic_crate_02", 7, Vector3.ZERO, true, false],
	["metal_trash_can", 5, Vector3(0.3, 0.45, 0.3), false, true],
]
const DOOR_CLUTTER := [
	["plastic_monobloc_chair_01", 10, Vector3.ZERO, false, false],
	["planter_pot_clay", 6, Vector3.ZERO, false, false],
	["ceramic_vase_02", 4, Vector3.ZERO, false, false],
]
## Parts of a model left out (its second variant, modelled beside the first).
const CLUTTER_SKIP := {"old_military_crate": ["_b"], "exterior_aircon_unit": ["_rusted"],
	"metal_trash_can": ["_can", "_can_lid", "_can_handle_left", "_can_handle_right"]}
## Models whose kept variant stands off the model's origin (its twin was beside it): centred.
const CLUTTER_CENTRE := ["metal_trash_can"]
## A spot by a wall every CLUTTER_STEP metres, taken about one time in CLUTTER_SHARE; drawn up to
## CLUTTER_FAR metres off by graphics level (low, medium, high, ultra; their shadows from high
## up). Air conditioners on the walls of houses at least 3.2 m tall, 2.3 m up.
const CLUTTER_STEP := 3.5
const CLUTTER_SHARE := 0.33
const CLUTTER_FAR := [25.0, 30.0, 45.0, 45.0]
const AIRCON_HEIGHT := 2.3

## Things set down by the walls (the owner: the streets looked empty and plain): crates, barrels,
## jerrycans, rubbish bags, boxes, an old tyre, a cabinet; a plastic chair or a pot by a doorway;
## air conditioners on house walls. Every few metres along each house's walls where a hash of the
## spot says so, against the wall, with 1.8 m of open ground in front (none in narrower lanes),
## clear of doorways, cars, palms and lamps and the city wall. The bigger ones are solid (a box
## each, on the server too), and kept off by spawns as the palms are. Built the same everywhere.
func _clutter() -> void:
	var picks := {}
	var body := StaticBody3D.new()
	body.set_meta("surface", 2)
	add_child(body)
	var solid := 0
	var sets := [CLUTTER, DOOR_CLUTTER]
	if String(data.get("style", "")) == "cairene":
		sets = CaireneStyle.clutter_sets(self, CLUTTER, DOOR_CLUTTER)
	for b: Dictionary in data["buildings"]:
		var kind: String = b["kind"]
		# (A landmark's arcade is no place for an air conditioner: one hung in the Qishla's arches.)
		if kind in ["mosque", "worship", "fort", "roof", "public", "landmark"] or OwnLandmarks.which(b) != "":
			continue
		var poly := _poly(b["poly"])
		if poly.size() < 3:
			continue
		if Geometry2D.is_polygon_clockwise(poly):
			poly.reverse()
		var h: float = b["height"]
		for i in poly.size():
			var a := poly[i]
			var e := poly[(i + 1) % poly.size()] - a
			var length := e.length()
			if length < 2.5:
				continue
			var dir := e / length
			var out := Vector2(dir.y, -dir.x)
			var t := 1.0
			while t < length - 1.0:
				var at := a + dir * t
				t += CLUTTER_STEP
				var hh := hash(Vector2i(roundi(at.x * 10.0), roundi(at.y * 10.0)))
				var front := at + out * 0.6
				if absf(front.x - _play_centre.x) > area_half or absf(front.y - _play_centre.y) > area_half:
					continue
				if _in_building(front) or _in_building(at + out * 1.8) or _near_wall(at, at + out * 1.8, 0.8):
					continue
				# High on the wall: an air conditioner now and then (it needs no room below).
				if h >= 3.2 and (hh / 13) % 100 < 9 and not _by_a_door(front) and not RiyadhCity.shop_wall(self, a, a + e):
					var face := atan2(out.x, out.y)
					_add_pick(picks, "exterior_aircon_unit", Transform3D(Basis(Vector3.UP, face), Vector3(at.x + out.x * 0.24, AIRCON_HEIGHT, at.y + out.y * 0.24)), false)
				if float(hh % 100) / 100.0 >= CLUTTER_SHARE:
					continue
				var door := _door_distance(front)
				if door < 1.3 or _in_a_car(front, 0.6) or not _room_for_body(front + out * 0.5):
					continue
				var set: Array = sets[1] if door < 3.0 else sets[0]
				var spec: Array = _weighted(set, hh / 101)
				var half: Vector3 = spec[2]
				var depth := maxf(half.z if not spec[3] else half.x, 0.2) if half != Vector3.ZERO else 0.25
				var spot := at + out * (depth + 0.06)
				# Its footprint's corners all in the open (at a corner or where houses meet, a
				# neighbour's wall can come within it).
				var along_half := (half.z if spec[3] else half.x) if half != Vector3.ZERO else 0.25
				var clear := true
				for q: Vector2 in [spot + dir * along_half + out * depth, spot - dir * along_half + out * depth,
						spot + dir * along_half - out * (depth - 0.03), spot - dir * along_half - out * (depth - 0.03), spot]:
					if _in_building(q):
						clear = false
				if not clear:
					continue
				var yaw := atan2(out.x, out.y) + (PI * 0.5 if spec[3] else 0.0) + (float((hh / 7) % 40) - 20.0) * 0.01
				var lift := 0.0
				if spec[0] == "old_tyre":
					# Stood on its edge, leant on the wall: its face to the street, not end on to it, and
					# up by half its height (the model's middle is at its hub: it was half in the ground).
					spot = at + out * 0.17
					yaw -= PI * 0.5
					lift = 0.29
				_add_pick(picks, spec[0], Transform3D(Basis(Vector3.UP, yaw), Vector3(spot.x, lift, spot.y)), spec[4])
				# Now and then a second crate on the first.
				if spec[0] == "wooden_crate_01" and (hh / 17) % 100 < 35:
					_add_pick(picks, spec[0], Transform3D(Basis(Vector3.UP, yaw + 0.12), Vector3(spot.x, half.y * 2.0, spot.y)), true)
					half.y *= 2.0
				_prop_spots.append(spot)
				clutter_spots.append([spot, half != Vector3.ZERO])
				var key := Vector2i(floori(spot.x / 4.0), floori(spot.y / 4.0))
				for gx in range(-1, 2):
					for gz in range(-1, 2):
						var k2 := key + Vector2i(gx, gz)
						if not _props_grid.has(k2):
							_props_grid[k2] = []
						(_props_grid[k2] as Array).append(spot)
				if half != Vector3.ZERO:
					var col := CollisionShape3D.new()
					var box := BoxShape3D.new()
					box.size = half * 2.0
					col.shape = box
					col.transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(spot.x, half.y, spot.y))
					body.add_child(col)
					solid += 1
	var cover_picks := {}
	var cover := _square_cover(cover_picks, body) + _pavement_cover(cover_picks, body)
	# (Riyadh's open ground that the grid left bare: scenes/maps/styles/riyadh_city.gd fill_cover.)
	if String(data.get("style", "")) == "najdi":
		cover += RiyadhCity.fill_cover(self, cover_picks, body)
	props["cover"] = cover
	solid += cover
	var count := 0
	for m: String in picks:
		count += (picks[m][0] as Array).size()
	props["clutter"] = count
	props["clutter_solid"] = solid
	var settings: Node = get_tree().root.get_node_or_null("Settings") if is_inside_tree() else null
	if server_only or (settings and "clutter" in settings.perf_off):
		return
	var level := clampi(int(settings.graphics) if settings else 1, 0, 3)
	for m: String in picks:
		var mesh := OwnWares.street_mesh(m)
		if mesh == null:
			mesh = MapKit.merged_mesh(m, CLUTTER_SKIP.get(m, []), m in CLUTTER_CENTRE)
		if mesh == null:
			push_warning("CityMap: clutter model missing: %s" % m)
			continue
		var xforms: Array[Transform3D] = []
		xforms.assign(picks[m][0])
		_instances(mesh, xforms, CLUTTER_FAR[level], picks[m][1] and level >= 2, 0.0, [], GRASS_CELL)
	# The cover groups seen from further off (they stand in the open: cover must be seen to be used).
	for m: String in cover_picks:
		var mesh: Mesh = _scanned_barrier() if m == "jersey" else (_sandbag_mesh() if m == "sandbag" else MapKit.merged_mesh(m, CLUTTER_SKIP.get(m, []), m in CLUTTER_CENTRE) if not m.begins_with("riyadh_cover_") else RiyadhCity.cover_mesh(m))
		if mesh == null:
			continue
		var xforms: Array[Transform3D] = []
		xforms.assign(cover_picks[m][0])
		_instances(mesh, xforms, COVER_FAR[level], level >= 1, 0.0, [], GRASS_CELL * 4.0)


## Groups set down in the open squares and yards of the fighting area (the owner: props over the
## streets and the squares, not in one place; the squares had nothing but grass): a sandbag wall,
## a pair of concrete barriers or a stack of military crates, each with a barrel. On a grid every
## COVER_STEP metres, about one spot in three by its place, where nothing is built within
## COVER_OPEN metres, at least COVER_OFF_STREET from every street's line (the bots' routes),
## clear of doorways, cars, other props and the no-combat buildings. Solid (a box per piece, on
## the server too): cover is the same for everyone. Returns how many groups.
const COVER_STEP := 13.0
const COVER_OPEN := 6.0
const COVER_OFF_STREET := 4.0
## How far off they are drawn by graphics level (low, medium, high, ultra), with shadows from medium.
const COVER_FAR := [70.0, 100.0, 140.0, 160.0]
## Each group's pieces: [model, x along the group, height, z across it, turn], its solid boxes:
## [centre x, centre y, centre z, size x, size y, size z].
const COVER_GROUPS := [
	{"pieces": [["sandbag", -0.7, 0.0, 0.0, 0.0], ["sandbag", 0.0, 0.0, 0.0, 0.0], ["sandbag", 0.7, 0.0, 0.0, 0.0],
		["sandbag", -0.35, 0.18, 0.0, 0.0], ["sandbag", 0.35, 0.18, 0.0, 0.0], ["sandbag", 1.05, 0.18, 0.0, 0.0],
		["sandbag", -0.7, 0.36, 0.0, 0.0], ["sandbag", 0.0, 0.36, 0.0, 0.0], ["sandbag", 0.7, 0.36, 0.0, 0.0],
		["sandbag", -0.35, 0.54, 0.0, 0.0], ["sandbag", 0.35, 0.54, 0.0, 0.0], ["sandbag", 1.05, 0.54, 0.0, 0.0],
		["Barrel_01", 1.95, 0.0, 0.1, 0.0]],
		"boxes": [[0.18, 0.37, 0.0, 2.3, 0.74, 0.48], [1.95, 0.44, 0.1, 0.56, 0.88, 0.56]]},
	{"pieces": [["jersey", -0.78, 0.0, 0.0, 0.0], ["jersey", 0.78, 0.0, 0.0, 0.0], ["barrel_03", 0.3, 0.0, -0.9, 0.0]],
		"boxes": [[0.0, 0.55, 0.0, 3.1, 1.1, 0.6], [0.3, 0.47, -0.9, 0.63, 0.93, 0.63]]},
	{"pieces": [["wooden_crate_01", 0.0, 0.0, 0.0, 0.0], ["wooden_crate_01", 0.05, 0.35, 0.0, 0.1], ["Barrel_01", -0.85, 0.0, 0.15, 0.0]],
		"boxes": [[0.0, 0.35, 0.0, 0.83, 0.7, 0.41], [-0.85, 0.44, 0.15, 0.56, 0.88, 0.56]]},
]
func _square_cover(picks: Dictionary, body: StaticBody3D) -> int:
	var made := 0
	# (The modern districts' open ground is wider, their squares and car parks bare: one spot in two
	# there, part 15's measure, tools/cover_exposure.gd.)
	var share := 2 if String(data.get("style", "")) == "gulf_modern" else 3
	var half := play_half()
	var x := _play_centre.x - half.x + COVER_STEP * 0.5
	while x < _play_centre.x + half.x:
		var z := _play_centre.y - half.y + COVER_STEP * 0.5
		while z < _play_centre.y + half.y:
			var h := hash(Vector2i(roundi(x), roundi(z)))
			var spot := Vector2(x, z) + Vector2(float(h % 300) / 100.0 - 1.5, float((h / 300) % 300) / 100.0 - 1.5)
			z += COVER_STEP
			if posmod(h / 90000, share) != 0 or not _open_square(spot) or in_no_combat(Vector3(spot.x, 0.0, spot.y)):
				continue
			if _put_cover(picks, body, spot, h):
				made += 1
		x += COVER_STEP
	# (Bur Dubai's and Deira's open ground besides: the squares off the souks, the wharves' backs,
	# 9% and 4% of their walkable ground with nothing to hide behind within 8 m, Dec 14.)
	if String(data.get("style", "")) == "gulf":
		for spot: Vector2 in GulfStyle.open_ground(self):
			var gh := hash(Vector2i(roundi(spot.x * 7.0), roundi(spot.y * 7.0)))
			_place_cover(picks, body, spot, COVER_GROUPS[posmod(gh / 7, COVER_GROUPS.size())], float(posmod(gh / 11, 628)) / 100.0)
			made += 1
	# (Jeddah's open lots and wide crossings: styles/hijazi.gd.)
	if String(data.get("style", "")) == "hijazi":
		for spot: Vector2 in HijaziStyle.open_ground(self):
			var oh := hash(Vector2i(roundi(spot.x * 7.0), roundi(spot.y * 7.0)))
			var at := HijaziStyle.open_cover_place(self, spot, float(posmod(oh / 11, 628)) / 100.0)
			if not at.is_empty():
				_place_cover(picks, body, at[0], COVER_GROUPS[posmod(oh / 7, COVER_GROUPS.size())], at[1])
				made += 1
	return made


## A cover group (COVER_GROUPS, by `h`) at `spot`, its pieces into `picks` and its boxes into
## `body`; kept in the props' grid. False where a Hijazi doorway is in its way.
func _put_cover(picks: Dictionary, body: StaticBody3D, spot: Vector2, h: int) -> bool:
	var group: Dictionary = COVER_GROUPS[posmod(h / 7, COVER_GROUPS.size())]
	# (Riyadh's own groups where they fit: scenes/maps/styles/riyadh_city.gd.)
	if String(data.get("style", "")) == "najdi":
		var own: Dictionary = RiyadhCity.cover_group(spot, h)
		if not own.is_empty():
			group = own
	var turn := float(posmod(h / 11, 628)) / 100.0
	if String(data.get("style", "")) == "hijazi" and HijaziStyle.on_a_door_way(self, spot, Vector2(cos(turn), -sin(turn))):
		return false
	_place_cover(picks, body, spot, group, turn)
	return true


## One cover group `group` set down at `spot` turned by `turn`: its pieces into `picks`, its solid
## boxes on `body`, and the spot kept for the props after it (_props_grid) and the bots.
func _place_cover(picks: Dictionary, body: StaticBody3D, spot: Vector2, group: Dictionary, turn: float) -> void:
	var basis := Basis(Vector3.UP, turn)
	for piece: Array in group["pieces"]:
		var at := Vector3(spot.x, 0.0, spot.y) + basis * Vector3(piece[1], 0.0, piece[3])
		_add_pick(picks, piece[0], Transform3D(Basis(Vector3.UP, turn + float(piece[4])), at + Vector3(0.0, piece[2], 0.0)), true)
	for bx: Array in group["boxes"]:
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(bx[3], bx[4], bx[5])
		col.shape = box
		col.transform = Transform3D(basis, Vector3(spot.x, 0.0, spot.y) + basis * Vector3(bx[0], 0.0, bx[2]) + Vector3(0.0, bx[1], 0.0))
		body.add_child(col)
	_prop_spots.append(spot)
	clutter_spots.append([spot, true])
	cover_spots.append(spot)
	var key := Vector2i(floori(spot.x / 4.0), floori(spot.y / 4.0))
	for gx in range(-1, 2):
		for gz in range(-1, 2):
			var k2 := key + Vector2i(gx, gz)
			if not _props_grid.has(k2):
				_props_grid[k2] = []
			(_props_grid[k2] as Array).append(spot)


## The modern districts' pavements (part 15: a third of Abu Dhabi's open ground stood more than 12 m
## from any cover, the old towns' a sixth): along every street PAVE_WIDE wide or more in the fighting
## area, every PAVE_STEP metres, one side then the other, about one spot in two by its place, a pair
## of the concrete barriers (as any Gulf city's roadworks and kerbs have them) on the pavement
## PAVE_OFF beyond the carriageway's edge, turned along the street; where nothing is built within
## PAVE_CLEAR (the walkway past it kept), off the other streets' lines, the doorways, the cars and
## the props. Returns how many.
const PAVE_WIDE := 10.0
const PAVE_STEP := 24.0
const PAVE_OFF := 2.4
const PAVE_CLEAR := 3.0


func _pavement_cover(picks: Dictionary, body: StaticBody3D) -> int:
	if String(data.get("style", "")) != "gulf_modern":
		return 0
	var made := 0
	var half := play_half()
	var area := Rect2(_play_centre - half, half * 2.0)
	var group: Dictionary = COVER_GROUPS[1]
	for st: Dictionary in data["streets"]:
		var w := float(st.get("width", 0.0))
		if w < PAVE_WIDE:
			continue
		var pts: Array = st["pts"]
		var side := 1.0
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var seg := b - a
			var length := seg.length()
			if length < PAVE_STEP * 0.5:
				continue
			var along := seg / length
			var across := Vector2(-along.y, along.x)
			var t := PAVE_STEP * 0.5
			while t < length - 4.0:
				var on := a + along * t
				t += PAVE_STEP
				side = -side
				var spot := on + across * side * (w * 0.5 + PAVE_OFF)
				var h := hash(Vector2i(roundi(spot.x), roundi(spot.y)))
				if posmod(h / 7919, 2) != 0 or not area.has_point(spot) or not _open_pavement(spot):
					continue
				_place_cover(picks, body, spot, group, -along.angle())
				made += 1
	return made


func _open_pavement(p: Vector2) -> bool:
	if _in_building(p) or _in_water(p) or _by_a_door(p) or _in_a_car(p, 2.5) or in_no_combat(Vector3(p.x, 0.0, p.y)):
		return false
	for k in 8:
		if _in_building(p + Vector2.from_angle(k * PI / 4.0) * PAVE_CLEAR):
			return false
	for q: Vector2 in _props_grid.get(Vector2i(floori(p.x / 4.0), floori(p.y / 4.0)), []):
		if q.distance_to(p) < 4.0:
			return false
	# (Off every street's line but its own carriageway's edge: not across a side street's mouth.)
	for st: Dictionary in data["streets"]:
		var pts: Array = st["pts"]
		var r := maxf(float(st.get("width", 6.0)) * 0.5 + 1.0, COVER_OFF_STREET)
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) < r:
				return false
	return true

## The concrete road barrier as it stands in the street: Poly Haven's scan (Concrete Road Barrier 02,
## CC0, 1.56 m long, 1.11 m high, 0.44 m thick), its light copy (tools/models/lite_mesh.gd: 1488
## triangles of its 23822, its own scanned textures, its LODs under that). The owner on his phone,
## Nov 24: "the game's level is still 5%": the 16-triangle block below stood in for it until then.
## The block when the copy is missing.
## Its scan's concrete toned down (BARRIER_TONE times its own colours): under the cities' noon sun
## and exposure its pale grey clipped to flat white, no texture left on it, the barriers across
## Riyadh's streets drawn as white slabs (Dec 18, every tier).
const BARRIER_LITE := "res://assets/models/concrete_road_barrier_02/concrete_road_barrier_02_lite.res"
const BARRIER_TONE := Color(0.7, 0.68, 0.65)
var _barrier_scan: Mesh
func _scanned_barrier() -> Mesh:
	if _barrier_scan == null:
		if ResourceLoader.exists(BARRIER_LITE):
			var scan := (load(BARRIER_LITE) as Mesh).duplicate() as ArrayMesh
			for i in scan.get_surface_count():
				var mat := scan.surface_get_material(i) as BaseMaterial3D
				if mat:
					mat = mat.duplicate() as BaseMaterial3D
					mat.albedo_color = mat.albedo_color * BARRIER_TONE
					scan.surface_set_material(i, mat)
			_barrier_scan = scan
		else:
			_barrier_scan = _jersey_mesh()
	return _barrier_scan


## One concrete road barrier, our own (Poly Haven's is 61 k triangles; this is 16): 1.5 m long,
## 1.1 m high, sloped from a 0.6 m foot to a 0.2 m top, a red and white band on both faces.
var _jersey: ArrayMesh
func _jersey_mesh() -> ArrayMesh:
	if _jersey:
		return _jersey
	_tint = Color.WHITE
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bands := SurfaceTool.new()
	bands.begin(Mesh.PRIMITIVE_TRIANGLES)
	var l := Vector2(-0.74, 0.0)
	var r := Vector2(0.74, 0.0)
	var along := Vector2(0.0, 1.0)
	for sgn: float in [-1.0, 1.0]:
		var foot := along * 0.3 * sgn
		var top := along * 0.1 * sgn
		var p0 := Vector3(l.x + foot.x, 0, l.y + foot.y)
		var p1 := Vector3(r.x + foot.x, 0, r.y + foot.y)
		var p2 := Vector3(r.x + top.x, 1.1, r.y + top.y)
		var p3 := Vector3(l.x + top.x, 1.1, l.y + top.y)
		if sgn > 0.0:
			_quad(st, PackedVector3Array(), p0, p1, p2, p3)
		else:
			_quad(st, PackedVector3Array(), p1, p0, p3, p2)
		var face := along * sgn
		_opening(bands, face * 0.19, Vector2(-face.y, face.x), face, 1.4, 0.55, 0.2, Color(0.75, 0.12, 0.1) if sgn > 0.0 else Color(0.92, 0.92, 0.9))
	_quad(st, PackedVector3Array(), Vector3(l.x, 1.1, -0.1), Vector3(r.x, 1.1, -0.1), Vector3(r.x, 1.1, 0.1), Vector3(l.x, 1.1, 0.1))
	for x: float in [-0.74, 0.74]:
		var n := Vector3(signf(x), 0, 0)
		_face(st, Vector3(x, 0.55, 0.0), n, Vector3.UP, 0.2, 0.55, Color.WHITE)
	_jersey = st.commit()
	_jersey.surface_set_material(0, MapKit.pbr("concrete_wall_008", 2.0, "1k", Color(0.82, 0.8, 0.76)))
	var band_mat := StandardMaterial3D.new()
	band_mat.vertex_color_use_as_albedo = true
	band_mat.vertex_color_is_srgb = true
	band_mat.roughness = 0.7
	bands.set_material(band_mat)
	bands.commit(_jersey)
	return _jersey


## One sandbag, our own: a burlap pillow 0.7 x 0.42 m and 0.18 m high, fuller at the middle than at
## its top and bottom (36 triangles; the cement sack it replaced had a maker's print on it).
var _sandbag: ArrayMesh
func _sandbag_mesh() -> ArrayMesh:
	if _sandbag:
		return _sandbag
	_tint = Color.WHITE
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Three rings: the foot and the top drawn in, the middle full.
	var rings := [[0.0, 0.3, 0.17], [0.09, 0.35, 0.21], [0.18, 0.29, 0.15]]
	for k in 2:
		var lo: Array = rings[k]
		var hi: Array = rings[k + 1]
		var a := [Vector3(-lo[1], lo[0], -lo[2]), Vector3(lo[1], lo[0], -lo[2]), Vector3(lo[1], lo[0], lo[2]), Vector3(-lo[1], lo[0], lo[2])]
		var b := [Vector3(-hi[1], hi[0], -hi[2]), Vector3(hi[1], hi[0], -hi[2]), Vector3(hi[1], hi[0], hi[2]), Vector3(-hi[1], hi[0], hi[2])]
		for i in 4:
			var j := (i + 1) % 4
			_quad(st, PackedVector3Array(), a[j], a[i], b[i], b[j])
	for cap: Array in [rings[0], rings[2]]:
		var y: float = cap[0]
		var up := y > 0.0
		var c := [Vector3(-cap[1], y, -cap[2]), Vector3(cap[1], y, -cap[2]), Vector3(cap[1], y, cap[2]), Vector3(-cap[1], y, cap[2])]
		if up:
			_quad(st, PackedVector3Array(), c[3], c[2], c[1], c[0])
		else:
			_quad(st, PackedVector3Array(), c[0], c[1], c[2], c[3])
	st.generate_normals()
	_sandbag = st.commit()
	_sandbag.surface_set_material(0, MapKit.pbr("hessian_230", 0.5, "1k", Color(0.74, 0.64, 0.47)))
	return _sandbag


## Open ground for a cover group: nothing built within COVER_OPEN metres (eight ways round), off
## the streets' lines, clear of doorways, cars and the props already set down.
func _open_square(p: Vector2) -> bool:
	if _in_building(p) or _near_street_line(p, COVER_OFF_STREET) or _by_a_door(p) or _in_a_car(p, 3.0):
		return false
	# (Not afloat: sandbags and barrels stood out on Tripoli's old harbour, its water no building.)
	if _in_water(p) or _in_water(p + Vector2(COVER_OPEN, 0.0)) or _in_water(p - Vector2(COVER_OPEN, 0.0)) \
			or _in_water(p + Vector2(0.0, COVER_OPEN)) or _in_water(p - Vector2(0.0, COVER_OPEN)):
		return false
	for k in 8:
		if _in_building(p + Vector2.from_angle(k * PI / 4.0) * COVER_OPEN):
			return false
	for q: Vector2 in _props_grid.get(Vector2i(floori(p.x / 4.0), floori(p.y / 4.0)), []):
		if q.distance_to(p) < 4.0:
			return false
	return true


static func _add_pick(picks: Dictionary, model: String, xf: Transform3D, shadows: bool) -> void:
	if not picks.has(model):
		picks[model] = [[], shadows]
	(picks[model][0] as Array).append(xf)


## One of `set`'s entries by its weight (entry[1]), from the number `n`.
static func _weighted(set: Array, n: int) -> Array:
	var total := 0
	for s: Array in set:
		total += int(s[1])
	var r := absi(n) % total
	for s: Array in set:
		r -= int(s[1])
		if r < 0:
			return s
	return set[0]


## Cars parked along the wide streets (12 m or more), as every street in these cities has them:
## at the kerb on either side, every 12 m where a hash of the spot says so (about 40%), clear of
## doorways, buildings and the props (palms, lamps); none on footways or lanes. A sedan or a pickup
## (our own simple shapes, no makes), in the common colours. Solid (a box each, on the server
## too: cover is the same for everyone), so it is built the same on every machine.
func _parked_cars() -> void:
	var body := StaticBody3D.new()
	# (The cars' bodies are metal: bullets clink off them with sparks.)
	body.set_meta("surface", 4)
	add_child(body)
	var sedans: Array[Transform3D] = []
	var pickups: Array[Transform3D] = []
	var sedan_cols: Array[Color] = []
	var pickup_cols: Array[Color] = []
	var paints := [Color(0.92, 0.92, 0.9), Color(0.92, 0.92, 0.9), Color(0.7, 0.71, 0.72), Color(0.12, 0.12, 0.13),
		Color(0.8, 0.74, 0.6), Color(0.45, 0.47, 0.5), Color(0.5, 0.12, 0.1), Color(0.2, 0.26, 0.38)]
	# (A city may bring its own street's paints and share of pickups, data "car_paints" and
	# "pickup_in": one car in that many is a pickup.)
	if data.has("car_paints"):
		paints = data["car_paints"]
	var pickup_in := int(data.get("pickup_in", 4))
	# (Baghdad's own: white and silver, the orange taxis, BaghdadiStyle.CAR_PAINTS.)
	if String(data.get("style", "")) == "baghdadi":
		paints = BaghdadiStyle.CAR_PAINTS
	# (Tripoli's and Algiers' small cars, parked along the narrower streets of the old towns too:
	# white, silver and grey, a dark blue, a faded red; Algiers' yellow taxis.)
	var narrowest := 12.0
	if String(data.get("style", "")) == "maghrebi":
		narrowest = MaghrebiStyle.CAR_STREET
		paints = MaghrebiStyle.car_paints(String(data.get("city", "")))
	# (Deira's and Bur Dubai's lanes, 7 to 12 m, are lined with cars too, one side, half up on the
	# kerb: GulfStyle.LANE_CARS, round the fighting area only.)
	var gulf_lanes := String(data.get("style", "")) == "gulf"
	var lane_area := Rect2(_play_centre - play_half(), play_half() * 2.0).grow(GulfStyle.LANE_CARS)
	# (One car at `spot`, pointing along `dir`, turned round when `flip`: its model, paint and body.)
	# (A car park's cars apart, `lot`: drawn as the real models nearer, as a lot holds a hundred.)
	var lot_sets: Array = [[] as Array[Transform3D], [] as Array[Transform3D], [] as Array[Color], [] as Array[Color]]
	var park := func(spot: Vector2, dir: Vector2, h: int, flip: bool, lot := false) -> void:
		var pickup := (h / 100) % pickup_in == 0
		var half := Vector2(2.6 if pickup else 2.3, 0.95)
		cars.append([spot, dir, half.x, half.y])
		var basis := Basis(Vector3.UP, atan2(-dir.x, -dir.y) + (PI if flip else 0.0))
		var xf := Transform3D(basis, Vector3(spot.x, 0.0, spot.y))
		var paint: Color = paints[(h / 7) % paints.size()]
		if lot:
			(lot_sets[1 if pickup else 0] as Array[Transform3D]).append(xf)
			(lot_sets[3 if pickup else 2] as Array[Color]).append(paint)
		elif pickup:
			pickups.append(xf)
			pickup_cols.append(paint)
		else:
			sedans.append(xf)
			sedan_cols.append(paint)
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.9, 1.45, half.x * 2.0)
		col.shape = box
		col.transform = Transform3D(basis, Vector3(spot.x, 0.72, spot.y))
		body.add_child(col)
	var si := -1
	for st: Dictionary in data["streets"]:
		si += 1
		var w := float(st["width"])
		var hijazi_lane := String(data.get("style", "")) == "hijazi" and w < 12.0 and HijaziStyle.parks_on(st)
		var gulf_lane := gulf_lanes and w >= 7.0 and w < 12.0 and String(st["kind"]) != "service"
		var lane := hijazi_lane or gulf_lane
		if (w < narrowest and not lane) or String(st["kind"]) in ["footway", "path", "steps", "pedestrian", "living_street"]:
			continue
		var pts: Array = st["pts"]
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var d := a.distance_to(b)
			if d < 8.0:
				continue
			if gulf_lane and not (lane_area.has_point(a) or lane_area.has_point(b)):
				continue
			var dir := (b - a) / d
			var side := Vector2(dir.y, -dir.x)
			var t := 4.0
			while t < d - 4.0:
				var sides: Array = [-1.0, 1.0]
				if hijazi_lane:
					sides = [1.0]
				elif gulf_lane:
					sides = [1.0 if si % 2 == 0 else -1.0]
				for sgn: float in sides:
					var spot := a + dir * t + side * sgn * (w * 0.5 - (0.85 if gulf_lane else 1.15))
					var h := hash(Vector2i(roundi(spot.x * 4.0), roundi(spot.y * 4.0)))
					if h % 100 >= 40:
						continue
					if absf(spot.x) > _half.x - 3.0 or absf(spot.y) > _half.y - 3.0 or _by_a_door(spot):
						continue
					if String(data.get("style", "")) == "hijazi" and HijaziStyle.on_a_door_way(self, spot, dir):
						continue
					var clear := true
					# (Past a pickup's ends, 2.6 m from its middle: at 2.4 one stood its back corner in a
					# house in Baghdad.)
					for q: Vector2 in [spot + dir * 2.7, spot - dir * 2.7, spot + side * 1.1, spot - side * 1.1]:
						if _in_building(q) or _in_a_car(q, 0.4):
							clear = false
							break
					for q: Vector2 in _props_grid.get(Vector2i(floori(spot.x / 4.0), floori(spot.y / 4.0)), []):
						if q.distance_to(spot) < 3.0:
							clear = false
					if not clear:
						continue
					park.call(spot, dir, h, sgn < 0.0 and (h / 400) % 2 == 0)
				t += 12.0
	# (Tripoli's and Algiers' car parks: a car in most of their bays, MaghrebiStyle.lot_bays.)
	if String(data.get("style", "")) in ["maghrebi", "cairene"]:
		for bay: Array in MaghrebiStyle.lot_bays(self):
			var spot: Vector2 = bay[0]
			var h := hash(Vector2i(roundi(spot.x * 4.0), roundi(spot.y * 4.0)))
			if h % 100 >= MaghrebiStyle.LOT_FULL or _in_a_car(spot, 0.3) or _by_a_door(spot):
				continue
			park.call(spot, bay[1], h, (h / 400) % 2 == 0, true)
	props["cars"] = cars.size()
	_car_sets = [sedans, sedan_cols, pickups, pickup_cols, lot_sets]


## The parked cars kept by _parked_cars, drawn once the styles have added theirs (Downtown Cairo's
## and Khartoum's taxis: CaireneStyle.street_life).
var _car_sets: Array = []
## The minibuses the styles park: [places, colours] (CaireneStyle._park).
var parked_buses: Array = [[] as Array[Transform3D], [] as Array[Color]]
func _draw_parked_cars() -> void:
	if server_only or _car_sets.is_empty():
		return
	var sedans: Array[Transform3D] = _car_sets[0]
	var sedan_cols: Array[Color] = _car_sets[1]
	var pickups: Array[Transform3D] = _car_sets[2]
	var pickup_cols: Array[Color] = _car_sets[3]
	var lot_sets: Array = _car_sets[4]
	_car_sets = []
	# Near: the real sedan and pickup (Comrade1280's car pack, CC BY 4.0, about 6 thousand triangles
	# each: the owner, Nov 2, "the cars realistic, their graphics a little higher"); past CAR_DETAIL
	# the light CarModel shapes, so a street of a hundred cars stays light for phones.
	# (In CAR_CELL squares: a range is measured to its square's middle, and in CHUNK squares a car
	# 5 m off was still drawn as the far shape.)
	# (On low the real models' shadows are cast by their light shapes, one surface: the four of
	# each real model cast apart, 20 shadow draws of parked cars down Al-Azhar Street, Dec 16.)
	var low := _gfx_level() == 0
	# (The modern Gulf cities' long straight roads lined with cars (and Downtown Cairo's and Khartoum's): their far shapes to CAR_FAR_MODERN,
	# a street view there drew 27 batches of them to 160 m.)
	var car_far := CAR_FAR_MODERN if String(data.get("style", "")) in ["gulf_modern", "najdi"] or CaireneStyle.modern_streets(self) else 160.0
	# (Our own saloons and pickup, each city its share of old saloons: CarModel.parked_sets.)
	var classics := int(CarModel.CLASSICS.get(String(data.get("style", "")), 25))
	for set: Array in CarModel.parked_sets(sedans, sedan_cols, false, classics) + CarModel.parked_sets(pickups, pickup_cols, true):
		_instances(set[0], set[2], CAR_DETAIL, not low, 0.0, set[3], CAR_CELL)
		if low:
			_instances(set[1], set[2], CAR_DETAIL, true, 0.0, set[3], CAR_CELL, 0.0, true)
		_instances(set[1], set[2], car_far, true, 0.0, set[3], CAR_CELL, CAR_DETAIL)
	# (Our own minibus where Downtown Cairo's and Khartoum's streets park one.)
	if not (parked_buses[0] as Array).is_empty():
		var buses: Array[Transform3D] = parked_buses[0]
		var bus_cols: Array[Color] = parked_buses[1]
		var bus := CarModel.own_mesh("minibus")
		var bus_far := CarModel.own_mesh("minibus", true)
		_instances(bus, buses, CAR_DETAIL, not low, 0.0, bus_cols, CAR_CELL)
		if low:
			_instances(bus_far, buses, CAR_DETAIL, true, 0.0, bus_cols, CAR_CELL, 0.0, true)
		_instances(bus_far, buses, car_far, true, 0.0, bus_cols, CAR_CELL, CAR_DETAIL)
	# (The car parks': the real models to MaghrebiStyle.LOT_DETAIL only. Tripoli's, three hundred
	# bays, drew 1.6 million triangles from its edge with the street's CAR_DETAIL.)
	var lot_sedans: Array[Transform3D] = lot_sets[0]
	var lot_pickups: Array[Transform3D] = lot_sets[1]
	var lot_sedan_cols: Array[Color] = lot_sets[2]
	var lot_pickup_cols: Array[Color] = lot_sets[3]
	if not lot_sedans.is_empty() or not lot_pickups.is_empty():
		# (Their light shapes cast a shadow to LOT_SHADOW only, and are gone past LOT_FAR.)
		var near := MaghrebiStyle.LOT_DETAIL
		var shade := MaghrebiStyle.LOT_SHADOW
		var far := minf(car_far, MaghrebiStyle.LOT_FAR)
		# (The real models in LOT_CELL squares: in CAR_CELL ones, measured to the square's middle, a
		# car 25 m off was drawn as the real one.)
		var cell := MaghrebiStyle.LOT_CELL
		# (On low: the real models nearer, no shadows, and nothing past LOT_FAR_LOW; a full car park
		# cost +84 draw calls and +277k triangles from inside it.)
		if _gfx_level() == 0:
			near = MaghrebiStyle.LOT_DETAIL_LOW
			shade = near
			far = minf(far, MaghrebiStyle.LOT_FAR_LOW)
		for set: Array in CarModel.parked_sets(lot_sedans, lot_sedan_cols, false, classics) + CarModel.parked_sets(lot_pickups, lot_pickup_cols, true):
			_instances(set[0], set[2], near, true, 0.0, set[3], cell)
			if shade > near:
				_instances(set[1], set[2], shade, true, 0.0, set[3], cell, near)
			_instances(set[1], set[2], far, false, 0.0, set[3], CAR_CELL, shade)
		# (Past that, two boxes each to the streets' car_far: a car not drawn still stops shots.)
		_instances(MaghrebiStyle.far_car(false), lot_sedans, car_far, false, 0.0, lot_sedan_cols, MaghrebiStyle.FAR_CAR_CELL, far)
		_instances(MaghrebiStyle.far_car(true), lot_pickups, car_far, false, 0.0, lot_pickup_cols, MaghrebiStyle.FAR_CAR_CELL, far)


## The real cars are drawn this near (metres); beyond, the light shapes.
const CAR_DETAIL := 45.0
const CAR_CELL := 20.0
const CAR_FAR_MODERN := 110.0


## True when `p` is within `margin` of a parked car's footprint.
func _in_a_car(p: Vector2, margin: float) -> bool:
	# (The cars by CAR_GRID cells, made again when more are parked: every car was asked, for each of
	# thousands of places tried while the district is built.)
	if _car_grid_count != cars.size():
		_car_grid.clear()
		for c: Array in cars:
			var k := Vector2i(floori((c[0] as Vector2).x / CAR_GRID), floori((c[0] as Vector2).y / CAR_GRID))
			if not _car_grid.has(k):
				_car_grid[k] = []
			(_car_grid[k] as Array).append(c)
		_car_grid_count = cars.size()
	var cell := Vector2i(floori(p.x / CAR_GRID), floori(p.y / CAR_GRID))
	var near: Array = []
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			near.append_array(_car_grid.get(cell + Vector2i(dx, dz), []))
	for c: Array in near:
		var to: Vector2 = p - (c[0] as Vector2)
		if to.length() > 4.0:
			continue
		var along: Vector2 = c[1]
		if absf(to.dot(along)) < float(c[2]) + margin and absf(to.cross(along)) < float(c[3]) + margin:
			return true
	return false


## Inside a house: within a building's footprint with a ceiling over `pos` (on its roof is
## outside). Footsteps there sound on tile.
func indoors(pos: Vector3) -> bool:
	var here := Vector2(pos.x, pos.z)
	if not _in_building(here):
		return false
	# An open house's inside is under its ceiling or its upper floor.
	for e: Array in _near(here):
		if (e[2] as Dictionary).get("entered", false) and (e[0] as Rect2).has_point(here) and Geometry2D.is_point_in_polygon(here, e[1]) and pos.y < float((e[2] as Dictionary)["height"]) - 0.5:
			return true
	# Something overhead within 9 m: looked for upwards, and downwards from 9 m up. (In Cairo's narrow
	# 14 m houses, upward rays met the ceiling at 3.4 m or not by their length alone: 6 m yes, 8 m no,
	# 10 m yes.)
	var space := get_world_3d().direct_space_state
	var up := PhysicsRayQueryParameters3D.create(pos + Vector3(0, 0.4, 0), pos + Vector3(0, 9.0, 0), 1)
	if not space.intersect_ray(up).is_empty():
		return true
	var down := PhysicsRayQueryParameters3D.create(pos + Vector3(0, 9.0, 0), pos + Vector3(0, 0.4, 0), 1)
	return not space.intersect_ray(down).is_empty()


## Whether `pos` stands on one of the open houses' rugs (clients, where they are laid): a step
## there is soft and carries less far (Range._footsteps). Rugs looked up in RUG_CELL squares.
const RUG_CELL := 8.0
var _rug_grid := {}
func on_rug(pos: Vector3) -> bool:
	if _rugs.is_empty():
		return false
	if _rug_grid.is_empty():
		for i in _rugs.size():
			var o := _rugs[i].origin
			# (A rug is at most 4.4 by 3 m: its half-diagonal reaches 2.7 m from its middle.)
			for x in range(floori((o.x - 2.7) / RUG_CELL), floori((o.x + 2.7) / RUG_CELL) + 1):
				for z in range(floori((o.z - 2.7) / RUG_CELL), floori((o.z + 2.7) / RUG_CELL) + 1):
					(_rug_grid.get_or_add(Vector2i(x, z), []) as Array).append(i)
	for i: int in _rug_grid.get(Vector2i(floori(pos.x / RUG_CELL), floori(pos.z / RUG_CELL)), []):
		var l := _rugs[i].affine_inverse() * pos
		if absf(l.x) <= 0.5 and absf(l.z) <= 0.5 and l.y > -0.3 and l.y < 0.8:
			return true
	return false


func _in_building(p: Vector2) -> bool:
	for e: Array in _near(p):
		if (e[0] as Rect2).grow(0.5).has_point(p) and Geometry2D.is_point_in_polygon(p, e[1]):
			return true
	return false


## The buildings ([bounds, footprint]) whose bounds touch the grid cell of `p`: a grid of
## GRID-metre cells built once, so a test looks at a handful of buildings, not all of them (the
## whole list made Cairo take 22 s to build).
func _near(p: Vector2) -> Array:
	if _boxes.is_empty():
		for b: Dictionary in data["buildings"]:
			if String(b["kind"]) == "roof":
				continue
			var poly := _poly(b["poly"])
			var box := Rect2(poly[0], Vector2.ZERO)
			for q in poly:
				box = box.expand(q)
			# (The building itself last: told apart by identity, as the twice-mapped ones are alike.)
			var e := [box, poly, b]
			_boxes.append(e)
			var g := box.grow(1.0)
			for gx in range(floori(g.position.x / GRID), floori(g.end.x / GRID) + 1):
				for gz in range(floori(g.position.y / GRID), floori(g.end.y / GRID) + 1):
					var key := Vector2i(gx, gz)
					if not _grid.has(key):
						_grid[key] = []
					(_grid[key] as Array).append(e)
	return _grid.get(Vector2i(floori(p.x / GRID), floori(p.y / GRID)), [])


# --- Helpers ------------------------------------------------------------------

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


static func _area(poly: PackedVector2Array) -> float:
	var a := 0.0
	for i in poly.size():
		a += poly[i].cross(poly[(i + 1) % poly.size()])
	return a * 0.5


# --- Collapse (the shelling) ----------------------------------------------------

## What the shelling can bring down: every building but the houses of worship (closed, never
## fought in) and the forts (landmarks), none under FALL_LEAST metres. A street canopy ("roof")
## is not hit itself: it comes down with a building it lies on (it stood over one's roof in
## Riyadh, left in the air when the building under it fell).
const FALL_KINDS_NOT := ["mosque", "worship", "fort"]
const FALL_LEAST := 2.5
## How long a building takes to come down (s), the texels a row of collapse_tex holds.
const FALL_SECS := 4.5
const FALL_TEX_W := 128
const FALL_FORMAT := Mesh.ARRAY_CUSTOM_R_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
## The heap it leaves: this share of its height, between RUBBLE_LEAST and RUBBLE_MOST metres, and
## spilling RUBBLE_SPILL metres past its walls into the street.
const RUBBLE_SHARE := 0.2
const RUBBLE_LEAST := 1.3
const RUBBLE_MOST := 5.0
const RUBBLE_SPILL := 1.6
## Broken pieces strewn on and round the heap (a building's walls in chunks), most and least.
const RUBBLE_CHUNKS := [18, 34]
## The heap's rings out from its middle: [share of the way to its walls, share of its height,
## how much each point's height may differ].
const RUBBLE_RINGS := [[1.0, 0.0, 0.0], [0.86, 0.38, 0.45], [0.66, 0.7, 0.35], [0.46, 0.92, 0.3], [0.24, 1.0, 0.35]]
## Broken stubs of its walls left standing, at its corners farthest out.
const RUBBLE_STUBS := 4
## Small broken pieces strewn over the heap (and four more a metre of the building's height).
const RUBBLE_GRAVEL := 50
## And one more piece every so many square metres of its footprint (a big block's heap as strewn
## as a house's), the small ones RUBBLE_GRAVEL_MOST at most (12 triangles each).
const RUBBLE_CHUNK_AREA := 18.0
const RUBBLE_GRAVEL_AREA := 3.0
const RUBBLE_GRAVEL_MOST := 450
## Medium and up: at most 160 * 11 rim triangles, 104 * 20 fragments,
## 18 * 24 for exposed bars and 450 * 4 small stones, on one surface.
const RUBBLE_RIM_MAX := 160
const RUBBLE_PLATES_MAX := 80
const RUBBLE_BAR_INTERVAL := 6

## A building starting to come down (every side): its number, its middle on the ground and height.
signal building_falls(id: int, centre: Vector3, height: float)
## Its heap solid now (every side).
signal heap_solid(id: int)

## Every building that can fall, by its number (the CUSTOM0 its vertices carry, less one):
## [footprint, height, first collision vertex, past its last, middle (x, z), collision chunk,
## wall material].
var falls: Array = []
## Down (its number: true), and coming down (its number: [seconds in, the side it leans to]).
var fallen := {}
var _falling := {}
var _fall_img: Image
var _fall_tex: ImageTexture
## All the buildings' collision triangles as built, and the bodies of those that can fall, one by
## CHUNK square (rebuilt without a fallen one: a few hundred triangles, not the district's).
var _solid_faces := PackedVector3Array()
var _fall_bodies := {}
var _fall_chunk := {}
var _rubble := {}


## The building being built now (its number for the shelling, or -1): its proxy carries it too.
var _fall_cur := -1
var _fall_by_corner := {}


## Building entry `b`'s number for the shelling (-1: it cannot fall).
func fall_of(b: Dictionary) -> int:
	return int(_fall_by_corner.get(Vector2(b["poly"][0][0], b["poly"][0][1]), -1))


## A proxy's chunk and rim tools: what comes next is building `id`'s (CUSTOM0, collapse.gdshaderinc).
static func _fall_tag(chunk: SurfaceTool, rim: SurfaceTool, id: int) -> void:
	for st: SurfaceTool in [chunk, rim]:
		if st:
			st.set_custom(0, Color(float(id + 1), 0.0, 0.0, 0.0))


## Building `b` about to be built (its collision from `faces`' end): its number for the shelling,
## or -1 if it cannot fall.
func _open_fall(b: Dictionary, poly: PackedVector2Array, h: float, faces: PackedVector3Array, c: Vector2, mat: Material) -> int:
	if String(b["kind"]) in FALL_KINDS_NOT or h < FALL_LEAST:
		return -1
	falls.append([poly, h, faces.size(), -1, c, Vector2i(floori(c.x / CHUNK), floori(c.y / CHUNK)), mat, String(b["kind"]) == "roof"])
	return falls.size() - 1


## The last building's collision ends here.
func _close_fall(faces: PackedVector3Array) -> void:
	if not falls.is_empty() and int(falls[falls.size() - 1][3]) < 0:
		falls[falls.size() - 1][3] = faces.size()


static func _has_fall_tags(arrays: Array) -> bool:
	return arrays.size() > Mesh.ARRAY_CUSTOM0 and arrays[Mesh.ARRAY_CUSTOM0] is PackedFloat32Array and not (arrays[Mesh.ARRAY_CUSTOM0] as PackedFloat32Array).is_empty()


## Every building's collision: [footprint, first vertex in the faces, past its last, its number
## for the shelling or -1].
var _parts: Array = []


func _open_part(poly: PackedVector2Array, faces: PackedVector3Array, fall_id: int) -> void:
	_parts.append([poly, faces.size(), -1, fall_id])


func _close_part(faces: PackedVector3Array) -> void:
	if not _parts.is_empty() and int(_parts[_parts.size() - 1][2]) < 0:
		_parts[_parts.size() - 1][2] = faces.size()


## Buildings this close (m) are one block: their collision in one body. (One body a CHUNK square
## left a seam where two buildings meet: a player sliding along a wall stuck at the corner where a
## fort met the houses beside it, Dubai, Dec 20.)
const BLOCK_TOUCH := 0.4


## The buildings' collision: each block of buildings that touch (BLOCK_TOUCH) in one body, so no
## two bodies meet where a player walks; the rest (what no building owns) in one more. A fallen
## building's block is rebuilt without it (_block_faces), the others as they were.
func _solid_buildings(faces: PackedVector3Array) -> void:
	_solid_faces = faces
	var blocks := _blocks()
	var rest := PackedVector3Array()
	var from := 0
	for k in _parts.size():
		rest.append_array(faces.slice(from, int(_parts[k][1])))
		from = int(_parts[k][2])
	rest.append_array(faces.slice(from))
	_solid_body(rest)
	for id in falls.size():
		var key: Vector2i = falls[id][5]
		if not _fall_chunk.has(key):
			_fall_chunk[key] = []
		(_fall_chunk[key] as Array).append(id)
	for b in blocks.size():
		var members: Array = blocks[b]
		_block_parts.append(members)
		for k: int in members:
			var fid := int(_parts[k][3])
			if fid >= 0:
				falls[fid].append(b)
		_fall_bodies[b] = _solid_body(_block_faces(b))
		_block_most = maxi(_block_most, _block_faces(b).size() / 3)
	set_meta("building_blocks", [blocks.size(), _block_most])


var _block_parts: Array = []
## The most triangles a block's body holds (rebuilt when one of its buildings falls).
var _block_most := 0


## The buildings in blocks: lists of _parts indices whose footprints come within BLOCK_TOUCH.
func _blocks() -> Array:
	var n := _parts.size()
	var parent := range(n)
	var find := func(x: int) -> int:
		var r := x
		while parent[r] != r:
			r = parent[r]
		while parent[x] != r:
			var nx: int = parent[x]
			parent[x] = r
			x = nx
		return r
	var boxes: Array[Rect2] = []
	var grid := {}
	const CELL := 25.0
	for k in n:
		var poly: PackedVector2Array = _parts[k][0]
		var box := Rect2(poly[0], Vector2.ZERO)
		for q in poly:
			box = box.expand(q)
		box = box.grow(BLOCK_TOUCH)
		boxes.append(box)
		for gx in range(floori(box.position.x / CELL), floori(box.end.x / CELL) + 1):
			for gz in range(floori(box.position.y / CELL), floori(box.end.y / CELL) + 1):
				var cell := Vector2i(gx, gz)
				for other: int in grid.get(cell, []):
					if find.call(other) == find.call(k) or not boxes[other].intersects(box):
						continue
					var grown := Geometry2D.offset_polygon(poly, BLOCK_TOUCH)
					if not grown.is_empty() and not Geometry2D.intersect_polygons(grown[0], _parts[other][0]).is_empty():
						parent[find.call(other)] = find.call(k)
				if not grid.has(cell):
					grid[cell] = []
				(grid[cell] as Array).append(k)
	var groups := {}
	for k in n:
		var r: int = find.call(k)
		if not groups.has(r):
			groups[r] = []
		(groups[r] as Array).append(k)
	return groups.values()


## Block `b`'s standing buildings' triangles.
func _block_faces(b: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for k: int in _block_parts[b]:
		var fid := int(_parts[k][3])
		if fid >= 0 and (fallen.has(fid) or _falling.has(fid)):
			continue
		out.append_array(_solid_faces.slice(int(_parts[k][1]), int(_parts[k][2])))
	return out


## Building `id`'s block's body rebuilt (it or a building of its block fell, or stands again).
func _rebuild_block(id: int) -> void:
	if falls[id].size() <= 8:
		return
	var b := int(falls[id][8])
	var body: CollisionShape3D = _fall_bodies.get(b)
	if body:
		var left := _block_faces(b)
		(body.shape as ConcavePolygonShape3D).set_faces(left)
		body.disabled = left.is_empty()


func _solid_body(f: PackedVector3Array) -> CollisionShape3D:
	var body := StaticBody3D.new()
	body.set_meta("surface", 2)
	add_child(body)
	var shape := CollisionShape3D.new()
	var trimesh := ConcavePolygonShape3D.new()
	trimesh.set_faces(f)
	# Solid from both sides: a wall or roof wound the other way must still stop people and rays.
	trimesh.backface_collision = true
	shape.shape = trimesh
	shape.disabled = f.is_empty()
	body.add_child(shape)
	return shape


## Every side: building `id` starts to come down, leaning towards `lean` (radians), `already`
## seconds in (a late joiner's view of one down before: FALL_SECS or more). Its walls stop
## nothing from the first moment (whoever was on its roof comes down with it); its heap is solid
## once it lies there.
func collapse(id: int, lean: float, already := 0.0) -> void:
	if id < 0 or id >= falls.size() or fallen.has(id) or _falling.has(id):
		return
	var f: Array = falls[id]
	_falling[id] = [already, lean]
	if f[7]:
		SouqLight.canopy_falls(self)
	# (The street canopies lying on it come down with it.)
	if not f[7]:
		var grown := Geometry2D.offset_polygon(f[0], 1.0)
		for other: int in _fall_chunk.get(f[5], []):
			if falls[other][7] and not grown.is_empty() and Geometry2D.is_point_in_polygon(falls[other][4], grown[0]):
				collapse(other, lean, already)
	var key: Vector2i = f[5]
	var prof := OS.get_environment("WOW_FALL_PROFILE") == "1"
	var t := Time.get_ticks_usec()
	var marks: Array = []
	_rebuild_block(id)
	if prof: marks.append(["block", Time.get_ticks_usec() - t]); t = Time.get_ticks_usec()
	_rebuild_carried(id)
	if prof: marks.append(["carried", Time.get_ticks_usec() - t]); t = Time.get_ticks_usec()
	if not f[7]:
		_doors_down(id, true)
		_shapes_down(id, true)
		if not server_only and not shutter_bays.is_empty():
			set_shutters(_shutter_mood)
	if prof: marks.append(["doors", Time.get_ticks_usec() - t]); t = Time.get_ticks_usec()
	# (What it hid is seen now: its chunk's occluder goes.)
	var occ := get_node_or_null("Occluder_%d_%d" % [key.x, key.y])
	if occ:
		occ.queue_free()
	if not server_only:
		_fall_box(id)
		_fall_texel(id, maxf(already / FALL_SECS, 0.001), lean)
		_fall_tex.update(_fall_img)
		if prof: marks.append(["tex", Time.get_ticks_usec() - t]); t = Time.get_ticks_usec()
		if not f[7]:
			# (Its heap is laid out a frame later, one a frame: not in the frame its walls go.)
			if already >= FALL_SECS:
				_rubble_heap(id)
			else:
				_heaps_due.append(id)
			if prof: marks.append(["heap", Time.get_ticks_usec() - t]); t = Time.get_ticks_usec()
			_hide_props_on(id)
			if prof: marks.append(["props", Time.get_ticks_usec() - t]); t = Time.get_ticks_usec()
	if prof:
		print("FALL PROFILE %d %s" % [id, " ".join(marks.map(func(m: Array) -> String: return "%s=%.1f" % [m[0], m[1] / 1000.0]))])
	building_falls.emit(id, Vector3(f[4].x, 0.0, f[4].y), float(f[1]))
	if already >= FALL_SECS:
		_falls_step(0.0)


## The buildings coming down, a frame on.
var _heaps_due: Array[int] = []
func _falls_step(dt: float) -> void:
	if not _heaps_due.is_empty():
		var due: int = _heaps_due.pop_front()
		if (_falling.has(due) or fallen.has(due)) and not _rubble.has(due):
			_rubble_heap(due)
	for id: int in _falling.keys():
		var st: Array = _falling[id]
		st[0] = float(st[0]) + dt
		var p := minf(float(st[0]) / FALL_SECS, 1.0)
		if not server_only:
			_fall_texel(id, maxf(p, 0.001), float(st[1]))
			var heap: Node3D = _rubble.get(id)
			if heap:
				# (The heap rises as the walls come down into it: it starts as they reach the ground.)
				heap.scale = Vector3(1.0, maxf(smoothstep(0.25, 1.0, p), 0.01), 1.0)
		if p >= 1.0:
			# (Its heap if it is still to lay: never a building down without one.)
			if not server_only and not falls[id][7] and not _rubble.has(id):
				_heaps_due.erase(id)
				_rubble_heap(id)
			_falling.erase(id)
			fallen[id] = true
			if not falls[id][7]:
				_rubble_solid(id)
	if _fall_tex:
		_fall_tex.update(_fall_img)


## collapse_box grown round building `id` (and the way it may lean: its height a little).
var _fall_rect := Rect2()
func _fall_box(id: int) -> void:
	var poly: PackedVector2Array = falls[id][0]
	var r := Rect2(poly[0], Vector2.ZERO)
	for p in poly:
		r = r.expand(p)
	r = r.grow(float(falls[id][1]) * 0.2 + 2.0)
	_fall_rect = r if _fall_rect.size == Vector2.ZERO else _fall_rect.merge(r)
	RenderingServer.global_shader_parameter_set("collapse_box", Vector4(_fall_rect.position.x, _fall_rect.position.y, _fall_rect.end.x, _fall_rect.end.y))


func _fall_texel(id: int, p: float, lean: float) -> void:
	if _fall_img == null:
		_fall_img = Image.create(FALL_TEX_W, maxi(1, ceili(float(falls.size()) / FALL_TEX_W)), false, Image.FORMAT_RGBAF)
		_fall_tex = ImageTexture.create_from_image(_fall_img)
		RenderingServer.global_shader_parameter_set("collapse_tex", _fall_tex)
		RenderingServer.global_shader_parameter_set("collapse_on", 1.0)
	_fall_img.set_pixel(id % FALL_TEX_W, id / FALL_TEX_W, Color(p, 0.0, float(falls[id][1]), lean))


## Building `id`'s footprint as rings out from its middle: [middle, points along its edges about
## every 2.5 m].
func _rubble_ring(id: int) -> Array:
	var poly: PackedVector2Array = falls[id][0]
	var c: Vector2 = falls[id][4]
	var ring := PackedVector2Array()
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var n := maxi(1, ceili(a.distance_to(b) / 2.5))
		for k in n:
			ring.append(a.lerp(b, float(k) / n))
	return [c, ring]


## The heap a building leaves: a low mound over its footprint spilling into the street, lumpy,
## its broken walls strewn on it, in the building's own wall material (its shader works in the
## world's coordinates: the same plaster, broken). Grows as the walls come down (_falls_step).
func _rubble_heap(id: int) -> void:
	var h: float = falls[id][1]
	var top := clampf(h * RUBBLE_SHARE, RUBBLE_LEAST, RUBBLE_MOST)
	var rr := _rubble_ring(id)
	var c: Vector2 = rr[0]
	var ring: PackedVector2Array = rr[1]
	var detailed := _gfx_level() >= Quality.MEDIUM
	if detailed:
		# Resample only this visual copy. The collider always uses the original footprint.
		var dense := PackedVector2Array()
		var count := mini(ring.size() * 2, RUBBLE_RIM_MAX)
		for i in count:
			var t := float(i) * ring.size() / count
			var k := floori(t)
			dense.append(ring[k].lerp(ring[(k + 1) % ring.size()], t - k))
		ring = dense
	var rng := RandomNumberGenerator.new()
	rng.seed = id * 7919 + 17
	# The heap's ground (broken stone and grit, RUBBLE_GROUND) and its pieces (the building's own walls).
	var ground := SurfaceTool.new()
	ground.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st := ground if detailed else SurfaceTool.new()
	if detailed:
		# Flat faces, with shade, grain, steel and dust coverage in the four colour channels.
		st.set_smooth_group(-1)
		st.set_color(Color(0.8, 1.0, 0.0))
	else:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_color(Color(0.74, 0.71, 0.67, 0.0))
	# Rings from the spill at the ground past the walls to the crown, each point pushed in or out
	# and raised or lowered of its own: a lumpy heap, not a dune.
	var rings: Array = []
	for r: Array in RUBBLE_RINGS:
		var pts := PackedVector3Array()
		for p: Vector2 in ring:
			var out := (p - c)
			if detailed:
				# Bound relief in metres even for very tall or long buildings.
				var jitter := rng.randf_range(0.7, 1.5) if r[0] == 1.0 else rng.randf_range(-0.28, 0.28)
				var q := c + out * float(r[0]) + out.normalized() * jitter
				var bump := minf(0.72, top * 0.32)
				var up := top * float(r[1]) + rng.randf_range(-bump, bump)
				pts.append(Vector3(q.x, up if r[1] > 0.0 else CURB_H + 0.02, q.y))
				continue
			var reach := float(r[0]) * (1.0 + rng.randf_range(-0.12, 0.12))
			var at := c + out * reach + (out.normalized() * RUBBLE_SPILL * rng.randf_range(0.5, 1.3) if r[0] == 1.0 else Vector2.ZERO)
			var y := top * float(r[1]) * (1.0 + rng.randf_range(-float(r[2]), float(r[2])))
			pts.append(Vector3(at.x, y if r[1] > 0.0 else -0.05, at.y))
		rings.append(pts)
	var crown := Vector3(c.x, top * 0.9, c.y)
	for k in rings.size() - 1:
		var lo: PackedVector3Array = rings[k]
		var hi: PackedVector3Array = rings[k + 1]
		for i in lo.size():
			var j := (i + 1) % lo.size()
			var out := (lo[i] + lo[j]) * 0.5 - Vector3(c.x, 0.0, c.y)
			out = Vector3(out.x, (out.length() * 0.6), out.z)
			if detailed:
				var base_y := top * (float(RUBBLE_RINGS[k][1]) + float(RUBBLE_RINGS[k + 1][1])) * 0.5
				var rise := (lo[i].y + lo[j].y + hi[i].y + hi[j].y) * 0.25 - base_y
				ground.set_color(Color(clampf(0.73 + rise * 0.64, 0.39, 1.0), 1.0, 0.0))
			_rubble_tri(ground, lo[i], lo[j], hi[j], out)
			_rubble_tri(ground, lo[i], hi[j], hi[i], out)
	if detailed:
		# One shared edge per neighbouring strip. Fade the dust back into the actual street.
		var rim: PackedVector3Array = rings[0]
		var toe := PackedVector3Array()
		for v in rim:
			var ray := Vector3(v.x - c.x, 0.0, v.z - c.y).normalized()
			var p := v + ray * rng.randf_range(1.5, 3.0)
			p.y = 0.025
			toe.append(p)
		for k in rim.size():
			var i := k
			var j := (k + 1) % rim.size()
			if (toe[i] - rim[i]).cross(rim[j] - rim[i]).y > 0.0:
				i = j
				j = k
			for v: Vector3 in [rim[i], toe[i], rim[j], rim[j], toe[i], toe[j]]:
				ground.set_color(Color(0.79, 0.24, 0.0, 1.0 if v.y > 0.1 else 0.0))
				ground.add_vertex(v)
		ground.set_color(Color(0.87, 1.0, 0.0))
	var last: PackedVector3Array = rings[rings.size() - 1]
	for i in last.size():
		_rubble_tri(ground, last[i], last[(i + 1) % last.size()], crown)
	# What is left of its walls: a broken stub at each of its corners (up to RUBBLE_STUBS), the
	# wall's own thickness, standing out of the heap to a jagged height.
	var poly: PackedVector2Array = falls[id][0]
	var corners := range(poly.size())
	corners.sort_custom(func(a: int, b: int) -> bool: return (poly[a] - c).length() > (poly[b] - c).length())
	for n in mini(RUBBLE_STUBS, corners.size()):
		var i: int = corners[n]
		var a := poly[i]
		for side: int in [-1, 1]:
			var b := poly[(i + side + poly.size()) % poly.size()]
			var along := (b - a).normalized()
			var len := minf(a.distance_to(b) * 0.6, rng.randf_range(2.0, 5.0))
			var tall := minf(h * 0.5, rng.randf_range(top * 0.7, top + 1.8))
			var basis := Basis(Vector3.UP, -Vector2(along.x, along.y).angle()).rotated(Vector3(along.x, 0.0, along.y), rng.randf_range(-0.1, 0.1))
			var inward := (c - a).normalized() * 0.18
			# (Broken off in steps, highest at the corner: three pieces, each shorter and lower.)
			var from_a := 0.0
			for step in 3:
				var piece: float = len * [0.45, 0.33, 0.22][step]
				var up: float = tall * [1.0, rng.randf_range(0.55, 0.8), rng.randf_range(0.25, 0.5)][step]
				var mid: Vector2 = a + along * (from_a + piece * 0.5) + inward
				var tr := Transform3D(basis, Vector3(mid.x, up * 0.5 - 0.2, mid.y))
				_rubble_box(st, tr, Vector3(piece, up, 0.32), &"wall" if detailed else &"", step == 1 and side == 1)
				from_a += piece
	# The broken floors and walls: slabs and blocks lying about on the heap and round it, tilted,
	# some on end.
	var area := absf(_area(falls[id][0]))
	var chunks := rng.randi_range(RUBBLE_CHUNKS[0], RUBBLE_CHUNKS[1]) + int(h * 1.5) + int(area / RUBBLE_CHUNK_AREA)
	var mesh: ArrayMesh
	if detailed:
		# Sample real triangles of the irregular heap so the broken plates touch the ground.
		chunks = mini(ceili(chunks * 0.65), RUBBLE_PLATES_MAX)
		var gravel := mini(RUBBLE_GRAVEL + int(h * 4.0) + int(area / RUBBLE_GRAVEL_AREA), RUBBLE_GRAVEL_MOST)
		for n in chunks + gravel:
			var level := mini(int(rng.randf() * rng.randf() * rings.size()), rings.size() - 2)
			var i := rng.randi_range(0, ring.size() - 1)
			var j := (i + 1) % ring.size()
			var a: Vector3 = rings[level][i]
			var b: Vector3 = rings[level + 1][j]
			var edge: Vector3 = rings[level][j] if rng.randf() < 0.5 else rings[level + 1][i]
			var at := edge.lerp(a.lerp(b, rng.randf()), sqrt(rng.randf()))
			var piece: Vector3
			if n < chunks:
				piece = Vector3(rng.randf_range(1.4, 3.5), rng.randf_range(0.18, 0.42), rng.randf_range(0.7, 2.1))
			else:
				piece = Vector3(rng.randf_range(0.18, 0.68), rng.randf_range(0.12, 0.42), rng.randf_range(0.2, 0.65))
			var rot := Basis.from_euler(Vector3(rng.randf_range(-0.7, 0.7), rng.randf() * TAU, rng.randf_range(-0.7, 0.7)))
			_rubble_box(st, Transform3D(rot, at), piece, &"slab" if n < chunks else &"chip", n % RUBBLE_BAR_INTERVAL == 0)
		st.generate_normals()
		mesh = st.commit()
		mesh.surface_set_material(0, _rubble_ground(falls[id][6]))
	else:
		for n in chunks:
			var p: Vector2 = ring[rng.randi() % ring.size()]
			var share := rng.randf_range(0.05, 1.15)
			var at2 := c + (p - c) * share
			var y := _rubble_height(top, share)
			var slab := rng.randf() < 0.4
			var size := Vector3(rng.randf_range(1.5, 3.5), rng.randf_range(0.2, 0.35), rng.randf_range(1.0, 2.5)) if slab \
				else Vector3(rng.randf_range(0.4, 1.6), rng.randf_range(0.3, 1.0), rng.randf_range(0.4, 1.4))
			var tilt := 0.9 if slab else 0.6
			var basis := Basis.from_euler(Vector3(rng.randf_range(-tilt, tilt), rng.randf() * TAU, rng.randf_range(-tilt, tilt)))
			_rubble_box(st, Transform3D(basis, Vector3(at2.x, y + size.y * 0.15, at2.y)), size)
		# Broken stone and plaster all over it: the heap's surface rough at a step's scale.
		for n in mini(RUBBLE_GRAVEL + int(h * 4.0) + int(area / RUBBLE_GRAVEL_AREA), RUBBLE_GRAVEL_MOST):
			var p: Vector2 = ring[rng.randi() % ring.size()]
			var share := sqrt(rng.randf()) * 1.05
			var at3 := c + (p - c) * share
			var size := Vector3(rng.randf_range(0.2, 0.7), rng.randf_range(0.15, 0.45), rng.randf_range(0.2, 0.7))
			_rubble_box(st, Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.7, 0.7), rng.randf() * TAU, rng.randf_range(-0.7, 0.7))), Vector3(at3.x, _rubble_height(top, share), at3.y)), size)
		ground.generate_normals()
		st.generate_normals()
		mesh = ground.commit()
		mesh.surface_set_material(0, _rubble_ground(falls[id][6]))
		st.commit(mesh)
		mesh.surface_set_material(1, falls[id][6] if falls[id][6] != null else _rubble_material())
	var mi := MeshInstance3D.new()
	mi.name = "Rubble_%d" % id
	mi.mesh = mesh
	if detailed:
		# Receive shadows. Crevices are shaded in the mesh, without redrawing debris per sun split.
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3(1.0, 0.01, 1.0)
	add_child(mi)
	_rubble[id] = mi


func _rubble_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward := Vector3.UP) -> void:
	# (Wound to face up and out: Godot draws the clockwise side.)
	if (b - a).cross(c - a).dot(outward) > 0.0:
		var t := b
		b = c
		c = t
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


func _rubble_box(st: SurfaceTool, t: Transform3D, size: Vector3, kind := &"", bars := false) -> void:
	# (Each piece a shade of its own, some dark with soot and shade, some pale broken plaster: the
	# heap reads as broken pieces, not one surface.)
	var shade := 0.55 + fposmod(sin(t.origin.dot(Vector3(12.9898, 78.233, 37.719))) * 43758.5453, 1.0) * 0.45
	var h := size * 0.5
	if kind == &"chip":
		# Four faces per stone, with the base partly buried.
		st.set_color(Color(shade * 0.94, 0.64, 0.0))
		var left := t * Vector3(-h.x, -h.y, h.z)
		var right := t * Vector3(h.x, -h.y, h.z)
		var back := t * Vector3(0, -h.y, -h.z)
		var apex := t * Vector3(h.x * (shade - 0.75), h.y, 0)
		_rubble_tri(st, left, right, apex, t.basis.z)
		_rubble_tri(st, back, left, apex, -t.basis.x)
		_rubble_tri(st, right, back, apex, t.basis.x)
		_rubble_tri(st, right, left, back, -t.basis.y)
		return
	if kind != &"":
		# A sheared slab with snapped corners and darker, rougher fracture faces.
		var bottom := PackedVector3Array()
		var upper := PackedVector3Array()
		var cut := 0.28 + (shade - 0.55) * 1.1
		for p: Vector2 in [Vector2(-1, -cut), Vector2(-cut, -1), Vector2(1, -1), Vector2(1, cut), Vector2(cut, 1), Vector2(-1, 1)]:
			bottom.append(t * Vector3(p.x * h.x, -h.y, p.y * h.z))
			upper.append(t * Vector3((p.x * 0.94 + 0.04) * h.x, h.y * (0.85 - p.x * 0.16 + p.y * 0.11), p.y * h.z))
		for i in 6:
			var j := (i + 1) % 6
			var out := bottom[i].lerp(upper[j], 0.5) - t.origin
			st.set_color(Color(shade * (0.88 if i % 3 == 0 else 0.64), 0.87, 0.0))
			_rubble_tri(st, bottom[i], upper[i], upper[j], out)
			_rubble_tri(st, bottom[i], upper[j], bottom[j], out)
		for i in range(1, 5):
			st.set_color(Color(shade, 0.34, 0.0))
			_rubble_tri(st, upper[0], upper[i], upper[i + 1], t.basis.y)
			st.set_color(Color(shade * 0.56, 0.43, 0.0))
			_rubble_tri(st, bottom[0], bottom[i + 1], bottom[i], -t.basis.y)
		if bars:
			# Twin bent bars embedded in the concrete. Two connected triangular prisms per bar.
			st.set_color(Color(0.69, 0.1, 1.0))
			var upright := kind == &"wall"
			var axis := t.basis.y if upright else t.basis.x
			var across := t.basis.x if upright else t.basis.z
			var bend := axis.cross(across)
			var start := t.origin + axis * (h.y * 0.63 if upright else h.x * 0.68)
			var gap := minf(0.22, (h.x if upright else h.z) * 0.45)
			var section := [across * 0.027, bend * 0.023 - across * 0.013, -bend * 0.023 - across * 0.013]
			for side: int in [-1, 1]:
				var root := start + across * side * gap
				var elbow := root + axis * (1.02 + 0.1 * side)
				var end := elbow + axis * (0.32 + 0.42 * shade) + bend * (shade - 0.5) + across * side * 0.17
				for i in 3:
					var a: Vector3 = section[i]
					var b: Vector3 = section[(i + 1) % 3]
					_rubble_tri(st, root + a, elbow + a, elbow + b, a + b)
					_rubble_tri(st, root + a, elbow + b, root + b, a + b)
					_rubble_tri(st, elbow + a, end + a, end + b, a + b)
					_rubble_tri(st, elbow + a, end + b, elbow + b, a + b)
		return
	st.set_color(Color(shade * 0.98, shade * 0.95, shade * 0.9, 0.0))
	var corners: Array[Vector3] = []
	for k in 8:
		corners.append(t * Vector3(h.x * (1 if k & 1 else -1), h.y * (1 if k & 2 else -1), h.z * (1 if k & 4 else -1)))
	for q: Array in [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]:
		var mid: Vector3 = (corners[q[0]] + corners[q[2]]) * 0.5
		var out: Vector3 = mid - t.origin
		_rubble_tri(st, corners[q[0]], corners[q[1]], corners[q[2]], out)
		_rubble_tri(st, corners[q[0]], corners[q[2]], corners[q[3]], out)


## The heap's ground: broken stone and grit (Poly Haven's dry_riverbed_rock, CC0) in the colour of
## the walls it came from (by the wall material: one a district's few wall materials).
const RUBBLE_GROUND := "dry_riverbed_rock"
var _rubble_grounds := {}
func _rubble_ground(wall: Material) -> Material:
	var key := wall.get_instance_id() if wall else 0
	if _gfx_level() >= Quality.MEDIUM:
		# Reuse the wall's entry warmed by _fall_looks, keeping Low's key separate.
		var detail_key := "debris_%d" % key
		if not _rubble_grounds.has(detail_key):
			var mat := ShaderMaterial.new()
			mat.shader = load("res://scenes/maps/rubble.gdshader")
			mat.set_shader_parameter("rock", load(MapKit.TEXTURES % [RUBBLE_GROUND, RUBBLE_GROUND, "diff", "1k"]))
			var plaster := _wall_mean(wall) if wall else Color(0.25, 0.2, 0.15)
			mat.set_shader_parameter("plaster", plaster.linear_to_srgb())
			_rubble_grounds[detail_key] = mat
		return _rubble_grounds[detail_key]
	if not _rubble_grounds.has(key):
		var mean := _wall_mean(wall) if wall else Color(0.62, 0.56, 0.48)
		var lum := maxf(mean.get_luminance(), 0.05)
		# (The rocks' own grey warmed a little towards the walls' colour: half its hue, no more.)
		var hue := Color(mean.r / lum, mean.g / lum, mean.b / lum)
		var tint := Color.WHITE.lerp(hue, 0.15) * 1.15
		_rubble_grounds[key] = MapKit.ground(RUBBLE_GROUND, 2.4, "1k", tint, 0.15, 0.25, Color(0.3, 0.27, 0.24), 0.6)
	return _rubble_grounds[key]


var _rubble_mat: StandardMaterial3D
func _rubble_material() -> StandardMaterial3D:
	if _rubble_mat == null:
		_rubble_mat = StandardMaterial3D.new()
		_rubble_mat.albedo_color = Color(0.62, 0.56, 0.48)
		_rubble_mat.roughness = 0.95
	return _rubble_mat


## The heap's height `share` of the way out from its middle (0) to its walls (1), as RUBBLE_RINGS.
static func _rubble_height(top: float, share: float) -> float:
	var prev: Array = [0.0, 1.0]
	for k in range(RUBBLE_RINGS.size() - 1, -1, -1):
		var r: Array = RUBBLE_RINGS[k]
		if share <= float(r[0]):
			return top * lerpf(float(prev[1]), float(r[1]), inverse_lerp(float(prev[0]), float(r[0]), share))
		prev = r
	return 0.0


## The heap solid once it lies there (people climb it, take cover behind it): one convex shape
## over its footprint and crown (a little under the drawn heap, so nobody floats on its lumps).
func _rubble_solid(id: int) -> void:
	var h: float = falls[id][1]
	var top := clampf(h * RUBBLE_SHARE, RUBBLE_LEAST, RUBBLE_MOST) * 0.9
	var rr := _rubble_ring(id)
	var c: Vector2 = rr[0]
	var pts := PackedVector3Array()
	for p: Vector2 in rr[1]:
		var out: Vector2 = p - c
		var spill: Vector2 = c + out + out.normalized() * RUBBLE_SPILL * 0.6
		pts.append(Vector3(spill.x, 0.0, spill.y))
		# (And straight down from there, deep into the ground: with its bottom at the ground, a bot
		# inside the house when it turned solid was pushed down through the ground, the shortest
		# way out, QA Dec 20: Jeddah heap 775, 5 of 5 runs. Deep, up over it is the shortest.)
		pts.append(Vector3(spill.x, -6.0, spill.y))
		var shoulder: Vector2 = c + out * 0.72
		pts.append(Vector3(shoulder.x, top * 0.62, shoulder.y))
	pts.append(Vector3(c.x, top, c.y))
	var body := StaticBody3D.new()
	body.name = "RubbleBody_%d" % id
	body.set_meta("surface", 2)
	var shape := CollisionShape3D.new()
	var hull := ConvexPolygonShape3D.new()
	hull.points = pts
	shape.shape = hull
	body.add_child(shape)
	add_child(body)
	# (Its outline on the ground, a body's width out: whoever stands there when it turns solid is
	# lifted over it, heap_under. Its spill reaches past the walls: a bot by the wall was left
	# inside it and pushed under the ground, QA Dec 20.)
	var flat := PackedVector2Array()
	for q: Vector3 in pts:
		flat.append(Vector2(q.x, q.z))
	var grown := Geometry2D.offset_polygon(Geometry2D.convex_hull(flat), 0.5)
	_heap_outline[id] = grown[0] if not grown.is_empty() else PackedVector2Array()
	heap_solid.emit(id)


## A heap's looks for each wall material a building that can fall has, never drawn: the match's
## warm-up builds their shaders with the rest (Range.warm_looks), so the first building to come
## down does not freeze the phone while they are built (the first collapse cost 0.4 to 0.55 s on
## the cloud machine, QA Dec 20). Pieces as _rubble_heap lays them: the same vertex layouts.
func _fall_looks() -> void:
	if server_only or falls.is_empty():
		return
	var holder := Node3D.new()
	holder.name = "FallLooks"
	holder.visible = false
	var seen := {}
	for f: Array in falls:
		var wall: Material = f[6]
		var key := wall.get_instance_id() if wall else 0
		if seen.has(key):
			continue
		seen[key] = true
		var ground := SurfaceTool.new()
		ground.begin(Mesh.PRIMITIVE_TRIANGLES)
		_rubble_tri(ground, Vector3.ZERO, Vector3(1, 0, 0), Vector3(0, 0, 1))
		ground.generate_normals()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_color(Color(0.74, 0.71, 0.67, 0.0))
		_rubble_box(st, Transform3D(), Vector3.ONE * 0.5)
		st.generate_normals()
		var mesh := ground.commit()
		mesh.surface_set_material(0, _rubble_ground(wall))
		st.commit(mesh)
		mesh.surface_set_material(1, wall if wall != null else _rubble_material())
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		holder.add_child(mi)
	add_child(holder)


## The heaps' outlines on the ground, a body's width out (_rubble_solid).
var _heap_outline := {}


## The heap whose outline holds `at` (x, z), or -1.
func heap_at(at: Vector2) -> int:
	for id: int in _heap_outline:
		var outline: PackedVector2Array = _heap_outline[id]
		if outline.size() >= 3 and Geometry2D.is_point_in_polygon(at, outline):
			return id
	return -1


## Whether `at` stands where heap `id` turned solid (within its outline, under its top): to lift.
func heap_under(id: int, at: Vector3) -> bool:
	var outline: PackedVector2Array = _heap_outline.get(id, PackedVector2Array())
	return outline.size() >= 3 and at.y < heap_top(id) + 0.3 and Geometry2D.is_point_in_polygon(Vector2(at.x, at.z), outline)


## What stood on and against building `id` (the water tanks and dishes on its roof, the air
## conditioners on its walls, its shops' shutters and boards: instances of the district's
## multimeshes) goes with it: [multimesh, instance, its transform] kept to put back.
var _props_hidden: Array = []
func _hide_props_on(id: int) -> void:
	var poly: PackedVector2Array = falls[id][0]
	var grown := Geometry2D.offset_polygon(poly, 0.8)
	var around: PackedVector2Array = grown[0] if not grown.is_empty() else poly
	var box := Rect2(around[0], Vector2.ZERO)
	for q in around:
		box = box.expand(q)
	var c0 := Vector2i(floori(box.position.x / PROPS_CELL), floori(box.position.y / PROPS_CELL))
	var c1 := Vector2i(floori(box.end.x / PROPS_CELL), floori(box.end.y / PROPS_CELL))
	for entry: Array in _props_index():
		var mmi: MultiMeshInstance3D = entry[0]
		if not is_instance_valid(mmi) or not mmi.visible or mmi.multimesh == null:
			continue
		var mm := mmi.multimesh
		var cells: Dictionary = entry[1]
		var to_local := mmi.global_transform
		for cx in range(c0.x, c1.x + 1):
			for cz in range(c0.y, c1.y + 1):
				for i: int in cells.get(Vector2i(cx, cz), PackedInt32Array()):
					var t := mm.get_instance_transform(i)
					var w := to_local * t.origin
					if w.y < 0.4 or not box.has_point(Vector2(w.x, w.z)) or not Geometry2D.is_point_in_polygon(Vector2(w.x, w.z), around):
						continue
					_props_hidden.append([mm, i, t])
					mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), t.origin))


## The district's multimeshes' instances by PROPS_CELL squares of where they stand (above the
## ground): [[instance node, {cell: indices}], ...], made the first time a building falls. Each
## collapse walked every instance of every multimesh in the district (15 to 25 ms a building on
## the cloud machine, QA Dec 20); now only those in its squares.
const PROPS_CELL := 20.0
var _props_cells: Array = []
var _props_indexed := false
func _props_index() -> Array:
	if _props_indexed:
		return _props_cells
	_props_indexed = true
	for node in find_children("*", "MultiMeshInstance3D", true, false):
		var mmi := node as MultiMeshInstance3D
		var mm := mmi.multimesh
		# (Not the doors' or the shutters': those come down by their own, _doors_down, set_shutters.)
		if mm == null or mm.instance_count == 0 or mmi == _door_leaves or _shutter_mm.values().has(mm):
			continue
		var cells := {}
		var to_local := mmi.global_transform
		for i in mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count:
			var w := to_local * mm.get_instance_transform(i).origin
			if w.y < 0.4:
				continue
			var key := Vector2i(floori(w.x / PROPS_CELL), floori(w.z / PROPS_CELL))
			var list: PackedInt32Array = cells.get(key, PackedInt32Array())
			list.append(i)
			cells[key] = list
		if not cells.is_empty():
			_props_cells.append([mmi, cells])
	return _props_cells


## Building `id`'s doors (their hinge within a metre of its walls): `down` takes them away with it
## (their collision off, their leaf hidden, never opened: door_near skips them), else back as they
## were (raise_all). A door left standing stopped the players at the heap's foot (QA, Dec 20).
func _doors_down(id: int, down: bool) -> void:
	var grown := Geometry2D.offset_polygon(falls[id][0], 1.0)
	if grown.is_empty():
		return
	var box := Rect2(grown[0][0], Vector2.ZERO)
	for q: Vector2 in grown[0]:
		box = box.expand(q)
	var c0 := Vector2i(floori(box.position.x / DOOR_CELL), floori(box.position.y / DOOR_CELL))
	var c1 := Vector2i(floori(box.end.x / DOOR_CELL), floori(box.end.y / DOOR_CELL))
	for cx in range(c0.x, c1.x + 1):
		for cz in range(c0.y, c1.y + 1):
			for i: int in _door_cells.get(Vector2i(cx, cz), []):
				var door: Dictionary = doors_list[i]
				var pivot: Node3D = door["pivot"]
				var at := Vector2(pivot.position.x, pivot.position.z)
				if bool(door.get("down", false)) == down or not Geometry2D.is_point_in_polygon(at, grown[0]):
					continue
				door["down"] = down
				for col in pivot.find_children("*", "CollisionShape3D", true, false):
					(col as CollisionShape3D).set_deferred("disabled", down)
				if _door_leaves:
					if down:
						_door_leaves.multimesh.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), pivot.position))
					else:
						_show_swing(i, pivot.rotation.y)


## Single shapes that building `id` carries (Baghdad's furniture and stair rails): off while it is
## down, back for a new round.
var _carried_shapes := {}
func carry_shape(col: CollisionShape3D, id: int) -> void:
	if id >= 0:
		(_carried_shapes.get_or_add(id, []) as Array).append(col)


func _shapes_down(id: int, down: bool) -> void:
	for col: CollisionShape3D in _carried_shapes.get(id, []):
		if is_instance_valid(col):
			col.set_deferred("disabled", down)


## Collision a style keeps apart that buildings carry (Jeddah's roof rooms and screens):
## [its shape, all its triangles, [[building number, from, to], ...]]. Rebuilt without the
## buildings down (_rebuild_carried).
var _carried: Array = []
## Building number -> the _carried entries holding a share of it.
var _carried_by := {}
## Its triangles are split into CARRIED_CELL squares, one shape each (the shape given keeps the
## first, the others are its siblings): a fall rebuilds only the squares it touches (the whole of
## Jeddah's roofs rebuilt took 13 ms a building on the cloud machine).
const CARRIED_CELL := 60.0
func add_carried(shape: CollisionShape3D, faces: PackedVector3Array, shares: Array) -> void:
	var by_cell := {}
	for sh: Array in shares:
		var from := int(sh[1])
		var to := int(sh[2])
		if to <= from:
			continue
		var at := faces[from]
		var key := Vector2i(floori(at.x / CARRIED_CELL), floori(at.z / CARRIED_CELL))
		# (A packed array taken out of an Array is a copy: put back.)
		var part: Array = by_cell.get_or_add(key, [PackedVector3Array(), []])
		var tris: PackedVector3Array = part[0]
		var local_from := tris.size()
		tris.append_array(faces.slice(from, to))
		part[0] = tris
		(part[1] as Array).append([int(sh[0]), local_from, tris.size()])
	var first := true
	for key: Vector2i in by_cell:
		var part: Array = by_cell[key]
		var col := shape
		if not first:
			# (A body of its own each, as the first's: its surface and name.)
			var parent := shape.get_parent()
			var body: CollisionObject3D = (parent as CollisionObject3D).duplicate(0) if parent is CollisionObject3D else null
			col = CollisionShape3D.new()
			var tri := ConcavePolygonShape3D.new()
			tri.backface_collision = (shape.shape as ConcavePolygonShape3D).backface_collision
			col.shape = tri
			if body:
				for child in body.get_children():
					child.free()
				parent.add_sibling(body)
				body.add_child(col)
			else:
				parent.add_child(col)
		first = false
		(col.shape as ConcavePolygonShape3D).set_faces(part[0])
		var k := _carried.size()
		_carried.append([col, part[0], part[1]])
		for sh: Array in part[1]:
			if int(sh[0]) >= 0:
				var list: Array = _carried_by.get_or_add(int(sh[0]), [])
				if not list.has(k):
					list.append(k)


func _rebuild_carried(id: int) -> void:
	for k: int in _carried_by.get(id, []):
		var c: Array = _carried[k]
		var shares: Array = c[2]
		var faces: PackedVector3Array = c[1]
		var out := PackedVector3Array()
		var from := 0
		for sh: Array in shares:
			var fid := int(sh[0])
			if fid >= 0 and (fallen.has(fid) or _falling.has(fid)):
				out.append_array(faces.slice(from, int(sh[1])))
				from = int(sh[2])
		out.append_array(faces.slice(from))
		var shape: CollisionShape3D = c[0]
		if is_instance_valid(shape):
			(shape.shape as ConcavePolygonShape3D).set_faces(out)
			shape.disabled = out.is_empty()


## A new round: every building stands again.
func raise_all() -> void:
	for h: Array in _props_hidden:
		if is_instance_valid(h[0]):
			(h[0] as MultiMesh).set_instance_transform(int(h[1]), h[2])
	_props_hidden.clear()
	if fallen.is_empty() and _falling.is_empty():
		return
	var down: Array = fallen.keys() + _falling.keys()
	for id: int in down:
		var heap: Node = _rubble.get(id)
		if heap:
			heap.queue_free()
		var body := get_node_or_null("RubbleBody_%d" % id)
		if body:
			body.queue_free()
		if _fall_img:
			_fall_img.set_pixel(id % FALL_TEX_W, id / FALL_TEX_W, Color(0, 0, 0, 0))
	fallen.clear()
	_falling.clear()
	_rubble.clear()
	_heap_outline.clear()
	_heaps_due.clear()
	_fall_rect = Rect2()
	if not server_only:
		RenderingServer.global_shader_parameter_set("collapse_box", Vector4.ZERO)
	var rebuilt := {}
	for id: int in down:
		if falls[id].size() > 8 and not rebuilt.has(falls[id][8]):
			rebuilt[falls[id][8]] = true
			_rebuild_block(id)
		_rebuild_carried(id)
		_doors_down(id, false)
		_shapes_down(id, false)
	if not server_only and not shutter_bays.is_empty():
		set_shutters(_shutter_mood)
	if _fall_tex:
		_fall_tex.update(_fall_img)


## Whether `at` is inside building `id` (its footprint, a little past its walls, up to its roof).
func inside_fall(id: int, at: Vector3) -> bool:
	var grown := Geometry2D.offset_polygon(falls[id][0], 0.5)
	return at.y < float(falls[id][1]) + 1.5 and not grown.is_empty() and Geometry2D.is_point_in_polygon(Vector2(at.x, at.z), grown[0])


## The top of building `id`'s heap (m).
func heap_top(id: int) -> float:
	return clampf(float(falls[id][1]) * RUBBLE_SHARE, RUBBLE_LEAST, RUBBLE_MOST)


## The building whose footprint holds `at` (x, z), or -1: one that can fall.
func fall_at(at: Vector2) -> int:
	var key := Vector2i(floori(at.x / CHUNK), floori(at.y / CHUNK))
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			for id: int in _fall_chunk.get(key + Vector2i(dx, dz), []):
				if not falls[id][7] and Geometry2D.is_point_in_polygon(at, falls[id][0]):
					return id
	return -1
