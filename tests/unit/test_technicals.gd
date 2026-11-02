extends TestCase
## Technicals (the owner, Nov 2): a pickup with a gun in its bed; the gunner holds the mounted gun
## (Loadout.mounted) instead of their own, and it fires; the rocket one's gun is the rockets.


func test_vehicle_kinds() -> void:
	var car := Vehicle.new()
	check(not car.is_technical() and car.gunner_seat() == -1 and car.seat_spots().size() == 4, "a car: no gun, four seats")
	var tech := Vehicle.new()
	tech.kind = Vehicle.Kind.TECHNICAL_MG
	check(tech.is_technical() and tech.gunner_seat() == 2 and tech.seat_spots().size() == 4, "a technical: the gunner in the third seat of four")
	check(tech.half_length() > car.half_length() and tech.height() > car.height(), "a pickup is longer and taller than the sedan")
	check((tech.seat_spots()[2] as Vector3).z > 1.0 and (tech.seat_spots()[2] as Vector3).y > 0.8, "the gunner stands in the bed, behind the cab")
	car.free()
	tech.free()


func test_mounted_gun() -> void:
	var l := Loadout.new([load("res://data/weapons/rifle.tres"), load("res://data/weapons/pistol.tres")])
	var mg := WeaponSim.new(load("res://data/vehicles/dshk.tres"))
	l.mounted = mg
	check_eq(l.current().data.id, "dshk", "at the gun, it is in the hands")
	var f := NetInput.new()
	f.buttons = NetInput.FIRE
	var shots := 0
	for i in 60:
		var out := l.step(f, 1.0 / 60.0, 0.0, true, false, 3.8, i)
		shots += (out.get("shots", []) as Array).size()
	check(shots >= 9 and shots <= 11, "it fires at its own rate: %d shots in a second (600 a minute)" % shots)
	check_eq(l.weapons[0].ammo, 30, "the player's own rifle is not touched")
	l.mounted = null
	check_eq(l.current().data.id, "rifle", "off the gun, their own is back")


func test_rockets_data() -> void:
	var r: WeaponData = load("res://data/vehicles/rockets.tres")
	check(r.id == "rockets" and r.magazine == 9 and r.rounds_per_minute <= 120.0, "the rocket pod: nine tubes, a rocket every %.1f s" % (60.0 / r.rounds_per_minute))
