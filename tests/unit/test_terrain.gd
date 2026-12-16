extends TestCase
## Ground surfaces and slopes (core/terrain.gd), the owner's "ground you can feel" (PROJECT_NOTES.md s4):
## road 1.00/1.00, mountain gravel 0.95/1.05, grass 0.95/1.00, rock 0.90/1.15, sand 0.86/1.25,
## shallow water 0.70/1.30; uphill -(grade x 1.8) to -65%, downhill to +12%. Engine-neutral, so these
## numbers are the same on the server and every client; this pins them against a silent drift.


func test_surface_multipliers_match_the_rules() -> void:
	var cfg := BalanceConfig.new()
	var want := {
		"road": [1.0, 1.0], "gravel": [0.95, 1.05], "grass": [0.95, 1.0],
		"rock": [0.9, 1.15], "sand": [0.86, 1.25], "water": [0.7, 1.3],
	}
	for surface: String in want:
		var s := Terrain.spec(surface, cfg)
		check_near(float(s["speed"]), want[surface][0], "%s speed is %.2f" % [surface, want[surface][0]])
		check_near(float(s["stamina"]), want[surface][1], "%s stamina/effort is %.2f" % [surface, want[surface][1]])


func test_unknown_surface_falls_back_to_sand() -> void:
	var cfg := BalanceConfig.new()
	var s := Terrain.spec("lava", cfg)
	check_near(float(s["speed"]), 0.86, "an unknown surface is treated as sand (speed)")
	check_near(float(s["stamina"]), 1.25, "an unknown surface is treated as sand (effort)")


func test_grade_is_the_rise_over_run_along_the_move() -> void:
	var cfg := BalanceConfig.new()
	# A 45-degree slope that rises towards +X: its floor normal leans back towards -X.
	var up_x := Vector3(-1.0, 1.0, 0.0).normalized()
	check_near(Terrain.grade(Vector3(1, 0, 0), up_x), 1.0, "walking up the slope is +1 grade")
	check_near(Terrain.grade(Vector3(-1, 0, 0), up_x), -1.0, "walking down it is -1 grade")
	check_near(Terrain.grade(Vector3(0, 0, 1), up_x), 0.0, "walking across it is level")
	check_near(Terrain.grade(Vector3(1, 0, 0), Vector3.UP), 0.0, "flat ground is never a slope")
	check_near(Terrain.grade(Vector3.ZERO, up_x), 0.0, "standing still has no grade")


func test_slope_and_surface_change_speed_and_effort() -> void:
	var cfg := BalanceConfig.new()
	# Flat ground: the surface alone.
	check_near(Terrain.speed_factor("road", 0.0, cfg), 1.0, "road on the flat is full speed")
	check_near(Terrain.effort("road", 0.0, cfg), 1.0, "road on the flat is no extra effort")
	check_near(Terrain.speed_factor("sand", 0.0, cfg), 0.86, "sand on the flat is 0.86 speed")
	check_near(Terrain.effort("sand", 0.0, cfg), 1.25, "sand on the flat is 1.25 effort")
	# Uphill: -(grade x 1.8), capped at -65%; and extra effort, capped at +1.2.
	check_near(Terrain.speed_factor("road", 0.2, cfg), 1.0 - 0.2 * 1.8, "a gentle climb slows by grade x 1.8")
	check_near(Terrain.speed_factor("road", 1.0, cfg), 0.35, "a steep climb is capped at -65% speed")
	check_near(Terrain.effort("road", 1.0, cfg), 2.2, "a steep climb is capped at +1.2 effort")
	# Downhill: a little faster, capped at +12%.
	check_near(Terrain.speed_factor("road", -0.1, cfg), 1.0 + 0.1 * 0.5, "a gentle descent speeds up")
	check_near(Terrain.speed_factor("road", -1.0, cfg), 1.12, "a steep descent is capped at +12% speed")
