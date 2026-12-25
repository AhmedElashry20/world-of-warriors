class_name OwnCityLandmarks
## Six more landmarks dressed as themselves on the solid walls they always had, with OwnLandmarks' pieces: Al-Azhar
## and Al-Hussein in Cairo, the Imam Turki mosque and Qasr Al-Hokm in Riyadh, the Palace of Justice in Damascus,
## the National Theatre in Algiers. Drawn only; every roof, wall and corner that stops a step or a shot is CityMap's.
## What goes up past the roof (minarets, domes, towers) stands inside the footprint, out of reach.

const NAMES := {"El Azhar Mosque": "azhar", "Hussein Mosque": "hussein", "Imam turki Bin Abdullah Grand Mosque": "turki",
	"Qasr Al Hokm": "hokm", "Palace of Justice": "justice", "Algerian National Theatre Mahieddine Bachtarzi": "theatre"}
## Its walls' plaster: [paint in the material, tint, how much lime over it].
const LOOKS := {
	"azhar": [Color(1.0, 0.90, 0.72), Color(1.0, 0.92, 0.78), 0.30],
	"hussein": [Color(0.95, 0.74, 0.60), Color(0.92, 0.70, 0.56), 0.30],
	"turki": [Color(1.0, 0.90, 0.74), Color(1.0, 0.92, 0.78), 0.30],
	"hokm": [Color(0.98, 0.86, 0.68), Color(0.98, 0.87, 0.70), 0.30],
	"justice": [Color(1.0, 0.92, 0.78), Color(1.0, 0.93, 0.80), 0.45],
	"theatre": [Color(1.0, 0.96, 0.88), Color(1.0, 0.96, 0.88), 0.85]}


static func wall(kind: String) -> Material:
	return MapKit.building("grey_plaster_03", 2.4, "1k", LOOKS[kind][0], "", LOOKS[kind][2])


static func dims(kind: String) -> Vector2:
	return {"azhar": Vector2(0.62, 0.72), "hussein": Vector2(0.62, 0.7), "turki": Vector2(0.62, 0.7), "hokm": Vector2(0.6, 0.68),
		"justice": Vector2(0.62, 0.7), "theatre": Vector2(0.66, 0.7)}[kind]


static func dress(map: CityMap, kind: String, st: SurfaceTool, near: OwnWares.Batch, top: OwnWares.Batch, poly: PackedVector2Array, h: float, fall: float) -> void:
	var walls := joined(poly)
	match kind:
		"azhar":
			_azhar(map, st, near, top, poly, walls, h, fall)
		"hussein":
			_hussein(map, st, near, top, poly, walls, h, fall)
		"turki", "hokm":
			_najdi(map, st, near, top, poly, walls, h, fall, kind == "turki")
		"justice":
			_justice(map, st, near, top, walls, h, fall)
		"theatre":
			_theatre(near, top, walls, h, fall)


## OwnLandmarks._walls with the corners on nearly one straight line taken out, each wall moved out to clear the ones
## it stands for: [corner, along, out, length].
static func joined(poly: PackedVector2Array) -> Array:
	var keep := PackedVector2Array()
	var n := poly.size()
	for i in n:
		var before := (poly[i] - poly[(i + n - 1) % n]).normalized()
		var after := (poly[(i + 1) % n] - poly[i]).normalized()
		if before.dot(after) < 0.9975:
			keep.append(poly[i])
	if keep.size() < 3:
		return OwnLandmarks._walls(poly)
	var walls := OwnLandmarks._walls(keep)
	for w: Array in walls:
		var most := 0.0
		for p in poly:
			var q: Vector2 = p - (w[0] as Vector2)
			var out := q.dot(w[2])
			if out < 1.2 and q.dot(w[1]) > 0.1 and q.dot(w[1]) < float(w[3]) - 0.1:
				most = maxf(most, out)
		w[0] = (w[0] as Vector2) + (w[2] as Vector2) * most
	return walls


## A big plain piece in the walls' own plaster, `shade` times as light, standing `deep` out of the wall and `back` into it.
static func _stone(map: CityMap, st: SurfaceTool, at: Vector2, w: Array, wide: float, y0: float, y1: float, deep: float, back: float, shade: Color) -> void:
	var d: Vector2 = w[1]
	var o: Vector2 = w[2]
	var whole := map._tint
	map._tint = whole * shade
	map._extrude(st, PackedVector3Array(), PackedVector2Array([at - d * wide * 0.5 + o * deep, at + d * wide * 0.5 + o * deep,
		at + d * wide * 0.5 - o * back, at - d * wide * 0.5 - o * back]), y0, y1, false)
	map._tint = whole


static func _v(p: Vector2, y := 0.0) -> Vector3:
	return Vector3(p.x, y, p.y)


static func _uv(name: String) -> Vector2:
	return OwnWares.patch(name)


## The wall facing nearest to `way`, the longest of those.
static func facing(walls: Array, way: Vector2) -> Array:
	var best: Array = walls[0]
	var most := -INF
	for w: Array in walls:
		var s := (w[2] as Vector2).dot(way.normalized()) * minf(float(w[3]), 60.0)
		if s > most:
			most = s
			best = w
	return best


## Thin courses of a second stone across the walls, every `step` metres from `y0` to `y1`.
static func _courses(b: OwnWares.Batch, walls: Array, y0: float, y1: float, step: float, tall: float, colour: String, fall: float, shade := 0.9) -> void:
	for w: Array in walls:
		var y := y0
		while y + tall < y1:
			var m := (w[0] as Vector2) + (w[1] as Vector2) * float(w[3]) * 0.5 + (w[2] as Vector2) * 0.035
			b.quad(_v(m, y + tall * 0.5), _v(w[2]), _v(w[1]) * float(w[3]) * 0.5, Vector3.UP * tall * 0.5, Rect2(_uv(colour), Vector2.ZERO), fall, shade, 1)
			y += step


