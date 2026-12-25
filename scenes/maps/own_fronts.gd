class_name OwnFronts
## What the houses wear on their fronts, of our own (tools/assets/blender/own/make_fronts.py): shut doors, wrought
## and welded balcony railings, washing on its line, pots of plants. All on one sheet, drawn by one
## material (own_fronts.gdshader) in one mesh a chunk beside its facades' (CityMap._facades_for puts
## the tool on the frames' tool as its "fronts"). Drawn only: nothing here is solid.
## OWN false: the old bars, boxes and planks.
const OWN := true
const SHEET := "res://assets/models/own/fronts/fronts_2k.png"
const SIZE := 2048.0
const TALL := 4096.0
enum Tile { DOOR_STAR, DOOR_GLASS, DOOR_STEEL, DOOR_STUDS, DOOR_TEAK, RAIL_SCROLL, RAIL_RINGS, RAIL_STEEL, WASH_0, WASH_1, PLANTS,
	MURAL_0, MURAL_1, MURAL_2, MURAL_3, POSTER_0, POSTER_1, POSTER_2, POSTER_3, POSTER_4, POSTER_5,
	TILES_0, TILES_1, TILES_2, TILES_3, WINDOW, METER, RUG }
## How far off they are drawn, by the graphics level (m, to the middle of their 100 m square).
const SEEN := [130.0, 180.0, 260.0, 360.0]
const RAIL_H := 0.95
## The welded doors' and railings' paints, and Damascus's old wood.
const STEEL_PAINTS := [Color(0.42, 0.55, 0.62), Color(0.38, 0.52, 0.42), Color(0.62, 0.42, 0.34), Color(0.80, 0.76, 0.66), Color(0.45, 0.42, 0.40), Color(0.30, 0.38, 0.52)]
const OLD_WOOD := Color(0.46, 0.31, 0.19)

static var _mat: ShaderMaterial
static var _ready := -1


## (Asked once on the main thread before the workers start: CityMap._start_facades.)
static func ready() -> bool:
	if _ready < 0:
		_ready = 1 if OWN and ResourceLoader.exists(SHEET) else 0
	return _ready == 1


static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://scenes/maps/own_fronts.gdshader")
	_mat.set_shader_parameter("sheet", load(SHEET.replace("_2k", "_1k") if OwnWares.low() else MobileRes.pick(SHEET)))
	return _mat


## The tool the fronts go into beside `st`; null when there is none (a tool's or a test's own mesh).
static func tool_of(st: SurfaceTool) -> SurfaceTool:
	return st.get_meta("fronts") as SurfaceTool if ready() and st.has_meta("fronts") else null


## Tile `t`'s place on the sheet (0..1).
static func rect(t: int) -> Rect2:
	if t <= Tile.DOOR_TEAK:
		return Rect2((8.0 + t * 408.0) / SIZE, 8.0 / TALL, 392.0 / SIZE, 672.0 / TALL)
	if t >= Tile.MURAL_0:
		return _wall_rect(t - Tile.MURAL_0)
	var k := t - Tile.RAIL_SCROLL
	return Rect2((8.0 + (k % 2) * 1020.0) / SIZE, (696.0 + (k / 2) * 450.0) / TALL, 1004.0 / SIZE, 434.0 / TALL)


## The lower half's (make_walls.py): murals, posters, tiles, an open window, a meter, a rug.
static func _wall_rect(k: int) -> Rect2:
	var r := Rect2(1892, 1716, 148, 316)
	if k < 4:
		r = Rect2(8 + (k % 2) * 1020, 8 + (k / 2) * 616, 1004, 600)
	elif k < 10:
		r = Rect2(8 + (k - 4) * 340, 1240, 324, 460)
	elif k < 14:
		r = Rect2(8 + (k - 10) * 332, 1716, 316, 316)
	elif k == 14:
		r = Rect2(1340, 1716, 380, 316)
	elif k == 15:
		r = Rect2(1736, 1716, 140, 316)
	return Rect2(r.position.x / SIZE, (r.position.y + 2048.0) / TALL, r.size.x / SIZE, r.size.y / TALL)


