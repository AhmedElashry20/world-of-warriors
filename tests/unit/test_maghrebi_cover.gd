extends TestCase
## Tripoli and Algiers (the maghrebi style): no long open run along a street with nothing solid in
## reach (styles/maghrebi.gd street_cover, measured as tools/maps/levant_cover_audit.gd measures
## it); the corniche and the boulevards never long without cover (seafront's own counts); and every
## piece set for it out of the houses, off the fighting-free places and the streets' middle lines;
## the car parks' bays in their car parks, off the houses and the streets, most with a car.

const Audit := preload("res://tools/maps/levant_cover_audit.gd")
## Before (Dec 14): Tripoli 300 m, Algiers 146 m. After: 34 m and 52 m (the Casbah's narrowest
## lanes, where doors stand too close for a piece, are the longest left).
const LONGEST := {"tripoli": 40.0, "algiers": 60.0}
## The longest view a standing man has along a boulevard pavement before a kiosk, a column, a house or
## the paving's end: before 246 m in both; after 66 m and 126 m (part 4); with the narrow pavements'
## slim columns 63 m and 96 m (Algiers' ramp, a metre of pavement, and a shop row with a footway, M7).
const SIGHT := {"tripoli": 70.0, "algiers": 110.0}
## Car park bays (part 7): Tripoli's big car park by the corniche 316 laid, Algiers' small ones 91.
const LOT_BAYS := {"tripoli": 250, "algiers": 50}


func test_no_long_open_runs() -> void:
	for city: String in LONGEST:
		var c := CityMap.new()
		c.build(city, true)
		var made: PackedVector2Array = c.get_meta("maghrebi_cover", PackedVector2Array())
		check(made.size() > 20, "%s: street cover pieces set (%d)" % [city, made.size()])
		var runs: Array = Audit.runs(c)
		var longest: float = runs[0][0] if not runs.is_empty() else 0.0
		check(longest <= LONGEST[city], "%s: the longest open run is %.0f m (at most %.0f)" % [city, longest, LONGEST[city]])
		var bad := 0
		for p in made:
			if c._in_building(p) or c.in_no_combat(Vector3(p.x, 0.0, p.y)) or c._near_street_line(p, 1.2):
				bad += 1
		check(bad == 0, "%s: no street piece in a house, a closed place or on a street's middle line (%d)" % [city, bad])
		var sea: Dictionary = c.props.get("seafront", {})
		check(float(sea.get("open_run_max_m", 0.0)) <= 12.0, "%s: the corniche's longest open stretch %.0f m (at most 12)" % [city, float(sea.get("open_run_max_m", 0.0))])
		check(float(sea.get("blvd_gap_mean_m", 0.0)) <= 20.0, "%s: a boulevard pavement's mean open stretch %.1f m (at most 20)" % [city, float(sea.get("blvd_gap_mean_m", 0.0))])
		# Standing, along a boulevard pavement (Dec 14 before: 246 m in both).
		check(float(sea.get("blvd_sight_max_m", 999.0)) <= SIGHT[city], "%s: the longest standing view along a boulevard pavement %.0f m (at most %.0f)" % [city, float(sea.get("blvd_sight_max_m", 999.0)), SIGHT[city]])
		bad = 0
		for e: Array in c.get_meta("maghrebi_tall", []):
			var q: Vector2 = e[0]
			if c._in_building(q) or c._door_distance(q) < 2.0 or c._near_street_line(q, 1.5):
				bad += 1
		check(bad == 0, "%s: no kiosk or poster column in a house, before a door or on a street's line (%d)" % [city, bad])
		var squares := int(sea.get("square_planters", 0)) + int(sea.get("square_nests", 0))
		check(squares > 0, "%s: cover on the open squares (%d)" % [city, squares])
		bad = 0
		for p: Vector2 in c.cover_spots:
			if c._in_building(p) or c.in_no_combat(Vector3(p.x, 0.0, p.y)):
				bad += 1
		check(bad == 0, "%s: no cover spot in a house or a closed place (%d)" % [city, bad])
		# The car parks (data/maps/<city>_plazas.json): bays in them, off the houses and the streets,
		# and cars in most; no grass on them or the squares.
		var plazas: Array = CityMap.MaghrebiStyle.plazas(c)
		check(not plazas.is_empty() and c.paved_areas.size() == plazas.size(), "%s: squares and car parks read (%d), kept from the grass (%d)" % [city, plazas.size(), c.paved_areas.size()])
		var bays: Array = CityMap.MaghrebiStyle.lot_bays(c)
		check(bays.size() >= LOT_BAYS[city], "%s: car park bays %d (at least %d)" % [city, bays.size(), LOT_BAYS[city]])
		var segs: Array = CityMap.GulfStyle._street_segments(c, c._play_centre, c.area_half * 1.5 + 80.0)
		bad = 0
		for bay: Array in bays:
			var at: Vector2 = bay[0]
			if not Geometry2D.is_point_in_polygon(at, bay[2]) or c._in_building(at) or CityMap.GulfStyle._near_street(segs, at, 0.0):
				bad += 1
		check(bad == 0, "%s: no bay outside its car park, in a house or on a street (%d)" % [city, bad])
		var parked := 0
		for car: Array in c.cars:
			if CityMap.MaghrebiStyle.plaza_at(c, car[0]) == "parking":
				parked += 1
		check(parked >= bays.size() / 4, "%s: cars in the car parks %d (bays %d)" % [city, parked, bays.size()])
		c.free()
