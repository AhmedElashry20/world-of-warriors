extends TestCase
## The ground underfoot (PROJECT_NOTES.md's surfaces): sand is slower than road; a city's streets are road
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


func test_slope() -> void:
	var cfg: BalanceConfig = load("res://data/balance.tres")
	# Ground rising 1 in 10 towards -Z (its normal leans back, to +Z).
	var n := Vector3(0, 1, 0.1).normalized()
	var up := FpsMovement.slope_speed(cfg, n, Vector3(0, 0, -1))
	var down := FpsMovement.slope_speed(cfg, n, Vector3(0, 0, 1))
	var across := FpsMovement.slope_speed(cfg, n, Vector3(1, 0, 0))
	check_near(up, 1.0 - 0.1 * cfg.uphill_speed_penalty, "1 in 10 uphill: %.2f of the speed" % up, 0.005)
	check_near(down, 1.0 + 0.1 * cfg.downhill_speed_per_grade, "downhill: %.2f" % down, 0.005)
	check_near(across, 1.0, "across the slope: all of it", 0.005)
	var steep := Vector3(0, 1, 0.7).normalized()
	check_near(FpsMovement.slope_speed(cfg, steep, Vector3(0, 0, -1)), 1.0 - cfg.max_uphill_penalty, "steep uphill: at most %.0f%% off" % (cfg.max_uphill_penalty * 100.0), 0.005)
	check_near(FpsMovement.slope_speed(cfg, steep, Vector3(0, 0, 1)), 1.0 + cfg.downhill_speed_bonus, "steep downhill: at most +%.0f%%" % (cfg.downhill_speed_bonus * 100.0), 0.005)
	check_near(FpsMovement.slope_speed(cfg, Vector3.UP, Vector3(0, 0, -1)), 1.0, "flat: all of it", 0.0001)
	check_near(FpsMovement.slope_speed(cfg, n, Vector3.ZERO), 1.0, "standing: nothing", 0.0001)


func test_healing_walks() -> void:
	var cfg: BalanceConfig = load("res://data/balance.tres")
	check_near(NetPlayer.heal_slow(cfg, false), 1.0, "not healing: full pace", 0.001)
	check_near(NetPlayer.heal_slow(cfg, true) * cfg.run_speed, cfg.walk_speed, "healing: a walk at most (%.2f m/s)" % (NetPlayer.heal_slow(cfg, true) * cfg.run_speed), 0.001)
	var slow := 1.05 / cfg.run_speed
	check_near(NetPlayer.heal_slow(cfg, true, slow), 1.0, "a slow walk keeps its pace while healing", 0.001)
	check_near(NetPlayer.heal_slow(cfg, true, 0.8) * 0.8 * cfg.run_speed, cfg.walk_speed, "a jog down to a walk", 0.001)


## The drop's speed is steered (PUBG's): falling free, the stick forward dives as looking down
## does; under the parachute, forward comes down faster and back slower.
func test_drop_speed_control() -> void:
	check(NetPlayer.CHUTE_FALL_FAST > NetPlayer.CHUTE_FALL and NetPlayer.CHUTE_FALL_SLOW < NetPlayer.CHUTE_FALL, "the parachute: forward faster (%.1f), back slower (%.1f) than %.1f m/s" % [NetPlayer.CHUTE_FALL_FAST, NetPlayer.CHUTE_FALL_SLOW, NetPlayer.CHUTE_FALL])
