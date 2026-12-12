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


## The wall finish of a grown building ("look" in its entry): modern Riyadh's cream plaster on the
## villas, white plaster, and the limestone cladding of its blocks and shop rows (sets already in
## assets/textures, so nothing new on the phone). "mud" or an unknown look keeps `mat`, the
## district's own Najdi mud plaster.
static func look(name: String, mat: Material) -> Material:
	match name:
		"cream":
			return MapKit.building("grey_plaster_03", 2.0, "1k", Color(0.98, 0.9, 0.76))
		"white":
			return MapKit.building("white_rough_plaster", 1.8, "1k", Color(1.0, 0.95, 0.86))
		"stone":
			return MapKit.building("large_sandstone_blocks_01", 1.6, "1k", Color(1.0, 0.93, 0.8))
	return mat
