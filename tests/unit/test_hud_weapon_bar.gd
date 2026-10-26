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


## Every weapon in the game has a silhouette for the kill feed and the slots, and so do the
## grenade and the mortar (what else the server can name a kill with).
func test_every_weapon_has_an_icon() -> void:
	for f: String in DirAccess.get_files_at("res://data/weapons"):
		if f.ends_with(".tres") or f.ends_with(".tres.remap"):
			var d: WeaponData = load("res://data/weapons/" + f.trim_suffix(".remap"))
			check(WeaponIcon.has(d.id), "%s has an icon" % d.id)
	check(WeaponIcon.has("grenade") and WeaponIcon.has("mortar") and WeaponIcon.has("vehicle"), "the grenade, the mortar and a car (run over) have icons")
	check(not WeaponIcon.has(""), "a kill by the circle has none (a dot is drawn)")


## The streak slots count our kills in a row from the kill feed as the server counts its streaks.
func test_streak_from_the_feed() -> void:
	var s := 0
	s = HudWeaponBar.next_streak(s, 1, 1, -3, "rifle")
	s = HudWeaponBar.next_streak(s, 1, 1, -4, "grenade")
	check_eq(s, 2, "two kills of ours: 2")
	s = HudWeaponBar.next_streak(s, 1, -2, -5, "rifle")
	check_eq(s, 2, "someone else's kill: no change")
	s = HudWeaponBar.next_streak(s, 1, 1, -6, "mortar")
	check_eq(s, 2, "a kill by our mortar does not add (as the server's streaks)")
	s = HudWeaponBar.next_streak(s, 1, -2, 1, "rifle")
	check_eq(s, 0, "our death ends it")
