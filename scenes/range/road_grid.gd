class_name RoadGrid
extends RefCounted
## The ground of a city, cell by cell (CELL metres), for the surface underfoot: the district's ground
## is one collider tagged sand, so the collider alone would make a street as slow as sand, and a
## park, a stony slope or the shallows of a river as sandy as the desert. Built once from the
## map's data, the same on the server and every client (the server decides the surface and the
## speed it gives; the client predicts with the same grid).
##
## What each cell is (PROJECT_NOTES.md's surfaces; the multipliers stay in BalanceConfig.surfaces):
##   road    a street (paved kinds), drawn on the ground.
##   gravel  an unpaved way (OSM highway=track, path), or a mapped gravel ground.
##   rock    stone steps (highway=steps), or a mapped rock ground (natural=bare_rock, scree, quarry).
##   grass   a mapped park or green (data["grounds"], kind "grass": leisure=park/garden, landuse=
##           grass/meadow/recreation_ground, natural=scrub), else the patches where the drawn grass
##           tufts grow thick (see CityMap.ground_grid: the committed extracts hold no parks).
##   water   the shallows along a water's bank (CityMap.in_wade_band), where one wades before the
##           deep water starts to swim.
## Precedence: a paved street, then the shallows, then a mapped ground (rock over gravel over
## grass) or an unpaved way, then the grass patches, then sand.

const CELL := 1.0

const SAND := 0
const ROAD := 1
const GRAVEL := 2
const GRASS := 3
const ROCK := 4
const WATER := 5
## A cell's code as a Terrain surface name.
const NAMES: Array[String] = ["sand", "road", "gravel", "grass", "rock", "water"]

## Street kinds that are not paved: how each reads underfoot.
const STREET_GROUND := {"track": GRAVEL, "path": GRAVEL, "steps": ROCK}

var _origin := Vector2.ZERO
var _w := 0
var _h := 0
var _cells := PackedByteArray()
## (x, z) -> bool in the shallows of a water (CityMap.in_wade_band); invalid: none.
var _wade: Callable
## Grass patches: a noise and the lowest cover (0..1, the tuft chance) that counts; null: none.
var _noise: FastNoiseLite
var _noise_min := 1.0


## From CityMap.data["streets"]: [{"pts": [[x, z], ...], "width": metres, "kind": "residential"}, ...]
## (the kind is optional: no kind is a paved street).
static func from_streets(streets: Array) -> RoadGrid:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for s: Dictionary in streets:
		var half := float(s["width"]) * 0.5
		for p: Array in s["pts"]:
			lo = Vector2(minf(lo.x, p[0] - half), minf(lo.y, p[1] - half))
			hi = Vector2(maxf(hi.x, p[0] + half), maxf(hi.y, p[1] + half))
	var g := RoadGrid.new()
	if lo.x == INF:
		return g
	g._size(lo, hi)
	g._rasterize(streets, [])
	return g


## A whole district: its streets, its mapped grounds (data["grounds"]: [{"poly": [[x, z], ...],
## "kind": "grass" | "gravel" | "rock"}]), its shallows (`wade`, see _wade) and its grass patches
## (`noise`, from `noise_min`). `half` is the district's half-size (the grid covers it and a margin).
static func from_map(data: Dictionary, half: Vector2, wade: Callable, noise: FastNoiseLite, noise_min: float) -> RoadGrid:
	var g := RoadGrid.new()
	g._size(-half - Vector2(20.0, 20.0), half + Vector2(20.0, 20.0))
	g._rasterize(data.get("streets", []), data.get("grounds", []))
	g._wade = wade
	g._noise = noise
	g._noise_min = noise_min
	return g


func _size(lo: Vector2, hi: Vector2) -> void:
	_origin = lo
	_w = ceili((hi.x - lo.x) / CELL) + 1
	_h = ceili((hi.y - lo.y) / CELL) + 1
	_cells.resize(_w * _h)


