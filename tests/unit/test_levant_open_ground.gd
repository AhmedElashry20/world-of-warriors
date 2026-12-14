extends TestCase
## The Levant's districts (Damascus, Amman, Beirut): no large patch of open ground (a square, a lot,
## a wide crossing) with nothing solid within 10 m of a player (styles/damascene.gd
## _open_ground_cover, measured as tools/maps/levant_open_ground_audit.gd measures it), and every
## group set for it out of the houses, off the fighting-free places and off the streets.

const OpenAudit := preload("res://tools/maps/levant_open_ground_audit.gd")
const CITIES := ["damascus", "amman", "beirut"]
## Before: the largest patch was 1,568 m2 in Damascus, 40,976 m2 in Amman, 14,880 m2 in Beirut.
const LARGEST := 1000.0


func test_no_large_open_ground() -> void:
	for city: String in CITIES:
		var c := CityMap.new()
		c.build(city, true)
		var made: PackedVector2Array = c.get_meta("levant_open_cover", PackedVector2Array())
		check(made.size() > 20, "%s: open ground groups set (%d)" % [city, made.size()])
		var patches: Array = OpenAudit.open_patches(c)
		var largest: float = float(patches[0][0]) * OpenAudit.STEP * OpenAudit.STEP if not patches.is_empty() else 0.0
		check(largest <= LARGEST, "%s: the largest open patch is %.0f m2 (at most %.0f)" % [city, largest, LARGEST])
		var bad := 0
		for p in made:
			if c._in_building(p) or c.in_no_combat(Vector3(p.x, 0.0, p.y)) or c._near_street_line(p, 2.0):
				bad += 1
		check(bad == 0, "%s: no group in a house, a closed place or on a street (%d)" % [city, bad])
		c.free()
