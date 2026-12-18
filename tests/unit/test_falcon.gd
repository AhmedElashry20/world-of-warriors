extends TestCase
## The falcon (FalconSim, docs/IDEAS.md 1): where it flies, how long, what it watches.


func _bird(from: Vector3, target: Vector3) -> FalconSim:
	var f := FalconSim.new()
	f.from = from
	f.target = target
	return f


func test_target_within_reach() -> void:
	var near := FalconSim.clamp_target(Vector3.ZERO, Vector3(30, 2, 40))
	check(near.is_equal_approx(Vector3(30, 2, 40)), "50 m off: the point itself")
	var far := FalconSim.clamp_target(Vector3.ZERO, Vector3(300, 5, 400))
	check(is_equal_approx(Vector2(far.x, far.z).length(), FalconSim.REACH), "500 m off: brought to REACH (%.0f m)" % Vector2(far.x, far.z).length())


func test_flies_out_then_circles() -> void:
	var f := _bird(Vector3(0, 1.9, 0), Vector3(60, 0, 0))
	check(f.position_at(0.0).is_equal_approx(Vector3(0, 1.9, 0)), "it leaves from the arm")
	check(not f.circling(0.5) and f.circling(f.out_time() + 1.0), "out first, then round the point")
	for k in 6:
		var p := f.position_at(f.out_time() + k * 2.7)
		check(is_equal_approx(Vector2(p.x - 60.0, p.z).length(), FalconSim.CIRCLE) and is_equal_approx(p.y, FalconSim.HEIGHT), "round the point, CIRCLE out and HEIGHT up (%s)" % p)
	check(f.done(f.out_time() + FalconSim.CIRCLE_TIME + 0.1) and not f.done(f.out_time() + 1.0), "gone after CIRCLE_TIME round it")
	var out_speed := f.position_at(0.6).distance_to(f.position_at(0.5)) / 0.1
	check(absf(out_speed - FalconSim.SPEED) < 0.5, "flies out at SPEED (%.1f m/s)" % out_speed)
	var c := f.out_time() + 3.0
	var soar := f.position_at(c + 0.1).distance_to(f.position_at(c)) / 0.1
	check(absf(soar - FalconSim.SOAR) < 0.3, "soars round at SOAR (%.1f m/s)" % soar)
	check(f.bank_at(0.5) == 0.0 and f.bank_at(c) > 0.5 and f.bank_at(c) <= FalconSim.MAX_BANK, "level out, banked round (%.2f rad)" % f.bank_at(c))


func test_a_bullet_brings_it_down() -> void:
	var bird := Vector3(0, 28, -40)
	var dir := (bird - Vector3(0, 1.6, 0)).normalized()
	var d := FalconSim.hit(Vector3(0, 1.6, 0), dir, bird, 300.0)
	check(absf(d - bird.distance_to(Vector3(0, 1.6, 0))) < 0.01, "aimed at it: hit at its distance (%.1f m)" % d)
	var wide := (bird + Vector3(1.0, 0, 0) - Vector3(0, 1.6, 0)).normalized()
	check(FalconSim.hit(Vector3(0, 1.6, 0), wide, bird, 300.0) < 0.0, "a metre wide: missed")
	check(FalconSim.hit(Vector3(0, 1.6, 0), dir, bird, 20.0) < 0.0, "out of the weapon's range: missed")
	check(FalconSim.hit(Vector3(0, 1.6, 0), -dir, bird, 300.0) < 0.0, "behind the shooter: missed")


func test_watches_the_open_ground_round_the_point() -> void:
	var clear := func(_a: Vector3, _b: Vector3) -> bool: return true
	var roofed := func(_a: Vector3, _b: Vector3) -> bool: return false
	var bird := Vector3(12, FalconSim.HEIGHT, 0)
	check(FalconSim.watches(Vector3.ZERO, bird, Vector3(30, 0, 10), clear), "in the open within SIGHT: seen")
	check(not FalconSim.watches(Vector3.ZERO, bird, Vector3(30, 0, 10), roofed), "under a roof: not seen")
	check(not FalconSim.watches(Vector3.ZERO, bird, Vector3(FalconSim.SIGHT + 5.0, 0, 0), clear), "past SIGHT: not seen")


func test_the_same_flight_everywhere() -> void:
	var f := _bird(Vector3(5, 2, -3), Vector3(-40, 1, 70))
	f.id = 7
	f.owner_id = 3
	f.team = 1
	f.tick = 4521
	var g := FalconSim.from_array(f.to_array())
	check(g.id == 7 and g.owner_id == 3 and g.team == 1 and g.tick == 4521, "who, whose side and when, as sent")
	for k in 5:
		var at := k * 3.1
		check(g.position_at(at).is_equal_approx(f.position_at(at)), "placed alike %.1f s after release" % at)
	check(not FalconSim.from_array([1, 2]).alive, "a bad message makes no bird")


## Each release draws a new bird from parts made once: its cry, its materials and its meshes (made
## anew each time, a release took 6 to 12 ms of the server's tick in Baghdad). Two birds share them.
func test_a_new_bird_reuses_the_first_ones_parts() -> void:
	var a := FalconModel.new(_bird(Vector3.ZERO, Vector3(40, 0, 0)))
	var t0 := Time.get_ticks_usec()
	var b := FalconModel.new(_bird(Vector3.ZERO, Vector3(-40, 0, 0)))
	var spent := Time.get_ticks_usec() - t0
	var cry_a: AudioStream = null
	var cry_b: AudioStream = null
	for n in a.get_children():
		if n is AudioStreamPlayer3D:
			cry_a = (n as AudioStreamPlayer3D).stream
	for n in b.get_children():
		if n is AudioStreamPlayer3D:
			cry_b = (n as AudioStreamPlayer3D).stream
	check(cry_a != null and cry_a == cry_b, "one cry for both")
	var meshes_a := a.find_children("*", "MeshInstance3D", true, false)
	var meshes_b := b.find_children("*", "MeshInstance3D", true, false)
	var same := meshes_a.size() == meshes_b.size() and meshes_a.size() > 0
	for i in mini(meshes_a.size(), meshes_b.size()):
		var ma := meshes_a[i] as MeshInstance3D
		var mb := meshes_b[i] as MeshInstance3D
		same = same and ma.mesh == mb.mesh and ma.material_override == mb.material_override
	check(same, "the same meshes and materials (%d parts)" % meshes_a.size())
	check(spent < 3000, "the second made in %d us (under 3 ms)" % spent)
	a.free()
	b.free()
