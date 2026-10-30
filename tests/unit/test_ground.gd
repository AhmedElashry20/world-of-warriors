extends TestCase
## The ground underfoot (CLAUDE.md's surfaces): sand is slower than road; a city's streets are road
## though its ground collider is tagged sand (RoadGrid).


func test_road_grid() -> void:
	# One street 8 m wide from (0, 0) to (40, 0), and a bend up to (40, 30).
	var g := RoadGrid.from_streets([{"pts": [[0.0, 0.0], [40.0, 0.0], [40.0, 30.0]], "width": 8.0}])
	check(g.is_road(20.0, 0.0) and g.is_road(20.0, 3.0), "on the street, and 3 m from its middle")
	check(not g.is_road(20.0, 6.0), "6 m from the middle of an 8 m street is off it")
	check(g.is_road(40.0, 15.0), "round the bend")
	check(not g.is_road(20.0, 20.0) and not g.is_road(-50.0, 0.0), "the blocks between, and far off the map")
	check(not RoadGrid.from_streets([]).is_road(0.0, 0.0), "no streets: nowhere")


func test_sand_is_slower() -> void:
	var cfg: BalanceConfig = load("res://data/balance.tres")
	check_near(FpsMovement.surface_speed(cfg, "sand"), 0.86, "sand: 0.86 of the speed", 0.001)
	check_near(FpsMovement.surface_speed(cfg, "road"), 1.0, "road: all of it", 0.001)
	check_near(FpsMovement.surface_speed(cfg, "lava"), 1.0, "a ground it does not know: all of it", 0.001)
	var run := NetInput.new()
	run.move = Vector2(0, -1)
	var v_road := Vector3.ZERO
	var v_sand := Vector3.ZERO
	for i in 120:
		v_road = FpsMovement.step_velocity(v_road, run, true, 1.0 / 60.0, cfg, 9.8, 1.0, 1.0)
		v_sand = FpsMovement.step_velocity(v_sand, run, true, 1.0 / 60.0, cfg, 9.8, 1.0, 0.86)
	check_near(v_road.length(), cfg.run_speed, "running on road: %.2f m/s" % v_road.length(), 0.05)
	check_near(v_sand.length(), cfg.run_speed * 0.86, "on sand: %.2f m/s" % v_sand.length(), 0.05)