## A row of merlons along the roof's edge. `steps` of them each narrower than the last (Al-Azhar's, Al-Hussein's), or
## one plain point (Najd's).
static func _merlons(b: OwnWares.Batch, walls: Array, y: float, wide: float, tall: float, gap: float, steps: int, colour: String, fall: float) -> void:
	for w: Array in walls:
		var l: float = w[3]
		var n := maxi(1, floori(l / (wide + gap)))
		var o: Vector2 = w[2]
		var d := _v(w[1])
		for k in n:
			var p := (w[0] as Vector2) + (w[1] as Vector2) * l * (k + 0.5) / n + o * 0.10
			for s in steps:
				var half := wide * 0.5 * (1.0 - float(s) / steps)
				var y0 := y + tall * s / steps
				for side: float in [1.0, -1.0]:
					var m := _v(p + o * 0.12 * side)
					if steps == 1:
						b.tri(m + d * half + Vector3.UP * y0, m - d * half + Vector3.UP * y0, m + Vector3.UP * (y0 + tall), _v(o) * side, _uv(colour), 0.95 if side > 0.0 else 0.7, fall, 2 if side > 0.0 else 1)
					else:
						b.quad(m + Vector3.UP * (y0 + tall / steps * 0.5), _v(o) * side, d * half, Vector3.UP * tall / steps * 0.5, Rect2(_uv(colour), Vector2.ZERO), fall, 0.95 if side > 0.0 else 0.7, 2 if side > 0.0 else 1)


## An upright block on a wall.
static func _block(b: OwnWares.Batch, at: Vector2, y: float, w: Array, size: Vector3, colour: String, fall: float, shade := 0.9, keep := 1) -> void:
	b.box(_v(at + (w[2] as Vector2) * size.z * 0.5, y), _v(w[1]), _v(w[2]), size, _uv(colour), fall, shade, keep)


## A pane with a grille of `bars` by `rails`, in a plain frame.
static func _window(b: OwnWares.Batch, at: Vector2, y: float, w: Array, wide: float, tall: float, pane: String, frame: String, fall: float, bars := 1, rails := 2, shade := 0.7) -> void:
	var d: Vector2 = w[1]
	var o: Vector2 = w[2]
	b.quad(_v(at + o * 0.04, y + tall * 0.5), _v(o), _v(d) * wide * 0.5, Vector3.UP * tall * 0.5, Rect2(_uv(pane), Vector2.ZERO), fall, shade)
	for s: float in [-1.0, 1.0]:
		_block(b, at + d * s * (wide * 0.5 + 0.09), y, w, Vector3(0.18, tall, 0.14), frame, fall)
	_block(b, at, y + tall, w, Vector3(wide + 0.5, 0.2, 0.18), frame, fall)
	_block(b, at, y - 0.16, w, Vector3(wide + 0.5, 0.16, 0.24), frame, fall)
	for k in bars:
		_block(b, at + d * wide * ((k + 1.0) / (bars + 1.0) - 0.5), y, w, Vector3(0.06, tall, 0.09), frame, fall, 0.7, 0)
	for k in rails:
		_block(b, at, y + tall * (k + 1.0) / (rails + 1.0), w, Vector3(wide, 0.06, 0.09), frame, fall, 0.7, 0)


static func _arch(b: OwnWares.Batch, at: Vector2, y: float, w: Array, wide: float, tall: float, point: float, glass: String, frame: String, rim: float, deep: float, fall: float, bars := 0, shade := 0.6) -> void:
	OwnLandmarks._arch(b, _v(at, y), _v(w[1]), _v(w[2]), wide, tall, point, glass, frame, rim, deep, fall, bars, shade)


## A balcony round a minaret on its flaring underside.
static func _gallery(top: OwnWares.Batch, at: Vector2, y: float, r: float, colour: String, fall: float, sides := 12) -> void:
	top.cone(_v(at, y - 1.3), r * 0.66, r, 1.3, _uv(colour), fall, sides, 0.62)
	top.ring(_v(at, y), r, 0.95, _uv(colour), fall, sides, 0.95)


## A Mamluk minaret: a square foot, an eight-sided shaft with niches, a round one, a small open lantern under a
## bulb. `heads` two: the shaft square all the way, two lanterns side by side (Al-Ghuri's).
static func _mamluk(map: CityMap, st: SurfaceTool, top: OwnWares.Batch, at: Vector2, ax: Vector2, h: float, tall: float, r: float, heads: int, fall: float) -> void:
	var none := PackedVector3Array()
	var az := Vector2(-ax.y, ax.x)
	var y1 := h + tall * 0.34
	var y2 := h + tall * 0.64
	var y3 := h + tall * 0.80
	var foot := OwnLandmarks._square(at, ax, r)
	map._extrude(st, none, foot, h, y1, false)
	map._proxy_ring(at, r * 0.9, h, h + tall * 0.95, 6)
	for w: Array in OwnLandmarks._walls(foot):
		var m: Vector2 = (w[0] as Vector2) + (w[1] as Vector2) * r
		_arch(top, m, h + tall * 0.10, w, r * 0.8, tall * 0.10, -1.0, "brown", "cream", 0.18, 0.14, fall, 0, 0.5)
	_gallery(top, at, y1, r * 1.55, "cream", fall, 8 if heads == 1 else 4)
	if heads == 2:
		var up := OwnLandmarks._square(at, ax, r * 0.86)
		map._extrude(st, none, up, y1, y2, false)
		for w: Array in OwnLandmarks._walls(up):
			var m: Vector2 = (w[0] as Vector2) + (w[1] as Vector2) * r * 0.86
			for k: float in [-0.4, 0.4]:
				_arch(top, m + (w[1] as Vector2) * k * r, y1 + tall * 0.06, w, r * 0.5, tall * 0.12, -1.0, "blue", "cream", 0.12, 0.10, fall, 0, 0.6)
		_gallery(top, at, y2, r * 1.5, "cream", fall, 4)
		for k: float in [-0.52, 0.52]:
			_lantern(top, at + az * k * r, y2 + 0.9, y3 + tall * 0.05, r * 0.42, fall)
		return
	map._ring_wall(st, at, r * 0.92, r * 0.86, y1, y2, 8, 0.0, Color.WHITE)
	for k in 8:
		var g := TAU * (k + 0.5) / 8.0 
		var o := Vector2(cos(g), sin(g))
		_arch(top, at + o * r * 0.86, y1 + tall * 0.07, [at, Vector2(-o.y, o.x), o, 0.0], r * 0.36, tall * 0.11, -1.0, "brown", "cream", 0.1, 0.09, fall, 0, 0.55)
	_gallery(top, at, y2, r * 1.32, "cream", fall, 12)
	map._ring_wall(st, at, r * 0.62, r * 0.56, y2, y3, 12, 0.0, Color.WHITE)
	_gallery(top, at, y3, r * 1.02, "cream", fall, 12)
	_lantern(top, at, y3 + 0.9, h + tall * 0.90, r * 0.60, fall)


