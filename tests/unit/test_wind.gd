extends TestCase
## The wind field (core/wind.gd), the owner's "air you can feel" (PROJECT_NOTES.md s4): gusts 3-17 m/s,
## moving into it up to -32% speed and extra effort, with it up to +6%. Deterministic from the clock,
## so the server and its clients agree on the wind without syncing it.


func test_gusts_stay_in_the_three_to_seventeen_range() -> void:
	var c := cfg()
	var w := Wind.new()
	var lo := 1.0e9
	var hi := -1.0e9
	for i in 600:
		w.advance(0.37)
		var s := w.speed(c)
		lo = minf(lo, s)
		hi = maxf(hi, s)
	check(lo >= c.wind_min_speed - 0.001 and hi <= c.wind_max_speed + 0.001,
		"the wind stays within 3..17 m/s over time (%.2f..%.2f)" % [lo, hi])


func test_headwind_slows_tailwind_speeds_crosswind_neither() -> void:
	var c := cfg()
	# A full-strength wind (at the top speed) blowing towards +X.
	var gale := Vector2(c.wind_max_speed, 0.0)
	check_near(Wind.move_factor(Vector3(-1, 0, 0), gale, c), 1.0 - c.wind_headwind_max_penalty, "straight into it: -32% speed")
	check_near(Wind.move_factor(Vector3(1, 0, 0), gale, c), 1.0 + c.wind_tailwind_max_bonus, "straight with it: +6% speed")
	check_near(Wind.move_factor(Vector3(0, 0, 1), gale, c), 1.0, "across it: no change")


func test_a_headwind_costs_effort_a_tailwind_does_not() -> void:
	var c := cfg()
	var gale := Vector2(c.wind_max_speed, 0.0)
	check(Wind.effort(Vector3(-1, 0, 0), gale, c) > 1.0, "a headwind is extra effort")
	check_near(Wind.effort(Vector3(1, 0, 0), gale, c), 1.0, "a tailwind is no extra effort")


func test_a_fixed_wind_can_be_pinned_for_scripted_weather() -> void:
	var c := cfg()
	var w := Wind.new()
	w.set_fixed(Vector2(5.0, 0.0))
	check_near(w.vector(c).x, 5.0, "a pinned wind blows exactly as set")
	w.release()
	# After release it is the deterministic field again (a speed in range).
	check(w.speed(c) >= c.wind_min_speed - 0.001, "released, it resumes the drifting field")
