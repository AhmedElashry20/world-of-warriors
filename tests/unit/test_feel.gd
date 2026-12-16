extends TestCase
## The movement's feel (the owner's S.T.A.L.K.E.R. 2 clip, 2026-10-30): the weapon trails the
## view's turn on a spring and settles, breathes standing still, and the view rolls into a turn.


## Runs the sway spring at `fps` through a turn at `rate` rad/s for `turn` seconds, then still
## for `rest` seconds. Returns [sway at the end of the turn, the most it swung past rest after].
func _sway_run(fps: float, rate: float, turn: float, rest: float) -> Array:
	var dt := 1.0 / fps
	var s := Vector2.ZERO
	var v := Vector2.ZERO
	var t := 0.0
	while t < turn:
		var r := Viewmodel.sway_step(s, v, Viewmodel.sway_target(Vector2(rate, 0.0), 0.0), dt)
		s = r[0]
		v = r[1]
		t += dt
	var at_stop := s
	var past := 0.0
	t = 0.0
	while t < rest:
		var r := Viewmodel.sway_step(s, v, Viewmodel.sway_target(Vector2.ZERO, 0.0), dt)
		s = r[0]
		v = r[1]
		past = maxf(past, -s.x * signf(at_stop.x))
		t += dt
	return [at_stop, past, s]


func test_sway_trails_the_turn() -> void:
	# Turning right (yaw falling) at 2.4 rad/s for half a second.
	var r := _sway_run(60.0, -2.4, 0.5, 0.6)
	var at_stop: Vector2 = r[0]
	check(at_stop.x > 0.05, "turning right, the weapon is held back to the left (%.3f rad)" % at_stop.x)
	check(at_stop.x <= Viewmodel.SWAY_MAX + 0.0001, "never past its limit")
	check(float(r[1]) < at_stop.x * 0.2, "stopping, it swings past the middle a little (%.3f), no more than a fifth" % float(r[1]))
	check(absf((r[2] as Vector2).x) < 0.003, "and is back within 0.6 s (%.4f rad)" % (r[2] as Vector2).x)
	var left := _sway_run(60.0, 2.4, 0.5, 0.0)
	check((left[0] as Vector2).x < -0.05, "turning left, the other way")
	check_near(Viewmodel.sway_target(Vector2(100.0, 0.0), 0.0).length(), Viewmodel.SWAY_MAX, "a flick: at most its limit", 0.0001)
	check(Viewmodel.sway_target(Vector2(-2.4, 0.0), 1.0).x < Viewmodel.sway_target(Vector2(-2.4, 0.0), 0.0).x * 0.3, "aimed, a quarter of it")


func test_sway_same_at_any_frame_rate() -> void:
	# The same turn at 30, 60 and 120 frames a second ends in the same place (the spring steps).
	var a: Vector2 = _sway_run(30.0, -2.4, 0.5, 0.0)[0]
	var b: Vector2 = _sway_run(60.0, -2.4, 0.5, 0.0)[0]
	var c: Vector2 = _sway_run(120.0, -2.4, 0.5, 0.0)[0]
	check(absf(a.x - b.x) < 0.004 and absf(c.x - b.x) < 0.004, "30/60/120 fps: %.4f / %.4f / %.4f rad" % [a.x, b.x, c.x])


func test_breathing() -> void:
	var lo := 1.0
	var hi := -1.0
	for i in 400:
		var b := Viewmodel.breath(i * 0.01, 0.0, 0.0)
		lo = minf(lo, b.x)
		hi = maxf(hi, b.x)
	check(hi - lo > Viewmodel.BREATH_AMP * 1.8, "standing, the weapon rises and falls with each breath (%.4f rad)" % (hi - lo))
	check(hi - lo < 0.02, "gently (under 0.02 rad, about a degree)")
	check(absf(Viewmodel.breath(1.0, 0.0, 2.0).x) == 0.0, "walking: no breathing sway")
	check(absf(Viewmodel.breath(1.0, 1.0, 0.0).x) < absf(Viewmodel.breath(1.0, 0.0, 0.0).x) * 0.4, "aimed, a third of it")


