class_name RoadGrid
extends RefCounted
## Where a city's streets are, cell by cell (CELL metres), for the ground underfoot: the district's
## ground is one collider tagged sand, its streets (asphalt or paving, CityMap._streets) drawn on
## it, so the collider alone would make a street as slow as sand. Built once from the map's street
## data (each street's points and width), the same on the server and every client.

const CELL := 1.0

var _origin := Vector2.ZERO
var _w := 0
var _h := 0
var _cells := PackedByteArray()


## From CityMap.data["streets"]: [{"pts": [[x, z], ...], "width": metres}, ...].
static func from_streets(streets: Array) -> RoadGrid:
	var g := RoadGrid.new()
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for s: Dictionary in streets:
		var half := float(s["width"]) * 0.5
		for p: Array in s["pts"]:
			lo = Vector2(minf(lo.x, p[0] - half), minf(lo.y, p[1] - half))
			hi = Vector2(maxf(hi.x, p[0] + half), maxf(hi.y, p[1] + half))
	if lo.x == INF:
		return g
	g._origin = lo
	g._w = ceili((hi.x - lo.x) / CELL) + 1
	g._h = ceili((hi.y - lo.y) / CELL) + 1
	g._cells.resize(g._w * g._h)
	for s: Dictionary in streets:
		var half := float(s["width"]) * 0.5
		var pts: Array = s["pts"]
		for i in pts.size() - 1:
			g._mark(Vector2(pts[i][0], pts[i][1]), Vector2(pts[i + 1][0], pts[i + 1][1]), half)
	return g


## True when (x, z) lies on a street.
func is_road(x: float, z: float) -> bool:
	var i := floori((x - _origin.x) / CELL)
	var j := floori((z - _origin.y) / CELL)
	if i < 0 or j < 0 or i >= _w or j >= _h:
		return false
	return _cells[j * _w + i] != 0


## Every cell whose middle is within `half` of the segment a-b.
func _mark(a: Vector2, b: Vector2, half: float) -> void:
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
				_cells[j * _w + i] = 1


## The grid as a picture, a pixel a cell, north up: road grey, the rest sand (for tools).
func image() -> Image:
	var img := Image.create(maxi(_w, 1), maxi(_h, 1), false, Image.FORMAT_RGB8)
	img.fill(Color("c8a978"))
	for j in _h:
		for i in _w:
			if _cells[j * _w + i] != 0:
				img.set_pixel(i, j, Color("4a4a48"))
	return img
