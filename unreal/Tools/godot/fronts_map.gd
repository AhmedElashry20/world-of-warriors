extends CityMap
## A district that writes down its fronts while it is built: every building's outline, floors, plaster and
## tint, and every opening Godot gave it (where, how large, what it dressed it with, and whether it is a
## real hole one can shoot or walk through). Nothing it builds is changed: each of the builder's calls
## overridden here notes what it was asked for and lets the builder go on.
## Used by export_city_raw.gd, which writes it all to fronts.json; Tools/import_fronts.py puts modelled
## windows, balconies, doors and cornices there (Tools/kit/__init__.py says how).

## By the building's number. Lengths in metres along the wall from its first corner, heights from the ground.
var fronts: Array[Dictionary] = []
var _of := {}                 # a footprint's first two corners -> its record
var _doing := {}              # thread -> the record whose front that thread is drawing
var _note := Mutex.new()


static func _key(poly: PackedVector2Array) -> Vector4i:
	return Vector4i(roundi(poly[0].x * 100.0), roundi(poly[0].y * 100.0), roundi(poly[1].x * 100.0), roundi(poly[1].y * 100.0))


func _open_fall(b: Dictionary, poly: PackedVector2Array, h: float, faces: PackedVector3Array, c: Vector2, mat: Material) -> int:
	var kind := String(b["kind"])
	if kind != "roof":
		var r := {"poly": poly.duplicate(), "height": h, "levels": clampi(int(b["levels"]), 1, 60), "kind": kind, "look": String(b.get("look", "")),
			"name": String(b.get("name_ar", b.get("name", ""))), "wall": mat, "tint": _tint, "parapet": 0.0 if kind in ["mosque", "worship"] else PARAPET,
			"enter": false, "door": -1, "openings": [], "own": OwnLandmarks.which(b), "houses": [],
			"seed": posmod(hash(Vector2i(roundi(c.x * 3.0), roundi(c.y * 3.0))), 1000000)}
		if String(data.get("style", "")) == "gulf_modern":
			r["curtain"] = GulfStyle.curtain(b)
		# (A long wall is several houses, each its own shade: HousePaint.cuts, _wall_houses.)
		if _cut_walls:
			for i in poly.size():
				var a := poly[i]
				var q := poly[(i + 1) % poly.size()]
				var cuts := HousePaint.cuts(a, q)
				if cuts.is_empty():
					continue
				var ends := Array(cuts) + [a.distance_to(q)]
				var from := 0.0
				for t: float in ends:
					var tint := _house_shade(a + (q - a).normalized() * (from + t) * 0.5, _tint)
					(r["houses"] as Array).append([i, from, t, tint])
					from = t
		fronts.append(r)
		_of[_key(poly)] = r
	return super._open_fall(b, poly, h, faces, c, mat)


func _last() -> Dictionary:
	return fronts[fronts.size() - 1]


func _extrude_open(st: SurfaceTool, faces: PackedVector3Array, poly: PackedVector2Array, h: float, door: int, levels := 1) -> void:
	var r := _last()
	r["enter"] = true
	r["door"] = door
	super._extrude_open(st, faces, poly, h, door, levels)


func _walled_fort(st: SurfaceTool, faces: PackedVector3Array, poly: PackedVector2Array, h: float) -> bool:
	var it := super._walled_fort(st, faces, poly, h)
	_last()["own"] = "fort" if it else _last()["own"]
	return it


func _great_mosque(st: SurfaceTool, faces: PackedVector3Array, poly: PackedVector2Array) -> bool:
	var it := super._great_mosque(st, faces, poly)
	_last()["own"] = "great_mosque" if it else _last()["own"]
	return it


func _lobby_tower(st: SurfaceTool, faces: PackedVector3Array, poly: PackedVector2Array, h: float, levels: int) -> PackedVector2Array:
	var ground := super._lobby_tower(st, faces, poly, h, levels)
	if not ground.is_empty():
		var ceil_y: float = _modern_lobbies(poly, h, levels)[0][4]
		for s: Array in _lobby_spans[_lobby_key(poly)]:
			(_last()["openings"] as Array).append({"what": "lobby", "edge": s[0], "t": (float(s[1]) + float(s[2])) * 0.5, "y": 0.0, "w": float(s[2]) - float(s[1]), "h": ceil_y, "hole": true})
	return ground


func _facade(st: SurfaceTool, poly: PackedVector2Array, h: float, levels: int, kind: String, open_door := false, open_upper := false, door := -1, lit: SurfaceTool = null, glass_st: SurfaceTool = null) -> void:
	var me := OS.get_thread_caller_id()
	_note.lock()
	var r: Dictionary = _of.get(_key(poly), {})
	_doing[me] = r
	if open_door and door >= 0:
		var edge := poly[door].distance_to(poly[(door + 1) % poly.size()])
		_put(r, {"what": "door", "edge": door, "t": edge * 0.5, "y": 0.0, "w": 1.2, "h": 2.3, "hole": true})
	if open_upper:
		for i in poly.size():
			if i != door:
				for u: Array in _upper_windows(poly, i, h, levels):
					_put(r, {"what": "window", "edge": i, "t": u[0], "y": u[1], "w": u[3], "h": u[2], "floor": 1, "hole": true})
	_note.unlock()
	super._facade(st, poly, h, levels, kind, open_door, open_upper, door, lit, glass_st)
	_note.lock()
	_doing.erase(me)
	_note.unlock()


func _put(r: Dictionary, o: Dictionary) -> void:
	if not r.is_empty():
		(r["openings"] as Array).append(o)