func test_turn_roll() -> void:
	check(NetPlayer.turn_roll(2.0) > 0.0 and NetPlayer.turn_roll(-2.0) < 0.0, "the view rolls into the turn, each way")
	check_near(absf(NetPlayer.turn_roll(30.0)), NetPlayer.TURN_ROLL_MAX, "a fast turn: at most its limit (about a degree)", 0.0001)
	check_eq(NetPlayer.turn_roll(0.0), 0.0, "not turning: level")


## Crouched, a cook, a throw or a heal keeps the hands within an arm's reach of the shoulder (placed
## for standing, the cook's was 0.5 m out of reach: the arm stretched up and the grenade, held at
## the target, hung over the hand).
func test_arm_moves_reach_crouched() -> void:
	# The right shoulder standing (model space, about), the crouch's drop, and an arm's reach.
	var shoulder := Vector3(0.2, 1.45, 0.0)
	var reach := 0.68
	for arm in ["cook", "throw", "heal"]:
		var standing: Vector3 = SoldierModel.action_hands(arm, 0.0)[0]
		var crouched: Vector3 = SoldierModel.action_hands(arm, 1.0)[0]
		var low := shoulder - Vector3(0.0, SoldierModel.ARMS_CROUCH_DROP, 0.0)
		check(standing.distance_to(shoulder) <= reach, "%s standing: the hand within reach (%.2f m)" % [arm, standing.distance_to(shoulder)])
		check(crouched.distance_to(low) <= reach, "%s crouched: within reach too (%.2f m)" % [arm, crouched.distance_to(low)])
	check_eq(SoldierModel.action_hands("climb", 1.0)[0], SoldierModel.ACTION_HANDS["climb"][0], "a climb is not lowered")


## A jump seen from outside: the knees drawn up most over the top, the legs long leaving the ground
## and falling fast.
func test_jump_tuck_by_the_jumps_moment() -> void:
	var top := NetPlayer.jump_tuck(0.0)
	check(is_equal_approx(top, NetPlayer.JUMP_TUCK), "over the top: the knees drawn up most (%.2f)" % top)
	check(NetPlayer.jump_tuck(5.0) < top * 0.3 and NetPlayer.jump_tuck(-6.0) < top * 0.3, "leaving the ground and falling fast: the legs long (%.2f, %.2f)" % [NetPlayer.jump_tuck(5.0), NetPlayer.jump_tuck(-6.0)])
	check(NetPlayer.jump_tuck(2.0) < top and NetPlayer.jump_tuck(2.0) > NetPlayer.jump_tuck(4.0), "and in between, between")


## The muzzle's puff on phones: starts unseen and small, shows, swells and is gone by its life's end.
func test_muzzle_puff_swells_and_fades() -> void:
	var born := Viewmodel.puff_look(0.0)
	var young := Viewmodel.puff_look(0.12)
	var old := Viewmodel.puff_look(Viewmodel.PUFF_LIFE * 0.8)
	var gone := Viewmodel.puff_look(Viewmodel.PUFF_LIFE)
	check(born.y == 0.0 and young.y > 0.5, "unseen at the muzzle, shown a moment after (%.2f, %.2f)" % [born.y, young.y])
	check(old.x > young.x * 1.5 and old.y < young.y * 0.2, "it swells and thins (%.2f m, %.2f)" % [old.x, old.y])
	check(gone.y == 0.0, "gone by the end of its life")


