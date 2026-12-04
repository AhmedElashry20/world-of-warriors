extends TestCase
## Feet that keep to the ground: at every speed one clip plays (SoldierModel.gait), sped up or
## slowed so it travels as fast as the body. (Two clips blended by the speed, each at its own rate,
## let the planted foot go a quarter faster or a sixth slower than the body: tools/foot_slide.gd.)


func test_one_clip_at_the_bodys_speed() -> void:
	for clips: Array in [[1.35, 2.88, 5.84], [1.3, 3.6]]:
		var worst := 0.0
		var s: float = float(clips[0]) * 0.5
		while s <= float(clips[-1]):
			var g := SoldierModel.gait(s, clips)
			check(is_equal_approx(g.x, roundf(g.x)) and g.x >= 1.0, "at %.2f m/s one clip, not a mix (%.2f)" % [s, g.x]) if s < float(clips[0]) * 0.5 + 0.01 else null
			worst = maxf(worst, absf(float(clips[int(roundf(g.x)) - 1]) * g.y - s))
			s += 0.05
		check(worst < 0.01, "clips %s: the clip shown travels as fast as the body from a slow walk to the top speed (worst %.3f m/s off)" % [clips, worst])


func test_which_clip() -> void:
	var clips := [1.35, 2.88, 5.84]
	check(SoldierModel.gait(1.6, clips).x == 1.0 and SoldierModel.gait(1.6, clips).y < 1.25, "a walk of 1.6 m/s: the walk clip, a little brisker (%s)" % [SoldierModel.gait(1.6, clips)])
	check(SoldierModel.gait(3.27, clips).x == 2.0 and SoldierModel.gait(3.8, clips).x == 2.0, "a jog of 3.3 to 3.8: the run clip")
	check(SoldierModel.gait(4.82, clips).x == 3.0 and SoldierModel.gait(5.6, clips).x == 3.0, "a sprint of 4.8 to 5.6: the sprint clip, a little slower")
	check(SoldierModel.gait(0.0, clips) == Vector2(0.0, 1.0), "standing: the idle at its own rate")
	check(SoldierModel.gait(12.0, clips).y <= SoldierModel.GAIT_FASTEST, "faster than any clip: sped up to a limit")
	# Where the clip changes, each is as far from its own pace as the other.
	var edge := sqrt(1.35 * 2.88)
	var under := SoldierModel.gait(edge - 0.01, clips)
	var over := SoldierModel.gait(edge + 0.01, clips)
	check(under.x == 1.0 and over.x == 2.0 and absf(under.y * over.y - 1.0) < 0.02, "the change from walk to run where both are equally off their pace (%s, %s)" % [under, over])


func test_the_soldiers_own_clip_speeds() -> void:
	# Measured from the clips themselves (the root's travel over a loop), not the old fixed numbers.
	for female: bool in [false, true]:
		var sp := SoldierModel.gait_speeds(SoldierModel._load_library(female))
		check(sp[0] < sp[1] and sp[1] < sp[2], "walk < run < sprint (%s)" % [sp])
		check(absf(float(sp[1]) - 2.88) < 0.1 and absf(float(sp[2]) - 5.83) < 0.1, "the run and sprint clips' own speeds (%s)" % [sp])
		check(absf(float(sp[0]) - (1.21 if female else 1.35)) < 0.1, "the walk clip's own speed (%s)" % [sp])



## The tactical levels' blend paths, made once (2026-12-04, performance), name each level's own.
func test_tactical_blend_paths_name_their_levels() -> void:
	check_eq(SoldierModel.TACTICAL_BLEND_PARAMS.size(), SoldierModel.TACTICAL_LEVELS.size(), "one path a level")
	for li in SoldierModel.TACTICAL_LEVELS.size():
		check_eq(String(SoldierModel.TACTICAL_BLEND_PARAMS[li]), "parameters/move/%s/blend_position" % SoldierModel.TACTICAL_LEVELS[li], "level %d's path" % li)
