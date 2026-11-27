class_name ItemCatalog
extends Resource
## Data-driven item definitions. Edit res://data/items.tres; code never hardcodes item stats.
## Fields: food (hunger restored), water (thirst restored), raw (eating it tires you),
## cooks_to / burns_to (campfire results), weight (kg).

@export var items: Dictionary = {
	"item.dates": {"food": 12.0, "water": 2.0, "weight": 0.2},
	"item.bread": {"food": 22.0, "water": 0.0, "weight": 0.4},
	"item.canned": {"food": 30.0, "water": 6.0, "weight": 0.45},
	"item.meat_raw": {"food": 10.0, "water": 0.0, "raw": true, "cooks_to": "item.meat_cooked", "burns_to": "item.meat_burnt", "weight": 0.6},
	"item.meat_cooked": {"food": 42.0, "water": 2.0, "weight": 0.5},
	"item.meat_burnt": {"food": 8.0, "water": 0.0, "weight": 0.4},
	"item.clothes_basic": {"weight": 1.5},
	"item.hand_wraps": {"weight": 0.1},
	"item.water_flask": {"weight": 0.3},
	# Night-vision goggles (Unreal: Wow::NightVision; the test bed does not draw them yet).
	"item.nvg": {"weight": 0.6},
	# A compass: at night, away from the lamps, one still knows north and his way (SkyNav).
	"item.compass": {"weight": 0.15},
}


static func load_default() -> ItemCatalog:
	var c := load("res://data/items.tres") as ItemCatalog
	return c if c else ItemCatalog.new()


func has(id: String) -> bool:
	return items.has(id)


func get_def(id: String) -> Dictionary:
	var d: Variant = items.get(id, {})
	return d if d is Dictionary else {}


## Total carried weight: gear, supplies and the water in the flask (1 kg per litre).
func load_kg(ch: CharacterData) -> float:
	var kg := ch.flask_ml / 1000.0
	for id in ch.inventory:
		kg += float(get_def(String(id)).get("weight", 0.0))
	for id in ch.supplies:
		kg += float(get_def(String(id)).get("weight", 0.0)) * int(ch.supplies[id])
	return kg


func is_edible(id: String) -> bool:
	return float(get_def(id).get("food", 0.0)) > 0.0 or float(get_def(id).get("water", 0.0)) > 0.0