## Eight thin posts from `y0` to `y1` under a ring and a stone bulb with its gilt finial.
static func _lantern(top: OwnWares.Batch, at: Vector2, y0: float, y1: float, r: float, fall: float) -> void:
	for k in 8:
		var g := TAU * k / 8.0
		top.cone(_v(at + Vector2(cos(g), sin(g)) * r * 0.82, y0), 0.10, 0.10, y1 - y0, _uv("cream"), fall, 4, 0.85, 1)
	top.cone(_v(at, y0), r * 0.42, r * 0.42, y1 - y0, _uv("tan"), fall, 6, 0.5)
	top.cone(_v(at, y1 - 0.4), r * 0.8, r * 1.2, 0.5, _uv("cream"), fall, 10, 0.7)
	top.ring(_v(at, y1 + 0.1), r * 1.2, 0.3, _uv("cream"), fall, 10, 0.95)
	top.cone(_v(at, y1 + 0.4), r * 0.45, r * 0.85, r * 1.0, _uv("cream"), fall, 10, 0.85)
	top.cone(_v(at, y1 + 0.4 + r * 1.0), r * 0.85, r * 0.12, r * 1.5, _uv("cream"), fall, 10, 0.95)
	top.finial(_v(at, y1 + 0.3 + r * 2.5), r * 1.4, _uv("ochre"), fall)


## An Ottoman minaret: slim and many-sided under a long pointed cap.
static func _pencil(map: CityMap, st: SurfaceTool, top: OwnWares.Batch, at: Vector2, ax: Vector2, h: float, tall: float, r: float, galleries: int, cap: String, fall: float) -> void:
	var foot := OwnLandmarks._square(at, ax, r * 1.15)
	map._extrude(st, PackedVector3Array(), foot, h, h + tall * 0.16, false)
	OwnLandmarks._band(top, OwnLandmarks._walls(foot), h + tall * 0.16 - 0.4, h + tall * 0.16, 0.2, "cream", fall)
	map._proxy_ring(at, r * 0.9, h, h + tall * 0.95, 6)
	var y := h + tall * 0.16
	var end := h + tall * 0.80
	var a := r
	for k in galleries + 1:
		var y1 := y + (end - h - tall * 0.16) / (galleries + 1)
		map._ring_wall(st, at, a, a * 0.9, y, y1, 12, 0.0, Color.WHITE)
		if k < galleries:
			_gallery(top, at, y1, a * 1.5, "cream", fall, 14)
		a *= 0.84
		y = y1
	top.ring(_v(at, end), a * 1.32, 0.5, _uv("cream"), fall, 12, 0.95)
	top.cone(_v(at, end + 0.5), a * 1.28, 0.05, tall * 0.18, _uv(cap), fall, 12, 0.85)
	top.finial(_v(at, h + tall * 0.98), 1.7, _uv("ochre"), fall)


## A dome on its drum with a ring of windows.
static func _domed(map: CityMap, st: SurfaceTool, top: OwnWares.Batch, c: Vector2, r: float, y: float, drum: float, tall: float, colour: String, rib: String, fall: float) -> void:
	map._ring_wall(st, c, r, r, y, y + drum, 20, 0.0, Color.WHITE, true)
	map._proxy_ring(c, r * 0.9, y, y + drum + r * tall * 0.7, 8)
	for k in 12:
		var g := TAU * (k + 0.5) / 12.0
		var o := Vector2(cos(g), sin(g))
		_arch(top, c + o * r, y + drum * 0.25, [c, Vector2(-o.y, o.x), o, 0.0], r * 0.22, drum * 0.32, 1.1, "black", "cream", 0.12, 0.10, fall, 0, 0.8)
	top.ring(_v(c, y + drum - 0.3), r * 1.05, 0.45, _uv("cream"), fall, 24, 0.95)
	top.dome(_v(c, y + drum + 0.15), r, tall, _uv(colour), _uv(rib), fall, 0.9, 24)
	top.finial(_v(c, y + drum + r * tall), 2.2, _uv("ochre"), fall)


## The spot in `poly` nearest `at` with a square of `half` clear of its edges, or INF.
static func _spot(poly: PackedVector2Array, at: Vector2, ax: Vector2, half: float) -> Vector2:
	var c := CityMap._centroid(poly)
	for k in 40:
		var p := at.lerp(c, k / 40.0)
		if OwnLandmarks._inside(poly, OwnLandmarks._square(p, ax, half)):
			return p
	return Vector2.INF


