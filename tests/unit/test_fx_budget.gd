extends TestCase
## A firefight's sounds and a grenade's marks within a phone's budget (Dec 14, the measured
## firefight: four rifles on full auto with their impacts took the twelve shared voices in turn, so
## 142 of 166 enemy shots were cut after 6% of their sound and every grenade after half of its; and
## the first grenade's mark compiled its shader in the frame it went off, a 28 ms hitch).

const P := RangeFx.Prio


func _fx() -> RangeFx:
	AudioSetup.ensure()
	var fx: RangeFx = load("res://scenes/range/range_fx.gd").new()
	if not fx.is_node_ready():
		fx._ready()
	return fx


func test_kinds() -> void:
	check_eq(RangeFx.voice_prio("explosion_close"), P.BLAST, "a blast")
	check_eq(RangeFx.voice_prio("mortar_whistle"), P.BLAST, "a shell coming in warns of a blast")
	check_eq(RangeFx.voice_prio("rifle_close"), P.SHOT, "a shot near")
	check_eq(RangeFx.voice_prio("sniper_far"), P.SHOT, "a shot far off")
	check_eq(RangeFx.voice_prio("crack_2"), P.SHOT, "a round passing")
	check_eq(RangeFx.voice_prio("impact_concrete_1"), P.IMPACT, "an impact")
	check_eq(RangeFx.voice_prio("ricochet_3"), P.IMPACT, "a ricochet")
	check_eq(RangeFx.voice_prio("case_hit_hard_2"), P.IMPACT, "a spent case")
	check_eq(RangeFx.voice_prio("door_open"), P.OTHER, "a door")


func test_a_free_voice_first() -> void:
	var v := [[true, P.SHOT, -10.0, false], [false, P.OTHER, -99.0, false], [true, P.IMPACT, -20.0, false]]
	check_eq(RangeFx.pick_voice(v, P.SHOT, -5.0), 1, "the free one")


func test_an_impact_never_cuts_a_shot_or_a_blast() -> void:
	var v := [[true, P.SHOT, -40.0, false], [true, P.BLAST, -60.0, false]]
	check_eq(RangeFx.pick_voice(v, P.IMPACT, 0.0), -1, "dropped, however loud")
	v.append([true, P.IMPACT, -30.0, false])
	check_eq(RangeFx.pick_voice(v, P.IMPACT, -10.0), 2, "it may take another impact's voice")
	check_eq(RangeFx.pick_voice(v, P.IMPACT, -35.0), -1, "but not a louder one's")


func test_a_shot_takes_the_least_first() -> void:
	var v := [[true, P.BLAST, -50.0, false], [true, P.SHOT, -12.0, false], [true, P.SHOT, -30.0, false], [true, P.IMPACT, -5.0, false]]
	check_eq(RangeFx.pick_voice(v, P.SHOT, -20.0), 3, "an impact goes before any shot")
	v[3] = [true, P.SHOT, -8.0, false]
	check_eq(RangeFx.pick_voice(v, P.SHOT, -20.0), 2, "then the quietest shot")
	check_eq(RangeFx.pick_voice(v, P.SHOT, -40.0), -1, "a shot quieter than every other is dropped")
	check_eq(RangeFx.pick_voice(v, P.BLAST, -70.0), 2, "a blast takes a shot's voice")


func test_impacts_hold_few_voices() -> void:
	var v := []
	for i in RangeFx.IMPACT_VOICES:
		v.append([true, P.IMPACT, -20.0 - i, false])
	v.append([false, P.OTHER, -99.0, false])
	check_eq(RangeFx.pick_voice(v, P.IMPACT, -10.0), RangeFx.IMPACT_VOICES - 1, "at its share an impact takes an impact's voice, not the free one")
	check_eq(RangeFx.pick_voice(v, P.SHOT, -10.0), RangeFx.IMPACT_VOICES, "a shot still has the free one")


