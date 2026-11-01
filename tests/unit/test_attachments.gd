extends TestCase
## Weapon attachments (Attachments, WeaponSim.mods): an extended magazine holds a third more, a
## compensator and a grip take kick off, a muzzle replaces the other, and the bits ride the
## weapon's network array.


func test_extended_magazine() -> void:
	check_eq(Attachments.magazine(30, 0), 30, "a rifle without: 30")
	check_eq(Attachments.magazine(30, Attachments.EXTENDED), 40, "with an extended magazine: 40")
	check_eq(Attachments.magazine(15, Attachments.EXTENDED), 20, "a pistol's 15: 20")
	var w := WeaponSim.new(load("res://data/weapons/rifle.tres"))
	w.mods = Attachments.EXTENDED
	w.ammo = 0
	w.reserve = 90
	var r := NetInput.new()
	r.buttons = NetInput.RELOAD
	w.step(r, 1.0 / 60.0, 0.0, true, false, 3.8, 1)
	var idle := NetInput.new()
	for i in 600:
		w.step(idle, 1.0 / 60.0, 0.0, true, false, 3.8, 1)
	check_eq(w.ammo, 40, "reloaded with an extended magazine, it holds 40")


func test_kick() -> void:
	check_near(Attachments.kick_up(0), 1.0, "nothing fitted: all the kick", 0.0001)
	check_near(Attachments.kick_up(Attachments.COMPENSATOR | Attachments.GRIP), 0.75 * 0.85, "compensator and grip: both take their share up", 0.0001)
	check_near(Attachments.kick_side(Attachments.GRIP), 1.0, "a grip leaves the side kick", 0.0001)
	# The same burst with and without a compensator: less climb.
	var climb := func(mods: int) -> float:
		var w := WeaponSim.new(load("res://data/weapons/rifle.tres"))
		w.mods = mods
		var f := NetInput.new()
		f.buttons = NetInput.FIRE
		for i in 12:
			w.step(f, 1.0 / 60.0, 0.0, true, false, 3.8, 7)
		return w.recoil.x
	var plain: float = climb.call(0)
	var comp: float = climb.call(Attachments.COMPENSATOR)
	check(comp < plain * 0.8, "a burst climbs less with a compensator (%.2f against %.2f degrees)" % [comp, plain])


func test_fitting() -> void:
	var m := Attachments.fit(0, Attachments.SUPPRESSOR)
	m = Attachments.fit(m, Attachments.GRIP)
	m = Attachments.fit(m, Attachments.COMPENSATOR)
	check(m & Attachments.COMPENSATOR and not (m & Attachments.SUPPRESSOR) and m & Attachments.GRIP, "a compensator replaces the suppressor; the grip stays")
	var w := WeaponSim.new(load("res://data/weapons/rifle.tres"))
	w.mods = m
	var copy := WeaponSim.new(load("res://data/weapons/rifle.tres"))
	copy.from_array(w.to_array())
	check_eq(copy.mods, m, "the attachments ride the weapon's network array")
	var old := WeaponSim.new(load("res://data/weapons/rifle.tres"))
	old.from_array(w.to_array().slice(0, 10))
	check_eq(old.mods, 0, "an older array without them reads as none")