## The middles of the small round footprints the map has inside `poly` (its minarets), nearest to `to` first.
static func _spires(map: CityMap, poly: PackedVector2Array, to: Vector2) -> Array[Vector2]:
	var found: Array[Vector2] = []
	for b: Dictionary in map.data["buildings"]:
		var q: Array = b["poly"]
		if q.size() < 10 or absf(float(q[0][0]) - poly[0].x) > 250.0:
			continue
		var box := Rect2(Vector2(q[0][0], q[0][1]), Vector2.ZERO)
		for e: Array in q:
			box = box.expand(Vector2(e[0], e[1]))
		if maxf(box.size.x, box.size.y) < 6.0 and Geometry2D.is_point_in_polygon(box.get_center(), poly):
			found.append(box.get_center())
	found.sort_custom(func(p: Vector2, q: Vector2) -> bool: return p.distance_squared_to(to) < q.distance_squared_to(to))
	return found


# ------------------------------------------------------------------ Al-Azhar, Cairo

static func _azhar(map: CityMap, st: SurfaceTool, near: OwnWares.Batch, top: OwnWares.Batch, poly: PackedVector2Array, walls: Array, h: float, fall: float) -> void:
	OwnLandmarks._band(near, walls, 0.0, 1.2, 0.14, "cream", fall, 0.62, 1)
	_courses(near, walls, 1.8, h - 1.2, 1.2, 0.42, "cream", fall, 0.80)
	OwnLandmarks._band(near, walls, h - 0.9, h - 0.6, 0.20, "cream", fall, 0.95)
	OwnLandmarks._band(near, walls, h - 0.05, h + 0.35, 0.26, "cream", fall, 0.95)
	_merlons(near, walls, h + 0.35, 1.0, 1.3, 0.35, 3, "cream", fall)
	var front := facing(walls, Vector2(-0.8, -0.6))
	# (Towards its northern end: the mosque across the lane has its own minaret right before the middle.)
	var gate: Vector2 = (front[0] as Vector2) + (front[1] as Vector2) * float(front[3]) * (0.5 + 0.24 * (1.0 if (front[1] as Vector2).y < 0.0 else -1.0))
	for w: Array in walls:
		var l: float = w[3]
		if l < 5.0:
			continue
		var n := maxi(1, floori(l / 5.6))
		for k in n:
			var at := (w[0] as Vector2) + (w[1] as Vector2) * l * (k + 0.5) / n
			if w == front and at.distance_to(gate) < 10.5:
				continue
			# A tall keel-arched recess with a grilled window low in it and a stucco one above.
			_arch(near, at, 1.2, w, 2.9, 4.4, -1.1, "cream", "cream", 0.26, 0.20, fall, 0, 0.60)
			_window(near, at, 1.9, w, 1.4, 2.0, "black", "brown", fall, 2, 3, 0.9)
			_arch(near, at + (w[2] as Vector2) * 0.02, 4.9, w, 0.9, 0.8, 1.0, "navy", "cream", 0.14, 0.12, fall, 1, 0.6)
			if k > 0:
				# (A round boss in the spandrel between two arches.)
				var s := (w[0] as Vector2) + (w[1] as Vector2) * l * k / n
				_block(near, s, 6.2, w, Vector3(0.8, 0.8, 0.10), "teal", fall, 0.7, 0)
	# The gate of two arches side by side under one carved, tiled face, taller than the wall.
	var d: Vector2 = front[1]
	var o: Vector2 = front[2]
	var high := h + 3.6
	_stone(map, st, gate, front, 17.0, 0.0, high, 0.35, 1.4, Color(1.06, 1.05, 1.04))
	top.box(_v(gate - o * 0.45, high), _v(d), _v(o), Vector3(17.6, 0.45, 2.2), _uv("cream"), fall, 1.0)
	_merlons(top, [[gate - d * 8.5 + o * 0.2, d, o, 17.0]], high + 0.45, 1.05, 1.5, 0.35, 3, "cream", fall)
	var g := gate + o * 0.35
	for s: float in [-1.0, 1.0]:
		var at := g + d * s * 3.7
		_arch(near, at, 0.0, front, 4.6, 5.0, 1.0, "brown", "cream", 0.7, 0.25, fall, 0, 0.35)
		_window(near, at + o * 0.02, 0.1, front, 2.6, 4.0, "brown", "cream", fall, 1, 3, 0.9)
		_block(near, g + d * s * 7.6, 0.0, front, Vector3(1.0, h - 0.4, 0.22), "cream", fall, 0.85)
		_arch(near, g + d * s * 3.7, h - 0.2, front, 1.3, 1.0, 1.0, "navy", "cream", 0.22, 0.14, fall, 1, 0.6)
	_block(near, g, 8.2, front, Vector3(14.0, 0.5, 0.16), "teal", fall, 0.65)
	_block(near, g, h + 2.6, front, Vector3(15.4, 0.5, 0.16), "blue", fall, 0.75)
	_block(near, g, 0.0, front, Vector3(1.2, 6.0, 0.2), "cream", fall, 0.85)
	# Its minarets where the map has them, bare posts till now: three by the gate, Al-Ghuri's with two heads in the
	# middle, an Ottoman one at the back.
	var ax := d
	var spires := _spires(map, poly, gate)
	for i in spires.size():
		if i == 3:
			_pencil(map, st, top, spires[i], ax, h, 30.0, 1.8, 1, "grey", fall)
		elif i < 3:
			var m: Array = [[31.0, 2.3, 1], [38.0, 2.5, 2], [28.0, 2.2, 1]][i]
			_mamluk(map, st, top, spires[i], ax, h, m[0], m[1], m[2], fall)
	var c := CityMap._centroid(poly)
	for q: Array in [[c - o * 22.0, 6.0, "white"], [gate - o * 9.0 + d * 33.0, 4.0, "cream"], [gate - o * 9.0 - d * 27.0, 3.6, "cream"]]:
		var p := _spot(poly, q[0], ax, float(q[1]) + 0.6)
		if p != Vector2.INF:
			_domed(map, st, top, p, q[1], h, 2.6, 1.05, q[2], "tan", fall)


