extends TestCase
## The third-person camera by a wall (the tester, Dec 19: in Damascus by a mosque's wall the
## helmet and pack filled the screen): out to the shoulder first, then back; and too close behind
## the head, the first-person view.


func test_in_the_open_it_lands_where_the_one_line_did() -> void:
	var side := Vector3(0.75, 0.28, 0.0)
	var back := Vector3(0.0, 0.0, 4.0)
	var rid := PhysicsServer3D.space_create()
	PhysicsServer3D.space_set_active(rid, true)
	var space := PhysicsServer3D.space_get_direct_state(rid)
	var none: Array[RID] = []
	var got := NetPlayer.tpp_place(space, Vector3(0, 1.6, 0), side, back, none, Callable())
	check((got - (side + back)).length() < 0.001, "nothing in the way: shoulder plus back (%s)" % got)
	PhysicsServer3D.space_set_active(rid, false)
	PhysicsServer3D.free_rid(rid)


func test_too_close_behind_the_head_is_first_person() -> void:
	var fwd := Vector3.FORWARD
	check(NetPlayer.tpp_too_close(Vector3(0.1, 0.1, 0.4), fwd, false), "under 0.6 m out")
	check(NetPlayer.tpp_too_close(Vector3(0.1, 0.05, 1.2), fwd, false), "1.2 m straight behind the head")
	check(not NetPlayer.tpp_too_close(Vector3(0.7, 0.2, 1.2), fwd, false), "1.2 m back but off the shoulder")
	check(not NetPlayer.tpp_too_close(Vector3(0.75, 0.28, 4.0), fwd, false), "all the way out")
	check(NetPlayer.tpp_too_close(Vector3(0.0, 0.0, 1.7), fwd, true), "a little more room asked to go back")
	check(not NetPlayer.tpp_too_close(Vector3(0.0, 0.0, 1.7), fwd, false), "but not to come in")
