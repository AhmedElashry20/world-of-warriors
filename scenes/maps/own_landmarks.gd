class_name OwnLandmarks
## Two landmarks dressed as themselves, on the solid walls they always had: the Muhammad al-Amin Mosque in Beirut
## (the blue domes, four tall minarets, ochre stone: a bare box with a small dome before) and the Egyptian Museum on
## Tahrir Square (its red walls, white trim, arched door and dome: a block of flats with washing before). Drawn
## only: every wall, roof and corner that stops a step or a shot is CityMap's own, unchanged. Built from the
## footprint here, no model file; painted parts wear the plain patches of OwnWares' sheet.

const OWN := true
const NAMES := {"Muhammad al-Amin Mosque": "amin", "Egyptian Museum": "museum"}
const MUSEUM_RED := Color(0.86, 0.52, 0.43)
const SEEN := 420.0
const SEEN_TOP := 1400.0


static func which(b: Dictionary) -> String:
	if not OWN:
		return ""
	var named := String(b.get("name", ""))
	return String(NAMES.get(named, OwnCityLandmarks.NAMES.get(named, "")))


## Its walls' material, or `mat` where it keeps the town's stone.
static func wall(kind: String, mat: Material) -> Material:
	if kind == "museum":
		return MapKit.building("grey_plaster_03", 2.4, "1k", Color(0.96, 0.66, 0.54), "", 0.30)
	return OwnCityLandmarks.wall(kind) if OwnCityLandmarks.LOOKS.has(kind) else mat


static func tint(kind: String) -> Color:
	if OwnCityLandmarks.LOOKS.has(kind):
		return OwnCityLandmarks.LOOKS[kind][1]
	return MUSEUM_RED if kind == "museum" else Color(1.0, 0.90, 0.68)


