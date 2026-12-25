class_name CityLooks
extends RefCounted
## The city collection: a look of its own for each of the game's cities, geometry after the crafts
## its streets are known for (tools/textures/make_city_patterns.py draws every pattern; our own
## work). For each city a cloth (shirt, trousers, helmet: "k_<city>"), a weapon's pattern
## ("gk_<city>"), a parachute ("ck_<city>") and the whole outfit ("city_<city>"), all in Outfits
## with the rest. Looks only, never power; sold for the stars earned in play (data/shop.json).

## In the order of the prints' layers (make_city_patterns.CITIES).
const CITIES: Array[String] = ["riyadh", "jeddah", "cairo", "damascus", "dubai", "abudhabi", "amman", "baghdad",
	"tripoli", "algiers", "beirut", "khartoum"]
## The maps that are a district of one of those cities (or the city itself).
const DISTRICTS := {"riyadh_olaya": "riyadh", "jeddah_hamra": "jeddah", "cairo_downtown": "cairo", "deira": "dubai"}
const PRINTS := "res://assets/textures/city/cloth_prints.png"
const GUN := "res://assets/textures/city/gun_%s.png"
## How many times the print repeats over each garment's map.
const CLOTH_SCALE := {"top": 5.0, "pants": 5.0, "head": 6.0}
## The colour that covers most of each cloth (which of its four): the sleeves near the eye
## (ArmSleeves) and a small swatch are in it alone.
const MAIN := {"riyadh": 2, "jeddah": 1, "cairo": 1, "damascus": 1, "dubai": 1, "abudhabi": 3, "amman": 2, "baghdad": 1,
	"tripoli": 3, "algiers": 1, "beirut": 1, "khartoum": 3}
## A pattern's repeat on a gun, in metres.
const GUN_TILE := 0.085

## How a city's four colours lie over its parachute (ChuteModel.cell_colour): the figure, the
## colours in turn (0 dark .. 3 light), and a chevron's slope.
const CHUTE_LAY := {
	"riyadh": ["diamond", "0312213"], "jeddah": ["check", "1302"], "cairo": ["diamond", "3021130"],
	"damascus": ["chevron", "01232", 0], "dubai": ["chevron", "0011230", 1], "abudhabi": ["check", "3123"],
	"amman": ["diamond", "1322312"], "baghdad": ["diamond", "1221013"], "tripoli": ["check", "1320"],
	"algiers": ["chevron", "0123210", 2], "beirut": ["arcade", "31203"], "khartoum": ["chevron", "3312013", 1],
}

static var _prints: TextureLayered


## The cloth prints, a layer a city (loaded once).
static func prints() -> TextureLayered:
	if _prints == null and ResourceLoader.exists(PRINTS):
		_prints = load(PRINTS) as TextureLayered
	return _prints


## The city a choice belongs to ("" for none): "k_cairo", "gk_cairo", "ck_cairo", "city_cairo".
static func city_of(choice: String) -> String:
	for pre: String in ["k_", "gk_", "ck_", "city_"]:
		if choice.begins_with(pre) and choice.substr(pre.length()) in CITIES:
			return choice.substr(pre.length())
	return ""


## A cloth choice's layer in prints(), -1 when it is not a city's.
static func layer(choice: String) -> float:
	return float(CITIES.find(choice.substr(2))) if choice.begins_with("k_") else -1.0


## A weapon choice's pattern (null when it is not a city's).
static func gun_pattern(choice: String) -> Texture2D:
	if not choice.begins_with("gk_") or not choice.substr(3) in CITIES:
		return null
	return load(GUN % choice.substr(3)) as Texture2D


## The city whose look goes with map `map` ("" for none: the range, the test yard).
static func of_map(map: String) -> String:
	var c := String(DISTRICTS.get(map, map))
	return c if c in CITIES else ""


## Every map of city `city`.
static func maps_of(city: String) -> Array[String]:
	var out: Array[String] = [city]
	for d: String in DISTRICTS:
		if DISTRICTS[d] == city:
			out.append(d)
	return out
