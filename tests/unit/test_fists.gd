extends TestCase
## The weapon put away (NetInput.HOLSTER, Loadout.holstered): no shots, the trigger punches in turn
## with each hand at most every PUNCH_TIME, the weapon takes its draw time to come back, and all of it
## travels to clients.

const DT := 1.0 / 60.0


func _in(buttons: int) -> NetInput:
	var f := NetInput.new()
	f.buttons = buttons
	return f


func _loadout() -> Loadout:
	return Loadout.new([load("res://data/weapons/rifle.tres"), load("res://data/weapons/pistol.tres")])


func test_put_away_the_trigger_punches_and_fires_nothing() -> void:
	var l := _loadout()
	var ammo := l.current().ammo
	var punches := 0
	var sides: Array[int] = []
	var shots := 0
	# One second of the trigger held down with the weapon put away.
	for i in 60:
		var out := l.step(_in(NetInput.HOLSTER | NetInput.FIRE), DT, 0.0, true, false, 4.6, 7)
		shots += (out["shots"] as Array).size()
		if out.get("punch", false):
			punches += 1
			sides.append(l.punch_side)
	check(l.holstered, "the weapon is put away")
	check_eq(shots, 0, "no shots with the fists")
	check_eq(l.current().ammo, ammo, "no round used")
	check(punches == 2 or punches == 3, "a punch every PUNCH_TIME (%d in a second)" % punches)
	check(sides.size() >= 2 and sides[0] != sides[1], "left and right in turn")
	check_eq(NetPlayer.punch_reach(0.0), 0.0, "a punch starts in the guard")
	check_eq(NetPlayer.punch_reach(0.35), 1.0, "and is out at full reach a third of the way through")
	check(NetPlayer.punch_reach(1.0) < 0.01, "and back by the end")


func test_drawn_again_the_weapon_comes_up_before_it_fires() -> void:
	var l := _loadout()
	l.step(_in(NetInput.HOLSTER), DT, 0.0, true, false, 4.6, 7)
	var out := l.step(_in(NetInput.FIRE), DT, 0.0, true, false, 4.6, 7)
	check(not l.holstered, "drawn again")
	check(l.equip_left > 0.0, "it takes its draw time")
	check_eq((out["shots"] as Array).size(), 0, "no shot the moment it is drawn")
	check(not out.has("punch"), "nor a punch")


func test_the_fists_travel_to_clients() -> void:
	var l := _loadout()
	l.step(_in(NetInput.HOLSTER | NetInput.FIRE), DT, 0.0, true, false, 4.6, 7)
	var copy := _loadout()
	copy.from_array(l.to_array())
	check(copy.holstered and copy.punch_left > 0.0 and copy.punch_side == l.punch_side, "own copy: put away, mid-punch, the same hand")
	check_eq(l.to_array().size(), Loadout.FIXED + 2, "the fixed fields then the two carried weapons")
