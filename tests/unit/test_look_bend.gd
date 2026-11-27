extends TestCase
## A body aiming up or down bends at the spine too (SoldierModel.look_bend), not only at the arms.


func test_the_spine_takes_part_of_the_look() -> void:
	check_near(SoldierModel.look_bend(0.0, false, 0.0), 0.0, "level: upright")
	var up := SoldierModel.look_bend(0.6, false, 0.0)
	var down := SoldierModel.look_bend(-0.6, false, 0.0)
	check(up > 0.1 and up < 0.6, "aiming up: leans back, by part of the look (%.2f of 0.6)" % up)
	check_near(down, -up, "aiming down: forward as much")
	check_near(SoldierModel.look_bend(1.5, false, 0.0), SoldierModel.BEND_MAX, "straight up: within what a back bends")
	check_near(SoldierModel.look_bend(0.6, true, 0.0), 0.0, "lying down: the body does not bend")
	check(absf(SoldierModel.look_bend(0.6, false, 1.0)) < 1e-6, "sliding: none")


## The crouch walk's back straightened (its clip curls it over, the head under the pack's top), and
## the third person camera higher crouched to see the head over the pack (tools/tpp_crouch_probe.gd).
func test_the_crouch_walk_keeps_the_head_over_the_pack() -> void:
	check_near(SoldierModel.crouch_walk_upright(1.0, 0.0), 0.0, "crouched still: the still crouch's own straightening only")
	check_near(SoldierModel.crouch_walk_upright(1.0, 1.4), SoldierModel.CROUCH_WALK_UPRIGHT, "walking crouched: the back straightened")
	check_near(SoldierModel.crouch_walk_upright(0.0, 3.0), 0.0, "walking upright: nothing")
	check(SoldierModel.crouch_walk_upright(0.5, 1.4) < SoldierModel.CROUCH_WALK_UPRIGHT, "on the way down: part of it")
	check(SoldierModel.CROUCH_UPRIGHT + SoldierModel.CROUCH_WALK_UPRIGHT < 1.0, "within what a back bends back (%.2f rad over the spine)" % (SoldierModel.CROUCH_UPRIGHT + SoldierModel.CROUCH_WALK_UPRIGHT))
	check_near(NetPlayer.tpp_lift(0.0), 0.0, "standing: the camera where it was")
	check(NetPlayer.tpp_lift(1.0) > 0.1 and NetPlayer.tpp_lift(1.0) < 0.3, "crouched: a little higher (%.2f m)" % NetPlayer.tpp_lift(1.0))
	check_near(NetPlayer.tpp_lift(2.0), NetPlayer.tpp_lift(1.0), "never more than at a full crouch")


func test_the_head_follows_the_aim() -> void:
	var low := SoldierModel.head_turn(0.0, 0.0, false)
	var aimed := SoldierModel.head_turn(0.0, 1.0, false)
	check(low.is_zero_approx(), "at the low ready, looking level: the head as the clip has it")
	check(aimed.x < -0.1 and aimed.y > 0.1, "aimed: the cheek down (%.2f) and over to the right (%.2f), onto the stock" % [aimed.x, aimed.y])
	check(SoldierModel.head_turn(0.6, 1.0, false).x > SoldierModel.head_turn(-0.6, 1.0, false).x, "it looks up with an aim up")
	check(SoldierModel.head_turn(0.6, 1.0, true).is_zero_approx(), "lying down or unarmed: left alone")


func test_others_reload_off_the_shoulder() -> void:
	check_near(SoldierModel.reload_down(0.0) + SoldierModel.reload_down(1.0), 0.0, "before and after: at the shoulder")
	check(SoldierModel.reload_down(0.5) > 0.99, "in the middle: down at the chest")
	var seen: Array[String] = []
	var p := 0.0
	while p <= 1.0:
		var w := SoldierModel.reload_mag(p)
		if seen.is_empty() or seen[-1] != w:
			seen.append(w)
		p += 0.01
	var want: Array[String] = []
	want.assign(["in", "hand", "gone", "hand", "in"])
	check(seen == want, "the magazine: in, out in the hand, stowed, a new one in the hand, in (%s)" % [seen])