## A piece of tile `t`, `part` of it (0..1 each way, from its top left), on the face whose corners are `a`
## (top left), `b` (top right), `c` (bottom right), `d` as seen from the side `n` points to.
static func quad(st: SurfaceTool, t: int, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, tint := Color.WHITE, part := Rect2(0, 0, 1, 1)) -> void:
	var r := rect(t)
	var p := r.position + part.position * r.size
	var e := p + part.size * r.size
	var at := [a, b, c, d]
	var uv := [p, Vector2(e.x, p.y), e, Vector2(p.x, e.y)]
	st.set_color(tint)
	st.set_normal(n)
	for k: int in [0, 1, 2, 0, 2, 3]:
		st.set_uv(uv[k])
		st.add_vertex(at[k])


## The door of a house at `mid` in this city: [its tile, its paint].
static func door_look(map: CityMap, mid: Vector2, kind := "house") -> Array:
	var hh := posmod(hash(Vector2i(roundi(mid.x * 3.0), roundi(mid.y * 3.0))), 997)
	if kind == "mosque":
		return [Tile.DOOR_STAR, Color.WHITE]
	var city := String(map.data.get("city", ""))
	match String(map.data.get("style", "")):
		"cairene":
			if city == "Khartoum":
				return [Tile.DOOR_STEEL, STEEL_PAINTS[hh % STEEL_PAINTS.size()]]
			return [Tile.DOOR_STAR if CaireneStyle.bays(map) else Tile.DOOR_GLASS, Color.WHITE]
		"damascene":
			if city == "Beirut":
				return [Tile.DOOR_GLASS, Color.WHITE]
			if city == "Amman":
				return [Tile.DOOR_STEEL, STEEL_PAINTS[hh % STEEL_PAINTS.size()]]
			return [Tile.DOOR_STUDS, OLD_WOOD]
		"maghrebi":
			var paint: Color = CityMap.MAGHREBI_SHUTTERS[posmod(hash(Vector2i(roundi(mid.x * 3.0), roundi(mid.y * 3.0))), CityMap.MAGHREBI_SHUTTERS.size())]
			return [Tile.DOOR_STUDS, Color(paint.r, paint.g, paint.b).lightened(0.12)]
		"baghdadi":
			return [Tile.DOOR_STEEL, STEEL_PAINTS[hh % STEEL_PAINTS.size()]] if hh % 3 > 0 else [Tile.DOOR_TEAK, Color.WHITE]
		"gulf_modern":
			return [Tile.DOOR_GLASS, Color.WHITE]
	return [Tile.DOOR_TEAK, Color.WHITE]


## A shut door in its doorway: true when drawn.
static func door(map: CityMap, st: SurfaceTool, mid: Vector2, dir: Vector2, out: Vector2, width: float, height: float, kind := "house") -> bool:
	var to := tool_of(st)
	if to == null:
		return false
	var o3 := Vector3(out.x, 0.0, out.y)
	var across := o3.cross(Vector3.UP)
	var look := door_look(map, mid, kind)
	var c := Vector3(mid.x, 0.0, mid.y) + o3 * 0.035
	var l := c + across * width * 0.5
	var r := c - across * width * 0.5
	var up := Vector3.UP * height
	quad(to, look[0], l + up, r + up, r, l, o3, look[1])
	return true


