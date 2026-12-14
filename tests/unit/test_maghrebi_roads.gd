extends TestCase

## Tripoli's and Algiers' car roads kept clear (styles/maghrebi.gd clear_roads): the houses drawn
## across a road go (Algiers' Ahmed Bouzrima Street ran into three), the gates, mosques, public and
## named buildings stay, and a second pass finds nothing more.

const MaghrebiStyle := preload("res://scenes/maps/styles/maghrebi.gd")


func _named(data: Dictionary) -> int:
	return data["buildings"].filter(func(b: Dictionary) -> bool:
		return String(b.get("name", "")) != "" or String(b.get("name_ar", "")) != "" or String(b["kind"]) not in ["house", "commercial"]).size()


func test_bouzrima_street_is_open() -> void:
	var data := CityMap.load_data("algiers")
	var before := (data["buildings"] as Array).size()
	var kept := _named(data)
	var gone: Array = MaghrebiStyle.clear_roads(data)
	check(gone.size() >= 5 and gone.size() <= 20, "a handful of Algiers' houses stood across a road (%d)" % gone.size())
	check((data["buildings"] as Array).size() == before - gone.size(), "each one dropped from the map's buildings")
	check(_named(data) == kept, "no gate, mosque, public or named building dropped")
	var on_bouzrima := gone.filter(func(p: Vector2) -> bool: return p.distance_to(Vector2(336.0, 188.0)) < 20.0).size()
	check(on_bouzrima == 3, "the three houses across Ahmed Bouzrima Street gone (%d)" % on_bouzrima)
	check(MaghrebiStyle.clear_roads(data).is_empty(), "a second pass finds none left")


func test_tripoli_lanes_too() -> void:
	var data := CityMap.load_data("tripoli")
	var kept := _named(data)
	var gone: Array = MaghrebiStyle.clear_roads(data)
	check(gone.size() >= 5 and gone.size() <= 30, "Tripoli's sheds and houses across its lanes (%d)" % gone.size())
	check(_named(data) == kept, "no mosque, public or named building dropped")
	check(MaghrebiStyle.clear_roads(data).is_empty(), "a second pass finds none left")
