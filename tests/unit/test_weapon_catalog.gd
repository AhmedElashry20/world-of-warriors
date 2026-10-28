extends TestCase
## The owner's list of 100 weapons and what the game makes of it.


func test_the_list() -> void:
	var all := WeaponCatalog.entries()
	check_eq(all.size(), 100, "100 weapons in the list")
	var ids := {}
	var cats := {}
	for e: Dictionary in all:
		ids[e["id"]] = true
		cats[e["category"]] = int(cats.get(e["category"], 0)) + 1
		check(String(e["ar"]) != "" and String(e["en"]) != "", "%s named in both languages" % e["id"])
	check_eq(ids.size(), 100, "every code is its own")
	check_eq(cats, {"assault_rifle": 18, "smg": 14, "sniper": 10, "dmr": 8, "shotgun": 10, "lmg": 8, "pistol": 12, "launcher": 4, "melee": 8, "throwable": 8},
		"the categories as in the list's summary")


func test_damage_a_second_as_listed() -> void:
	# The list works it out: damage x rounds a minute / 60.
	for e: Dictionary in WeaponCatalog.entries():
		if float(e["rpm"]) > 0.0 and float(e["damage"]) > 0.0 and e["category"] in ["assault_rifle", "smg", "lmg"]:
			check(absf(float(e["damage"]) * float(e["rpm"]) / 60.0 - float(e["dps"])) <= 1.0, "%s: %s a second" % [e["id"], e["dps"]])


func test_playable_weapons() -> void:
	var guns := WeaponCatalog.weapons()
	check(guns.size() >= 60, "most firearms are in the game (%d)" % guns.size())
	var falcon: WeaponData = guns.filter(func(w: WeaponData) -> bool: return w.id == "ar_01")[0]
	check(falcon.damage == 27.0 and falcon.magazine == 30 and falcon.rounds_per_minute == 741.0 and falcon.max_range == 495.0,
		"Falcon: 27 damage, 30 rounds, 741 a minute, 495 m")
	check(falcon.model == "AK47" and falcon.name_key == "weapon.ar_01" and falcon.automatic, "drawn as the AK, named, automatic")
	for w in guns:
		check(w.model in WeaponCatalog.MODELS and w.magazine > 0 and w.reload_time > 0.0, "%s usable" % w.id)
		check(tr(w.name_key) != w.name_key, "%s has its name" % w.id)
	# The template is not changed by making a weapon from it.
	check_eq((load("res://data/weapons/rifle.tres") as WeaponData).damage, 25.0, "the rifle's own numbers stay")
