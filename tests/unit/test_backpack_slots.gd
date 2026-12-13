extends TestCase
## The backpack's gear column (HudBackpack.gear_column): every place in order, the ones held with
## their row and the empty ones as {"slot": name}; the pistol's place is never shown empty.


func test_empty_places_are_shown_in_order() -> void:
	var col := HudBackpack.gear_column([])
	var slots := []
	for it: Dictionary in col:
		slots.append(it.get("slot", ""))
	check_eq(slots, ["gun1", "gun2", "vest", "helmet", "pack"], "nothing worn: five empty places, no pistol place")


func test_held_things_take_their_place() -> void:
	var items := [
		{"where": "gear", "icon": "helmet_2"},
		{"where": "gun", "drop": "", "kind": "pistol"},
		{"where": "bag", "icon": "bandage"},
		{"where": "gun", "drop": "gun1", "kind": "rifle"},
		{"where": "gear", "icon": "backpack_m"},
	]
	var col := HudBackpack.gear_column(items)
	var names := []
	for it: Dictionary in col:
		names.append(String(it["slot"]) + "-" if it.has("slot") else HudBackpack.slot_of(it))
	check_eq(names, ["gun1", "gun2-", "pistol", "vest-", "helmet", "pack"], "held rows in their places, the rest empty")
	check_eq(HudBackpack.slot_of({"where": "bag", "icon": "bandage"}), "", "a thing in the bag has no gear place")


## On the ground a gun shows by its picture and rounds alone (no weapon names, the owner's rule);
## other things keep their name and level.
func test_ground_rows() -> void:
	var gun := HudBackpack.ground_row({"kind": 0, "ammo": 30, "reserve": 60}, [_Gun.new()], "pickup.rifle", 0)
	check(gun["where"] == "gun" and gun["gun"] == "rifle_x" and gun["amount"] == "90", "a gun: its picture and its rounds, shown as a gun (no name)")
	var vest := HudBackpack.ground_row({"kind": 100, "ammo": 3, "reserve": 0}, [_Gun.new()], "item.vest", 3)
	check(not vest.has("where") and vest["level"] == 3 and vest["name"] == "item.vest", "a vest: its name and level")


class _Gun:
	func icon_id() -> String:
		return "rifle_x"