func test_landing_clip_bends_the_knees_then_lets_go() -> void:
	check(SoldierModel.land_clip_weight(-1.0) == 0.0, "no landing: no landing clip")
	var early := SoldierModel.land_clip_weight(0.05)
	check(early > 0.8, "just touched down: the landing clip holds the legs (%.2f)" % early)
	check(SoldierModel.land_clip_weight(2.0) == 0.0, "long after: the legs are the walk's again")
	check(SoldierModel.land_clip_weight(0.7) < early, "and it fades before then")


func test_landing_strength_by_the_fall() -> void:
	check(NetPlayer.land_clip_strength(0.5) == 0.0, "a step down: no squat")
	var hop := NetPlayer.land_clip_strength(3.0)
	var drop := NetPlayer.land_clip_strength(8.0)
	check(hop > 0.4 and hop < drop, "a jump's landing bends less than a drop (%.2f, %.2f)" % [hop, drop])
	check(drop <= 1.0, "never past the clip")


func test_hit_clip_in_at_once_and_out_with_the_clip() -> void:
	check(SoldierModel.hit_clip_weight(-1.0, 0.33) == 0.0, "no hit: nothing")
	check(SoldierModel.hit_clip_weight(0.05, 0.33) == 1.0, "just hit: all of the clip's jerk")
	check(SoldierModel.hit_clip_weight(0.4, 0.33) == 0.0, "the clip over: nothing")


func test_hit_delta_settles_on_the_rest() -> void:
	var a := Animation.new()
	a.length = 0.3
	var t := a.add_track(Animation.TYPE_ROTATION_3D)
	a.track_set_path(t, NodePath("Skeleton3D:Bip01 Spine"))
	var settled := Quaternion(Vector3.UP, 0.2)
	a.rotation_track_insert_key(t, 0.0, Quaternion(Vector3.RIGHT, -0.5) * settled)
	a.rotation_track_insert_key(t, 0.3, settled)
	var rest := Quaternion(Vector3.FORWARD, 0.7)
	var d := SoldierModel.delta_clip(a, {"Bip01 Spine": rest, "Bip01 Head": rest})
	check(d.get_track_count() == 1, "only the bones the clip has")
	check(d.rotation_track_interpolate(0, 0.3).is_equal_approx(rest), "settled: no turn added (the rest)")
	var jerk := rest.inverse() * d.rotation_track_interpolate(0, 0.0)
	check(is_equal_approx(jerk.get_angle(), 0.5), "at the hit: the clip's own turn from where it settles (%.2f)" % jerk.get_angle())


func test_vault_clip_in_and_out_of_the_vault() -> void:
	check(SoldierModel.vault_clip_weight(-1.0) == 0.0 and SoldierModel.vault_clip_weight(1.0) == 0.0, "not vaulting: none")
	check(SoldierModel.vault_clip_weight(0.5) == 1.0, "over the top: all of it")
	check(SoldierModel.vault_clip_weight(0.03) < 0.5 and SoldierModel.vault_clip_weight(0.95) < 0.5, "eased in from the run and out to the landing")


func test_far_soldiers_animated_less_often() -> void:
	check(SoldierModel.anim_every(10.0 * 10.0) == 1 and SoldierModel.anim_every(40.0 * 40.0) == 2, "near every frame, past 25 m every other")
	check(SoldierModel.anim_every(80.0 * 80.0) == 3 and SoldierModel.anim_every(200.0 * 200.0) == 4, "past 60 m every third, past 120 m every fourth")
	for d: float in [10.0, 40.0, 80.0, 200.0]:
		check(RigCopy.every_for(d) == SoldierModel.anim_every(d * d) or d < 25.0 and RigCopy.every_for(d) == 1, "the drawn body posed as often as its clips advance (%d m)" % d)


func test_knocked_body_propped_up_head_raised() -> void:
	check(SoldierModel.downed_lift(0.0, 0.0, 0.0) == Vector2.ZERO, "not knocked: the lying pose as it was")
	var up := SoldierModel.downed_lift(0.0, 0.0, 1.0)
	check(up.x > 0.2 and up.y > 0.3, "knocked: the chest arched up off the ground and the head up (%s)" % up)
	check(SoldierModel.downed_lift(0.0, 0.0, 0.5).x < up.x, "eased in, not snapped")