func test_one_shooter_cuts_only_their_own_tail() -> void:
	# Two voices already hold this shooter's burst; others hold other shooters' quieter shots.
	var v := [[true, P.SHOT, -25.0, true], [true, P.SHOT, -15.0, true], [true, P.SHOT, -40.0, false], [false, P.OTHER, -99.0, false]]
	check_eq(RangeFx.pick_voice(v, P.SHOT, -10.0), 0, "the shooter's own older shot, not the free voice or another's")
	v[1] = [false, P.OTHER, -99.0, false]
	check_eq(RangeFx.pick_voice(v, P.SHOT, -10.0), 1, "under their share, a free voice")


func test_heard_fades_with_distance_and_age() -> void:
	check_near(RangeFx.heard_db(0.0, 10.0, 0.0), -20.0, "10 m: 20 dB down", 0.01)
	check_near(RangeFx.heard_db(0.0, 0.5, 0.0), 0.0, "within a metre: as played", 0.01)
	check(RangeFx.heard_db(0.0, 10.0, 1.0) < RangeFx.heard_db(0.0, 10.0, 0.0), "an older sound counts for less")


## Four rifles at ten rounds a second each, every round's impact heard, and a grenade, for two
## seconds, through pick_voice as play_3d uses it: the grenade keeps its voice to its end and no
## shooter's shot is cut by another's (only by their own next one, as a burst sounds).
func test_a_firefight_keeps_its_blast_and_every_shooters_tail() -> void:
	var n := RangeFx.MAX_VOICES_3D
	# Per voice: [ends at, prio, played db, born, where].
	var voices := []
	for i in n:
		voices.append([0.0, P.OTHER, 0.0, 0.0, Vector3.INF])
	var shooters := [Vector3(-8, 1.4, -14), Vector3(-3, 1.4, -18), Vector3(4, 1.4, -16), Vector3(9, 1.4, -12)]
	var cut_by_other := 0
	var blast_cut := false
	var events := [[0.0, "explosion_close", Vector3(2, 0, -9), 6.0, 2.6]]
	for k in 20:
		for j in shooters.size():
			var t := k * 0.1 + j * 0.02
			events.append([t, "rifle_close", shooters[j], 2.0, 2.5])
			events.append([t + 0.03, "impact_concrete_1", shooters[j] * 0.3, -4.0, 0.25])
	events.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for e: Array in events:
		var now: float = e[0]
		var states := []
		for v: Array in voices:
			states.append([v[0] > now, v[1], RangeFx.heard_db(v[2], (v[4] as Vector3).length(), now - v[3]), (v[4] as Vector3).distance_to(e[2]) < RangeFx.SAME_SOURCE])
		var prio := RangeFx.voice_prio(e[1])
		var pick := RangeFx.pick_voice(states, prio, RangeFx.heard_db(e[3], (e[2] as Vector3).length(), 0.0))
		if pick < 0:
			continue
		if states[pick][0]:
			if voices[pick][1] == P.BLAST:
				blast_cut = true
			elif voices[pick][1] == P.SHOT and not states[pick][3]:
				cut_by_other += 1
		voices[pick] = [now + e[4], prio, e[3], now, e[2]]
	check(not blast_cut, "the grenade is heard to its end")
	check_eq(cut_by_other, 0, "no shooter's shot is cut by another shooter's")


func test_grenade_marks_and_flashes_are_pooled() -> void:
	var fx := _fx()
	var before := fx.get_child_count()
	for i in 10:
		fx._blast_flash(Vector3(i, 0, 0), 6.0, 0.1)
	check_eq(fx.get_child_count(), before, "ten blasts' flashes make no new nodes")
	check(fx._blast_flashes.any(func(m: MeshInstance3D) -> bool: return m.visible and is_equal_approx(m.scale.x, 6.0)), "a flash shown at its size")
	check_eq(fx._scorches.size(), RangeFx.SCORCHES, "a fixed number of marks")
	var mat := fx._scorches[0].material_override
	var one := true
	for m in fx._scorches:
		one = one and m.material_override == mat
	check(one, "every mark shares one material (one shader, compiled at spawn)")
	check_near(RangeFx.scorch_fade(RangeFx.SCORCH_TIME), 0.0, "a new mark is dark", 0.001)
	check_near(RangeFx.scorch_fade(RangeFx.SCORCH_TIME * 0.5), 0.0, "still dark at half its time", 0.001)
	check_near(RangeFx.scorch_fade(RangeFx.SCORCH_TIME * 0.25), 0.5, "then fading", 0.001)
	check_near(RangeFx.scorch_fade(0.0), 1.0, "gone", 0.001)
	fx.free()


