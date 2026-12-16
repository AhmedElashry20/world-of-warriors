extends TestCase
## The ground's share of the effort in the online body (FpsMovement.surface_stamina, slope_effort):
## PROJECT_NOTES.md section 4's stamina multipliers and the climb's extra effort, the same numbers as the
## offline player's Terrain.effort.


func test_surface_stamina_shares() -> void:
	var cfg := BalanceConfig.new()
	var want := {"road": 1.0, "gravel": 1.05, "grass": 1.0, "rock": 1.15, "sand": 1.25, "water": 1.3}
	for surface: String in want:
		check_near(FpsMovement.surface_stamina(cfg, surface), want[surface], "%s costs x%.2f stamina" % [surface, want[surface]])
	check_near(FpsMovement.surface_stamina(cfg, "lava"), 1.0, "ground it does not know costs a road's")


func test_climb_effort() -> void:
	var cfg := BalanceConfig.new()
	var up := Vector3(0, 1, 0.3).normalized()  # rises towards -Z: grade 0.3 walking -Z
	check_near(FpsMovement.slope_effort(cfg, up, Vector3(0, 0, -1)), 1.0 + 0.3 * cfg.uphill_stamina, "a 0.3 grade climb: x1.60")
	check_near(FpsMovement.slope_effort(cfg, up, Vector3(0, 0, 1)), 1.0, "downhill costs no more")
	check_near(FpsMovement.slope_effort(cfg, up, Vector3(1, 0, 0)), 1.0, "across it is level")
	check_near(FpsMovement.slope_effort(cfg, Vector3.UP, Vector3(0, 0, -1)), 1.0, "flat ground")
	var steep := Vector3(0, 1, 2.0).normalized()
	check_near(FpsMovement.slope_effort(cfg, steep, Vector3(0, 0, -1)), 1.0 + cfg.max_uphill_effort, "a steep climb is capped at +120%")


func test_wind_share_of_speed_and_effort() -> void:
	var cfg := BalanceConfig.new()
	var gale := Vector2(0, -cfg.wind_max_speed)  # blowing towards -Z at the top speed
	var into := FpsMovement.wind_share(cfg, gale, Vector3(0, 0, 1))
	check_near(float(into[0]), 1.0 - cfg.wind_headwind_max_penalty, "walking into a full gale: -32% speed (0.68)")
	check_near(float(into[1]), 1.0 + cfg.wind_max_effort, "and 1.6 x the effort")
	var with := FpsMovement.wind_share(cfg, gale, Vector3(0, 0, -1))
	check_near(float(with[0]), 1.0 + cfg.wind_tailwind_max_bonus, "with it: +6% (1.06)")
	check_near(float(with[1]), 1.0, "no extra effort")
	var across := FpsMovement.wind_share(cfg, gale, Vector3(1, 0, 0))
	check_near(float(across[0]), 1.0, "across it: neither")
	var calm := FpsMovement.wind_share(cfg, Vector2(0, -cfg.wind_min_speed), Vector3(0, 0, 1))
	check_near(float(calm[0]), 1.0, "a breeze at the least speed does nothing")
	var still := FpsMovement.wind_share(cfg, Vector2.ZERO, Vector3(0, 0, 1))
	check_near(float(still[0]), 1.0, "no wind: 1")
	var mid := FpsMovement.wind_share(cfg, Vector2(0, -10.0), Vector3(0, 0, 1))
	check(float(mid[0]) < 1.0 and float(mid[0]) > 0.68, "a 10 m/s wind: %.3f of the speed" % float(mid[0]))


func test_swimming_numbers() -> void:
	var cfg := BalanceConfig.new()
	check_near(cfg.swim_speed_factor, 0.42, "swimming goes at 42% of a run (PROJECT_NOTES.md)")
	check_near(100.0 / cfg.swim_stamina_per_sec, 20.0, "a full 100 stamina lasts 20 s of swimming")
	check_near(cfg.swim_stamina_per_sec * cfg.swim_tread_share, 2.0, "and 50 s of treading water")
	check_near(100.0 / cfg.drown_damage_per_sec, 10.0, "100 health lasts 10 s once drowning")
