class_name WorldMapView
extends Node2D
## The Arab world's map drawn flat (ArabWorld): the countries in sand, their borders, the main roads
## (motorways and trunk roads stronger), the cities as dots sized by population, the capitals and
## the biggest cities named in Arabic. `focus` (km, ArabWorld.project) and `km_per_px` set the view;
## `route` (a list of places) is drawn over it. A Node2D of `size` pixels (Controls drawn in a
## SubViewport under a --script main loop did not show on this Mac; Node2Ds do).

const SEA := Color(0.16, 0.27, 0.36)
const LAND := Color(0.86, 0.78, 0.6)
const BORDER := Color(0.42, 0.3, 0.2)
const ROAD := {"motorway": Color(0.75, 0.25, 0.15), "trunk": Color(0.85, 0.45, 0.2), "primary": Color(0.55, 0.47, 0.38)}
const CITY := Color(0.2, 0.12, 0.08)
const CAPITAL := Color(0.6, 0.08, 0.08)
## Countries named from this far out (km a pixel), in COUNTRY_SIZE type.
const COUNTRY_NAMES_FROM := 3.0
const COUNTRY_SIZE := 20
const COUNTRY_INK := Color(0.32, 0.22, 0.14, 0.75)
## Names shown for cities over this population (capitals always).
const NAMED_POP := 1500000

var size := Vector2(1600, 900)
var world: ArabWorld
var focus := Vector2(1500.0, 300.0)
var km_per_px := 8.0
var route: Array = []
## The playable districts (WorldDistricts), when given: each city that has one is ringed and always
## named, with how many it has when more than one.
var districts: WorldDistricts
const PLAYABLE := Color(0.05, 0.45, 0.25)
## Rings drawn in the last frame (for the pictures' tool).
var marks_drawn := 0
## Names drawn in the last frame (for the pictures' tool).
var labels_drawn := 0
var _font: Font
## The land as a picture (tools/maps/world_raster.py): the countries cut back to the coast.
var _land: Texture2D
var _land_rect := Rect2()


func _ready() -> void:
	_font = load("res://assets/fonts/IBMPlexSansArabic-Bold.ttf")


func set_world(w: ArabWorld) -> void:
	world = w
	if not w.raster.is_empty():
		_land = load(String(w.raster["file"])) as Texture2D
		if _land:
			var o: Array = w.raster["origin_km"]
			var k := float(w.raster["km_per_px"])
			_land_rect = Rect2(Vector2(o[0], o[1]), _land.get_size() * k)
	queue_redraw()


## A country's largest ring, in km.
func _biggest_ring(cn: Dictionary) -> PackedVector2Array:
	var best := PackedVector2Array()
	var best_area := 0.0
	for ring: Array in cn["rings"]:
		var pts := PackedVector2Array()
		for q: Array in ring:
			pts.append(ArabWorld.project(q[0], q[1]))
		var area := 0.0
		for i in pts.size():
			area += pts[i].cross(pts[(i + 1) % pts.size()])
		if absf(area) > best_area:
			best_area = absf(area)
			best = pts
	return best


func _to_screen(p: Vector2) -> Vector2:
	return size * 0.5 + (p - focus) / km_per_px


## The cities with playable districts: [{"place", "keys" (its districts), "at" (on the screen), "r"
## (the ring's radius)}], in the districts' own order.
func playable_marks() -> Array:
	var out: Array = []
	if world == null or districts == null:
		return out
	for d: Dictionary in districts.list:
		var p: Dictionary = d["place"]
		if p.is_empty():
			continue
		var known := false
		for m: Dictionary in out:
			if m["place"] == p:
				(m["keys"] as Array).append(d["key"])
				known = true
				break
		if not known:
			out.append({"place": p, "keys": [d["key"]], "at": _to_screen(ArabWorld.at(p)),
				"r": clampf(1.5 + sqrt(float(p["population"])) / 600.0, 1.5, 6.0) + 5.0})
	return out


## Segment lists in kilometres, built once (one draw call per kind: 56 thousand roads drawn one
## by one were more than a frame's draw commands hold, and the map came out blank).
var _segs := {}


func _segments(lines: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for line: Array in lines:
		var prev := Vector2.INF
		for q: Array in line:
			var p := ArabWorld.project(q[0], q[1])
			if prev != Vector2.INF:
				out.append(prev)
				out.append(p)
			prev = p
	return out


func _build_segments() -> void:
	_segs["border"] = _segments(world.land_borders)
	for kind: String in ROAD:
		var lines := []
		for r: Dictionary in world.roads:
			if r["kind"] == kind:
				lines.append(r["pts"])
		_segs[kind] = _segments(lines)
	var rings := []
	for c: Dictionary in world.countries:
		rings.append_array(c["rings"])
	_segs["rings"] = _segments(rings)


## Drawn on layers, each its own canvas item: the land and the roads in kilometres on a Node2D placed
## and scaled to the view (draw_set_transform drew the land picture at twice the scale and off to the
## side on this Mac), the cities and their names on the screen. (All on one item, the whole map's 4
## thousand cities and 56 thousand roads were more than one item draws.)
var _km_layers: Array[Node2D] = []
var _screen_layers: Array[Node2D] = []


func _ensure_layers() -> void:
	if not _km_layers.is_empty():
		return
	for i in 2:
		var n := Node2D.new()
		add_child(n)
		var k := i
		n.draw.connect(func() -> void: _draw_km(k, n))
		_km_layers.append(n)
	for i in 2:
		var c := Node2D.new()
		add_child(c)
		var k := i
		c.draw.connect(func() -> void: _draw_screen(k, c))
		_screen_layers.append(c)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAW:
		_ensure_layers()
		var k := 1.0 / km_per_px
		for n in _km_layers:
			n.position = size * 0.5 - focus * k
			n.scale = Vector2(k, k)
			n.queue_redraw()
		for c in _screen_layers:
			c.queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), SEA)