func _rasterize(streets: Array, grounds: Array) -> void:
	# Mapped grounds first (grass, then gravel, then rock over it), the unpaved ways over them,
	# the paved streets over everything.
	for kind in ["grass", "gravel", "rock"]:
		for gd: Dictionary in grounds:
			if String(gd.get("kind", "")) == kind and (gd.get("poly", []) as Array).size() >= 3:
				_fill_polygon(gd["poly"], NAMES.find(kind))
	for pass_paved in [false, true]:
		for s: Dictionary in streets:
			var code := int(STREET_GROUND.get(String(s.get("kind", "")), ROAD))
			if (code == ROAD) != pass_paved:
				continue
			var half := float(s["width"]) * 0.5
			var pts: Array = s["pts"]
			for i in pts.size() - 1:
				_mark(Vector2(pts[i][0], pts[i][1]), Vector2(pts[i + 1][0], pts[i + 1][1]), half, code)


func _fill_polygon(poly_pts: Array, code: int) -> void:
	var poly := PackedVector2Array()
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for q: Array in poly_pts:
		var v := Vector2(q[0], q[1])
		poly.append(v)
		lo = Vector2(minf(lo.x, v.x), minf(lo.y, v.y))
		hi = Vector2(maxf(hi.x, v.x), maxf(hi.y, v.y))
	var i0 := maxi(floori((lo.x - _origin.x) / CELL), 0)
	var i1 := mini(floori((hi.x - _origin.x) / CELL), _w - 1)
	var j0 := maxi(floori((lo.y - _origin.y) / CELL), 0)
	var j1 := mini(floori((hi.y - _origin.y) / CELL), _h - 1)
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			if Geometry2D.is_point_in_polygon(_origin + Vector2((i + 0.5) * CELL, (j + 0.5) * CELL), poly):
				_cells[j * _w + i] = code


## The ground at (x, z) as a Terrain surface name ("sand", "road", "gravel", "grass", "rock",
## "water"); sand off the grid.
func surface_at(x: float, z: float) -> String:
	var code := _code_at(x, z)
	if code == ROAD:
		return "road"
	if _wade.is_valid() and bool(_wade.call(x, z)):
		return "water"
	if code == SAND and _noise != null and _noise.get_noise_2d(x, z) * 1.6 + 0.35 >= _noise_min:
		return "grass"
	return NAMES[code]


func _code_at(x: float, z: float) -> int:
	var i := floori((x - _origin.x) / CELL)
	var j := floori((z - _origin.y) / CELL)
	if i < 0 or j < 0 or i >= _w or j >= _h:
		return SAND
	return _cells[j * _w + i]


## True when (x, z) lies on a paved street.
func is_road(x: float, z: float) -> bool:
	return _code_at(x, z) == ROAD


## Every cell whose middle is within `half` of the segment a-b.
func _mark(a: Vector2, b: Vector2, half: float, code := ROAD) -> void:
	var i0 := maxi(floori((minf(a.x, b.x) - half - _origin.x) / CELL), 0)
	var i1 := mini(floori((maxf(a.x, b.x) + half - _origin.x) / CELL), _w - 1)
	var j0 := maxi(floori((minf(a.y, b.y) - half - _origin.y) / CELL), 0)
	var j1 := mini(floori((maxf(a.y, b.y) + half - _origin.y) / CELL), _h - 1)
	var ab := b - a
	var len2 := maxf(ab.length_squared(), 0.0001)
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var c := _origin + Vector2((i + 0.5) * CELL, (j + 0.5) * CELL)
			var t := clampf((c - a).dot(ab) / len2, 0.0, 1.0)
			if c.distance_to(a + ab * t) <= half:
				_cells[j * _w + i] = code


## The grid as a picture, a pixel a cell, north up: road grey, the rest sand (for tools).
func image() -> Image:
	var img := Image.create(maxi(_w, 1), maxi(_h, 1), false, Image.FORMAT_RGB8)
	img.fill(Color("c8a978"))
	for j in _h:
		for i in _w:
			var code := _cells[j * _w + i]
			if code != 0:
				img.set_pixel(i, j, [Color("c8a978"), Color("4a4a48"), Color("8a8578"), Color("6f8a4a"), Color("6a625a"), Color("4a7a9a")][code])
	return img
