extends TestCase
## The armed soldier's tactical walk and jog (SoldierModel.TACTICAL: 100STYLE's Swat takes, baked by
## tools/animation/style100.sh). The owner, Nov 24: "I need fantastic graphics and movement": the
## soldier walked as a townsman with the rifle held on, backwards the walk played backwards, sideways
## the legs walked ahead turned to the side.


func test_the_clips_go_their_ways() -> void:
	var lib := SoldierModel._load_library(false)
	for level: String in SoldierModel.TACTICAL_LEVELS:
		var lengths := []
		for k in SoldierModel.DIRECTIONS.size():
			var name: String = level + SoldierModel.DIRECTIONS[k]
			check(lib.has_animation(name), "%s is in the soldiers' library" % name)
			if not lib.has_animation(name):
				continue
			var anim := lib.get_animation(name)
			lengths.append(anim.length)
			var feet: Vector2 = anim.get_meta("feet", Vector2.ZERO)
			# DIRECTION_AT is x to the right; the feet meta x to the left.
			var want: Vector2 = SoldierModel.DIRECTION_AT[k] * Vector2(-1.0, 1.0)
			check(feet.length() > 0.3 and feet.normalized().dot(want) > 0.99,
				"%s's feet keep to the ground going its way (%s m/s, x left, y ahead)" % [name, feet])
			check(anim.loop_mode == Animation.LOOP_LINEAR, "%s loops" % name)
			check(String(anim.get_meta("source", "")).contains("CC BY 4.0"), "%s says where it is from" % name)
		check(lengths.size() == 4 and lengths.all(func(l: float) -> bool: return absf(l - float(lengths[0])) < 0.001),
			"%s's four ways take as long as each other, so blended they step together (%s)" % [level, lengths])
	check(lib.has_animation("tac_idle"), "the ready stance is in the library")


func test_ways_in_the_blend() -> void:
	var even := [1.0, 1.0, 1.0, 1.0]
	check(SoldierModel.direction_blend(0.0, even).is_equal_approx(Vector2(0.0, 1.0)), "straight ahead: the clip ahead")
	check(SoldierModel.direction_blend(PI * 0.5, even).is_equal_approx(Vector2(-1.0, 0.0)), "to the left: the left sidestep")
	check(SoldierModel.direction_blend(-PI * 0.5, even).is_equal_approx(Vector2(1.0, 0.0)), "to the right: the right one")
	check(SoldierModel.direction_blend(PI, even).is_equal_approx(Vector2(0.0, -1.0)), "straight back: the backpedal")
	check(SoldierModel.direction_blend(PI * 0.25, even).is_equal_approx(Vector2(-0.5, 0.5)), "ahead-left, clips as fast: half each")
	# Clips at their own paces: the shares such that the blended feet go the way asked.
	var speeds := [1.0, 0.7, 0.5, 0.6]
	for deg: float in [20.0, 45.0, 70.0, 135.0, -60.0, -150.0]:
		var off := deg_to_rad(deg)
		var p := SoldierModel.direction_blend(off, speeds)
		var feet := Vector2(maxf(-p.x, 0.0) * speeds[2] - maxf(p.x, 0.0) * speeds[3], maxf(p.y, 0.0) * speeds[0] - maxf(-p.y, 0.0) * speeds[1])
		check(absf(rad_to_deg(angle_difference(atan2(feet.x, feet.y), off))) < 0.1, "%.0f degrees: the blend's feet go that way (%.1f)" % [deg, rad_to_deg(atan2(feet.x, feet.y))])
		check(is_equal_approx(feet.length(), SoldierModel.direction_speed(speeds, off)), "%.0f degrees: at the pace direction_speed says" % deg)
	check(is_equal_approx(SoldierModel.direction_speed(speeds, 0.0), 1.0) and is_equal_approx(SoldierModel.direction_speed(speeds, PI), 0.7),
		"the blend's pace ahead and back: those clips'")


func test_legs_turn_only_past_the_clips_pace() -> void:
	# (The soldier's state as _ready sets it up for an armed man with the clips: the runner's tree is
	# not running, and a body built outside it cannot hold its rifle.)
	var s := SoldierModel.new()
	s._tactical = true
	s._dir_speeds = SoldierModel.tactical_speeds(SoldierModel._load_library(false))
	s._gait = [s._dir_speeds[0][0], s._dir_speeds[1][0], SoldierModel.SOLDIER_FEET[1], SoldierModel.SOLDIER_FEET[2]]
	check(s._gait[0] < s._gait[1] and s._gait[1] < s._gait[2], "walk, jog, run, sprint in order (%s)" % [s._gait])
	var ahead := s.legs_for(0.0, 1.6)
	check(absf(float(ahead["turn"])) < 0.001 and not ahead["backward"], "walking ahead: the legs straight")
	var back := s.legs_for(PI, 1.6)
	check(absf(float(back["turn"])) < 0.001 and not back["backward"], "walking back: legs ahead, its own backwards clip (not the walk reversed)")
	var slow_side := s.legs_for(PI * 0.5, 0.8)
	check(absf(float(slow_side["turn"])) < 0.001, "stepping slowly to the side: a sidestep, the legs ahead (turned %.2f)" % float(slow_side["turn"]))
	var fast_side := s.legs_for(PI * 0.5, 2.66)
	check(float(fast_side["turn"]) > 0.5, "aimed and moving fast sideways: the legs turn that way (%.2f)" % float(fast_side["turn"]))
	var run_back := s.legs_for(PI, 3.8)
	check(run_back["backward"], "running backwards: past the jog, the run played backwards as before")
	s._raised_seen = 1.0
	check(s._gait_level(2.66, s._gait).x == 2.0, "aiming and moving at 2.66 m/s: the tactical jog (%s)" % [s._gait_level(2.66, s._gait)])
	s._raised_seen = 0.0
	check(s._gait_level(2.66, s._gait).x == 3.0, "not aiming at that pace: the run")
	s._crouch_seen = 1.0
	var crouched_side := s.legs_for(PI * 0.5, 0.8)
	check(absf(float(crouched_side["turn"]) - float(StrafeLegs.legs(PI * 0.5)["turn"])) < 0.001,
		"crouched, stepping aside: the legs turned as before (the crouch walk goes ahead only)")
	s.free()


