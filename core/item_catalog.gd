class_name ItemCatalog
extends Resource
## Data-driven item definitions. Edit res://data/items.tres; code never hardcodes item stats.
## Fields: food (hunger restored), water (thirst restored), raw (eating it tires you),
## cooks_to / burns_to (campfire results).

@export var items: Dictionary = {
	"item.dates": {"food": 12.0, "water": 2.0},
	"item.bread": {"food": 22.0, "water": 0.0},
	"item.canned": {"food": 30.0, "water": 6.0},
	"item.meat_raw": {"food": 10.0, "water": 0.0, "raw": true, "cooks_to": "item.meat_cooked", "burns_to": "item.meat_burnt"},
	"item.meat_cooked": {"food": 42.0, "water": 2.0},
	"item.meat_burnt": {"food": 8.0, "water": 0.0},
}


static func load_default() -> ItemCatalog:
	var c := load("res://data/items.tres") as ItemCatalog
	return c if c else ItemCatalog.new()


func has(id: String) -> bool:
	return items.has(id)


func get_def(id: String) -> Dictionary:
	var d: Variant = items.get(id, {})
	return d if d is Dictionary else {}


func is_edible(id: String) -> bool:
	return float(get_def(id).get("food", 0.0)) > 0.0 or float(get_def(id).get("water", 0.0)) > 0.0
