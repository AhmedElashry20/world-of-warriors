extends RefCounted
## The Maghreb's walls (the "maghrebi" style: Tripoli's old city and Italian quarter, the Casbah of
## Algiers and the French blocks round it).
##
## Inside the medina the houses are lime-washed white every year (the style's own wall, CityMap's
## "maghrebi" materials). Outside it the colonial city: Tripoli's Italian blocks and arcades and
## Algiers' Haussmann-like boulevards are a smooth cream-white render ("Alger la Blanche"), some
## washed ochre or sand, and since the 1970s plain concrete flats stand among them. Each building's
## wall is chosen when the map is imported ("look", by tools/maps/import_city.py's vary_maghrebi):
## "white", "colonial", "ochre", "concrete".


## Its flat roof terraces: lime-washed too, a light grey from the plane.
const ROOF := Vector3(0.86, 0.86, 0.84)


static func _roofed(m: Material) -> Material:
	if m is ShaderMaterial:
		(m as ShaderMaterial).set_shader_parameter("roof_tint", ROOF)
	return m


## A building's own wall by its "look"; any other look keeps `mat` (the medina's lime-wash).
static func look(name: String, mat: Material) -> Material:
	match name:
		# The colonial render: smooth, cream-white, lime-washed half over (its relief kept).
		"colonial":
			return _roofed(MapKit.building("grey_plaster_03", 2.0, "1k", Color(1.0, 0.97, 0.9), "", 0.55))
		# Washed ochre or sand (Tripoli's Italian villas, some of Bab El Oued's blocks).
		"ochre":
			return _roofed(MapKit.building("grey_plaster_03", 2.0, "1k", Color(1.0, 0.86, 0.66), "", 0.15))
		# Bare concrete flats, grey-beige.
		"concrete":
			return _roofed(MapKit.building("concrete_wall_008", 2.4, "1k", Color(0.96, 0.93, 0.86)))
	return mat
