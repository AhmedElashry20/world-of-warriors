extends TestCase
## Falling free out of the plane, seen from outside (SoldierModel.fall, 2026-11-27): a skydiver's
## box position on the body NetPlayer tips belly-down, not the standing pose tipped over (arms out
## like a cross, the legs in a walking stride).

## The soldier's arms reach about this far from the shoulder to the wrist (the Rocketbox body's
## upper arm and forearm), and its shoulders are about here (the model's frame).
const ARM := 0.56
const RIGHT_SHOULDER := Vector3(0.2, 1.4, -0.03)
## Its legs: thigh and shin together, and the right hip.
const LEG := 0.82
const RIGHT_HIP := Vector3(0.09, 0.9, -0.02)


func test_a_place_is_mirrored_to_the_other_side() -> void:
	check(SoldierModel.mirrored(Vector3(0.5, 1.2, -0.3)).is_equal_approx(Vector3(-0.5, 1.2, -0.3)), "only X turns over")
	check(SoldierModel.mirrored(SoldierModel.mirrored(SoldierModel.FALL_RIGHT_HAND)).is_equal_approx(SoldierModel.FALL_RIGHT_HAND), "twice: back where it was")


func test_the_arms_are_in_the_box_position() -> void:
	var hand := SoldierModel.FALL_RIGHT_HAND
	# Out to the side and up beside the head, a little ahead: the forearm up from a bent elbow.
	check(hand.x > 0.45 and hand.x < 0.7, "the hand out to the side (%.2f m)" % hand.x)
	check(hand.y > RIGHT_SHOULDER.y + 0.1, "above the shoulder, by the head (%.2f m up)" % hand.y)
	check(hand.z < 0.0, "a little to his front")
	var reach := hand.distance_to(RIGHT_SHOULDER)
	check(reach < ARM * 0.95, "nearer the shoulder than the arm reaches: the elbow bends (%.2f of %.2f m)" % [reach, ARM])
	check(reach > ARM * 0.6, "but not folded up against him")
	# The elbow drawn out to the side, not down by the ribs.
	var pole := SoldierModel.FALL_RIGHT_ELBOW_POLE
	check(pole.x > 1.0 and absf(pole.y - RIGHT_SHOULDER.y) < 0.2, "the elbow drawn out level with the shoulder")


func test_the_legs_are_bent_with_the_feet_up_behind() -> void:
	var foot := SoldierModel.FALL_RIGHT_FOOT
	check(foot.z > 0.2, "the foot behind him (up, when he is belly-down: %.2f m)" % foot.z)
	check(foot.y > 0.4 and foot.y < 0.75, "at about the knee's height, not under him")
	var reach := foot.distance_to(RIGHT_HIP)
	check(reach < LEG * 0.7, "the knee well bent (%.2f of %.2f m)" % [reach, LEG])
	check(foot.x > 0.15 and foot.x < 0.35, "the legs a little apart, side by side")
	var knee := SoldierModel.FALL_RIGHT_KNEE_POLE
	check(knee.z < -0.5, "the knee drawn to his front (the ground's way, belly-down)")
	check(knee.x >= foot.x, "and not across the other leg")


func test_the_chest_arches_back() -> void:
	# The bend is the one looking up gives (SoldierModel.look_bend: + up); falling free it is an arch
	# whatever the look (looking down 0.9 rad it bent forward 0.36).
	check(SoldierModel.FALL_ARCH > 0.15 and SoldierModel.FALL_ARCH < 0.45, "an arch back (%.2f rad)" % SoldierModel.FALL_ARCH)
	check(SoldierModel.look_bend(-0.9, false, 0.0) < 0.0, "looking down alone would bend him forward")
