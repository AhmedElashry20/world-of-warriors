extends TestCase
## The pistols in the hands at the hip (Viewmodel.pistol_hip, pistol_hands, 2026-11-27): placed by
## the right wrist, turned in so the pistol's side shows over both hands; a machine pistol held by
## its grip behind the trigger, the other hand round its magazine.

## The pack's bones (the gun's own frame, its muzzle along -Z; tools printed them, Nov 27).
const M1911 := {"mag": Vector3(0.0, -0.001, -0.002), "trigger": Vector3(0.0, 0.025, -0.045), "sight": Vector3(0.0, 0.088, -0.167)}
const TEC9 := {"mag": Vector3(0.0, -0.029, -0.123), "trigger": Vector3(0.0, 0.052, -0.065), "sight": Vector3(0.0, 0.114, -0.253)}
## The weapon in the hands is drawn in a 64 degree upright view: a point this far under the line of
## sight for each metre ahead is on the screen's lower edge.
const EDGE := 0.6249


func test_hip_is_set_by_the_wrist() -> void:
	var turn := Basis.from_euler(Viewmodel.PISTOL_HIP_ROT)
	for gun: Dictionary in [M1911, TEC9]:
		var hands := Viewmodel.pistol_hands(gun["mag"], gun["trigger"])
		var hip := Viewmodel.pistol_hip(hands[0])
		check((hip + turn * hands[0]).is_equal_approx(Viewmodel.PISTOL_HIP_WRIST), "the right wrist is at the same place before the eye, whatever the pistol")
		# Its front sight under the line of sight and to the right of it, ahead of the eye.
		var sight: Vector3 = hip + turn * (gun["sight"] as Vector3)
		check(sight.z < -0.3 and sight.y < -0.03 and sight.x > 0.0, "its front sight ahead, under the line of sight (%s)" % sight)
		check(-sight.y / -sight.z < EDGE * 0.4, "and well above the screen's lower edge")
	var wrist := Viewmodel.PISTOL_HIP_WRIST
	var slope := -wrist.y / -wrist.z
	check(slope > EDGE and slope < EDGE * 1.2, "the wrist just under the screen's lower edge: the hand above it is in view (%.2f of %.2f)" % [slope, EDGE])
	check(wrist.x > 0.1, "to the right of the eye")
	check(Viewmodel.PISTOL_HIP_ROT.y > 0.25 and Viewmodel.PISTOL_HIP_ROT.y < 0.45, "turned in: its side shows")
	check(Viewmodel.PISTOL_HIP_ROT.z > 0.05, "and canted")


func test_a_machine_pistol_is_held_by_its_grip() -> void:
	var pistol := Viewmodel.pistol_hands(M1911["mag"], M1911["trigger"])
	check(pistol[0].is_equal_approx((M1911["mag"] as Vector3) + Vector3(0.02, -0.035, 0.07)), "a pistol: the right wrist behind its magazine's well")
	check(pistol[1].distance_to(pistol[0]) < 0.08, "the left hand on the right's")
	var machine := Viewmodel.pistol_hands(TEC9["mag"], TEC9["trigger"])
	var trigger := TEC9["trigger"] as Vector3
	var mag := TEC9["mag"] as Vector3
	check(machine[0].z > trigger.z + 0.08 and machine[0].y < trigger.y, "a machine pistol: the right wrist behind and under its trigger, at the grip")
	check(machine[0].z > mag.z + 0.12, "not on its magazine (the hand was put there)")
	check(absf(machine[1].z - mag.z) < 0.06 and machine[1].x < 0.0, "the left hand round the magazine, from the left")
	check(machine[1].z < machine[0].z - 0.08, "ahead of the right")
	# The same distance from the trigger to the wrist as on a pistol: the same hand.
	var on_pistol := pistol[0] - (M1911["trigger"] as Vector3)
	check((machine[0] - trigger).is_equal_approx(on_pistol), "the wrist as far behind and under the trigger as a pistol's")