# ------------------------------------------------------------------ Al-Hussein, Cairo

static func _hussein(map: CityMap, st: SurfaceTool, near: OwnWares.Batch, top: OwnWares.Batch, poly: PackedVector2Array, walls: Array, h: float, fall: float) -> void:
	OwnLandmarks._band(near, walls, 0.0, 1.3, 0.16, "cream", fall, 0.8, 1)
	OwnLandmarks._band(near, walls, h - 1.0, h - 0.7, 0.18, "cream", fall, 0.95)
	OwnLandmarks._band(near, walls, h - 0.05, h + 0.4, 0.28, "cream", fall, 1.0)
	_merlons(near, walls, h + 0.4, 0.95, 1.25, 0.4, 3, "cream", fall)
	var front := facing(walls, Vector2(-0.4, 0.9))
	for w: Array in walls:
		var l: float = w[3]
		var d: Vector2 = w[1]
		var o: Vector2 = w[2]
		var n := maxi(3, floori(l / 5.8))
		if n % 2 == 0:
			n += 1
		var doors := [n / 2] if w != front else [n / 2 - 3, n / 2, n / 2 + 3]
		for k in n + 1:
			_block(near, (w[0] as Vector2) + d * (0.5 + (l - 1.0) * k / n), 1.3, w, Vector3(0.75, h - 2.3, 0.3), "cream", fall, 0.85)
		for k in n:
			var at := (w[0] as Vector2) + d * (0.5 + (l - 1.0) * (k + 0.5) / n)
			if k in doors:
				# A marble door case standing a hand's breadth out, a pointed arch in it, a gable over.
				_block(near, at, 0.0, w, Vector3(4.4, h - 1.2, 0.34), "white", fall, 0.9, 2)
				_arch(near, at + o * 0.34, 0.1, w, 2.8, 4.0, -1.0, "maroon", "tan", 0.3, 0.16, fall, 0, 0.5)
				_window(near, at + o * 0.36, 0.1, w, 1.9, 3.3, "brown", "ochre", fall, 1, 3, 0.8)
				_block(near, at + o * 0.34, h - 1.9, w, Vector3(3.6, 0.4, 0.1), "green", fall, 0.7, 0)
				continue
			# Two lancets and a round light over them in one pointed white frame.
			_arch(near, at, 1.5, w, 2.6, 3.7, -1.15, "cream", "white", 0.26, 0.2, fall, 0, 0.8)
			for s: float in [-0.62, 0.62]:
				_arch(near, at + d * s + o * 0.03, 1.8, w, 0.9, 2.7, -1.0, "navy", "white", 0.1, 0.12, fall, 1, 0.55)
			_arch(near, at + o * 0.03, 5.3, w, 0.8, 0.2, 1.0, "teal", "white", 0.1, 0.12, fall, 0, 0.6)
	var fd: Vector2 = front[1]
	var fo: Vector2 = front[2]
	var ax := fd
	# The tall slim minaret on the square's corner, an old low one by the green dome of the shrine.
	var p := _spot(poly, (front[0] as Vector2) + fd * 3.4 - fo * 3.4, ax, 2.9)
	if p != Vector2.INF:
		_pencil(map, st, top, p, ax, h, 42.0, 2.3, 2, "grey", fall)
	p = _spot(poly, (front[0] as Vector2) + fd * (float(front[3]) - 6.0) - fo * 14.0, ax, 2.6)
	if p != Vector2.INF:
		_mamluk(map, st, top, p, ax, h, 19.0, 1.9, 1, fall)
	p = _spot(poly, (front[0] as Vector2) + fd * float(front[3]) * 0.72 - fo * 24.0, ax, 8.0)
	if p != Vector2.INF:
		_domed(map, st, top, p, 7.0, h, 3.6, 1.05, "pine", "green", fall)


# ------------------------------------------------------------------ Imam Turki's mosque and Qasr Al-Hokm, Riyadh

## A stepped cluster of small three-cornered openings, the widest row lowest.
static func _triangles(b: OwnWares.Batch, at: Vector2, y: float, w: Array, rows: int, size: float, fall: float, keep := 1) -> void:
	var d := _v(w[1])
	var o := _v(w[2])
	for r in rows:
		var n := rows - r
		for k in n:
			var m := _v(at, y + r * size * 1.45) + d * (k - (n - 1) * 0.5) * size * 1.5 + o * 0.04
			b.tri(m - d * size * 0.5, m + d * size * 0.5, m + Vector3.UP * size, o, _uv("black"), 0.8, fall, keep)