## Something of `what` kind stands at `at` on the wall whose front this thread is drawing.
func _stands(what: String, at: Vector2, out: Vector2, w: float, y: float, h: float, more := {}) -> void:
	_note.lock()
	var r: Dictionary = _doing.get(OS.get_thread_caller_id(), {})
	if not r.is_empty():
		var poly: PackedVector2Array = r["poly"]
		var best := 1.2
		var o := {"what": what, "edge": -1, "t": 0.0, "y": y, "w": w, "h": h, "hole": false}
		for i in poly.size():
			var a := poly[i]
			var q := poly[(i + 1) % poly.size()]
			var l := a.distance_to(q)
			if l < 0.5:
				continue
			var d := (q - a) / l
			if Vector2(d.y, -d.x).dot(out) < 0.99:
				continue
			var t := (at - a).dot(d)
			var off := absf((at - a).dot(out))
			if t > -0.05 and t < l + 0.05 and off < best:
				best = off
				o["edge"] = i
				o["t"] = t
		if int(o["edge"]) >= 0:
			o["floor"] = floori((y + 0.3) / (float(r["height"]) / int(r["levels"]))) if String(r["kind"]) != "mosque" else 0
			o.merge(more, true)
			_put(r, o)
	_note.unlock()


func _window_frame(st: SurfaceTool, at: Vector2, dir: Vector2, out: Vector2, width: float, y0: float, height: float, style: String) -> void:
	_stands("window", at, out, width, y0, height)
	super._window_frame(st, at, dir, out, width, y0, height, style)


func _window_frame_flat(st: SurfaceTool, at: Vector2, dir: Vector2, out: Vector2, width: float, y0: float, height: float, style := "gulf_modern") -> void:
	_stands("window", at, out, width, y0, height)
	super._window_frame_flat(st, at, dir, out, width, y0, height, style)


func _mashrabiya(st: SurfaceTool, at: Vector2, dir: Vector2, out: Vector2, y0: float, height: float, wood := BAY_WOOD, width := 1.5, plain := false) -> void:
	_stands("bay", at, out, width, y0, height)
	super._mashrabiya(st, at, dir, out, y0, height, wood, width, plain)


func _balcony(st: SurfaceTool, at: Vector2, dir: Vector2, out: Vector2, width: float, y: float) -> void:
	_stands("balcony", at, out, width, y, 1.1)
	super._balcony(st, at, dir, out, width, y)


func _wood_door(st: SurfaceTool, mid: Vector2, dir: Vector2, out: Vector2, width: float, height: float) -> void:
	_stands("door", mid, out, width, 0.0, height)
	super._wood_door(st, mid, dir, out, width, height)


func _arched_opening(st: SurfaceTool, at: Vector2, d3: Vector3, o3: Vector3, r: float, sill: float, spring: float, trim: Color, door: bool) -> void:
	_stands("portal" if door else "arch", at, Vector2(o3.x, o3.z), r * 2.0, sill, spring - sill + 1.27 * r)
	super._arched_opening(st, at, d3, o3, r, sill, spring, trim, door)


## (Its bays, laid out as CityMap._shopfront lays them; `room`: what is sold there, as the sign over it says.)
func _shopfront(st: SurfaceTool, a: Vector2, dir: Vector2, out: Vector2, edge: float, floor_h: float, with_door: bool, glass_st: SurfaceTool = null, lobby_spans: Array = []) -> void:
	var bays := maxi(1, floori((edge - 0.6) / SHOP_BAY))
	var top := minf(2.9, floor_h - 0.75)
	for k in bays:
		var t := (k + 0.5) / bays * edge
		if with_door and absf(t - edge * 0.5) < SHOP_BAY * 0.5 + 0.4 or not lobby_spans.is_empty() and _in_spans(lobby_spans, t, edge / bays * 0.5):
			continue
		var at := a + dir * t
		_stands("shop", at, out, edge / bays - 0.35, 0.12, top - 0.12,
			{"room": _window_number(posmod(hash(Vector2i(roundi(at.x * 2.0), roundi(at.y * 2.0) + 5)), 9973)), "band": posmod(hash(Vector2i(roundi(at.x * 3.0), roundi(at.y * 3.0))), SHOP_COLOURS.size())})
	super._shopfront(st, a, dir, out, edge, floor_h, with_door, glass_st, lobby_spans)


## fronts.json's text, the walls' materials as `index_of` numbers them.
func written(index_of: Callable) -> Dictionary:
	var list := []
	for r in fronts:
		var o := r.duplicate()
		var p := []
		for q: Vector2 in r["poly"]:
			p.append([snappedf(q.x, 0.001), snappedf(q.y, 0.001)])
		o["poly"] = p
		o["wall"] = index_of.call(r["wall"])
		o["tint"] = _rgb(r["tint"])
		o["houses"] = (r["houses"] as Array).map(func(s: Array) -> Array: return [s[0], snappedf(s[1], 0.001), snappedf(s[2], 0.001), _rgb(s[3])])
		for w: Dictionary in o["openings"]:
			for k: String in ["t", "y", "w", "h"]:
				w[k] = snappedf(w[k], 0.001)
		list.append(o)
	return {"city": data.get("city", ""), "district": data.get("district", ""), "style": data.get("style", ""), "bay": WINDOWS.get(String(data.get("style", "")), WINDOWS["najdi"])[3], "buildings": list}


static func _rgb(c: Color) -> Array:
	return [snappedf(c.r, 0.0001), snappedf(c.g, 0.0001), snappedf(c.b, 0.0001)]
