extends RefCounted
## Riyadh grown past its real district (the owner, Dec 12: "the cities big, not small"): the
## generated land round Al-Dirah (data/maps_grow/riyadh.json, made by tools/maps/riyadh_grow.py)
## added to the real map when it is loaded, so everything that builds a district (houses, doors,
## rooms, sidewalks, props, the skyline kept off it) builds the new streets and blocks as well.
## The fighting area stays where the real map had it ("focus").

const GROW := "res://data/maps_grow/%s.json"


## Adds the generated streets and buildings to `data` (a district's map, as load_data read it), the
## new size and the fighting area's middle; the real streets the new ones cross get their corner
## there. Nothing when the district has no grown file.
static func grow(city_name: String, data: Dictionary) -> void:
	var f := FileAccess.open(GROW % city_name, FileAccess.READ)
	if f == null:
		return
	var g: Variant = JSON.parse_string(f.get_as_text())
	if not g is Dictionary or data.is_empty():
		return
	var streets: Array = data["streets"]
	var corners: Dictionary = g.get("street_corners", {})
	for k: String in corners:
		var i := int(k)
		if i >= 0 and i < streets.size():
			(streets[i] as Dictionary)["pts"] = corners[k]
	streets.append_array(g["streets"])
	(data["buildings"] as Array).append_array(g["buildings"])
	data["size"] = g["size"]
	data["focus"] = g["focus"]
	data["grown"] = true