static func _najdi(map: CityMap, st: SurfaceTool, near: OwnWares.Batch, top: OwnWares.Batch, poly: PackedVector2Array, walls: Array, h: float, fall: float, mosque: bool) -> void:
	OwnLandmarks._band(near, walls, 0.0, 0.9, 0.12, "cream", fall, 0.62, 1)
	_courses(near, walls, 2.4, h - 0.6, 1.5, 0.06, "brown", fall, 0.75)
	OwnLandmarks._band(near, walls, h - 0.1, h + 0.8, 0.20, "cream", fall, 0.95)
	_merlons(near, walls, h + 0.8, 0.9, 0.9, 0.9, 1, "cream", fall)
	var front := facing(walls, Vector2(0.45, 0.9) if mosque else Vector2(-0.8, -0.55))
	var gate: Vector2 = (front[0] as Vector2) + (front[1] as Vector2) * float(front[3]) * 0.5
	for w: Array in walls:
		var l: float = w[3]
		var d: Vector2 = w[1]
		var o: Vector2 = w[2]
		if l < 6.0:
			continue
		var bay := 6.4 if mosque else 8.0
		var n := maxi(1, floori(l / bay))
		for k in n:
			var at := (w[0] as Vector2) + d * l * (k + 0.5) / n
			if w == front and at.distance_to(gate) < 11.0:
				continue
			if mosque:
				# A tall plain opening in shade between piers, a screen of wood low in it.
				_block(near, at, 0.9, w, Vector3(3.9, h - 3.3, 0.10), "cream", fall, 0.85, 2)
				near.quad(_v(at + o * 0.13, 0.9 + (h - 4.0) * 0.5), _v(o), _v(d) * 1.5, Vector3.UP * (h - 4.0) * 0.5, Rect2(_uv("brown"), Vector2.ZERO), fall, 0.34)
				for s: float in [-1.0, 0.0, 1.0]:
					_block(near, at + d * s * 0.75 + o * 0.12, 0.9, w, Vector3(0.12, h - 4.0, 0.06), "brown", fall, 0.8, 0)
				_block(near, at + o * 0.12, 3.4, w, Vector3(3.0, 0.16, 0.08), "brown", fall, 0.9, 0)
				_triangles(near, at, h - 1.9, w, 2, 0.5, fall, 0)
			else:
				# High blank walls: slits below, stepped clusters of triangles above, a few deep windows between.
				for s: float in [-1.3, 0.0, 1.3]:
					near.quad(_v(at + d * s + o * 0.05, 3.5), _v(o), _v(d) * 0.18, Vector3.UP * 1.3, Rect2(_uv("black"), Vector2.ZERO), fall, 0.8, 1)
				if k % 2 == 0:
					_triangles(near, at, h - 5.6, w, 4, 0.62, fall)
				else:
					for s: float in [-1.5, 1.5]:
						_window(near, at + d * s, 7.0, w, 1.3, 2.2, "black", "cream", fall, 1, 2, 0.75)
					_triangles(near, at, h - 3.0, w, 2, 0.55, fall)
				if k > 0:
					_stone(map, st, (w[0] as Vector2) + d * l * k / n, w, 1.4, 0.0, h - 0.1, 0.24, 0.1, Color(1.05, 1.04, 1.03))
	# The gate: one tall flat frame with a deep doorway under a wall of triangles.
	var gd: Vector2 = front[1]
	var go: Vector2 = front[2]
	var over := 3.2 if mosque else 4.2
	_stone(map, st, gate, front, 18.0, 0.0, h + over, 0.36, 3.4, Color(1.07, 1.06, 1.05))
	_merlons(top, [[gate - gd * 9.0 + go * 0.15, gd, go, 18.0]], h + over, 1.0, 1.0, 0.8, 1, "cream", fall)
	var g := gate + go * 0.36
	var door := minf(h - 2.6, 8.5)
	near.quad(_v(g + go * 0.03, door * 0.5), _v(go), _v(gd) * 4.0, Vector3.UP * door * 0.5, Rect2(_uv("brown"), Vector2.ZERO), fall, 0.32)
	_block(near, g, door, front, Vector3(9.4, 0.7, 0.22), "cream", fall, 0.95, 2)
	for s: float in [-1.0, 1.0]:
		_block(near, g + gd * s * 4.35, 0.0, front, Vector3(0.7, door, 0.22), "cream", fall, 0.95, 2)
		_block(near, g + gd * s * 1.15, 0.0, front, Vector3(2.1, 4.2, 0.12), "brown", fall, 0.95)
		for k in 3:
			_block(near, g + gd * s * 1.15 + go * 0.12, 0.7 + k * 1.2, front, Vector3(1.7, 0.10, 0.04), "ochre", fall, 0.9, 0)
		_triangles(near, g + gd * s * 6.9, h - 6.0, front, 4, 0.55, fall)
	_triangles(top, g, h + 0.4, front, 3 if mosque else 4, 0.62, fall)
	var ax := gd
	if mosque:
		# Two square minarets, plain to near their tops, by the gate.
		for s: float in [-1.0, 1.0]:
			var p := _spot(poly, gate + gd * s * 21.0 - go * 6.0, ax, 3.0)
			if p != Vector2.INF:
				_square_minaret(map, st, top, p, ax, h, 38.0, 2.7, fall)
		return
	# The palace's square towers, a storey over its walls, at its corners and either side of the gate.
	var stood: Array[Vector2] = []
	var tries: Array[Vector2] = [gate + gd * 15.0 - go * 5.0, gate - gd * 15.0 - go * 5.0]
	tries.append_array(Array(poly))
	for t in tries:
		var p := _spot(poly, t, ax, 4.6)
		var clear := p != Vector2.INF and stood.size() < 7
		for q in stood:
			clear = clear and q.distance_to(p) > 22.0
		if not clear:
			continue
		stood.append(p)
		var sq := OwnLandmarks._square(p, ax, 4.2)
		var up := h + (7.0 if stood.size() < 3 else 5.0)
		map._extrude(st, PackedVector3Array(), sq, h, up, false)
		map._proxy(sq, h, up, false)
		var tw := OwnLandmarks._walls(sq)
		OwnLandmarks._band(top, tw, up - 0.3, up + 0.5, 0.2, "cream", fall)
		_merlons(top, tw, up + 0.5, 0.95, 1.0, 0.7, 1, "cream", fall)
		for w: Array in tw:
			_triangles(top, (w[0] as Vector2) + (w[1] as Vector2) * 4.2, h + 1.3, w, 3, 0.62, fall, 2)