func test_a_grenade_just_after_spawn_is_full_size() -> void:
	# As the warm-up leaves a blast: tiny until its particles die.
	var p := CPUParticles3D.new()
	p.scale_amount_min = 0.001
	p.scale_amount_max = 0.001
	check(RangeFx.full_size(p), "a grenade going off then sizes its own system")
	check(is_equal_approx(p.scale_amount_min, RangeFx.BLAST_SCALE.x) and is_equal_approx(p.scale_amount_max, RangeFx.BLAST_SCALE.y), "fire, smoke and dust at full size")
	# Then the warm-up's end leaves that one burning: it is full size already.
	check(not RangeFx.full_size(p), "the warm-up's end does not stop a grenade already burning")
	p.free()
	var src := FileAccess.get_file_as_string("res://scenes/range/range_fx.gd")
	var boom := src.substr(src.find("func explosion("), 1600)
	check(boom.contains("full_size(p)"), "every grenade sizes its system before letting it out")


func test_a_shot_behind_the_eye_is_not_drawn() -> void:
	# The eye at the origin looking along -z (a camera's way).
	var eye := Transform3D()
	check(RangeFx.behind_eye(eye, Vector3(0, 0, 5)) > 4.9, "a point at +z is behind")
	check(RangeFx.behind_eye(eye, Vector3(3, 1, -5)) < 0.0, "a point at -z is in front")
	check(RangeFx.streak_unseen(eye, Vector3(-10, 1, 6), Vector3(10, 1, 30)), "a streak all behind is not drawn")
	check(not RangeFx.streak_unseen(eye, Vector3(-10, 1, 30), Vector3(10, 1, -6)), "a streak crossing in front is drawn")
	check(not RangeFx.streak_unseen(eye, Vector3(0, 1, 1), Vector3(0, 1, 40)), "a streak starting beside the eye is drawn")
	var turned := Transform3D(Basis(Vector3.UP, PI), Vector3(100, 0, 0))
	check(not RangeFx.streak_unseen(turned, Vector3(90, 1, 20), Vector3(110, 1, 40)), "turned round, the same way is in front")
	var fx := _fx()
	var p: CPUParticles3D = fx._puffs[0]
	var amount := p.amount
	fx._unseen_puffs = true
	fx._setup_puff(p, amount + 7, 0.5, Color.WHITE, 1.0, 2.0, 0.3)
	fx._emit(p)
	check_eq(p.amount, amount, "a puff behind the eye is not set up")
	check(not p.emitting or not p.visible, "nor thrown")
	fx._unseen_puffs = false
	fx._setup_puff(p, amount + 7, 0.5, Color.WHITE, 1.0, 2.0, 0.3)
	check_eq(p.amount, amount + 7, "in sight it is")
	fx.free()


func test_a_sound_past_the_voices_reach_takes_no_voice() -> void:
	check(RangeFx.out_of_reach(Vector3.ZERO, Vector3(0, 0, RangeFx.VOICE_REACH + 1.0)), "past the reach")
	check(not RangeFx.out_of_reach(Vector3.ZERO, Vector3(0, 0, RangeFx.VOICE_REACH - 1.0)), "within it")
	var fx := _fx()
	check_eq(fx._voices3d[0].max_distance, RangeFx.VOICE_REACH, "the voices fall silent at the same reach")
	fx.free()
