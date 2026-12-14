extends TestCase
## Fights far off (part 13): past DISTANT_FROM a shot or a blast is heard on voices of its own out to
## its weapon's reach, instead of cut dead at the world voices' 400 m. One fight, one voice.


func test_the_hand_over_is_before_the_old_cliff() -> void:
	check(RangeFx.DISTANT_FROM < 400.0, "handed over before the world voices' 400 m")
	check(RangeFx.DISTANT_MAX >= RangeFx.DISTANT_BLAST_REACH, "the voices carry as far as the farthest sound")
	for kind: String in RangeFx.DISTANT_REACHES:
		check(RangeFx.distant_reach(kind) > RangeFx.DISTANT_FROM and RangeFx.distant_reach(kind) <= RangeFx.DISTANT_MAX, "%s heard past the hand-over, within the voices" % kind)


func test_bigger_guns_carry_farther() -> void:
	check(RangeFx.distant_reach("sniper") > RangeFx.distant_reach("rifle"), "a sniper farther than a rifle")
	check(RangeFx.distant_reach("rifle") > RangeFx.distant_reach("pistol"), "a rifle farther than a pistol")
	check_eq(RangeFx.distant_reach("rifle"), RangeFx.DISTANT_REACH, "an unlisted kind takes the default")


func test_one_fight_one_voice() -> void:
	var a := Vector3(500, 0, 0)
	var b := Vector3(-700, 0, 300)
	# A burst from the fight already playing on voice 1 takes voice 1 again.
	var voices := [[true, b, 1.0], [true, a, 2.0], [false, Vector3.ZERO, 0.5]]
	check_eq(RangeFx.pick_distant(voices, a + Vector3(10, 0, 5)), 1, "the same fight's voice")
	# Another fight: the free voice.
	check_eq(RangeFx.pick_distant(voices, Vector3(0, 0, 900)), 2, "a free voice for a new fight")
	# All busy with other fights: the oldest.
	voices[2] = [true, Vector3(900, 0, 900), 3.0]
	check_eq(RangeFx.pick_distant(voices, Vector3(0, 0, -900)), 0, "else the oldest")


func test_where_a_shot_is_heard() -> void:
	check_eq(RangeFx.shot_route("rifle", 20.0), "near", "20 m: the world voices as before")
	check_eq(RangeFx.shot_route("rifle", 379.0), "near", "379 m: still near")
	check_eq(RangeFx.shot_route("rifle", 410.0), "distant", "410 m: heard (was silent past 400 m)")
	check_eq(RangeFx.shot_route("rifle", 800.0), "distant", "800 m: heard")
	check_eq(RangeFx.shot_route("pistol", 700.0), "none", "a pistol 700 m off: not heard")
	check_eq(RangeFx.shot_route("sniper", 1100.0), "distant", "a sniper 1.1 km off: heard")


func test_the_shot_and_the_blast_use_it() -> void:
	var src := FileAccess.get_file_as_string("res://scenes/range/range_fx.gd")
	check(src.contains("if d > DISTANT_FROM:\n\t\t_distant_shot(gunshot_sound(kind, d)"), "a far shot goes to the distant voices")
	check(src.contains("_distant_shot(\"explosion_far\""), "a far blast too")
