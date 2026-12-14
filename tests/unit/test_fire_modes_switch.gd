extends TestCase
## Fire modes from data (the team standard, Dec 14): a weapon has the modes its kind has
## (data/weapons/fire_modes.json), starts in the first, and the fire-mode button moves to the next
## once a press; single fires once a press, a burst its rounds even if let go, auto while held.

const TICK := 1.0 / 60.0


func _held(buttons: int) -> NetInput:
	var f := NetInput.new()
	f.buttons = buttons
	return f


## Ticks `n` of `buttons` held; the rounds fired.
func _run(w: WeaponSim, buttons: int, n: int) -> int:
	var fired := 0
	for i in n:
		fired += int(w.step(_held(buttons), TICK, 0.0, true, false, 6.0, i)["fired"])
	return fired


func _rifle() -> WeaponSim:
	var w := WeaponSim.new(load("res://data/weapons/rifle.tres"))
	w.reserve = 0
	return w


func test_modes_by_kind() -> void:
	var by := {}
	for d: WeaponData in WeaponCatalog.weapons():
		by[d.id] = d
	check_eq(Array((by["ar_01"] as WeaponData).modes()), ["auto", "burst", "single"], "a rifle: auto first, burst, single")
	check(by["ar_01"].automatic, "and it starts automatic")
	check_eq(Array((by["ar_06"] as WeaponData).modes()), ["burst", "single"], "a burst rifle starts in bursts")
	check(not by["ar_06"].automatic, "and is not automatic")
	for d: WeaponData in by.values():
		check(not d.modes().is_empty(), "%s has a mode" % d.id)
		if d.category == "sniper" or d.category == "shotgun":
			check_eq(Array(d.modes()), ["single"], "%s fires single only" % d.id)
		if d.category == "lmg":
			check_eq(Array(d.modes()), ["auto"], "%s fires auto only" % d.id)
	var plain := WeaponData.new()
	plain.automatic = false
	check_eq(Array(plain.modes()), ["single"], "no modes given: from automatic")


func test_the_switch_moves_once_a_press() -> void:
	var w := _rifle()
	check_eq(w.mode_name(), "auto", "starts in auto")
	var out := w.step(_held(NetInput.FIRE_MODE), TICK, 0.0, true, false, 6.0, 0)
	check_eq(out.get("mode", ""), "burst", "a press: burst, told")
	for i in 10:
		w.step(_held(NetInput.FIRE_MODE), TICK, 0.0, true, false, 6.0, i)
	check_eq(w.mode_name(), "burst", "held: still burst")
	w.step(_held(0), TICK, 0.0, true, false, 6.0, 0)
	w.step(_held(NetInput.FIRE_MODE), TICK, 0.0, true, false, 6.0, 0)
	check_eq(w.mode_name(), "single", "the next press: single")
	w.step(_held(0), TICK, 0.0, true, false, 6.0, 0)
	w.step(_held(NetInput.FIRE_MODE), TICK, 0.0, true, false, 6.0, 0)
	check_eq(w.mode_name(), "auto", "and round again to auto")
	var sniper := WeaponSim.new(load("res://data/weapons/dmr.tres"))
	sniper.data.fire_modes = PackedStringArray(["single"])
	sniper.step(_held(NetInput.FIRE_MODE), TICK, 0.0, true, false, 6.0, 0)
	check_eq(sniper.mode_name(), "single", "a weapon with one mode does not switch")


func test_auto_single_burst() -> void:
	var w := _rifle()
	# Two seconds held in auto: about its rate (750 a minute is 12.5 a second; the magazine is 30).
	check_eq(_run(w, NetInput.FIRE, 120), 25, "auto: 25 rounds in two seconds held")
	w = _rifle()
	w.mode = 2
	check_eq(_run(w, NetInput.FIRE, 120), 1, "single: one round for a held press")
	_run(w, 0, 5)
	check_eq(_run(w, NetInput.FIRE, 10), 1, "and one for the next press")
	w = _rifle()
	w.mode = 1
	check_eq(_run(w, NetInput.FIRE, 120), 3, "burst held: three rounds, then nothing")
	_run(w, 0, 20)
	# A tap shorter than the burst: the burst still lets out all three.
	var fired := _run(w, NetInput.FIRE, 1) + _run(w, 0, 30)
	check_eq(fired, 3, "a tap: the whole burst")
	check(w.data.burst_interval() < w.data.fire_interval(), "a burst comes faster than auto fire")


func test_bursts_stop_for_an_empty_magazine_and_a_reload() -> void:
	var w := _rifle()
	w.mode = 1
	w.ammo = 2
	check_eq(_run(w, NetInput.FIRE, 30), 2, "two rounds left: two")
	check_eq(w.burst_left, 0, "the burst is over")


func test_the_mode_travels_with_the_state() -> void:
	var w := _rifle()
	w.mode = 1
	w.mode_held = true
	w.burst_left = 2
	var copy := _rifle()
	copy.from_array(w.to_array())
	check(copy.mode == 1 and copy.mode_held and copy.burst_left == 2, "mode, switch and burst in the state the server sends")
	var old := _rifle()
	old.from_array(w.to_array().slice(0, 11))
	check_eq(old.mode, 0, "an older state without them: the first mode")
	check(NetInput.ALL_BUTTONS & NetInput.FIRE_MODE != 0, "the switch is sent with the input")