func test_a_shotgun_reload_is_its_own_move() -> void:
	# (NetPlayer._arm_action: a weapon that loads a round at a time is "reload_shell".)
	var w := WeaponSim.new(load("res://data/weapons/shotgun.tres"))
	check(w.data.reload_per_round, "the shotgun loads a shell at a time")
	check(SoldierModel.SHELL_BELT.y < 1.2 and SoldierModel.SHOTGUN_PORT.y < 0.0, "the hand goes down to the belt and to the port under the receiver")


func test_the_pump_is_worked_after_a_shot() -> void:
	check_near(SoldierModel.pump_stroke(0.0), 0.0, "the shot: pump forward")
	check(SoldierModel.pump_stroke(0.47) > 0.95, "then racked back")
	check_near(SoldierModel.pump_stroke(1.0), 0.0, "and forward again before the next")


func test_a_shot_kicks_seen_from_outside() -> void:
	check_near(SoldierModel.kick_curve(-0.1), 0.0, "before the shot: still")
	check_near(SoldierModel.kick_curve(SoldierModel.KICK_IN), 1.0, "at once to the full kick")
	check(SoldierModel.kick_curve(0.3) < 0.1, "settled within a third of a second (%.2f)" % SoldierModel.kick_curve(0.3))


func test_a_hit_jerks_the_body() -> void:
	check_near(SoldierModel.flinch_curve(-0.01), 0.0, "before the hit: nothing")
	check_near(SoldierModel.flinch_curve(0.04), 1.0, "at once, the whole jerk")
	check(SoldierModel.flinch_curve(0.5) < 0.05, "gone within half a second (%.3f)" % SoldierModel.flinch_curve(0.5))


func test_own_view_snaps_with_the_hit() -> void:
	var nr: Script = load("res://scenes/range/net_player.gd")
	var graze: Vector2 = nr.hurt_punch(5.0, Vector3(0, 0, 1))
	var round_: Vector2 = nr.hurt_punch(40.0, Vector3(0, 0, 1))
	check(round_.x > graze.x * 2.0, "a heavy hit snaps the head harder than a graze (%.1f vs %.1f)" % [round_.x, graze.x])
	var from_left: Vector2 = nr.hurt_punch(25.0, Vector3(1, 0, 0))
	check(from_left.y < 0.0, "shot from the left, the head turns right, away from it")


func test_a_still_body_breathes() -> void:
	var lo := 0.0
	var hi := 0.0
	var t := 0.0
	while t < 8.0:
		var b := SoldierModel.idle_breath(t, 0.0, 0.0)
		lo = minf(lo, b.x)
		hi = maxf(hi, b.x)
		t += 0.05
	check(hi - lo > 0.008, "standing still the weapon rises and falls with the breath (%.1f mm)" % ((hi - lo) * 1000.0))
	check(SoldierModel.idle_breath(1.0, 0.0, 1.0).length() < SoldierModel.idle_breath(1.0, 0.0, 0.0).length(), "aimed, steadier")


func test_a_door_is_pushed_by_hand() -> void:
	var np: Script = load("res://scenes/range/net_player.gd")
	check_near(np.door_push(-0.1), 0.0, "before the push: hand on the weapon")
	check(np.door_push(0.2) > 0.95, "out on the door soon after")
	check_near(np.door_push(np.DOOR_PUSH_TIME + 0.01), 0.0, "back on the weapon after")
	var feet := Vector3(0.0, 0.0, 2.0)
	var far: Vector3 = np.door_reach(feet, Vector3(0.0, 1.05, 0.0))
	var shoulder := feet + Vector3(0.0, np.DOOR_SHOULDER_UP, 0.0)
	check_near(far.distance_to(shoulder), np.DOOR_ARM, "a door a step away: no further than an arm")
	check(far.z < shoulder.z - 0.4, "still toward the door")
	var near := Vector3(0.0, 1.2, 1.7)
	check(np.door_reach(feet, near).is_equal_approx(near), "a door within reach: the hand on it")


func test_a_lean_bends_at_the_waist() -> void:
	var np: Script = load("res://scenes/range/net_player.gd")
	check(np.LEAN_TILT < 0.1, "the legs stay under the body (tipped %.2f rad from the feet)" % np.LEAN_TILT)
	# The head about 1.6 m up, 0.6 m above the waist: it comes out about as far as the eye goes.
	var head: float = 1.6 * sin(np.LEAN_TILT) + 0.6 * sin(np.LEAN_BEND)
	check(absf(head - FpsMovement.LEAN_OFFSET) < 0.06, "the head out %.2f m, the eye %.2f m" % [head, FpsMovement.LEAN_OFFSET])