func test_knocked_crawl_hand_pulls_in_step() -> void:
	check(SoldierModel.downed_stroke(1.0, 0.0) == Vector3.ZERO, "still: the hand stays where it lies")
	var ahead := SoldierModel.downed_stroke(PI * 0.5, 1.0)
	var back := SoldierModel.downed_stroke(PI * 1.5, 1.0)
	check(ahead.z < -0.1 and back.z > 0.1, "reaches ahead, then pulls back (%s, %s)" % [ahead, back])
	check(SoldierModel.downed_stroke(0.0, 1.0).y > 0.05 and SoldierModel.downed_stroke(PI, 1.0).y == 0.0, "lifted going ahead, on the ground pulling")


func test_dead_arms_let_go() -> void:
	check(Ragdoll.ARMS_DROP.y < -1.0 and is_zero_approx(Ragdoll.ARMS_DROP.x) and is_zero_approx(Ragdoll.ARMS_DROP.z), "killed, the arms start down (limp), not held out in the aim")


func test_far_soldiers_cast_no_shadow() -> void:
	check(not SoldierModel.shadow_off(20.0 * 20.0, false), "near: his shadow")
	check(SoldierModel.shadow_off(45.0 * 45.0, false), "far: none (a few pixels of it, a whole body drawn again)")
	var edge := SoldierModel.SHADOW_FROM - 1.0
	check(not SoldierModel.shadow_off(edge * edge, false) and SoldierModel.shadow_off(edge * edge, true), "held either side of the edge (no flicker walking along it)")


func test_nimr_eyes_and_lenses_apart_near_only() -> void:
	var n := NimrModel.instantiate()
	var body := n.find_child("NimrBody", true, false) as MeshInstance3D
	var detail := n.find_child("NimrDetail", true, false) as MeshInstance3D
	check(body != null and detail != null, "the body and its small detail apart")
	if body and detail:
		check(body.mesh.get_surface_count() == 1, "the body one surface (the atlas)")
		check(detail.mesh.get_surface_count() == 2, "only the eyes and the lenses in the detail")
		check(is_equal_approx(body.lod_bias, NimrModel.LOD_BIAS) and is_equal_approx(detail.lod_bias, NimrModel.LOD_BIAS), "levels of detail by his real size (the file is in cm)")
		var d := RenderingServer.mesh_get_surface(body.mesh.get_rid(), 0)
		check((d.get("lods", []) as Array).size() > 0, "the body keeps its levels of detail split off")
	check(SoldierModel.DETAIL_FAR < SoldierModel.SHADOW_FROM, "the eyes go before the shadow")
	n.free()


func test_punch_thrown_from_the_hips() -> void:
	check(SoldierModel.action_turn("punch", 0.0) == 0.0 and SoldierModel.action_lean("punch", 0.0) == 0.0, "in the guard: the chest square")
	check(SoldierModel.action_turn("punch", 1.0) > 0.2 and SoldierModel.action_turn("punch_l", 1.0) < -0.2, "the right punch turns the chest left (the right shoulder ahead), the left one right")
	check(SoldierModel.action_lean("punch_l", 1.0) < -0.05, "leaning in over the front foot")
	check(SoldierModel.action_turn("reload", 1.0) == 0.0 and SoldierModel.action_lean("reload", 1.0) == 0.0, "other moves unturned")