static func _square_minaret(map: CityMap, st: SurfaceTool, top: OwnWares.Batch, at: Vector2, ax: Vector2, h: float, tall: float, half: float, fall: float) -> void:
	var none := PackedVector3Array()
	var y1 := h + tall * 0.80
	var y2 := h + tall
	map._extrude(st, none, OwnLandmarks._square(at, ax, half), h, y1, false)
	map._extrude(st, none, OwnLandmarks._square(at, ax, half * 0.72), y1, y2, false)
	map._proxy_ring(at, half, h, y2, 4)
	var low := OwnLandmarks._walls(OwnLandmarks._square(at, ax, half))
	var high := OwnLandmarks._walls(OwnLandmarks._square(at, ax, half * 0.72))
	OwnLandmarks._band(top, low, y1 - 0.3, y1 + 0.8, 0.45, "cream", fall)
	OwnLandmarks._band(top, high, y2 - 0.2, y2 + 0.5, 0.25, "cream", fall)
	_merlons(top, high, y2 + 0.5, 0.8, 0.9, 0.3, 1, "cream", fall)
	for w: Array in low:
		var m: Vector2 = (w[0] as Vector2) + (w[1] as Vector2) * half
		_triangles(top, m, y1 - 7.0, w, 4, 0.72, fall, 2)
		for y: float in [0.18, 0.40]:
			top.quad(_v(m + (w[2] as Vector2) * 0.04, h + tall * y), _v(w[2]), _v(w[1]) * 0.22, Vector3.UP * 1.8, Rect2(_uv("black"), Vector2.ZERO), fall, 0.8)
	for w: Array in high:
		var m: Vector2 = (w[0] as Vector2) + (w[1] as Vector2) * half * 0.72
		top.quad(_v(m + (w[2] as Vector2) * 0.04, (y1 + y2) * 0.5 + 0.6), _v(w[2]), _v(w[1]) * half * 0.36, Vector3.UP * tall * 0.055, Rect2(_uv("brown"), Vector2.ZERO), fall, 0.35)
	top.finial(_v(at, y2 + 0.3), 2.6, _uv("ochre"), fall)


# ------------------------------------------------------------------ The Palace of Justice, Damascus

static func _justice(map: CityMap, st: SurfaceTool, near: OwnWares.Batch, top: OwnWares.Batch, walls: Array, h: float, fall: float) -> void:
	var floor_h := h / 3.0
	OwnLandmarks._band(near, walls, 0.0, 1.0, 0.18, "grey", fall, 0.6, 1)
	_courses(near, walls, 1.4, floor_h - 0.3, 0.9, 0.38, "grey", fall, 0.62)
	_courses(near, walls, floor_h + 0.7, h - 1.2, 1.8, 0.30, "cream", fall, 0.78)
	OwnLandmarks._band(near, walls, floor_h - 0.2, floor_h + 0.15, 0.24, "cream", fall, 0.95)
	OwnLandmarks._band(near, walls, h - 0.9, h - 0.6, 0.20, "grey", fall, 0.6, 1)
	OwnLandmarks._band(near, walls, h - 0.2, h + 0.35, 0.55, "cream", fall, 0.95)
	OwnLandmarks._band(near, walls, h + 0.35, h + 1.2, 0.20, "cream", fall, 0.85)
	var front := facing(walls, Vector2(1.0, 0.0))
	var gate: Vector2 = (front[0] as Vector2) + (front[1] as Vector2) * float(front[3]) * 0.5
	for w: Array in walls:
		var l: float = w[3]
		if l < 3.6:
			continue
		var n := maxi(1, floori(l / 4.4))
		for k in n:
			var at := (w[0] as Vector2) + (w[1] as Vector2) * l * (k + 0.5) / n
			if w == front and at.distance_to(gate) < 10.4:
				continue
			_arch(near, at, 1.0, w, 1.9, 1.9, 1.0, "black", "cream", 0.24, 0.16, fall, 1, 0.75)
			for s: float in [-0.62, 0.62]:
				_arch(near, at + (w[1] as Vector2) * s, floor_h + 1.1, w, 0.95, 1.9, 1.0, "navy", "cream", 0.14, 0.14, fall, 1, 0.5)
				_window(near, at + (w[1] as Vector2) * s, floor_h * 2.0 + 0.9, w, 0.9, 2.1, "navy", "cream", fall, 1, 2, 0.5)
			_block(near, at, floor_h + 0.75, w, Vector3(2.9, 0.22, 0.4), "cream", fall, 0.95)
	# A tall porch laid on the wall: three great arches in striped stone, a crowning step.
	var d: Vector2 = front[1]
	var o: Vector2 = front[2]
	_stone(map, st, gate, front, 18.6, 0.0, h + 0.6, 0.4, 1.4, Color(1.05, 1.05, 1.05))
	top.box(_v(gate - o * 0.5, h + 0.6), _v(d), _v(o), Vector3(19.4, 0.6, 2.2), _uv("cream"), fall, 1.0)
	top.box(_v(gate - o * 0.6, h + 1.2), _v(d), _v(o), Vector3(14.0, 1.5, 1.6), _uv("cream"), fall, 0.88)
	top.box(_v(gate - o * 0.55, h + 2.7), _v(d), _v(o), Vector3(14.6, 0.4, 1.9), _uv("cream"), fall, 1.0)
	var g := gate + o * 0.4
	for k in 9:
		_block(near, g, 1.0 + k * 1.3, front, Vector3(18.6, 0.36, 0.03), "grey", fall, 0.62, 1)
	for s: float in [-5.6, 0.0, 5.6]:
		_arch(near, g + d * s + o * 0.04, 0.1, front, 3.9, 6.6, 1.0, "brown", "white", 0.42, 0.26, fall, 0, 0.28)
		_window(near, g + d * s + o * 0.08, 0.1, front, 2.4, 3.6, "brown", "cream", fall, 1, 3, 0.8)
		_block(near, g + d * s + o * 0.04, 4.6, front, Vector3(3.9, 0.25, 0.2), "cream", fall, 0.9)
		for t: float in [-1.0, 0.0, 1.0]:
			_arch(near, g + d * (s + t * 1.25), floor_h * 2.0 + 0.9, front, 0.9, 1.7, 1.0, "navy", "white", 0.12, 0.14, fall, 0, 0.5)
	for s: float in [-8.6, -2.8, 2.8, 8.6]:
		_block(near, g + d * s, 0.0, front, Vector3(0.9, h - 0.4, 0.24), "cream", fall, 1.0)
	for k in 3:
		_block(near, g + o * 0.15 * (2 - k), 0.0, front, Vector3(17.0 - k * 0.6, 0.12 * (k + 1), 0.16), "grey", fall, 0.9)