func test_the_weapon_lags_a_lean() -> void:
	# Leaning out to the right: the weapon trails left of the eye and rolls behind the view.
	var vm_s: Script = load("res://scenes/range/viewmodel.gd")
	check(vm_s.LEAN_LAG > 0.0 and vm_s.LEAN_ROLL_LAG > 0.0, "a lean is felt in the hands")
	var peak_roll: float = rad_to_deg(vm_s.LEAN_ROLL_LAG * FpsMovement.LEAN_RATE)
	check(peak_roll < rad_to_deg(0.14), "the roll's lag (at most %.1f deg) under the view's own roll" % peak_roll)


func test_a_throw_turns_the_chest() -> void:
	var sm: Script = load("res://scenes/range/soldier_model.gd")
	check(sm.action_turn("cook", 1.0) < -0.2, "drawing back: the chest turned away to the right")
	check(sm.action_turn("throw", 1.0) > 0.2, "throwing: round into it, to the left")
	check_near(sm.action_turn("heal", 1.0), 0.0, "a heal: square on")
	check_near(sm.action_turn("cook", 0.0), 0.0, "before the move: none")


func test_pills_tip_the_head_back() -> void:
	var sm: Script = load("res://scenes/range/soldier_model.gd")
	check(sm.PILLS_HEAD_BACK > 0.2 and sm.PILLS_HEAD_BACK < 0.8, "the head back to swallow (%.2f rad), within a neck's reach" % sm.PILLS_HEAD_BACK)


func test_a_grenade_is_seen_in_the_hand() -> void:
	var vm_s: Script = load("res://scenes/range/viewmodel.gd")
	var idle: Dictionary = vm_s.grenade_hand(0.0, 0.0)
	check_near(float(idle["weight"]), 0.0, "no grenade: the hand on the weapon")
	var cook: Dictionary = vm_s.grenade_hand(0.5, 0.0)
	check(float(cook["weight"]) > 0.99 and cook["held"], "cooking: up in the hand, held")
	var out: Dictionary = vm_s.grenade_hand(0.0, Loadout.THROW_RECOVER * 0.6)
	check(not out["held"] and (out["at"] as Vector3).z < cook["at"].z, "thrown: out of the hand, further ahead")
	var back: Dictionary = vm_s.grenade_hand(0.0, 0.001)
	check(float(back["weight"]) < 0.05, "and back on the weapon at the end")


func test_a_bandage_is_wound_round_the_arm() -> void:
	var vm_s: Script = load("res://scenes/range/viewmodel.gd")
	var start: Dictionary = vm_s.bandage_hands(0.0, Loadout.BANDAGE_TIME)
	check_near(float(start["weight"]), 0.0, "at the start: the hands not yet there")
	var a: Dictionary = vm_s.bandage_hands(1.0, Loadout.BANDAGE_TIME)
	var b: Dictionary = vm_s.bandage_hands(1.0 + 0.5 / vm_s.BANDAGE_TURNS, Loadout.BANDAGE_TIME)
	check(float(a["weight"]) > 0.99, "meanwhile: both hands on it")
	check((a["right"] as Vector3).distance_to(b["right"]) > vm_s.BANDAGE_RADIUS, "the right hand goes round (half a turn apart)")
	check_near(float(vm_s.bandage_hands(Loadout.BANDAGE_TIME, Loadout.BANDAGE_TIME)["weight"]), 0.0, "done: back to the weapon")


func test_a_crawl_reaches_ahead() -> void:
	var vm_s: Script = load("res://scenes/range/viewmodel.gd")
	check_near(float(vm_s.crawl_hand(0.25, 0.0)), 0.0, "lying still: the hand on the weapon")
	check(float(vm_s.crawl_hand(0.25, 1.0)) > 0.99, "crawling, mid-pull: out on the ground")
	check_near(float(vm_s.crawl_hand(0.75, 1.0)), 0.0, "between pulls: back on the weapon")