func test_weapon_put_away_hands_go_over_the_shoulder_into_the_guard() -> void:
	var pivot := Vector3(0.0, 1.4, 0.0)
	var start := SoldierModel.stow_hands(0.0)
	var mid := SoldierModel.stow_hands(0.5)
	var end := SoldierModel.stow_hands(1.0)
	check((start[0] as Vector3).is_equal_approx(SoldierModel.RIGHT_HAND - pivot) and (start[1] as Vector3).is_equal_approx(SoldierModel.LEFT_HAND - pivot), "from the grip")
	check((end[0] as Vector3).is_equal_approx(SoldierModel.FIST_RIGHT) and (end[1] as Vector3).is_equal_approx(SoldierModel.FIST_LEFT), "into the guard")
	check((mid[0] as Vector3).z > 0.1, "the right hand back over the shoulder on the way (%s)" % mid[0])
	check(SoldierModel.FIST_RIGHT.y > 0.1 and SoldierModel.FIST_LEFT.y > 0.1, "the guard up at the chin, above the aim pivot")


func test_swimming_treads_still_and_strokes_moving() -> void:
	check(SoldierModel.swim_stroke(0.0) == 0.0 and SoldierModel.swim_stroke(1.2) == 1.0, "still: treading water; at a swim: the stroke")
	check(SoldierModel.swim_sink(0.0, 0.0) == 0.0, "out of the water: not sunk")
	var tread := SoldierModel.swim_sink(1.0, 0.0)
	var stroke := SoldierModel.swim_sink(1.0, 1.2)
	check(tread > 0.8 and tread < 1.3, "treading: in to the shoulders (%.2f m)" % tread)
	check(stroke > 0.4 and stroke < tread, "swimming: lying along the surface, less deep (%.2f m)" % stroke)
	check(SoldierModel.swim_sink(0.5, 0.0) < tread * 0.6, "going in: eased, not dropped")
	check(ResourceLoader.exists(SoldierModel.UAL["swim"]) and ResourceLoader.exists(SoldierModel.UAL["tread"]), "the swim clips baked")


func test_far_soldiers_shadow_edge_by_tier() -> void:
	# On the low tier the edge comes nearer (Quality.soldier_shadow_from), held either side as well.
	var edge := Quality.soldier_shadow_from(Quality.LOW)
	check(edge < SoldierModel.SHADOW_FROM, "low: nearer")
	check(SoldierModel.shadow_off((edge + 1.0) * (edge + 1.0), false, edge), "low: past it none")
	check(not SoldierModel.shadow_off((edge - 1.0) * (edge - 1.0), false, edge) and SoldierModel.shadow_off((edge - 1.0) * (edge - 1.0), true, edge), "low: held either side")


func test_nimr_kit_left_off_not_drawn() -> void:
	var n := NimrModel.instantiate()
	var body := n.find_child("NimrBody", true, false) as MeshInstance3D
	var detail := n.find_child("NimrDetail", true, false) as MeshInstance3D
	# The atlas body keeps its one surface: the parts left off folded away in its shader, by the
	# kit on that soldier alone (nimr_atlas.gdshader); the lenses go from the detail.
	NimrModel.set_kit(n, 0, 0, 0)
	check(body.get_instance_shader_parameter("kit") == Vector4(0, 0, 0, 0), "no helmet, vest or pouches drawn")
	check(detail.mesh.get_surface_count() == 1, "the lenses left off with the helmet (%d)" % detail.mesh.get_surface_count())
	NimrModel.set_kit(n, 0, 1, 1)
	check(body.get_instance_shader_parameter("kit") == Vector4(1, 1, 0, 0) and detail.mesh.get_surface_count() == 2, "a helmet and a vest: only the pouches left off")
	var lods := RenderingServer.mesh_get_surface(body.mesh.get_rid(), 0)
	check((lods.get("lods", []) as Array).size() > 0, "the body keeps its levels of detail")
	check(body.get_surface_override_material(0) == NimrModel.atlas_material(), "every kit one shared material")
	NimrModel.set_team(n, 1)
	check(body.get_instance_shader_parameter("kit") == Vector4(2, 2, 0, 0) and body.get_instance_shader_parameter("team") == 1.0, "his full kit again, in team 1's colours")
	n.free()
