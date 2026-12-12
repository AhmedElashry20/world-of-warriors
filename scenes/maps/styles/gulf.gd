extends RefCounted
## The Gulf districts (data/maps/dubai.json: Al Fahidi and Bastakiya, data/maps/deira.json: Deira's
## souqs) grown into big cities (the owner, Dec 12: "the cities big, not small"): the generated
## land and water round the real district (data/maps_grow/<city>.json, made by
## tools/maps/gulf_grow.py) added when the map is loaded, so everything that builds a district
## (houses, doors, rooms, sidewalks, props, the skyline kept off it) builds the new streets and
## blocks as well. The fighting area stays where the real map had it ("focus").
##
## Dubai Creek comes with it: the importer's outline was cut by the district's box and dropped by
## the map as a flood, so neither district had any water. The grown file's water takes its place.
##
## Every generated building carries "gulf": "coral" (the old coral-stone and gypsum houses, round
## the fighting area's middle), "block" (the 1970s-90s blocks), "shops" (shop rows on the wide
## streets), "tower" (the newer city's towers at the outer edge) or "mosque"; all but the coral
## houses and mosques carry "look", the plaster finish riyadh_city.gd's look() picks.

const GROW := "res://data/maps_grow/%s.json"


## Adds the generated water, streets and buildings to `data` (a district's map, as load_data read
## it), the new size and the fighting area's middle; the real streets the new ones cross get their
## corner there. Nothing when the district has no grown file.
static func grow(city_name: String, data: Dictionary) -> void:
	var f := FileAccess.open(GROW % city_name, FileAccess.READ)
	if f == null or data.is_empty():
		return
	var g: Variant = JSON.parse_string(f.get_as_text())
	if not g is Dictionary:
		return
	var streets: Array = data["streets"]
	var corners: Dictionary = g.get("street_corners", {})
	for k: String in corners:
		var i := int(k)
		if i >= 0 and i < streets.size():
			(streets[i] as Dictionary)["pts"] = corners[k]
	streets.append_array(g["streets"])
	(data["buildings"] as Array).append_array(g["buildings"])
	data["water"] = g.get("water", [])
	data["size"] = g["size"]
	data["focus"] = g["focus"]
	data["grown"] = true
	data["gulf_grown"] = true


## Whether a house of `foot` m² standing at `c` carries a wind tower (barjeel): half the coral
## houses, a third of the real map's houses (the rule the district had), never a block or a tower.
static func wind_tower(b: Dictionary, c: Vector2, foot: float) -> bool:
	if foot <= 50.0 or foot >= 500.0:
		return false
	var kind := String(b.get("gulf", ""))
	if kind == "coral":
		return posmod(int(c.x * 7.0 + c.y * 13.0), 2) == 0
	if kind != "":
		return false
	return posmod(int(c.x * 7.0 + c.y * 13.0), 3) == 0