# ------------------------------------------------------------------ The National Theatre, Algiers

static func _theatre(near: OwnWares.Batch, top: OwnWares.Batch, walls: Array, h: float, fall: float) -> void:
	var low := 6.2
	OwnLandmarks._band(near, walls, 0.0, 0.9, 0.2, "grey", fall, 0.8, 1)
	for y: float in [1.6, 2.6, 3.6, 4.6]:
		OwnLandmarks._band(near, walls, y, y + 0.07, 0.03, "tan", fall, 0.6, 0)
	OwnLandmarks._band(near, walls, low, low + 0.5, 0.42, "white", fall, 0.95)
	OwnLandmarks._band(near, walls, h - 3.2, h - 2.8, 0.25, "white", fall, 0.95, 1)
	OwnLandmarks._band(near, walls, h - 0.9, h - 0.3, 0.6, "white", fall, 1.0)
	OwnLandmarks._band(near, walls, h + 0.7, h + 0.95, 0.3, "white", fall, 1.0)
	var front := facing(walls, Vector2(1.0, 0.35))
	var gate: Vector2 = (front[0] as Vector2) + (front[1] as Vector2) * float(front[3]) * 0.5
	for w: Array in walls:
		var l: float = w[3]
		var d: Vector2 = w[1]
		var o: Vector2 = w[2]
		if l < 3.2:
			continue
		var n := maxi(1, roundi(l / 4.6))
		if w == front and n % 2 == 0:
			n += 1
		for k in n + 1:
			var p := (w[0] as Vector2) + d * (0.45 + (l - 0.9) * k / n)
			# A giant pilaster over the arcade, its foot and leafy head; a post in the balustrade above it.
			_block(near, p, low + 0.5, w, Vector3(0.8, h - 3.7 - low, 0.28), "white", fall, 0.95)
			_block(near, p, h - 4.1, w, Vector3(1.05, 0.9, 0.42), "cream", fall, 1.0, 0)
			_block(near, p, low + 0.5, w, Vector3(1.05, 0.6, 0.38), "white", fall, 1.0, 0)
			_block(near, p, h - 0.3, w, Vector3(0.7, 1.3, 0.34), "white", fall, 1.0)
		var little := floori(l / 0.62)
		for k in little:
			_block(near, (w[0] as Vector2) + d * l * (k + 0.5) / little, h - 0.3, w, Vector3(0.22, 1.0, 0.2), "white", fall, 0.9, 0)
		for k in n:
			var at := (w[0] as Vector2) + d * (0.45 + (l - 0.9) * (k + 0.5) / n)
			_arch(near, at, 0.1 if w == front else 0.9, w, 2.5, 3.6 if w == front else 2.8, 1.0, "brown" if w == front else "black", "white", 0.3, 0.22, fall, 1, 0.45)
			_arch(near, at, low + 1.5, w, 1.9, 3.4, 1.0, "navy", "white", 0.26, 0.2, fall, 1, 0.55)
			_block(near, at, low + 0.9, w, Vector3(2.6, 0.55, 0.45), "white", fall, 0.95)
			_block(near, at, low + 6.5, w, Vector3(0.6, 0.8, 0.34), "cream", fall, 1.0, 0)
			_window(near, at, h - 6.2, w, 1.4, 1.7, "navy", "white", fall, 1, 1, 0.55)
	# The front's own crown: a low gable over its three middle bays, the shield in it left plain.
	var fd: Vector2 = front[1]
	var fo: Vector2 = front[2]
	var half := minf(8.0, float(front[3]) * 0.3)
	top.box(_v(gate - fo * 0.4, h + 0.95), _v(fd), _v(fo), Vector3(half * 2.0, 1.3, 1.6), _uv("white"), fall, 0.92)
	for s: float in [1.0, -1.0]:
		var m := _v(gate - fo * 0.4 + fo * 0.8 * s, h + 2.25)
		top.tri(m - _v(fd) * (half + 0.4), m + _v(fd) * (half + 0.4), m + Vector3.UP * 2.6, _v(fo) * s, _uv("white"), 0.95, fall)
	for s: float in [1.0, -1.0]:
		var a := _v(gate - fo * 0.4, h + 2.25) + _v(fd) * (half + 0.4) * s
		var b := _v(gate - fo * 0.4, h + 4.85)
		var z := _v(fo) * 0.95
		top.four(a - z, a + z, b + z, b - z, (Vector3.UP * (half + 0.4) + _v(fd) * 2.6 * s).normalized(), _uv("cream"), 1.0, fall)
	near.box(_v(gate + fo * 0.45, h + 2.7), _v(fd), _v(fo), Vector3(1.5, 1.4, 0.12), _uv("ochre"), fall, 0.8, 1)
