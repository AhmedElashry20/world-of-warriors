class_name RegionMap
extends Control
## The lobby's city picker as a map of the region (the owner, Dec 12: "instead of the cities as
## squares, a map, and he picks the place"): the land and the sea drawn once from Natural Earth
## (public domain; tools/maps/region_map.py makes assets/ui/region/region.jpg), a pin and a name
## for each city with districts in the game, and the countries that hold them named faintly.
## A tap on a pin (or its name) picks the city and the map flies in on it; a tap on the sea or the
## land away from the pins flies back out. Drag to move it, the wheel or a pinch to zoom.
## Everything is drawn in this one control's _draw (one picture and a few lines and words).

signal city_picked(city: String)

const PICTURE := "res://assets/ui/region/region.jpg"
const LABELS := "res://data/ui/region_labels.json"
## The picture's frame (keep in step with tools/maps/region_map.py).
const LON0 := -9.0
const LON1 := 61.0
const LAT0 := 10.0
const LAT1 := 41.0
## Where each city is (its centre, longitude and latitude) and which side its name goes, so the
## close ones (Beirut, Damascus, Amman; Dubai, Abu Dhabi; Riyadh and the town) do not cover each
## other. "town" is the game's own walled town, set in Najd.
const CITY_AT := {
	"Riyadh": [46.71, 24.63, "right"],
	"town": [44.0, 26.3, "up"],
	"Jeddah": [39.19, 21.49, "left"],
	"Cairo": [31.25, 30.05, "left"],
	"Damascus": [36.31, 33.51, "right"],
	"Beirut": [35.50, 33.89, "left"],
	"Amman": [35.93, 31.95, "down"],
	"Baghdad": [44.39, 33.34, "right"],
	"Dubai": [55.30, 25.26, "right"],
	"Abu Dhabi": [54.37, 24.47, "down"],
	"Khartoum": [32.53, 15.60, "right"],
	"Tripoli": [13.18, 32.89, "down"],
	"Algiers": [3.06, 36.78, "down"],
}
const ZOOM_IN := 2.8
const ZOOM_MAX := 6.0
const GOLD := Color("e2b04a")

## city -> {name, maps (ids), at (Vector2: lon, lat), side}
var cities := {}
var chosen := ""
var _tex: Texture2D
var _countries: Array = []
## The view: how far in, and the picture's point (0..1) at the middle.
var zoom := 1.0
var centre := Vector2(0.5, 0.5)
var _tween: Tween
var _press_at := Vector2.ZERO
var _dragged := false
var _touches := {}
var _pinch0 := 0.0
var _zoom0 := 1.0
## Where each pin and name was drawn last (for the taps).
var _hit := {}


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_tex = load(PICTURE)
	var f := FileAccess.open(LABELS, FileAccess.READ)
	if f:
		var parsed: Variant = JSON.parse_string(f.get_as_text())
		if parsed is Dictionary:
			_countries = parsed.get("countries", [])
	resized.connect(queue_redraw)


## The maps to show, grouped by their city (data/maps/<id>.json's "city"; "town" alone).
func set_maps(map_ids: Array, names_of: Callable) -> void:
	cities.clear()
	for id: String in map_ids:
		var key := "town"
		if id != "town":
			var data := CityMap.load_data(id)
			key = String(data.get("city", id))
		if not CITY_AT.has(key):
			continue
		if not cities.has(key):
			var at: Array = CITY_AT[key]
			cities[key] = {"name": String(names_of.call(id)[0]), "maps": [], "at": Vector2(at[0], at[1]), "side": at[2]}
		cities[key]["maps"].append(id)
	queue_redraw()


static func city_of(map_id: String) -> String:
	if map_id == "town":
		return "town"
	return String(CityMap.load_data(map_id).get("city", ""))


## The picture's point (0..1) of a place.
static func uv_of(lonlat: Vector2) -> Vector2:
	return Vector2((lonlat.x - LON0) / (LON1 - LON0), (LAT1 - lonlat.y) / (LAT1 - LAT0))


## The picture's rectangle on screen at zoom 1 (the whole picture, fitted in and centred).
func _base_rect() -> Rect2:
	if _tex == null:
		return Rect2(Vector2.ZERO, size)
	var ts := _tex.get_size()
	# (Covering the control: the edges of the picture are the far ends of the region.)
	var k := maxf(size.x / ts.x, size.y / ts.y)
	return Rect2((size - ts * k) * 0.5, ts * k)


func _to_screen(uv: Vector2) -> Vector2:
	var b := _base_rect()
	return size * 0.5 + (uv - centre) * b.size * zoom


func _clamp_view() -> void:
	var b := _base_rect()
	var half := size * 0.5 / (b.size * zoom)
	for a in 2:
		var lo := half[a]
		var hi := 1.0 - half[a]
		centre[a] = 0.5 if lo > hi else clampf(centre[a], lo, hi)


## Flies to a city (or back out with `out`).
func fly_to(city: String, out := false) -> void:
	var to_zoom := 1.0 if out else ZOOM_IN
	var to_centre := Vector2(0.5, 0.5)
	if not out and cities.has(city):
		to_centre = uv_of(cities[city]["at"])
	if _tween:
		_tween.kill()
	_tween = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_method(func(z: float) -> void:
		zoom = z
		_clamp_view()
		queue_redraw(), zoom, to_zoom, 0.45)
	_tween.tween_method(func(c: Vector2) -> void:
		centre = c
		_clamp_view()
		queue_redraw(), centre, to_centre, 0.45)


