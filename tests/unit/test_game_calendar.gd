extends TestCase
## The in-game clock (core/game_calendar.gd): time only moves while the world runs, accelerated by
## game_seconds_per_real_second, and it rolls up into days and a Gregorian date. Deterministic from a
## second count, so the server and its clients share one calendar.


func test_it_starts_at_the_configured_hour() -> void:
	var c := cfg()
	var cal := GameCalendar.starting(c)
	check_near(cal.hour(), c.start_hour, "the first day starts at start_hour")
	check_eq(cal.day(), 0, "on day 0")


func test_real_time_is_accelerated_and_never_runs_back() -> void:
	var c := cfg()
	var cal := GameCalendar.starting(c)
	var h0 := cal.hour()
	cal.advance_real(60.0, c)
	check_near(cal.hour(), h0 + 60.0 * c.game_seconds_per_real_second / 3600.0, "60 real s at x60 is one game hour")
	var before := cal.total_seconds
	cal.advance_real(-5.0, c)
	check_near(cal.total_seconds, before, "a negative real step never turns the clock back")
	# A scale speeds the pace (sleeping through the night, say).
	cal.advance_real(1.0, c, 10.0)
	check_near(cal.total_seconds, before + 1.0 * c.game_seconds_per_real_second * 10.0, "the scale multiplies the pace")


func test_days_and_hours_wrap() -> void:
	var cal := GameCalendar.new()
	cal.total_seconds = GameCalendar.SECONDS_PER_DAY * 3.0 + 13.5 * 3600.0
	check_eq(cal.day(), 3, "three whole days in")
	check_near(cal.hour(), 13.5, "and halfway through the fourth afternoon")


func test_the_date_uses_the_gregorian_months() -> void:
	var c := cfg()
	var cal := GameCalendar.new()
	cal.total_seconds = 0.0
	var first := cal.date(c)
	check(first["year"] == 1 and first["month"] == 1 and first["day"] == 1, "day 0 is year 1, 1 January")
	# 31 (January) + 28 (February) days in is 1 March.
	cal.total_seconds = 59.0 * GameCalendar.SECONDS_PER_DAY
	var march := cal.date(c)
	check(march["month"] == 3 and march["day"] == 1, "day 59 is 1 March")
	# A whole year on is year 2.
	cal.total_seconds = float(c.days_per_year) * GameCalendar.SECONDS_PER_DAY
	check_eq(cal.date(c)["year"], 2, "a year later is year 2")
