extends TestCase
## Recoil patterns from data (data/weapons/recoil_patterns.json): each kind, and each model inside a
## kind, kicks in its own pattern, the same every burst, set without touching the scripts.


func _by_id() -> Dictionary:
	var by := {}
	for d: WeaponData in WeaponCatalog.weapons():
		by[d.id] = d
	return by


## The side the aim ends up after `n` shots held, from the pattern alone (no randomness).
func _drift(d: WeaponData, n: int) -> Array:
	var out := []
	var at := 0.0
	for b in range(1, n + 1):
		at += WeaponSim.pattern_side(d, b) * d.recoil_side
		out.append(at)
	return out


func test_patterns_come_from_the_file() -> void:
	var by := _by_id()
	var ak: WeaponData = by["ar_01"]
	var m4: WeaponData = by["ar_02"]
	var smg: WeaponData = by["smg_01"]
	check_eq(ak.pattern_straight, 2, "the AK-pattern rifle swings aside after 2 straight shots")
	check_eq(m4.pattern_straight, 4, "the M4-pattern one after 4")
	check_near(ak.pattern_climb, 1.1, "and the AK climbs harder")
	check_near(smg.pattern_pace, 0.55, "an SMG swings fast")
	for b in range(1, ak.pattern_straight + 1):
		check_eq(WeaponSim.pattern_side(ak, b), 0.0, "shot %d straight up" % b)
	check(WeaponSim.pattern_side(ak, 3) != 0.0, "the third swings")
	check(WeaponSim.pattern_side(m4, 3) == 0.0, "the M4's third is still straight")
	check(absf(WeaponSim.pattern_side(ak, 6)) <= 1.15 + 0.0001, "no wider than its width")


func test_same_every_burst_and_differs_by_model() -> void:
	var by := _by_id()
	check_eq(_drift(by["ar_01"], 20), _drift(by["ar_01"], 20), "the same pattern each time")
	var a: Array = _drift(by["ar_01"], 20)
	var b: Array = _drift(by["ar_02"], 20)
	var differs := false
	for i in 20:
		differs = differs or absf(float(a[i]) - float(b[i])) > 0.05
	check(differs, "two models kick differently")


func test_climb_after_the_straight_shots() -> void:
	var d := WeaponData.new()
	d.id = "x"
	d.pattern_straight = 2
	d.pattern_climb = 1.5
	d.pattern_jitter = 0.0
	d.automatic = true
	d.rounds_per_minute = 600.0
	d.magazine = 30
	var w := WeaponSim.new(d)
	var f := NetInput.new()
	f.buttons = NetInput.FIRE
	var ups := []
	var last := 0.0
	for i in 40:
		var out := w.step(f, 1.0 / 60.0, 0.0, true, false, 6.0, i)
		if int(out["fired"]) > 0:
			ups.append(w.recoil.x - last)
			last = w.recoil.x
	check(ups.size() >= 3, "three shots fired")
	check_near(float(ups[2]) / float(ups[1]), 1.5, "the third climbs 1.5 times the second", 0.01)


func test_unset_falls_back_to_the_id() -> void:
	var d := WeaponData.new()
	d.id = "rifle"
	check_eq(WeaponSim.straight_of(d), WeaponSim.PATTERN_STRAIGHT, "straight shots: the default")
	check_near(WeaponSim.jitter_of(d), WeaponSim.PATTERN_JITTER, "jitter: the default")
	d.pattern_side = -1
	check(WeaponSim.pattern_side(d, WeaponSim.PATTERN_STRAIGHT + 1) < 0.0, "a side set in data: it swings left first")
	d.pattern_side = 1
	check(WeaponSim.pattern_side(d, WeaponSim.PATTERN_STRAIGHT + 1) > 0.0, "and right")
