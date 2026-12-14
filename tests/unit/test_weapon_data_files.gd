extends TestCase
## Weapon numbers changed in data files, with no script edit (the team standard, Dec 14): what each
## attachment does (its own Resource file in data/weapons/attachments/) and how much of a vest each kind of weapon's
## round goes through (data/weapons/armour_piercing.json), the server applying it.

const RANGE := preload("res://scenes/range/range.gd")


func test_attachments_read_from_their_files() -> void:
	for id: String in Attachments.IDS.values():
		check(ResourceLoader.exists(Attachments.DIR + id + ".tres"), "%s's file is there" % id)
	check_near(Attachments.suppressed_reach(), 0.4, "a suppressed shot heard at 0.4 of the distance")
	check_near(Attachments.compensator_kick(), 0.75, "a compensator leaves 0.75 of the kick")
	check_near(Attachments.grip_kick(), 0.85, "a grip leaves 0.85 of the upward kick")
	check_eq(Attachments.magazine(30, Attachments.EXTENDED), 40, "an extended 30-round magazine holds 40")
	check_eq(Attachments.magazine(15, Attachments.EXTENDED), 20, "15 holds 20")
	check_eq(Attachments.magazine(5, Attachments.EXTENDED), 7, "5 holds 7 (a third, rounded up)")
	check_eq(Attachments.magazine(30, 0), 30, "without it, as it was")
	check_near(Attachments.kick_up(Attachments.COMPENSATOR | Attachments.GRIP), 0.75 * 0.85, "both on the upward kick")
	check_near(Attachments.number("suppressor", "no_such_number", 0.5), 0.5, "a number the file leaves out: the default")
	check_near(Attachments.number("no_such_attachment", "heard_share", 0.25), 0.25, "an attachment it leaves out: the default")


func test_the_export_carries_the_file_numbers() -> void:
	var t := Attachments.table()
	check_near(float(t["suppressor"]["heard_share"]), Attachments.suppressed_reach(), "suppressor")
	check_near(float(t["vertical_grip"]["kick_up"]), Attachments.grip_kick(), "grip")


func test_armour_piercing_by_kind() -> void:
	var by := WeaponCatalog.piercing()
	for cat in ["pistol", "smg", "shotgun", "assault_rifle", "lmg", "dmr", "sniper"]:
		check(by.has(cat), "the file names %s" % cat)
	check(float(by["sniper"]) > float(by["assault_rifle"]) and float(by["assault_rifle"]) > float(by["pistol"]), "a sniper's round goes through more than a rifle's, a rifle's more than a pistol's")
	var seen := {}
	for w: WeaponData in WeaponCatalog.weapons():
		seen[w.category] = w.armor_piercing
		check_near(w.armor_piercing, float(by.get(w.category, 0.0)), "%s carries its kind's piercing" % w.id)
	check(seen.size() >= 5, "the catalog's weapons cover the kinds (%d)" % seen.size())
	check_near((load("res://data/weapons/rifle.tres") as WeaponData).armor_piercing, 0.1, "the built-in rifle")
	check_near((load("res://data/weapons/pistol.tres") as WeaponData).armor_piercing, 0.0, "the built-in pistol")


func test_what_a_vest_takes_off() -> void:
	check_near(RANGE.armour_share(0.35, 0.0), 0.35, "no piercing: the vest's whole share")
	check_near(RANGE.armour_share(0.35, 0.4), 0.21, "a sniper's round: 0.6 of it")
	check_near(RANGE.armour_share(0.35, 1.0), 0.0, "all the way through: nothing")
	check_near(RANGE.armour_share(0.35, 3.0), 0.0, "never below nothing")


## The server's damage: the same hit on a level-2 vest from a pistol and from a sniper rifle.
func test_the_server_lets_a_sniper_round_through_more() -> void:
	var r: Node = RANGE.new()
	r.cfg = load("res://data/balance.tres")
	var shot := func(piercing: float) -> float:
		var v := NetPlayer.new()
		v.peer_id = 7
		v.hp = 100.0
		v.armor = 100.0
		v.armor_level = 2
		var a := NetPlayer.new()
		a.peer_id = 3
		r._damage(3, a, v, 50.0, false, "test", false, false, piercing)
		var lost := 100.0 - v.hp
		v.free()
		a.free()
		return lost
	check_near(shot.call(0.0), 50.0 * (1.0 - 0.35), "a pistol's 50: the vest takes 35% (32.5)", 0.01)
	check_near(shot.call(0.4), 50.0 * (1.0 - 0.21), "a sniper's 50: the vest takes 21% (39.5)", 0.01)
	r.free()


func test_reload_sounds_by_kind() -> void:
	var seen := {}
	for d: WeaponData in WeaponCatalog.weapons():
		seen[d.category] = d.reload_pitch
	check(seen.get("pistol", 1.0) > 1.0, "a pistol's small magazine sounds higher (%.2f)" % seen.get("pistol", 1.0))
	check(seen.get("lmg", 1.0) < 1.0, "a machine gun's box lower (%.2f)" % seen.get("lmg", 1.0))
	check_near(float(seen.get("assault_rifle", 0.0)), 1.0, "a rifle's as recorded")
	check(float(WeaponCatalog.handling_sounds().get("remote_reload_reach", 0.0)) > 10.0, "another's reload is heard from more than 10 m")