## The railing `t` round a balcony `width` wide and `deep` out from the wall, its foot at `y`, its front `belly`
## metres swelled as old Cairo's and Algiers' are; and by `wh` washing hung out over it or pots
## behind it. `at`: the middle of the balcony at the wall. `high`: the railing's height.
static func railing(to: SurfaceTool, t: int, at: Vector3, o3: Vector3, width: float, deep: float, y: float, tint: Color, belly: float, wh: int, high := RAIL_H) -> void:
	var across := o3.cross(Vector3.UP)
	var hw := width * 0.5
	var base := Vector3(at.x, y, at.z)
	var cut := 1.0 - high / RAIL_H if t == Tile.RAIL_STEEL else 0.0
	# Its front from the foot up: [how high, how far it swells].
	var prof := [[0.0, 0.0], [0.30, 1.0], [0.62, 0.7], [1.0, 0.0]] if belly > 0.0 else [[0.0, 0.0], [1.0, 0.0]]
	for k in prof.size() - 1:
		var z0: float = prof[k][0]
		var z1: float = prof[k + 1][0]
		var f0 := base + o3 * (deep + belly * float(prof[k][1])) + Vector3.UP * z0 * high
		var f1 := base + o3 * (deep + belly * float(prof[k + 1][1])) + Vector3.UP * z1 * high
		var n := (o3 * (z1 - z0) * high - Vector3.UP * belly * (float(prof[k + 1][1]) - float(prof[k][1]))).normalized()
		quad(to, t, f1 + across * hw, f1 - across * hw, f0 - across * hw, f0 + across * hw, n, tint, Rect2(0, (1.0 - z1) * (1.0 - cut), 1, (z1 - z0) * (1.0 - cut)))
	# Its two ends, as much of the pattern as they are deep.
	var share := minf(deep / 2.2, 1.0)
	if t == Tile.RAIL_SCROLL:
		share = 0.25
	elif t == Tile.RAIL_STEEL:
		share = 1.0 / 3.0
	for side: float in [-1.0, 1.0]:
		var e := base + across * side * hw
		var far := e + o3 * deep
		var up := Vector3.UP * high
		# (Its street end on the left from one side, on the right from the other.)
		var l := far if (across * side).cross(Vector3.UP).dot(o3) > 0.0 else e
		var r := e if l == far else far
		quad(to, t, l + up, r + up, r, l, across * side, tint, Rect2(0, 0, share, 1.0 - cut))
	match posmod(wh / 17, 6):
		0, 1:
			# Washing on a line just outside the rail, hung by where it is.
			var w := minf(width - 0.1, 2.3)
			var c := base + o3 * (deep + belly + 0.09) + Vector3.UP * (high - RAIL_H + 0.02)
			var up := Vector3.UP * RAIL_H
			quad(to, Tile.WASH_0 + posmod(wh / 131, 2), c + across * w * 0.5 + up, c - across * w * 0.5 + up, c - across * w * 0.5, c + across * w * 0.5, o3)
		2, 3:
			# Pots along its foot, their heads over the rail.
			var w := minf(width - 0.15, 2.3)
			var c := base + o3 * (deep - 0.14)
			var up := Vector3.UP * RAIL_H * 1.15
			quad(to, Tile.PLANTS, c + across * w * 0.5 + up, c - across * w * 0.5 + up, c - across * w * 0.5, c + across * w * 0.5, o3)


## A picture flat on a wall: tile `t`, `w` by `h`, the middle of its foot at `at` (the wall's own line), facing `o3`.
static func flat(to: SurfaceTool, t: int, at: Vector3, o3: Vector3, w: float, h: float, tint := Color.WHITE, off := 0.02) -> void:
	var across := o3.cross(Vector3.UP) * w * 0.5
	var c := at + o3 * off
	var up := Vector3.UP * h
	quad(to, t, c + across + up, c - across + up, c - across, c + across, o3, tint)


## The surround of a window that is a real hole in the wall (CityMap._upper_windows), `w` by `h` with its sill
## at `y`: a frame, its louvred leaves folded back; nothing in the hole itself.
static func open_window(st: SurfaceTool, at: Vector2, out: Vector2, w: float, y: float, h: float, wh: int) -> void:
	var to := tool_of(st)
	if to == null:
		return
	var tall := h * 316.0 / 281.0
	flat(to, Tile.WINDOW, Vector3(at.x, y - tall * 22.0 / 316.0, at.y), Vector3(out.x, 0.0, out.y), w * 380.0 / 172.0, tall,
		[Color.WHITE, Color(1.0, 0.86, 0.72), Color(0.80, 0.92, 1.0), Color(0.86, 0.82, 0.78)][posmod(wh, 4)], 0.03)


