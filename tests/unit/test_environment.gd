extends TestCase


func test_wind_is_deterministic_and_bounded() -> void:
	var c := cfg()
	var a := Wind.new()
	var b := Wind.new()
	for t in [0.0, 3.3, 47.0, 600.0]:
		a.time = t
		b.time = t
		check_eq(a.vector(c), b.vector(c), "same time gives same wind")
		var s := a.speed(c)
		check(s >= c.wind_base_speed - 0.001 and s <= c.wind_base_speed + c.wind_gust_speed + 0.001, "speed within base..base+gust")


func test_headwind_slows_and_tires() -> void:
	var c := cfg()
	var north := Vector3(0, 0, -1)
	var head := Vector2(0, 10)    # blowing south, into a north-moving walker
	var tail := Vector2(0, -10)
	check(Wind.move_factor(north, head, c) < 1.0, "headwind slows")
	check(Wind.move_factor(north, tail, c) > 1.0, "tailwind helps a little")
	check(Wind.move_factor(north, tail, c) - 1.0 < 1.0 - Wind.move_factor(north, head, c), "help is smaller than hindrance")
	check(Wind.effort(north, head, c) > 1.0, "headwind costs effort")
	check_near(Wind.effort(north, tail, c), 1.0, "tailwind costs nothing")
	check_near(Wind.move_factor(north, Vector2(10, 0), c), 1.0, "pure crosswind neither helps nor hinders")
	check(Wind.move_factor(north, Vector2(0, 1000), c) >= 0.55, "headwind penalty capped")


func test_fixed_wind_override() -> void:
	var c := cfg()
	var w := Wind.new()
	w.set_fixed(Vector2(3, 4))
	check_near(w.speed(c), 5.0, "fixed speed")
	w.time = 0.0
	w.release()
	check_eq(w.vector(c), Wind.new().vector(c), "release returns to the natural wind")


func test_surfaces() -> void:
	var c := cfg()
	var road := Terrain.speed_factor(Terrain.ROAD, 0.0, c)
	var sand := Terrain.speed_factor(Terrain.SAND, 0.0, c)
	var rock := Terrain.speed_factor(Terrain.ROCK, 0.0, c)
	check(sand < rock and rock < road, "sand slower than rock slower than road")
	check(Terrain.effort(Terrain.SAND, 0.0, c) > Terrain.effort(Terrain.ROAD, 0.0, c), "sand more tiring than road")
	check_near(Terrain.speed_factor("lava", 0.0, c), sand, "unknown surface falls back to sand")


func test_slopes() -> void:
	var c := cfg()
	var up_normal := Vector3(0, 1, 1).normalized()   # ground rising toward -Z
	var north := Vector3(0, 0, -1)
	check_near(Terrain.grade(north, up_normal), 1.0, "45 degree climb is grade 1")
	check_near(Terrain.grade(-north, up_normal), -1.0, "descending is negative")
	check_near(Terrain.grade(Vector3(1, 0, 0), up_normal), 0.0, "traversing is flat")
	check(Terrain.speed_factor(Terrain.ROAD, 0.3, c) < Terrain.speed_factor(Terrain.ROAD, 0.0, c), "uphill slower")
	check(Terrain.speed_factor(Terrain.ROAD, -0.3, c) > Terrain.speed_factor(Terrain.ROAD, 0.0, c), "downhill a little faster")
	check(Terrain.effort(Terrain.ROAD, 0.3, c) > Terrain.effort(Terrain.ROAD, -0.3, c), "climbing costs more than descending")
	check(Terrain.speed_factor(Terrain.ROAD, 50.0, c) >= 1.0 - c.max_uphill_penalty - 0.0001, "uphill penalty capped")


func test_strain_builds_fatigue() -> void:
	var c := cfg()
	var ch := make_character(c)
	var v := Vitals.new()
	v.strain(ch, 1.0, 10.0, c)
	check_near(ch.fatigue, 0.0, "easy going adds no fatigue")
	v.strain(ch, 1.6, 10.0, c)
	check(ch.fatigue > 0.0, "hard going adds fatigue")
	var tough := make_character(c)
	tough.attributes["endurance"] = 65.0
	v.strain(tough, 1.6, 10.0, c)
	check(tough.fatigue < ch.fatigue, "endurance reduces strain fatigue")
