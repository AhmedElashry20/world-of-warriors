extends TestCase
## Crouched and still the soldier is on one knee (PUBG's and CoD's crouch): the back knee set down
## on the ground under the hip, the shin back along the ground, the hips and head where they were.


func test_kneel_targets() -> void:
	var thigh := 0.45
	var shin := 0.44
	var hip := Vector3(0.1, 0.52, 0.0)
	var t: Array = SoldierModel.kneel_targets(hip, thigh, shin)
	var knee: Vector3 = t[0]
	var ankle: Vector3 = t[1]
	check(is_equal_approx(knee.y, SoldierModel.KNEEL_KNEE_Y), "the knee on the ground (%.2f)" % knee.y)
	check(knee.z < hip.z and hip.z - knee.z <= SoldierModel.KNEEL_KNEE_AHEAD + 0.001, "the knee a little ahead of the hip")
	check(hip.distance_to(knee) <= thigh + 0.001, "the knee within the thigh's reach (%.3f)" % hip.distance_to(knee))
	check(ankle.z > knee.z + 0.3 and ankle.distance_to(knee) <= shin + 0.001, "the shin back along the ground")
	check(is_equal_approx(knee.x, hip.x) and is_equal_approx(ankle.x, hip.x), "the leg straight under the hip, not crossed")
	# A hip too high for the knee to reach the ground: the thigh straight down, the knee off it.
	var high: Array = SoldierModel.kneel_targets(Vector3(0.0, 0.9, 0.0), thigh, shin)
	check(is_equal_approx(Vector3(high[0]).y, 0.9 - thigh), "a high hip: the knee as low as the thigh reaches")
