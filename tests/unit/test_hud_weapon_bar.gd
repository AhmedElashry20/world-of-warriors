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


## The hurt arcs: a shooter in front is up on the screen, to the right is right, behind is down,
## to the left is left, turning with the view.
func test_hurt_angle() -> void:
	var cam := Transform3D(Basis.IDENTITY, Vector3(0, 1.6, 0))
	check(absf(RangeHud.hurt_angle(cam, Vector3(0, 1.6, -10))) < 0.01, "in front: up")
	check(absf(RangeHud.hurt_angle(cam, Vector3(10, 1.6, 0)) - PI * 0.5) < 0.01, "to the right: right")
	check(absf(absf(RangeHud.hurt_angle(cam, Vector3(0, 1.6, 10))) - PI) < 0.01, "behind: down")
	check(absf(RangeHud.hurt_angle(cam, Vector3(-10, 1.6, 0)) + PI * 0.5) < 0.01, "to the left: left")
	var turned := Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(0, 1.6, 0))
	check(absf(RangeHud.hurt_angle(turned, Vector3(10, 1.6, 0))) < 0.01, "turned right to face it: up")


## Hits from two places make two marks; another from the same place renews its own; four at most.
func test_hurt_marks() -> void:
	var r: Node = load("res://scenes/range/range.gd").new()
	r._note_hurt(Vector3(10, 0, 0))
	r._note_hurt(Vector3(-10, 0, 0))
	r._note_hurt(Vector3(10.5, 0, 1))
	check(r.hurt_marks.size() == 2 and (r.hurt_marks[-1][0] as Vector3).is_equal_approx(Vector3(10.5, 0, 1)), "two shooters, two marks; the same place renewed (%d)" % r.hurt_marks.size())
	for i in 5:
		r._note_hurt(Vector3(0, 0, 10.0 * (i + 2)))
	check_eq(r.hurt_marks.size(), 4, "four at most")
	r.free()


func test_gear_pictures() -> void:
	var bar := HudWeaponBar.new()
	for kind in ["helmet", "vest"]:
		for level in [1, 2, 3]:
			check(bar.gear_icon(kind, level) != null, "%s level %d has its own picture" % [kind, level])
	check(bar.gear_icon("helmet", 1) != bar.gear_icon("helmet", 3), "each level its own picture")
	check(HudWeaponBar.gear_color(0.9) != HudWeaponBar.gear_color(0.4), "a worn piece turns amber")
	check(HudWeaponBar.gear_color(0.2) == Color("ee4b3c"), "nearly gone: red")
	bar.free()
