extends TestCase
## The houses that take a wounded player in (Havens): which, for how long, and by which door he goes on.


static func _two() -> Havens:
	var h := Havens.new()
	h.add(Vector2(0, 0), Vector2(0, -1), Vector2(0, 12), Vector2(0, 1))
	h.add(Vector2(60, 0), Vector2(1, 0), Vector2(50, 5), Vector2(0, 1))
	return h


func test_who_may_knock() -> void:
	check(Havens.is_hurt(60.0, false) and not Havens.is_hurt(61.0, false), "at 60 health and under")
	check(Havens.is_hurt(100.0, true), "or down")
	var h := _two()
	check_eq(h.near(Vector3(0, 0, -1)), 0, "at the front door")
	check_eq(h.near(Vector3(0, 0, 13)), -1, "not at the other")
	check_eq(h.near(Vector3(0, 0, -5)), -1, "nor from 5 m")
	check_eq(h.near(Vector3(0, 6, -1)), -1, "nor from the roof")
	check_eq(h.nearest(Vector3(40, 0, 0), 80.0), 1, "the nearer of two")
	h.used[1] = 1
	check_eq(h.nearest(Vector3(40, 0, 0), 80.0), 0, "of those still open")


func test_a_knock_is_answered_and_the_house_is_closed() -> void:
	var h := _two()
	h.knock(7, 0)
	check(h.tick(Havens.KNOCK - 0.1).is_empty(), "not at once")
	check_eq(h.tick(0.2), [[7, 0]], "then the door is opened")
	h.take_in(7, 0)
	check_eq(h.near(Vector3(0, 0, -1)), -1, "one guest a match")
	check(not h.may_knock(7) and h.may_knock(8), "he rests before another, others need not")
	h.tick(Havens.REST + Havens.STAY + 0.1)
	check(h.may_knock(7), "for a time")
	h.knock(8, 1)
	h.give_up(8)
	check(h.tick(5.0).is_empty(), "a knock given up is not answered")
	h.restore()
	check(h.is_whole() and h.near(Vector3(0, 0, -1)) == 0, "a new match: open again")


func test_the_stay_heals() -> void:
	var hp := 12.0
	for i in int(Havens.STAY * 30.0):
		hp = Havens.mend(hp, 1.0 / 30.0)
	check(absf(hp - Havens.HEALED) < 0.01, "healed by the end of it")
	check_eq(Havens.mend(95.0, 1.0), 95.0, "never less than he came with")


func test_the_door_he_faces() -> void:
	var h := _two()
	check_eq(h.door_faced(0, 0.0), 0, "facing north: the north door")
	check_eq(h.door_faced(0, PI), 1, "south: the other")
	check_eq(h.door_faced(1, -PI * 0.5), 0, "east: the second house's front")
	check_eq(h.door_faced(1, PI), 1, "south: its other")
	check_eq(HavenRoom.side_of(Vector2(0, -1), Vector2(0, 1)), 1, "a room with its doors opposite")
	check_eq(HavenRoom.side_of(Vector2(0, -1), Vector2(1, 0)), 2, "or the other to the right")
	check_eq(HavenRoom.side_of(Vector2(1, 0), Vector2(0, -1)), 3, "or to the left")


func test_a_city_has_some_and_apart() -> void:
	var only := OS.get_environment("WOW_CITIES").split(",", false)
	for city: String in (only if not only.is_empty() else PackedStringArray(["dubai", "riyadh"])):
		var map := CityMap.new()
		map.build(city, true)
		var h: Havens = map.havens
		# (Jeddah's sea front has none: towers, each house's walls by an open doorway or off the streets.)
		check((h.houses.size() >= 3 or city == "jeddah_hamra") and h.houses.size() <= Havens.MOST, "%s has %d" % [city, h.houses.size()])
		var least := INF
		var bad := 0
		for i in h.houses.size():
			for d in 2:
				if map._in_building(h.step_of(i, d)) or map._in_water(h.step_of(i, d)):
					bad += 1
			for j in i:
				least = minf(least, (h.houses[i][0][0] as Vector2).distance_to(h.houses[j][0][0]))
		print("    %s: %d houses, %.0f m apart at the least" % [city, h.houses.size(), least])
		check(least >= Havens.APART, "%s: apart (%.0f m)" % [city, least])
		check_eq(bad, 0, "%s: every door on open ground" % city)
		if city == "dubai":
			var seen := CityMap.new()
			seen.build(city, false)
			check(seen.havens.houses == h.houses, "the same houses on a client")
			# (Its facades are still being made on other threads.)
			if seen._facade_task >= 0:
				WorkerThreadPool.wait_for_group_task_completion(seen._facade_task)
				seen._facade_task = -1
			seen.free()
		map.free()