## What people put on a house's bare wall by the street (one wall of `poly`, from its corner `i`, not a shop's): on some
## street corners a mural, on more of them a poster; by the door a meter or a panel of tiles; a rug hung out.
## Returns where along the wall a mural stands [from, to], for the windows to keep out of it; [] none.
## (Few: there are only four of them. One or two in a neighbourhood is a landmark, one on every corner wallpaper.)
const MURAL_SHARE := 5
const POSTER_SHARE := 46
const MURAL := Vector2(3.4, 2.03)
static func wall(map: CityMap, st: SurfaceTool, poly: PackedVector2Array, i: int, dir: Vector2, out: Vector2, edge: float, floor_h: float, is_door: bool, bay: float) -> Array:
	var to := tool_of(st)
	if to == null or edge < 5.0:
		return []
	var n := poly.size()
	var a := poly[i]
	var o3 := Vector3(out.x, 0.0, out.y)
	var style := String(map.data.get("style", ""))
	var taken := []
	for end in 2:
		var at := a if end == 0 else a + dir * edge
		var beyond := poly[(i + n - 1) % n] if end == 0 else poly[(i + 2) % n]
		var side := (at - beyond)
		if side.length() < 5.0:
			continue
		var away := ((dir if end == 1 else -dir) + side.normalized())
		# (An outer corner, open ground beyond it.)
		if (dir if end == 1 else -dir).dot(-side.normalized()) > 0.8 or side.normalized().dot(out) < 0.3 or map._in_building(at + away.normalized() * 3.5):
			continue
		var hh := posmod(hash(Vector2i(roundi(at.x * 3.0), roundi(at.y * 3.0))), 100000)
		var from := func(t: float) -> Vector2: return at + dir * (t if end == 0 else -t)
		# (None in Jeddah and the old Gulf towns: their souqs' shops stand before these walls and would hide half.)
		var murals := 0 if style in ["hijazi", "gulf"] else MURAL_SHARE
		if hh % 100 < murals:
			if (hh / 100) % 2 == end and floor_h >= 2.9 and edge > (11.0 if is_door else 6.0) and taken.is_empty() and map.beside_height(from.call(2.2), out) < 0.3:
				var c: Vector2 = from.call(0.5 + MURAL.x * 0.5)
				flat(to, _mural(style, String(map.data.get("city", "")), hh / 200), Vector3(c.x, 0.55, c.y), o3, MURAL.x, MURAL.y)
				taken = [0.4, 0.6 + MURAL.x] if end == 0 else [edge - 0.6 - MURAL.x, edge - 0.4]
		elif hh % 100 < murals + POSTER_SHARE and bay > 2.4:
			var c: Vector2 = from.call(0.48)
			if map.beside_height(c, out) < 0.3:
				var tilt := Color.WHITE.darkened(0.03 * float(hh / 100 % 5))
				flat(to, Tile.POSTER_0 + (hh / 700 + end * 2) % 6, Vector3(c.x, 1.05 + 0.05 * float(hh / 300 % 4), c.y), o3, 0.62, 0.88, tilt)
	if is_door and edge > 7.0:
		var hd := posmod(hash(Vector2i(roundi(a.x * 5.0 + edge * 3.0), roundi(a.y * 5.0))), 10000)
		var m := a + dir * (edge * 0.5 + 1.22)
		if hd % 10 < 4 and map.beside_height(m, out) < 0.3:
			flat(to, Tile.METER, Vector3(m.x, 0.75, m.y), o3, 0.42, 0.95 * 1.9)
		m = a + dir * (edge * 0.5 - 1.22)
		if hd / 10 % 10 < 4 and style != "najdi" and map.beside_height(m, out) < 0.3:
			flat(to, Tile.TILES_0 + {"maghrebi": 1, "damascene": 2, "gulf": 3, "baghdadi": 0, "hijazi": 3}.get(style, hd % 4), Vector3(m.x, 1.45, m.y), o3, 0.60, 0.60)
	elif taken.is_empty() and style in ["najdi", "baghdadi", "maghrebi"]:
		# (Between two of its windows, where there is one bay between two others.)
		var bays := floori((edge - 1.0) / bay)
		var hr := posmod(hash(Vector2i(roundi(a.x * 4.0 - edge), roundi(a.y * 4.0 + 3.0))), 10000)
		if bays >= 3 and hr % 6 == 0:
			var m := a + dir * edge * float(1 + hr / 6 % (bays - 1)) / bays
			if map.beside_height(m, out) < 0.3:
				flat(to, Tile.RUG, Vector3(m.x, 0.85, m.y), o3, 0.86, 1.84)
	return taken


static func _mural(style: String, city: String, hh: int) -> int:
	var of: Array = {"najdi": [0, 1], "damascene": [2], "maghrebi": [2, 3], "cairene": [3, 2], "baghdadi": [3, 1]}.get(style, [2])
	if city == "Khartoum":
		of = [3]
	return Tile.MURAL_0 + int(of[hh % of.size()])