## Dresses the building `kind` with the footprint `poly` (counter-clockwise), `h` high: stone parts into its walls'
## own `st`, the painted ones as meshes under `map`.
static func dress(map: CityMap, kind: String, st: SurfaceTool, poly: PackedVector2Array, h: float) -> void:
	if map.server_only or st == null or not OwnWares.ready():
		return
	_round = 4 if OwnWares.low() else 6
	var near := OwnWares.Batch.new()
	var top := OwnWares.Batch.new()
	# (Big shapes: they keep their frames and piers further off than a sack of rice does.)
	near.off = [0.0, 0.25, 0.8]
	top.off = [0.0, 0.3, 1.2]
	var fall := float(map.fall_at(CityMap._centroid(poly)) + 1)
	match kind:
		"amin":
			near.dim = 0.7
			_amin(map, st, near, top, poly, h, fall)
		"museum":
			near.dim = 0.5
			top.dim = 0.6
			_museum(map, st, near, top, poly, h, fall)
		_:
			var dims := OwnCityLandmarks.dims(kind)
			near.dim = dims.x
			top.dim = dims.y
			OwnCityLandmarks.dress(map, kind, st, near, top, poly, h, fall)
	var parts := [[top, SEEN_TOP, "Top"]]
	# (Its walls in four, by the side they stand on: the ones across from the player lighter, those behind not drawn.)
	for q: OwnWares.Batch in quarters(near, CityMap._centroid(poly)):
		parts.append([q, SEEN, "Walls%d" % parts.size()])
	for part: Array in parts:
		if (part[0] as OwnWares.Batch).empty():
			continue
		var mi := MeshInstance3D.new()
		mi.name = "OwnLandmark_%s_%s" % [kind, part[2]]
		mi.mesh = (part[0] as OwnWares.Batch).commit()
		mi.visibility_range_end = part[1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if part[2] == "Top" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		map.add_child(mi)


## `b` cut in four round `c`, every triangle whole in one of them.
static func quarters(b: OwnWares.Batch, c: Vector2) -> Array[OwnWares.Batch]:
	var out: Array[OwnWares.Batch] = []
	var at: Array[PackedInt32Array] = []
	for g in 4:
		var one := OwnWares.Batch.new()
		one.off = b.off
		out.append(one)
		var none := PackedInt32Array()
		none.resize(b.verts.size())
		none.fill(-1)
		at.append(none)
	for k in 3:
		var from := b.levels[k]
		for t in range(0, from.size(), 3):
			var m := (b.verts[from[t]] + b.verts[from[t + 1]] + b.verts[from[t + 2]]) / 3.0
			var g := (1 if m.x > c.x else 0) + (2 if m.z > c.y else 0)
			var one := out[g]
			for e in 3:
				var i := from[t + e]
				if at[g][i] < 0:
					at[g][i] = one.verts.size()
					one.verts.append(b.verts[i])
					one.normals.append(b.normals[i])
					one.uvs.append(b.uvs[i])
					one.uv2s.append(b.uv2s[i])
					one.colours.append(b.colours[i])
					one.falls.append(b.falls[i])
				one.levels[k].append(at[g][i])
	return out


## The walls of `poly` one after another: [corner, along, out, length].
static func _walls(poly: PackedVector2Array) -> Array:
	var out := []
	for i in poly.size():
		var a := poly[i]
		var e := poly[(i + 1) % poly.size()] - a
		var l := e.length()
		if l > 0.5:
			var d := e / l
			out.append([a, d, Vector2(d.y, -d.x), l])
	return out


static func _v(p: Vector2, y := 0.0) -> Vector3:
	return Vector3(p.x, y, p.y)


static func _uv(name: String) -> Vector2:
	return OwnWares.patch(name)


## How many pieces go to half an arch's round (fewer on the lowest setting).
static var _round := 6


## A tall opening on a wall: its foot's middle `at`, `w` wide, `h` to the spring of its arch (`point`: how much
## higher than round; under 0 two straight-backed curves meeting in a point, that much taller), the pane's `glass`, a frame `rim` wide standing `deep` out; a mullion and bars.
static func _arch(b: OwnWares.Batch, at: Vector3, d: Vector3, o: Vector3, w: float, h: float, point: float, glass: String, frame: String, rim: float, deep: float, fall: float, bars := 0, shade := 0.6) -> void:
	var n := _round
	var r := w * 0.5
	var ring: Array[Vector2] = [Vector2(-r, 0.0)]
	for i in n * 2 + 1:
		var a := PI - PI * i / (n * 2.0)
		if point >= 0.0:
			ring.append(Vector2(cos(a) * r, h + sin(a) * r * point))
			continue
		# (Each side an arc about the other side's foot.)
		var t := float(i) / n if i <= n else 2.0 - float(i) / n
		var lean := PI - t * PI / 3.0
		ring.append(Vector2((r + cos(lean) * w) * (1.0 if i <= n else -1.0), h - sin(lean) * w * point * 0.8))
	ring.append(Vector2(r, 0.0))
	var place := func(p: Vector2, z: float) -> Vector3: return at + d * p.x + Vector3.UP * p.y + o * z
	for i in ring.size() - 1:
		if glass != "":
			b.tri(place.call(Vector2.ZERO, 0.03), place.call(ring[i], 0.03), place.call(ring[i + 1], 0.03), o, _uv(glass), shade, fall)
		if rim <= 0.0:
			continue
		var p := ring[i]
		var q := ring[i + 1]
		var c := Vector2(0.0, h)
		var grow := func(e: Vector2) -> Vector2:
			return e + (Vector2(signf(e.x) * rim, 0.0) if e.y < h else (e - c).normalized() * rim)
		var pp: Vector2 = grow.call(p)
		var qq: Vector2 = grow.call(q)
		b.four(place.call(p, deep), place.call(q, deep), place.call(qq, deep), place.call(pp, deep), o, _uv(frame), 0.95, fall, 1)
		# (The frame's inner side, in its own shade.)
		var mid := (p + q) * 0.5
		var into := (Vector2(0.0, minf(mid.y, h)) - mid).normalized()
		b.four(place.call(p, 0.03), place.call(q, 0.03), place.call(q, deep), place.call(p, deep), d * into.x + Vector3.UP * into.y, _uv(frame), 0.55, fall, 0)
	for k in bars:
		var x := -r + w * (k + 1.0) / (bars + 1.0)
		var tall := h + (sqrt(maxf(r * r - x * x, 0.0)) * point if point >= 0.0 else sqrt(maxf(w * w - (absf(x) + r) * (absf(x) + r), 0.0)) * -point * 0.8)
		b.box(at + d * x + o * 0.05, d, o, Vector3(0.09, tall, 0.06), _uv(frame), fall, 0.8, 0)
	if bars > 0:
		for y: float in [h * 0.33, h * 0.66, h]:
			b.box(at + Vector3.UP * (y - 0.04) + o * 0.05, d, o, Vector3(w, 0.09, 0.05), _uv(frame), fall, 0.8, 0)


## A band round the walls from `y0` to `y1`, standing `deep` out.
static func _band(b: OwnWares.Batch, walls: Array, y0: float, y1: float, deep: float, colour: String, fall: float, shade := 0.9, keep := 2) -> void:
	for w: Array in walls:
		b.box(_v((w[0] as Vector2) + (w[1] as Vector2) * float(w[3]) * 0.5 + (w[2] as Vector2) * deep * 0.5, y0), _v(w[1]), _v(w[2]),
			Vector3(float(w[3]) + deep * 2.0, y1 - y0, deep), _uv(colour), fall, shade, keep)


# ------------------------------------------------------------------ Muhammad al-Amin, Beirut

static func _amin(map: CityMap, st: SurfaceTool, near: OwnWares.Batch, top: OwnWares.Batch, poly: PackedVector2Array, h: float, fall: float) -> void:
	var walls := _walls(poly)
	var none := PackedVector3Array()
	var longest: Array = walls[0]
	for w: Array in walls:
		if float(w[3]) > float(longest[3]):
			longest = w
	_band(near, walls, 0.0, 1.0, 0.16, "tan", fall, 0.75, 1)
	_band(near, walls, h - 1.5, h - 1.1, 0.22, "cream", fall, 0.9)
	_band(near, walls, h - 0.1, h + 0.55, 0.38, "cream", fall, 0.95)
	_band(near, walls, 7.5, 7.75, 0.12, "cream", fall, 0.85, 1)
	for w: Array in walls:
		var a: Vector2 = w[0]
		var d: Vector2 = w[1]
		var o: Vector2 = w[2]
		var l: float = w[3]
		if l < 5.0:
			continue
		var n := maxi(1, floori(l / 5.4))
		var door := roundi((n - 1) * 0.5) if l > 30.0 else -1
		for k in n:
			var at := a + d * l * (k + 0.5) / n
			if k > 0:
				# (A flat pier of the same stone between the bays.)
				var p := a + d * l * k / n
				near.box(_v(p + o * 0.12), _v(d), _v(o), Vector3(0.7, h - 1.5, 0.24), _uv("tan"), fall, 0.9, 1)
			if k == door:
				# A door under a tall pointed niche, striped stone round it.
				near.box(_v(at + o * 0.15), _v(d), _v(o), Vector3(5.0, 14.4, 0.30), _uv("cream"), fall, 0.85)
				_arch(near, _v(at + o * 0.30), _v(d), _v(o), 3.4, 9.0, 1.25, "tan", "ochre", 0.35, 0.18, fall, 0, 0.45)
				_arch(near, _v(at + o * 0.34), _v(d), _v(o), 2.2, 4.0, 1.0, "brown", "cream", 0.25, 0.14, fall, 1, 0.5)
				continue
			_arch(near, _v(at, 1.6), _v(d), _v(o), 1.5, 3.6, 1.15, "black", "cream", 0.24, 0.16, fall, 1, 0.8)
			_arch(near, _v(at, 8.6), _v(d), _v(o), 1.9, 5.0, 1.25, "navy", "cream", 0.28, 0.18, fall, 1, 0.45)
	# The prayer hall up over the roof, square to the longest wall, on the biggest square that fits.
	var c := CityMap._centroid(poly)
	var ax: Vector2 = longest[1]
	var half := 0.0
	var middle := c
	for x in range(-5, 6):
		for z in range(-5, 6):
			var at := middle + Vector2(x, z) * 2.5
			while half < 21.0 and _inside(poly, _square(at, ax, half + 4.7)):
				half += 0.5
				c = at
	var sq := _square(c, ax, half * 0.90)
	map._extrude(st, none, sq, h, h + 7.5, false)
	map._proxy(sq, h, h + 7.5, false)
	var up := _walls(sq)
	_band(top, up, h + 6.9, h + 7.7, 0.35, "cream", fall)
	for w: Array in up:
		var m: Vector2 = (w[0] as Vector2) + (w[1] as Vector2) * float(w[3]) * 0.5
		for k: float in [-1.0, 0.0, 1.0]:
			_arch(top, _v(m + (w[1] as Vector2) * k * half * 0.42, h + 1.2), _v(w[1]), _v(w[2]), 2.6 if k == 0.0 else 2.0, 3.2 if k == 0.0 else 2.6, 1.15, "navy", "cream", 0.3, 0.2, fall, 1, 0.5)
		# A half dome leaning on each side.
		var hc := m + (w[2] as Vector2) * 0.3
		top.dome(_v(hc, h + 0.2), half * 0.30, 0.75, _uv("blue"), _uv("cream"), fall, 0.8, 10)
	# The drum with its ring of windows, the great blue dome, its gold finial.
	var r := half * 0.76
	var y := h + 7.5
	map._ring_wall(st, c, r * 1.03, r * 1.03, y, y + 4.6, 24, 0.0, Color.WHITE, true)
	map._proxy_ring(c, r, y, y + 4.6 + r * 0.7, 10)
	for k in 16:
		var g := TAU * k / 16.0
		var o := Vector2(cos(g), sin(g))
		_arch(top, _v(c + o * (r * 1.03 + 0.02), y + 0.9), _v(Vector2(-o.y, o.x)), _v(o), r * 0.17, 1.9, 1.0, "black", "cream", 0.16, 0.12, fall, 0, 0.8)
	top.ring(_v(c, y + 4.2), r * 1.10, 0.6, _uv("cream"), fall, 28, 0.95)
	top.dome(_v(c, y + 4.7), r * 1.02, 1.0, _uv("blue"), _uv("teal"), fall, 1.0, 28)
	top.finial(_v(c, y + 4.6 + r * 1.02), 4.2, _uv("ochre"), fall)
	# Four small domes on the hall's corners, four minarets further out.
	for k in 4:
		var s := sq[k]
		var t := s.lerp(c, 0.10)
		map._ring_wall(st, t, 2.9, 2.9, h + 7.5, h + 9.4, 12, 0.0, Color.WHITE, true)
		top.dome(_v(t, h + 9.4), 3.0, 0.95, _uv("blue"), _uv("teal"), fall, 0.95, 14)
		top.finial(_v(t, h + 12.1), 1.5, _uv("ochre"), fall)
		_minaret(map, st, top, c + (s - c).normalized() * (half + 2.4) * 1.414, ax, h, fall)




## One of the mosque's tall minarets: a square foot, an eight-sided shaft with two balconies, a slim lantern under a
## long blue cone. 65 m to its tip.
static func _minaret(map: CityMap, st: SurfaceTool, top: OwnWares.Batch, at: Vector2, ax: Vector2, h: float, fall: float) -> void:
	var foot := _square(at, ax, 2.1)
	map._extrude(st, PackedVector3Array(), foot, h, h + 7.0, false)
	map._proxy_ring(at, 1.9, h, 56.0, 6)
	_band(top, _walls(foot), h + 6.6, h + 7.2, 0.25, "cream", fall)
	map._ring_wall(st, at, 1.75, 1.6, h + 7.0, 39.0, 8, 0.0, Color.WHITE)
	map._ring_wall(st, at, 1.45, 1.3, 39.0, 50.0, 8, 0.0, Color.WHITE)
	map._ring_wall(st, at, 1.0, 1.0, 50.0, 55.5, 8, 0.0, Color.WHITE)
	for y: Array in [[38.4, 2.7], [49.4, 2.3]]:
		top.cone(_v(at, float(y[0]) - 1.5), float(y[1]) * 0.62, float(y[1]), 1.5, _uv("cream"), fall, 10, 0.7)
		top.ring(_v(at, float(y[0])), float(y[1]), 1.15, _uv("cream"), fall, 10, 0.95)
	top.ring(_v(at, 55.2), 1.35, 0.5, _uv("cream"), fall, 10, 0.95)
	top.cone(_v(at, 55.7), 1.3, 0.05, 7.4, _uv("blue"), fall, 10, 0.95)
	top.finial(_v(at, 63.0), 1.9, _uv("ochre"), fall)


static func _square(c: Vector2, ax: Vector2, half: float) -> PackedVector2Array:
	var az := Vector2(-ax.y, ax.x)
	return PackedVector2Array([c - ax * half - az * half, c + ax * half - az * half, c + ax * half + az * half, c - ax * half + az * half])


static func _inside(poly: PackedVector2Array, sq: PackedVector2Array) -> bool:
	for p in sq:
		if not Geometry2D.is_point_in_polygon(p, poly):
			return false
	return true


# ------------------------------------------------------------------ The Egyptian Museum, Cairo

static func _museum(map: CityMap, st: SurfaceTool, near: OwnWares.Batch, top: OwnWares.Batch, poly: PackedVector2Array, h: float, fall: float) -> void:
	var walls := _walls(poly)
	_band(near, walls, 0.0, 1.7, 0.20, "cream", fall, 0.72, 1)
	_band(near, walls, 1.7, 1.95, 0.30, "cream", fall, 0.95, 1)
	_band(near, walls, h - 3.0, h - 2.6, 0.22, "cream", fall, 0.9, 1)
	_band(near, walls, h - 0.9, h - 0.3, 0.45, "cream", fall, 0.95)
	_band(near, walls, h - 0.3, h + 0.85, 0.24, "cream", fall, 0.85)
	# (The front: the southernmost long wall, facing the square; its door in the middle of the whole side.)
	var box := Rect2(poly[0], Vector2.ZERO)
	for p in poly:
		box = box.expand(p)
	var cx := box.get_center().x
	var front: Array = []
	for w: Array in walls:
		var a: Vector2 = w[0]
		var q := a + (w[1] as Vector2) * float(w[3])
		if (w[2] as Vector2).y > 0.9 and minf(a.x, q.x) < cx + 6.0 and maxf(a.x, q.x) > cx - 6.0 and (front.is_empty() or float(w[3]) > float(front[3])):
			front = w
	var portal := Vector2(cx, box.end.y)
	if not front.is_empty():
		var a: Vector2 = front[0]
		portal = a + (front[1] as Vector2) * clampf((Vector2(cx, a.y) - a).dot(front[1]), 9.0, maxf(9.0, float(front[3]) - 9.0))
	for w: Array in walls:
		var a: Vector2 = w[0]
		var d: Vector2 = w[1]
		var o: Vector2 = w[2]
		var l: float = w[3]
		if l < 3.5:
			continue
		var n := maxi(1, roundi(l / 5.0))
		for k in n + 1:
			var p := a + d * (0.5 + (l - 1.0) * k / n)
			if w == front and p.distance_to(portal) < 8.2:
				continue
			# A flat pilaster with its foot and head.
			near.box(_v(p + o * 0.13, 1.95), _v(d), _v(o), Vector3(0.8, h - 4.95, 0.26), _uv("cream"), fall, 0.88, 1)
			near.box(_v(p + o * 0.18, h - 3.6), _v(d), _v(o), Vector3(1.05, 0.6, 0.36), _uv("cream"), fall, 0.95, 0)
		for k in n:
			var at := a + d * (0.5 + (l - 1.0) * (k + 0.5) / n)
			if w == front and at.distance_to(portal) < 8.6:
				continue
			# A blind arch in the red, a window low in it and a round-headed one above.
			_arch(near, _v(at, 2.1), _v(d), _v(o), 2.7, h - 7.4, 1.0, "", "cream", 0.30, 0.20, fall, 0, 0.95)
			_arch(near, _v(at + o * 0.03, 3.0), _v(d), _v(o), 1.5, h - 9.6, 1.0, "black", "cream", 0.16, 0.14, fall, 1, 0.75)
	if not front.is_empty():
		_portal(near, top, portal, front[1], front[2], h, fall)
	# The low dome over the hall behind the door.
	var facing: Vector2 = Vector2(0.0, 1.0) if front.is_empty() else front[2]
	var c := portal - facing * 24.0
	if Geometry2D.is_point_in_polygon(c, poly):
		map._ring_wall(st, c, 10.5, 10.5, h, h + 3.4, 20, 0.0, Color.WHITE, true)
		map._proxy_ring(c, 10.0, h, h + 7.0, 10)
		for k in 12:
			var g := TAU * (k + 0.5) / 12.0
			var o := Vector2(cos(g), sin(g))
			_arch(top, _v(c + o * 10.45, h + 0.8), _v(Vector2(-o.y, o.x)), _v(o), 1.7, 1.0, 1.0, "black", "cream", 0.2, 0.15, fall, 0, 0.75)
		top.ring(_v(c, h + 3.2), 11.0, 0.6, _uv("cream"), fall, 24, 0.95)
		top.dome(_v(c, h + 3.8), 10.4, 0.52, _uv("white"), _uv("grey"), fall, 0.85, 24)
		top.ring(_v(c, h + 9.0), 1.6, 1.0, _uv("cream"), fall, 10, 0.95)
		top.dome(_v(c, h + 10.0), 1.5, 0.8, _uv("white"), _uv("white"), fall, 0.85, 10)


## The museum's door: a white block with one great arch between two pairs of columns, a stepped top with a keystone.
static func _portal(near: OwnWares.Batch, top: OwnWares.Batch, at: Vector2, d: Vector2, o: Vector2, h: float, fall: float) -> void:
	var d3 := _v(d)
	var o3 := _v(o)
	near.box(_v(at + o * 0.20), d3, o3, Vector3(15.0, h + 0.8, 0.40), _uv("cream"), fall, 0.92)
	top.box(_v(at - o * 0.5, h + 0.8), d3, o3, Vector3(15.6, 0.7, 2.0), _uv("cream"), fall, 1.0)
	top.box(_v(at - o * 0.5, h + 1.5), d3, o3, Vector3(11.0, 1.7, 1.6), _uv("cream"), fall, 0.9)
	top.box(_v(at - o * 0.5, h + 3.2), d3, o3, Vector3(11.6, 0.4, 1.9), _uv("cream"), fall, 1.0)
	_arch(near, _v(at + o * 0.40, 0.9), d3, o3, 5.6, 7.2, 1.0, "brown", "white", 0.55, 0.30, fall, 0, 0.1)
	# The doors under it, their fan light and bars.
	near.box(_v(at + o * 0.46, 0.9), d3, o3, Vector3(3.6, 5.2, 0.08), _uv("brown"), fall, 0.45)
	for k: float in [-0.9, 0.9]:
		near.box(_v(at + d * k + o * 0.52, 1.3), d3, o3, Vector3(1.3, 4.3, 0.05), _uv("brown"), fall, 1.4, 0)
	near.box(_v(at + o * 0.50, 6.1), d3, o3, Vector3(5.6, 0.35, 0.25), _uv("white"), fall, 0.9, 1)
	for k in 5:
		var g := PI * (k + 1.0) / 6.0
		near.box(_v(at + d * cos(g) * 1.35 + o * 0.46, 6.5), d3, o3, Vector3(0.10, 1.6 + sin(g) * 2.6, 0.05), _uv("white"), fall, 0.75, 0)
	near.box(_v(at + o * 0.62, 10.2), d3, o3, Vector3(0.9, 1.7, 0.45), _uv("white"), fall, 1.0, 1)
	# (Round columns half let into the wall, two either side, on one plinth and under one beam.)
	for side: float in [-1.0, 1.0]:
		near.box(_v(at + d * side * 5.35 + o * 0.45), d3, o3, Vector3(3.2, 1.9, 0.95), _uv("cream"), fall, 0.8, 1)
		near.box(_v(at + d * side * 5.35 + o * 0.45, h - 3.4), d3, o3, Vector3(3.3, 1.0, 0.95), _uv("cream"), fall, 0.95, 1)
		for k: float in [-0.85, 0.85]:
			var p := at + d * (side * 5.35 + k) + o * 0.42
			near.cone(_v(p, 1.9), 0.46, 0.39, h - 5.9, _uv("white"), fall, 10, 0.95)
			near.box(_v(p, h - 4.0), d3, o3, Vector3(1.15, 0.6, 0.95), _uv("white"), fall, 0.95, 1)
	# The steps up to it lie against the wall, no deeper than a foot.
	for k in 3:
		near.box(_v(at + o * (0.36 + 0.18 * (3 - k)), 0.3 * k), d3, o3, Vector3(7.4 - 0.4 * k, 0.3, 0.36), _uv("grey"), fall, 0.9, 1)
