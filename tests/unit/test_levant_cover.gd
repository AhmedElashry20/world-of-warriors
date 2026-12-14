extends TestCase
## The Levant's districts (Damascus, Amman, Beirut): no long open run along a street with nothing
## solid to drop behind (styles/damascene.gd street_cover, measured as
## tools/maps/levant_cover_audit.gd measures it), and every piece set for it out of the houses, off
## the fighting-free places and clear of the streets' middle lines (the bots' ways).

const Audit := preload("res://tools/maps/levant_cover_audit.gd")
const CITIES := ["damascus", "amman", "beirut"]
## Before street_cover: 128 m in Damascus, 112 m in Amman, 200 m in Beirut.
const LONGEST := 32.0


func test_no_long_open_runs() -> void:
	for city: String in CITIES:
		var c := CityMap.new()
		c.build(city, true)
		var made: PackedVector2Array = c.get_meta("levant_cover", PackedVector2Array())
		check(made.size() > 40, "%s: cover pieces set (%d)" % [city, made.size()])
		var runs: Array = Audit.runs(c)
		var longest: float = runs[0][0] if not runs.is_empty() else 0.0
		check(longest <= LONGEST, "%s: the longest open run is %.0f m (at most %.0f)" % [city, longest, LONGEST])
		var bad := 0
		for p in made:
			if c._in_building(p) or c.in_no_combat(Vector3(p.x, 0.0, p.y)) or c._near_street_line(p, 1.2):
				bad += 1
		check(bad == 0, "%s: no piece in a house, a closed place or on a street's middle line (%d)" % [city, bad])
		c.free()
