class_name Radios
extends RefCounted
## The radios by the city's shops and doors (Dec 25): a few old sets on wall shelves, each playing one of two
## stations, day and night. One hears from a street away where one is, and a street without its tune has had
## someone through it: a round or a blast silences a set for the match, and by night the quarter's power does.
##
## Rules only, the same on the server and every client (the places come from the map's data); the server
## decides what a bullet breaks.

## How far apart two sets are and how many a city has at most.
const APART := 62.0
const MOST := 9
## How near the set a round must pass, and a blast be.
const SET := 0.3
const BLAST := 6.0
const STATIONS := 2
## The shelf: how far along the wall from the door, how high, how far out.
const ALONG := -1.75
const HIGH := 1.52
const OUT := 0.17

## Each: [where the set stands (Vector3), the way it faces (Vector2), its station].
var places: Array = []
var broken := PackedByteArray()


func add(at: Vector3, out: Vector2) -> void:
	places.append([at, out, places.size() % STATIONS])
	broken.append(0)


func is_whole() -> bool:
	return broken.count(1) == 0


func mend() -> void:
	broken.fill(0)


## The set a round from `from` along `dir`, stopped after `dist`, goes through first (-1: none).
func hit(from: Vector3, dir: Vector3, dist: float) -> int:
	var best := -1
	var best_t := dist + 0.6
	for i in places.size():
		var t := ((places[i][0] as Vector3) - from).dot(dir)
		if broken[i] == 0 and t > 0.3 and t < best_t and (from + dir * t).distance_to(places[i][0]) < SET:
			best = i
			best_t = t
	return best


func around(at: Vector3, reach: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in places.size():
		if broken[i] == 0 and at.distance_to(places[i][0]) < reach:
			out.append(i)
	return out


## Out of a city's walls (NightLight.walls) within `area`: by house doors, on the side the lantern is not, apart
## from each other, wherever `clear` (Callable(Vector2 on the wall, Vector2 out) -> bool) lets one hang.
static func choose(faces: Array, area: Rect2, clear: Callable) -> Radios:
	var r := Radios.new()
	var doors := faces.filter(func(w: Dictionary) -> bool:
		return w["door"] and float(w["len"]) > 6.4 and w["kind"] != "entered" and area.has_point(w["at"]))
	var middle := area.get_center()
	doors.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var da := middle.distance_squared_to(a["at"])
		var db := middle.distance_squared_to(b["at"])
		return da < db if da != db else int(a["house"]) < int(b["house"]))
	for w: Dictionary in doors:
		if r.places.size() >= MOST:
			break
		var on: Vector2 = (w["at"] as Vector2) + (w["dir"] as Vector2) * ALONG
		var out: Vector2 = w["out"]
		if r.places.any(func(p: Array) -> bool: return on.distance_to(Vector2(p[0].x, p[0].z)) < APART) or not clear.call(on, out):
			continue
		r.add(Vector3(on.x + out.x * OUT, HIGH, on.y + out.y * OUT), out)
	return r
