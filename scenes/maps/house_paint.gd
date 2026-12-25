class_name HousePaint
## Each house in its own colour, and a long block told apart into the houses it is made of.
## Beirut's, Downtown Cairo's, Khartoum's and Damascus's plaster takes a coat of paint (building.gdshader's
## whitewash, the vertex colour half way into it, as GulfStyle.paint has it in Dubai) in the city's own
## colours; the other old towns keep their bare plaster and brick, each house its own shade of it.

## By city (data "city"): how thick the coat is, and its paints: [of a hundred houses, colour]. (Strong: the
## shader takes a colour only half way.)
const COATS := {
	# Honey and cream over the sandstone, some rose, pale yellow and grey-green.
	"Beirut": [0.66, [[28, Color(1.0, 0.86, 0.58)], [24, Color(1.0, 0.93, 0.76)], [14, Color(1.0, 0.74, 0.60)], [12, Color(1.0, 0.90, 0.50)], [12, Color(0.86, 0.90, 0.80)], [10, Color(0.92, 0.80, 0.66)]]],
	# The Khedivial blocks: cream, stone, dusty pink, soot-grey.
	"Cairo/Downtown": [0.50, [[34, Color(1.0, 0.90, 0.68)], [22, Color(0.94, 0.84, 0.66)], [14, Color(1.0, 0.80, 0.64)], [18, Color(0.84, 0.80, 0.72)], [12, Color(1.0, 0.94, 0.80)]]],
	# Lime washes: white, ochre, mint and sky, as Khartoum's streets have them.
	"Khartoum": [0.55, [[30, Color(1.0, 0.92, 0.74)], [24, Color(1.0, 0.80, 0.50)], [14, Color(0.76, 0.92, 0.80)], [12, Color(0.74, 0.88, 1.0)], [20, Color(1.0, 0.70, 0.52)]]],
	# Old Damascus: lime plaster gone grey, straw and a faded blue here and there.
	"Damascus": [0.42, [[34, Color(1.0, 0.95, 0.82)], [30, Color(0.95, 0.86, 0.66)], [20, Color(0.86, 0.86, 0.84)], [8, Color(0.80, 0.88, 0.96)], [8, Color(1.0, 0.82, 0.66)]]],
}
## Riyadh's blocks of the seventies and eighties: cream, beige, off-white, a dusty rose, sand.
const RIYADH_COAT := 0.62
const RIYADH_CREAMS := [[30, Color(1.0, 0.90, 0.68)], [24, Color(1.0, 0.84, 0.60)], [18, Color(0.94, 0.86, 0.72)], [14, Color(1.0, 0.78, 0.64)], [14, Color(1.0, 0.94, 0.80)]]
const RIYADH_WHITES := [[50, Color(1.0, 0.98, 0.90)], [30, Color(0.94, 0.94, 0.92)], [20, Color(1.0, 0.94, 0.80)]]
## A wall longer than this (m) is cut into houses about HOUSE wide.
const LONG := 26.0
const HOUSE := 14.0
const OWN := true
## The styles whose long walls are cut (not the towers, nor the towns with one owner a block).
const STYLES := ["cairene", "damascene", "baghdadi", "gulf", "maghrebi"]


static func _coat(data: Dictionary) -> Array:
	if not OWN:
		return []
	var city := String(data.get("city", ""))
	if city == "Cairo":
		return COATS["Cairo/Downtown"] if String(data.get("district", "")).to_lower().contains("downtown") else []
	return COATS.get(city, [])


## How thick this city's coat of paint is (MapKit.building's `whitewash`), 0 for none.
static func coat(data: Dictionary) -> float:
	var c := _coat(data)
	return 0.0 if c.is_empty() else float(c[0])


static func painted(data: Dictionary) -> bool:
	return not _coat(data).is_empty()


## The paint of the house at `c`.
static func paint(data: Dictionary, c: Vector2) -> Color:
	return _pick(_coat(data)[1], c)


static func riyadh(c: Vector2, white: bool) -> Color:
	return _pick(RIYADH_WHITES if white else RIYADH_CREAMS, c)


static func _pick(list: Array, c: Vector2) -> Color:
	var h := posmod(hash(Vector2i(roundi(c.x * 3.0), roundi(c.y * 3.0))), 1000000)
	var pick := h % 100
	var col: Color = list[0][1]
	for p: Array in list:
		if pick < int(p[0]):
			col = p[1]
			break
		pick -= int(p[0])
	return col.darkened(float(h / 100 % 10) * 0.022)


## Where the wall from `a` to `b` is cut into houses: how far along it each cut is (m), none for a short one.
## The same whichever end it is told from.
static func cuts(a: Vector2, b: Vector2) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var l := a.distance_to(b)
	if l < LONG or not OWN:
		return out
	var turned := b.x < a.x or (b.x == a.x and b.y < a.y)
	var n := roundi(l / HOUSE)
	var m := (a + b) * 0.5
	for k in range(1, n):
		var i := n - k if turned else k
		var j := float(posmod(hash(Vector3i(roundi(m.x), roundi(m.y), i)), 100)) / 100.0 - 0.5
		var t := l * (i + j * 0.42) / n
		out.append(l - t if turned else t)
	return out


## A drainpipe down the wall from the roof's edge (`h`) to `y0` (the ground, or the roof over the shops): its
## hopper at the top, brackets, a shoe.
static func pipe(map: CityMap, st: SurfaceTool, at: Vector2, dir: Vector2, out: Vector2, y0: float, h: float) -> void:
	var o3 := Vector3(out.x, 0.0, out.y)
	var d3 := Vector3(dir.x, 0.0, dir.y)
	var col := Color(0.40, 0.39, 0.36) if posmod(hash(at), 2) == 0 else Color(0.30, 0.22, 0.17)
	var c := Vector3(at.x, 0.0, at.y) + o3 * 0.03
	var top := h - 0.15
	var mid := c + o3 * 0.10 + Vector3.UP * (y0 + top) * 0.5
	map._face(st, mid, o3, Vector3.UP, 0.05, (top - y0) * 0.5, col)
	for side: float in [-1.0, 1.0]:
		map._face(st, mid + d3 * side * 0.05 - o3 * 0.05, d3 * side, Vector3.UP, 0.05, (top - y0) * 0.5, col.darkened(0.15))
	map._merlon(st, c + Vector3.UP * (top + 0.02) + o3 * 0.09, d3, o3, 0.11, 0.13, 0.09, col.darkened(0.1))
	if y0 < 0.1:
		map._merlon(st, c + Vector3.UP * 0.14 + o3 * 0.13, d3, o3, 0.06, 0.09, 0.10, col.darkened(0.1))
