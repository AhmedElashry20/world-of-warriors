extends TestCase
## AiSenses: the enemy AI's sight by the light, the stance and the air. The same cases and numbers
## as the Unreal rules' tests (unreal/RulesTests/ai_tests.cpp and weather_tests.cpp).

const EYE := Vector3(0.0, 1.6, 0.0)
## Yaw 0 looks along -Z.
const AHEAD := Vector3.FORWARD


func _open(_from: Vector3, _to: Vector3) -> bool:
	return true


func _wall(_from: Vector3, _to: Vector3) -> bool:
	return false


## Whether a standing player with their feet at (x, 0, z) is seen from EYE, looking AHEAD.
func _sees(x: float, z: float, night: bool, fighting: bool, clear: Callable, air: float = 1.0) -> bool:
	var reach := AiSenses.sight_range_for(true, false, FpsMovement.STAND, night, 5.0, air)
	return AiSenses.can_see(EYE, AHEAD, Vector3(x, 1.3, z), reach, night, fighting, clear)


func test_sight_ranges() -> void:
	var stand := FpsMovement.STAND
	check_near(AiSenses.sight_range_for(true, false, stand, false), 75.0, "a standing average player is seen at 75 m by day")
	check_near(AiSenses.sight_range_for(true, false, stand, true), 75.0 * 0.45, "less at night")
	check_near(AiSenses.sight_range_for(true, false, FpsMovement.CROUCH, false), 75.0 * 0.7, "less against a crouched player")
	check_near(AiSenses.sight_range_for(true, false, FpsMovement.PRONE, false), 75.0 * 0.45, "less still against a prone one")
	check_near(AiSenses.sight_range_for(true, false, stand, false, 15.0), 75.0 * 0.7, "a tactically aware player is harder to spot")
	check_near(AiSenses.sight_range_for(true, false, stand, false, 50.0), 75.0 * AiSenses.TACTICAL_FLOOR, "but never invisible")
	check_eq(AiSenses.sight_range_for(true, true, stand, false), 0.0, "a player just back is left alone")
	check_eq(AiSenses.sight_range_for(false, false, stand, false), 0.0, "the dead are not seen")


func test_sees_only_in_cone_and_line() -> void:
	check(_sees(0, -50, false, false, _open), "ahead at 50 m: seen")
	check(not _sees(0, 50, false, false, _open), "behind at 50 m: not seen")
	check(_sees(0, 5, false, false, _open), "behind but within 7 m: noticed")
	check(not _sees(0, -50, false, false, _wall), "a wall between: not seen")
	check(not _sees(0, -50, true, false, _open), "50 m at night: too far")
	check(_sees(0, -30, true, false, _open), "30 m at night: seen")
	check(not _sees(60, -20, false, false, _open), "far off to the side: outside the cone")
	check(_sees(30, 10, false, true, _open), "already fighting: kept in view out of the cone at close range")
	check(not _sees(30, 10, false, false, _open), "not fighting: the same place out of the cone is not seen")
	check(not AiSenses.can_see(EYE, AHEAD, Vector3(0, 1.3, -5), 0.0, false, false, _open), "no reach (the dead, the just back): not seen even near")


func test_night_narrows_the_cone() -> void:
	check_near(AiSenses.sight_cone(false), 1.13, "65 degrees each side by day")
	check_near(AiSenses.sight_cone(true), 1.13 * 0.8, "four fifths of it at night")
	# 20 m off, 58 degrees from straight ahead: inside the day's cone, outside the night's.
	var x := 20.0 * sin(deg_to_rad(58.0))
	var z := -20.0 * cos(deg_to_rad(58.0))
	check(_sees(x, z, false, false, _open), "58 degrees off at 20 m by day: seen")
	check(not _sees(x, z, true, false, _open), "the same at night: outside the narrower cone")


func test_rain_shortens_sight() -> void:
	var c := cfg()
	check_near(c.weather_rain_sight, 0.65, "the Unreal rules' WeatherRainSight")
	check_near(AiSenses.rain_sight(0.0, c), 1.0, "dry: the whole sight")
	check_near(AiSenses.rain_sight(1.0, c), 0.65, "the hardest rain")
	check_near(AiSenses.rain_sight(0.5, c), 0.825, "half as hard: half the loss")
	check_near(AiSenses.rain_sight(7.0, c), 0.65, "never below the hardest rain's")
	check_near(AiSenses.rain_sight(-3.0, c), 1.0, "never above dry")
	check_near(AiSenses.rain_sight(NAN, c), 1.0, "no number: dry")
	var stand := FpsMovement.STAND
	var clear := AiSenses.sight_range_for(true, false, stand, false)
	check_near(AiSenses.sight_range_for(true, false, stand, false, 5.0, AiSenses.rain_sight(1.0, c)), clear * 0.65, "rain shortens it")
	check_near(AiSenses.sight_range_for(true, false, stand, true, 5.0, 0.5), AiSenses.sight_range_for(true, false, stand, true) * 0.5, "night and the air together")
	check_near(AiSenses.sight_range_for(true, false, stand, false, 5.0, NAN), clear, "no number: no effect (never all-seeing)")
	check_near(AiSenses.sight_range_for(true, false, stand, false, 5.0, 7.0), clear, "never beyond clear air")
	check(_sees(0, -45, false, false, _open, 0.65), "45 m ahead in rain by day: seen (48.75 m)")
	check(not _sees(0, -55, false, false, _open, 0.65), "55 m ahead in rain: lost in it")


