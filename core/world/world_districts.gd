class_name WorldDistricts
extends RefCounted
## The playable districts on the Arab world's map (the owner's war mode: every city its own map,
## travel between them along the real roads): where each of CityMap's districts is
## (data/world/districts.json, written by tools/maps/districts_index.py), the city of ArabWorld it
## belongs to, and the travel between two of them. Plain data: the world server and every client
## read the same. (The Unreal rules': Wow::World::Districts.)

const DATA := "res://data/world/districts.json"
## A district belongs to the nearest city of the world's map within this many kilometres.
const CITY_REACH := 30.0

## Each: {"key", "city", "city_ar", "district", "district_ar", "at": [lat, lon], "place": the
## world's place it belongs to ({} when none is near)}.
var list: Array = []


static func load_districts(world: ArabWorld, path := DATA) -> WorldDistricts:
	var out := WorldDistricts.new()
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return out
	var d: Variant = JSON.parse_string(f.get_as_text())
	if not (d is Dictionary) or not ((d as Dictionary).get("districts") is Array):
		return out
	for raw: Variant in d["districts"]:
		if not (raw is Dictionary) or not (raw as Dictionary).has("key") or not ((raw as Dictionary).get("at") is Array) or (raw["at"] as Array).size() != 2:
			continue
		var one: Dictionary = (raw as Dictionary).duplicate()
		one["place"] = city_near(world, float(one["at"][0]), float(one["at"][1]))
		out.list.append(one)
	return out


## The world's city nearest to (lat, lon) within CITY_REACH ({} when none): a place of kind "city"
## first, else any place.
static func city_near(world: ArabWorld, lat: float, lon: float) -> Dictionary:
	var here := ArabWorld.project(lat, lon)
	var best := {}
	var best_d := CITY_REACH
	var best_city := false
	for p: Dictionary in world.places:
		var d := ArabWorld.at(p).distance_to(here)
		if d > CITY_REACH:
			continue
		var is_city: bool = p["kind"] == "city"
		if (is_city and not best_city) or (is_city == best_city and d < best_d):
			best = p
			best_d = d
			best_city = is_city
	return best


func find(key: String) -> Dictionary:
	for d: Dictionary in list:
		if d["key"] == key:
			return d
	return {}


## The keys of the districts of the world's place `place` (a city may have several).
func in_city(place: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for d: Dictionary in list:
		if not (d["place"] as Dictionary).is_empty() and d["place"] == place:
			out.append(d["key"])
	return out


## From district `a` to district `b`: {"km", "by_road", "minutes"}; {} when either is unknown or has
## no city. Two districts of one city: no road, the shortest travel.
func travel(world: ArabWorld, a: String, b: String) -> Dictionary:
	var da := find(a)
	var db := find(b)
	if da.is_empty() or db.is_empty() or (da["place"] as Dictionary).is_empty() or (db["place"] as Dictionary).is_empty():
		return {}
	if da["place"] == db["place"]:
		return {"km": 0.0, "by_road": true, "minutes": ArabWorld.MINUTES_BASE}
	var way := world.distance(da["place"], db["place"])
	return {"km": way["km"], "by_road": way["by_road"], "minutes": ArabWorld.travel_minutes(way["km"])}
