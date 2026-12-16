extends TestCase
## The server-side opponent (scenes/range/bot_brain.gd), PROJECT_NOTES.md s4's enemy AI. The cues that
## read a positioned body in a live scene tree -- a shot heard, a teammate's report, being flanked
## -- are driven against a real server in tests/run_bot_tests.gd (a Node3D's global_position only
## works inside the tree). Here are the parts that need no tree: the rule for when a bot reports the
## enemy to its team, and the cover geometry it fights from (crouching hides it, standing shows it).


## NetPlayer is a CharacterBody3D, but nothing here reads its position, so a bare body (never added
## to the tree) is enough to satisfy the brain's type. Each test frees what it makes, so none leaks.
func _body() -> NetPlayer:
	return NetPlayer.new()


func _brain() -> BotBrain:
	return BotBrain.new(_body(), 1)


func test_a_bot_starts_on_patrol() -> void:
	var bot := _brain()
	check_eq(bot.state, BotBrain.State.PATROL, "a new bot is patrolling, not hunting")
	bot.body.free()


func test_a_report_is_due_only_in_a_fight_with_the_enemy_in_sight_and_is_throttled() -> void:
	var bot := _brain()
	check(not bot.report_due(), "patrolling, there is nothing to tell the team")
	bot.state = BotBrain.State.COMBAT
	bot._visible = true
	bot.target = _body()
	bot.reported_at = -100000
	check(bot.report_due(), "fighting with the enemy in sight: a report is due")
	check(not bot.report_due(), "but not again at once: reports are throttled")
	bot.target.free()
	bot.body.free()


# --- Cover: crouching hides, standing shows ---------------------------------------------------
# _cover_kind reads only the player's last-known place and _clear(from, to) (true when nothing
# solid blocks the line). These stand-ins decide from the head point being tested (the second
# argument), so each kind of spot can be read deterministically, no body or tree needed.

## A low wall: it blocks the line to anything below 1.3 m, clears anything above.
func _low_wall(_from: Vector3, to: Vector3) -> bool:
	return to.y >= 1.3


## A narrow pillar on the line of sight: it blocks the head dead ahead (on the line, z ~ 0) but a
## lean to either side (which shifts sideways, here in z) peeks past it.
func _pillar(_from: Vector3, to: Vector3) -> bool:
	return absf(to.z) > 0.2


func _open(_from: Vector3, _to: Vector3) -> bool:
	return true


func _wall(_from: Vector3, _to: Vector3) -> bool:
	return false


func test_a_low_wall_is_low_cover() -> void:
	# The player is at the origin; the cover spot is 5 m off with a low wall between.
	var bot := _brain()
	bot.last_known = Vector3.ZERO
	bot._clear = _low_wall
	check_eq(bot._cover_kind(Vector3(5, 0, 0)), 2, "a low wall: crouched is hidden, standing shows -> low cover")
	check(bot._covers(Vector3(5, 0, 0)), "and that counts as cover")
	bot.body.free()


func test_open_ground_is_no_cover() -> void:
	var bot := _brain()
	bot.last_known = Vector3.ZERO
	bot._clear = _open
	check_eq(bot._cover_kind(Vector3(5, 0, 0)), 0, "nothing between: the spot hides nothing")
	check(not bot._covers(Vector3(5, 0, 0)), "so it is not cover")
	bot.body.free()


func test_a_pillar_is_corner_cover_to_lean_from() -> void:
	var bot := _brain()
	bot.last_known = Vector3.ZERO
	bot._clear = _pillar
	# Standing dead behind the pillar is hidden; leaning out to a side exposes the eye to shoot.
	check(bot._cover_kind(Vector3(5, 0, 0)) != 0, "a pillar hiding the standing head is a corner to lean from")
	check(bot._covers(Vector3(5, 0, 0)), "and that counts as cover")
	bot.body.free()


func test_a_solid_wall_that_no_lean_beats_is_no_firing_cover() -> void:
	var bot := _brain()
	bot.last_known = Vector3.ZERO
	bot._clear = _wall
	check_eq(bot._cover_kind(Vector3(5, 0, 0)), 0, "blocked every way, it cannot shoot from there: no cover")
	bot.body.free()


func test_match_bots_at_each_level_are_mostly_weak_with_a_few_better() -> void:
	for level: String in ["easy", "normal", "hard"]:
		var skills: Array[float] = []
		for i in 100:
			skills.append(BotBrain.skill_for(level, (i + 0.5) / 100.0))
		var weak: Array = (BotBrain.LEVEL_SKILL[level] as Array)
		var cut: float = (weak[1] as Vector2).y
		var under := skills.filter(func(v: float) -> bool: return v <= cut + 0.0001).size()
		check(under >= 55 and under < 100, "%s: most bots weak, some better (%d of 100 weak)" % [level, under])
	check(BotBrain.skill_for("easy", 0.5) < BotBrain.skill_for("normal", 0.5), "an easy bot is worse than a normal one")
	check(BotBrain.skill_for("normal", 0.5) < BotBrain.skill_for("hard", 0.5), "and a normal one than a hard one")
	check(BotBrain.skill_for("hard", 0.5) >= 0.9, "hard is about the bots of before (skill 1)")
	check_eq(BotBrain.skill_for("nonsense", 0.5), BotBrain.skill_for("easy", 0.5), "an unknown level is easy")
	check(is_finite(BotBrain.skill_for("easy", NAN)), "a roll that is no number still gives a skill")


func test_a_bot_reacts_in_about_half_a_second_and_its_aim_wanders_more_far_off_and_moving() -> void:
	for roll: float in [0.0, 0.5, 1.0]:
		var t := BotBrain.reaction_for(0.45, roll)
		check(t >= 0.39 and t <= 0.85, "a weak bot reacts in 0.4-0.8 s (%.2f)" % t)
	check(BotBrain.reaction_for(1.2, 0.5) < BotBrain.reaction_for(0.45, 0.5), "a better bot reacts sooner")
	var near := BotBrain.sway_for(20.0, 0.0, 0.0, 0.5)
	check(BotBrain.sway_for(50.0, 0.0, 0.0, 0.5) > near, "the aim wanders more at 50 m than 20")
	check(BotBrain.sway_for(20.0, 5.0, 0.0, 0.5) > near, "and when the target runs")
	check(BotBrain.sway_for(20.0, 0.0, 5.0, 0.5) > near, "and when the bot itself moves")
	check(BotBrain.sway_for(20.0, 0.0, 0.0, 1.0) < near, "and less for a better shot")
	check(BotBrain.careless_chance(0.45) > 0.3, "a weak bot often fights in the open")
	check_eq(BotBrain.careless_chance(1.0), 0.0, "a bot as good as before always looks for cover")
