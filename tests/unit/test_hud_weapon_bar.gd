extends TestCase
## The weapon bar's ammo colours and words (as Call of Duty Mobile shows them): white, orange
## when the magazine is low, red when empty; "low ammo" while there is more to load, "reloading"
## while reloading.


func test_ammo_colour() -> void:
	check_eq(HudWeaponBar.ammo_color(30, 30), Color.WHITE, "a full magazine is white")
	check_eq(HudWeaponBar.ammo_color(8, 30), Color.WHITE, "8 of 30 is not low yet")
	check_eq(HudWeaponBar.ammo_color(7, 30), HudWeaponBar.LOW, "7 of 30 (a quarter) is low: orange")
	check_eq(HudWeaponBar.ammo_color(0, 30), HudWeaponBar.EMPTY, "empty is red")


func test_ammo_word() -> void:
	var w := WeaponSim.new(load("res://data/weapons/rifle.tres"))
	check(HudWeaponBar.ammo_word(w).is_empty(), "a full magazine says nothing")
	w.ammo = 5
	check_eq(HudWeaponBar.ammo_word(w)[0], "range.low_ammo", "5 left: low ammo")
	w.reload_left = 1.0
	check_eq(HudWeaponBar.ammo_word(w)[0], "range.reloading", "while reloading it says so")
	w.reload_left = 0.0
	w.ammo = 0
	w.reserve = 0
	check(HudWeaponBar.ammo_word(w).is_empty(), "nothing left at all: no 'low ammo' to load")
	check(HudWeaponBar.ammo_word(null).is_empty(), "no weapon: nothing")
