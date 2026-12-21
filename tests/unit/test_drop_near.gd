extends TestCase
## The near clip plane moved out high in the drop (the ground's layers' depths no longer tie from the
## sky), back to the eye's own near the ground.


func test_near_plane_follows_the_height_in_the_drop() -> void:
	check_near(NetPlayer.drop_near(0.0), NetPlayer.NEAR, "on the ground the eye's own", 0.0001)
	check_near(NetPlayer.drop_near(NetPlayer.DROP_NEAR_FROM), NetPlayer.NEAR, "still the eye's own at the start", 0.0001)
	var at_230 := NetPlayer.drop_near(230.0)
	check(at_230 > 0.25 and at_230 < 0.35, "about 30 cm at 230 m (%.3f)" % at_230)
	check_near(NetPlayer.drop_near(2000.0), NetPlayer.DROP_NEAR_MOST, "never past the most", 0.0001)
	check(NetPlayer.drop_near(120.0) < NetPlayer.drop_near(200.0), "higher, further out")


func test_third_person_clear_of_walls_moves_the_near_plane_out() -> void:
	check_near(NetPlayer.eye_near(false, 0.0, false, true), NetPlayer.TPP_NEAR, "third person, nothing near the camera: 12 cm", 0.0001)
	check_near(NetPlayer.eye_near(false, 0.0, false, false), NetPlayer.NEAR, "pulled in against a wall: the eye's own", 0.0001)
	check_near(NetPlayer.eye_near(false, 0.0, true, true), NetPlayer.NEAR, "hands drawn: the eye's own", 0.0001)
	check_near(NetPlayer.eye_near(true, 230.0, false, true), NetPlayer.drop_near(230.0), "in the drop: the drop's", 0.0001)
	check(NetPlayer.TPP_NEAR > NetPlayer.NEAR and NetPlayer.TPP_NEAR < 0.2, "between the eye's and the wall check's 0.2 m")
