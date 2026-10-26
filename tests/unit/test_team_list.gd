extends TestCase
## The squad list beside the score: a teammate's state from what the snapshot carries.


func test_team_states() -> void:
	check_eq(MatchHud.team_state(true, false, 100.0), "ok", "healthy")
	check_eq(MatchHud.team_state(true, false, 20.0), "low", "under 35 hp: low (red)")
	check_eq(MatchHud.team_state(true, true, 20.0), "knocked", "knocked down (a combat operation): knocked")
	check_eq(MatchHud.team_state(false, false, 0.0), "down", "dead: down (grey)")