func _draw_km(i: int, n: Node2D) -> void:
	if world == null:
		return
	if _segs.is_empty():
		_build_segments()
	if i == 0:
		if _land:
			n.draw_texture_rect(_land, _land_rect, false)
			n.draw_multiline(_segs["border"], BORDER, 1.5 * km_per_px)
		else:
			n.draw_multiline(_segs["rings"], BORDER, 1.5 * km_per_px)
	else:
		for kind: String in ["primary", "trunk", "motorway"]:
			n.draw_multiline(_segs[kind], ROAD[kind], (0.9 if kind == "primary" else 1.6) * km_per_px)


func _draw_screen(i: int, c: Node2D) -> void:
	if world == null:
		return
	var view := Rect2(Vector2.ZERO, size).grow(20)
	if i == 0:
		# The route along its roads.
		for j in route.size() - 1:
			var way := PackedVector2Array()
			for q in world.route_points(route[j], route[j + 1]):
				way.append(_to_screen(q))
			if way.size() >= 2:
				c.draw_polyline(way, Color(0.1, 0.5, 0.95), 4.0, true)
		for p: Dictionary in world.places:
			var s := _to_screen(ArabWorld.at(p))
			if not view.has_point(s):
				continue
			var r := clampf(1.5 + sqrt(float(p["population"])) / 600.0, 1.5, 6.0)
			c.draw_circle(s, r + (1.5 if p["capital"] else 0.0), CAPITAL if p["capital"] else CITY)
		# A ring round each city that can be played in.
		marks_drawn = 0
		for m: Dictionary in playable_marks():
			if view.has_point(m["at"]):
				c.draw_arc(m["at"], m["r"], 0.0, TAU, 32, PLAYABLE, 2.5, true)
				marks_drawn += 1
		return
	# More names closer in: cities over NAMED_POP on the whole map, down to a tenth of it close up.
	# Placed in order (capitals, then the most populous), each left out where it would cover one
	# already placed (the Nile Delta's names ran into each other).
	var named := NAMED_POP * clampf(km_per_px / 6.3, 0.1, 1.0)
	var playable: Array = playable_marks().map(func(m: Dictionary) -> Dictionary: return m["place"])
	var order: Array = world.places.filter(func(p: Dictionary) -> bool: return p["capital"] or float(p["population"]) >= named or p in playable)
	order.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		if x["capital"] != y["capital"]:
			return x["capital"]
		return float(x["population"]) > float(y["population"]))
	var taken: Array[Rect2] = []
	labels_drawn = 0
	# Zoomed out: the countries' names, large and pale, in the middle of each one's biggest piece of
	# land (drawn first: the cities' names keep clear of them).
	if km_per_px >= COUNTRY_NAMES_FROM:
		for cn: Dictionary in world.countries:
			var ring := _biggest_ring(cn)
			if ring.is_empty():
				continue
			var mid := Vector2.ZERO
			for q: Vector2 in ring:
				mid += q
			mid /= ring.size()
			var s0 := _to_screen(mid)
			if not view.has_point(s0):
				continue
			var name0: String = cn["name_ar"]
			var w0 := _font.get_string_size(name0, HORIZONTAL_ALIGNMENT_LEFT, -1, COUNTRY_SIZE).x
			var at0 := s0 + Vector2(-w0 * 0.5, COUNTRY_SIZE * 0.4)
			var box0 := Rect2(at0 + Vector2(0, -COUNTRY_SIZE), Vector2(w0, COUNTRY_SIZE + 4))
			var free := true
			for t in taken:
				if t.intersects(box0):
					free = false
			if not free:
				continue
			taken.append(box0)
			c.draw_string_outline(_font, at0, name0, HORIZONTAL_ALIGNMENT_LEFT, -1, COUNTRY_SIZE, 5, Color(1, 1, 1, 0.5))
			c.draw_string(_font, at0, name0, HORIZONTAL_ALIGNMENT_LEFT, -1, COUNTRY_SIZE, COUNTRY_INK)
	for p: Dictionary in order:
		var s := _to_screen(ArabWorld.at(p))
		if not view.has_point(s):
			continue
		var label: String = p["name_ar"]
		# (A city with several districts says how many.)
		var here: int = districts.in_city(p).size() if districts and p in playable else 0
		if here > 1:
			label += " (%d)" % here
		var fs := 15 if p["capital"] else 12
		var w := _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var at := s + Vector2(-w * 0.5, -8)
		var box := Rect2(at + Vector2(0, -fs), Vector2(w, fs + 4)).grow(2)
		var clear := true
		for t in taken:
			if t.intersects(box):
				clear = false
				break
		if not clear:
			continue
		taken.append(box)
		labels_drawn += 1
		c.draw_string_outline(_font, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(1, 1, 1, 0.85))
		c.draw_string(_font, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, PLAYABLE if p in playable else (CAPITAL if p["capital"] else CITY))
