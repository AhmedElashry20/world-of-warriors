class_name StoryBriefMap
extends Control
## The briefing's map (as the console campaigns open a mission on a tactical map): the district's
## real streets and buildings round the mission's places, drawn from the city map this machine has
## built, with where it starts (blue), the place it is about (a gold diamond), and the car out
## (green). Reads session.map and session.story_places.

const MARGIN := 45.0
const BG := Color(0.07, 0.08, 0.09, 0.92)
const STREET := Color(0.3, 0.3, 0.29)
const HOUSE := Color(0.62, 0.55, 0.45)
const START := Color("5aa0d8")
const GOAL := Color("f2d27a")
const OUT := Color("6cc68a")

var session: Node
var _built_for := {}
var _area := Rect2()
var _polys: Array[PackedVector2Array] = []
var _streets: Array = []


func _ready() -> void:
	custom_minimum_size = Vector2(260, 260)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# (Streets run on past the frame: drawn only inside it.)
	clip_contents = true


func _process(_dt: float) -> void:
	var places: Dictionary = session.get("story_places") if session else {}
	if not places.is_empty() and places != _built_for:
		_build(places)
		queue_redraw()


func _build(places: Dictionary) -> void:
	_built_for = places.duplicate()
	var pts: Array[Vector2] = []
	for k: String in ["start", "landmark", "extract", "landmark_approach", "mid"]:
		if places.has(k):
			var p: Vector3 = places[k]
			pts.append(Vector2(p.x, p.z))
	if pts.is_empty():
		return
	var r := Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		r = r.expand(p)
	# (A search's whole area is on the map.)
	var sm: StoryMission = session.get("story_view")
	if sm:
		for st: Dictionary in sm.steps:
			if String(st.get("kind", "")) == "search" and places.get(String(st.get("at", ""))) is Vector3:
				var sc: Vector3 = places[String(st["at"])]
				var sr := float(st.get("radius", 40.0))
				r = r.expand(Vector2(sc.x - sr, sc.z - sr)).expand(Vector2(sc.x + sr, sc.z + sr))
	r = r.grow(MARGIN)
	# Square, about its middle.
	var side := maxf(r.size.x, r.size.y)
	_area = Rect2(r.get_center() - Vector2(side, side) * 0.5, Vector2(side, side))
	_polys.clear()
	_streets.clear()
	var map: Node = session.get("map")
	if not map is CityMap:
		return
	var data: Dictionary = (map as CityMap).data
	for b: Dictionary in data.get("buildings", []):
		var poly := CityMap._poly(b["poly"])
		if poly.size() >= 3 and _area.grow(5.0).has_point(CityMap._centroid(poly)) and not Geometry2D.triangulate_polygon(poly).is_empty():
			_polys.append(poly)
	for s: Dictionary in data.get("streets", []):
		var line := PackedVector2Array()
		for q: Array in s["pts"]:
			line.append(Vector2(q[0], q[1]))
		if line.size() >= 2:
			_streets.append([line, float(s["width"])])


func _to_screen(p: Vector2) -> Vector2:
	return (p - _area.position) / _area.size.x * size.x


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BG)
	if _area.size.x <= 0.0:
		return
	var k := size.x / _area.size.x
	for s: Array in _streets:
		var line: PackedVector2Array = s[0]
		var out := PackedVector2Array()
		for p in line:
			out.append(_to_screen(p))
		draw_polyline(out, STREET, maxf(float(s[1]) * k, 1.0))
	for poly in _polys:
		var out := PackedVector2Array()
		for p in poly:
			out.append(_to_screen(p))
		draw_colored_polygon(out, HOUSE)
	var places: Dictionary = _built_for
	# A search's area: a ring round where it is made (the points are picked when it begins).
	var m: StoryMission = session.get("story_view") if session else null
	if m:
		for st: Dictionary in m.steps:
			if String(st.get("kind", "")) == "search" and places.get(String(st.get("at", ""))) is Vector3:
				var c := _to_screen(Vector2((places[String(st["at"])] as Vector3).x, (places[String(st["at"])] as Vector3).z))
				draw_arc(c, float(st.get("radius", 40.0)) * k, 0.0, TAU, 48, Color(GOAL, 0.7), 1.5)
	_mark(places.get("start"), START, 6.0, false)
	_mark(places.get("extract"), OUT, 6.0, false)
	_mark(places.get("landmark"), GOAL, 9.0, true)
	draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.15), false, 1.0)


func _mark(at: Variant, col: Color, r: float, diamond: bool) -> void:
	if not at is Vector3:
		return
	var p := _to_screen(Vector2((at as Vector3).x, (at as Vector3).z))
	if diamond:
		var pts := PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0)])
		draw_colored_polygon(pts, Color(0, 0, 0, 0.6))
		pts = PackedVector2Array([p + Vector2(0, -r + 2.5), p + Vector2(r - 2.5, 0), p + Vector2(0, r - 2.5), p + Vector2(-r + 2.5, 0)])
		draw_colored_polygon(pts, col)
	else:
		draw_circle(p, r + 1.5, Color(0, 0, 0, 0.6))
		draw_circle(p, r, col)