func test_the_times_of_day_give_the_light_and_the_rain() -> void:
	var c := cfg()
	check(not TimeOfDay.is_night("noon") and is_equal_approx(AiSenses.rain_sight(TimeOfDay.rain_of("noon"), c), 1.0), "noon: day, dry")
	check(TimeOfDay.is_night("night") and is_equal_approx(AiSenses.rain_sight(TimeOfDay.rain_of("night"), c), 1.0), "night: night, dry")
	check(not TimeOfDay.is_night("rain") and AiSenses.rain_sight(TimeOfDay.rain_of("rain"), c) < 1.0, "rain: day, the air takes some sight")
	check(TimeOfDay.is_night("night_rain") and AiSenses.rain_sight(TimeOfDay.rain_of("night_rain"), c) < 1.0, "a rainy night: both")
	var stand := FpsMovement.STAND
	var worst := AiSenses.sight_range_for(true, false, stand, true, 5.0, AiSenses.rain_sight(TimeOfDay.rain_of("night_rain"), c))
	check_near(worst, 75.0 * 0.45 * 0.65, "a standing player on a rainy night: seen at 21.9 m")
	check(worst > AiSenses.NOTICE_RANGE, "still further than the all-round notice")


func test_the_bots_use_these_numbers() -> void:
	check_eq(BotBrain.SIGHT_RANGE, AiSenses.SIGHT_RANGE, "BotBrain's range is AiSenses'")
	check_eq(BotBrain.SIGHT_CONE, AiSenses.SIGHT_CONE, "and its cone")
	check_eq(BotBrain.NOTICE_RANGE, AiSenses.NOTICE_RANGE, "and its notice range")


func test_footsteps_heard() -> void:
	var stand := FpsMovement.STAND
	check_near(AiSenses.steps_heard_within(true, 4.0, false, stand), 6.0, "a run or a walk is heard at 6 m")
	check_near(AiSenses.steps_heard_within(true, 5.6, true, stand), 15.0, "sprinting is heard at 15 m")
	check_near(AiSenses.steps_heard_within(true, 1.5, false, FpsMovement.CROUCH), 2.0, "creeping only at 2 m")
	check_near(AiSenses.steps_heard_within(true, 0.9, false, FpsMovement.PRONE), 2.0, "crawling too")
	check_eq(AiSenses.steps_heard_within(true, 0.0, false, stand), 0.0, "standing still makes no sound")
	check_eq(AiSenses.steps_heard_within(false, 5.6, true, stand), 0.0, "nor do the dead")
	check_near(AiSenses.steps_heard_within(true, 5.6, true, stand, 15.0), 15.0 * 0.7, "a tactically aware player steps quieter")
	check_eq(AiSenses.steps_heard_within(true, NAN, true, stand), 0.0, "no number for the speed: nothing heard")


func test_rain_covers_footsteps() -> void:
	var c := cfg()
	check_near(c.weather_rain_hearing, 0.6, "the Unreal rules' WeatherRainHearing")
	check_near(AiSenses.rain_hearing(0.0, c), 1.0, "dry: the whole range")
	check_near(AiSenses.rain_hearing(1.0, c), 0.6, "rain: steps heard nearer")
	check_near(AiSenses.rain_hearing(0.5, c), 0.8, "half as hard: half the loss")
	check_near(AiSenses.rain_hearing(NAN, c), 1.0, "no number: dry")
	# The enemy hears a runner 12 m behind a wall in the clear, not in the rain (15 m x 0.6 = 9 m).
	var sprint := AiSenses.steps_heard_within(true, 5.6, true, FpsMovement.STAND)
	var wet := AiSenses.rain_hearing(1.0, c)
	check(AiSenses.hears_steps(12.0, sprint), "clear: a sprinter 12 m off is heard")
	check(not AiSenses.hears_steps(12.0, sprint, wet), "rain: not heard")
	check(AiSenses.hears_steps(8.0, sprint, wet), "rain: heard from 8 m")
	check(AiSenses.hears_steps(12.0, sprint, NAN), "no number: hears as in the clear")
	check(AiSenses.hears_steps(14.0, sprint, 7.0) and not AiSenses.hears_steps(16.0, sprint, 7.0), "never further than in the clear")
	check(not AiSenses.hears_steps(1.0, 0.0), "no steps: nothing to hear, however near")