func pick(city: String, fly := true) -> void:
	chosen = city
	if fly:
		fly_to(city)
	queue_redraw()
	city_picked.emit(city)


func _process(_dt: float) -> void:
	# (Only for the chosen pin's slow pulse.)
	if chosen != "" and is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	_clamp_view()
	var b := _base_rect()
	if _tex:
		var view_size := b.size * zoom
		var tl := size * 0.5 - centre * view_size
		draw_texture_rect(_tex, Rect2(tl, view_size), false)
	var font := UITheme.font()
	var bold := UITheme.font(true)
	var ar := TranslationServer.get_locale().begins_with("ar")
	# The countries, faint, behind the pins.
	var cfs := int(clampf(12.0 + zoom * 2.0, 12.0, 22.0))
	for c: Dictionary in _countries:
		var name_text := String(c["ar" if ar else "en"])
		var p := _to_screen(uv_of(Vector2(float(c["lon"]), float(c["lat"]))))
		var w := font.get_string_size(name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, cfs).x
		draw_string(font, p - Vector2(w * 0.5, 0), name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, cfs, Color(0.18, 0.14, 0.09, 0.42))
	# The pins and their names.
	_hit.clear()
	var t := Time.get_ticks_msec() / 1000.0
	var fs := 16
	for key: String in cities:
		var city: Dictionary = cities[key]
		var p := _to_screen(uv_of(city["at"]))
		if not Rect2(Vector2.ZERO, size).grow(60).has_point(p):
			continue
		var on := key == chosen
		if on:
			var pulse := fmod(t, 1.4) / 1.4
			draw_arc(p, 8.0 + 16.0 * pulse, 0.0, TAU, 32, Color(GOLD, 0.8 * (1.0 - pulse)), 2.0, true)
		draw_circle(p, 9.0 if on else 7.0, Color(0.05, 0.06, 0.07, 0.85))
		draw_circle(p, 6.0 if on else 4.5, GOLD if on else Color(0.96, 0.94, 0.9))
		var text := String(city["name"])
		var n: int = city["maps"].size()
		var tf: Font = bold
		var ts := tf.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var at := p
		match String(city["side"]):
			"left":
				at += Vector2(-14.0 - ts.x, 6.0)
			"right":
				at += Vector2(14.0, 6.0)
			"up":
				at += Vector2(-ts.x * 0.5, -14.0)
			_:
				at += Vector2(-ts.x * 0.5, 26.0)
		draw_string_outline(tf, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color(0, 0, 0, 0.75))
		draw_string(tf, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, GOLD if on else Color(1, 1, 1, 0.95))
		var label_rect := Rect2(at - Vector2(0, ts.y * 0.8), ts)
		# The districts it has, a small number after the name.
		if n > 1:
			var badge := str(n)
			var bp := Vector2(label_rect.end.x + 4.0, at.y) if String(city["side"]) != "left" else Vector2(label_rect.position.x - 16.0, at.y)
			draw_circle(bp + Vector2(6, -5), 8.0, Color(0.05, 0.06, 0.07, 0.85))
			draw_string(bold, bp + Vector2(2.5, 0), badge, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, GOLD)
		_hit[key] = [p, label_rect.grow(6.0)]
	# The data's credit, small at the foot.
	draw_string(font, Vector2(8, size.y - 6), "Natural Earth", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1, 1, 1, 0.35))


func _city_at(pos: Vector2) -> String:
	var best := ""
	var best_d := 30.0
	for key: String in _hit:
		var h: Array = _hit[key]
		if (h[1] as Rect2).has_point(pos):
			return key
		var d := pos.distance_to(h[0])
		if d < best_d:
			best_d = d
			best = key
	return best


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_touches[st.index] = st.position
		else:
			_touches.erase(st.index)
		if _touches.size() == 2:
			var pts: Array = _touches.values()
			_pinch0 = (pts[0] as Vector2).distance_to(pts[1])
			_zoom0 = zoom
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_touches[sd.index] = sd.position
		if _touches.size() == 2 and _pinch0 > 1.0:
			var pts: Array = _touches.values()
			_set_zoom(_zoom0 * (pts[0] as Vector2).distance_to(pts[1]) / _pinch0)
			_dragged = true
			accept_event()
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_set_zoom(zoom * 1.15)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_set_zoom(zoom / 1.15)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_press_at = mb.position
				_dragged = false
			elif not _dragged and _touches.size() <= 1:
				var key := _city_at(mb.position)
				if key != "":
					pick(key)
				elif zoom > 1.05:
					fly_to("", true)
			accept_event()
	elif event is InputEventMouseMotion and (event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT:
		var mm := event as InputEventMouseMotion
		if _dragged or mm.position.distance_to(_press_at) > 12.0:
			_dragged = true
			if _touches.size() <= 1:
				centre -= mm.relative / (_base_rect().size * zoom)
				_clamp_view()
				queue_redraw()
		accept_event()
	elif event is InputEventMagnifyGesture:
		_set_zoom(zoom * (event as InputEventMagnifyGesture).factor)
		accept_event()


func _set_zoom(z: float) -> void:
	if _tween:
		_tween.kill()
	zoom = clampf(z, 1.0, ZOOM_MAX)
	_clamp_view()
	queue_redraw()
