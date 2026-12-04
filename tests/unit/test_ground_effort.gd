extends TestCase
## The ground's share of the effort in the online body (FpsMovement.surface_stamina, slope_effort):
## CLAUDE.md section 4's stamina multipliers and the climb's extra effort, the same numbers as the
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