func test_a_reviver_is_seen_at_it_while_the_revive_goes_on() -> void:
	var np: Script = load("res://scenes/range/net_player.gd")
	check(np.REVIVING_HOLD > 0.1 and np.REVIVING_HOLD < 1.0, "a moment's gap in the revive does not stand the reviver up (%.2f s)" % np.REVIVING_HOLD)
	var sm: Script = load("res://scenes/range/soldier_model.gd")
	var hands: Array = sm.action_hands("revive", 1.0)
	check((hands[0] as Vector3).z < -0.4 and (hands[0] as Vector3).y < 0.6, "on a knee: the hands down and ahead, on the teammate")


func test_a_hard_landing_bends_the_knees() -> void:
	var np: Script = load("res://scenes/range/net_player.gd")
	check_near(float(np.land_crush(3.0)), 0.0, "a jump's own landing: none")
	check(float(np.land_crush(6.0)) > 0.3 and float(np.land_crush(6.0)) < 0.7, "a fall from a wall: part way")
	check_near(float(np.land_crush(12.0)), 1.0, "a drop from a roof: all the way down")
	check(float(np.land_curve(0.12)) > 0.95, "down at once")
	check_near(float(np.land_curve(0.7)), 0.0, "up again within the second")


func test_out_of_breath_breathes_fast_and_deep() -> void:
	var vm_s: Script = load("res://scenes/range/viewmodel.gd")
	var sm: Script = load("res://scenes/range/soldier_model.gd")
	var rate: float = 15.0 * vm_s.PUFF_RATE
	check(rate > 30.0 and rate < 50.0, "panting: %.0f breaths a minute (a run's, not a rest's 15)" % rate)
	check(vm_s.PUFF_DEPTH > 2.0 and sm.PUFF_DEPTH == vm_s.PUFF_DEPTH and sm.PUFF_RATE == vm_s.PUFF_RATE, "deeper, the same seen from the eye and from outside")


func test_a_hurt_arm_trembles() -> void:
	var vm_s: Script = load("res://scenes/range/viewmodel.gd")
	var most := 0.0
	var sign_changes := 0
	var was := 0.0
	for i in 600:
		var v: Vector2 = vm_s.arm_tremor(i / 600.0)
		most = maxf(most, absf(v.x))
		if v.x * was < 0.0:
			sign_changes += 1
		was = v.x
	check(most > 0.001 and most < 0.01, "a small tremble (%.4f rad at most)" % most)
	check(sign_changes > 10, "a fast one: %d swings a second" % sign_changes)


func test_a_round_past_the_head_makes_one_duck() -> void:
	var np: Script = load("res://scenes/range/net_player.gd")
	check(float(np.duck_curve(0.08)) > 0.95, "at once")
	check_near(float(np.duck_curve(0.6)), 0.0, "up again within the second")
	check(np.DUCK_DEPTH < 0.5, "a duck, not a crouch (%.2f of one)" % np.DUCK_DEPTH)


func test_taking_a_thing_off_the_ground() -> void:
	var np: Script = load("res://scenes/range/net_player.gd")
	check(float(np.pick_reach(0.2)) > 0.95, "down for it")
	check_near(float(np.pick_reach(np.PICK_TIME + 0.01)), 0.0, "up again")
	check_near(float(np.pick_reach(-0.1)), 0.0, "not before")


func test_a_pistol_slide_cycles_and_locks_back_empty() -> void:
	var vm_s: Script = load("res://scenes/range/viewmodel.gd")
	check_near(float(vm_s.slide_back(0.0, false, -1.0)), 0.0, "loaded, at rest: home")
	check(float(vm_s.slide_back(0.5, false, -1.0)) > 0.95, "mid-shot: all the way back")
	check_near(float(vm_s.slide_back(0.0, true, -1.0)), 1.0, "empty: locked back")
	check_near(float(vm_s.slide_back(0.0, true, 0.95)), 0.0, "the reload's end sends it home")


func test_the_pack_guns_parts_that_cycle_are_found() -> void:
	var vm_s: Script = load("res://scenes/range/viewmodel.gd")
	for name: String in ["1911", "M14"]:
		var holder := Node3D.new()
		var gun: Node3D = ClassicGun.instantiate(name)
		holder.add_child(gun)
		var s: Dictionary = vm_s._find_slide(holder)
		check(not s.is_empty() and (s["bones"] as Array).size() >= 1, "%s: a part that runs back" % name)
		if not s.is_empty():
			check_near(float(s["travel"]), 0.028 if name == "1911" else 0.075, "%s: its travel" % name)
		holder.free()
