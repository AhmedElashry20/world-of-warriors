extends TestCase
## The weapons a soldier carries when they are not in his hands (CarriedGuns, 2026-11-27): which
## is where, by what is in the hands; where each place is on his body; and, seen from outside, his
## fingers closed round what he holds (BodyGrip) and the shotgun held with its butt in the shoulder
## (SoldierModel.SHOTGUN_CENTRE and its hands).

const RIFLE := 0
const PISTOL := 1
const SHOTGUN := 3


func test_what_is_not_in_the_hands_is_carried() -> void:
	# The long gun in the hands: the pistol in its holster, nothing on the back.
	var p := CarriedGuns.places(0, RIFLE, -1, true, false)
	check_eq(p["holster"], PISTOL, "the rifle in the hands: the pistol in its holster")
	check(p["right"] == -1 and p["left"] == -1, "and nothing on the back")
	# The pistol out: the long gun down the back, the holster empty.
	p = CarriedGuns.places(1, RIFLE, -1, true, false)
	check_eq(p["right"], RIFLE, "the pistol in the hands: the rifle on the back")
	check_eq(p["holster"], -1, "and the holster empty")
	# Two long guns (one picked up): the one not in the hands on the back, each on its own side.
	p = CarriedGuns.places(0, RIFLE, SHOTGUN, true, false)
	check(p["right"] == -1 and p["left"] == SHOTGUN and p["holster"] == PISTOL, "the first long gun in the hands: the second on the left of the back (%s)" % p)
	p = CarriedGuns.places(2, RIFLE, SHOTGUN, true, false)
	check(p["right"] == RIFLE and p["left"] == -1 and p["holster"] == PISTOL, "the second in the hands: the first on the right, where it is whenever it is carried (%s)" % p)
	p = CarriedGuns.places(1, RIFLE, SHOTGUN, true, false)
	check(p["right"] == RIFLE and p["left"] == SHOTGUN and p["holster"] == -1, "the pistol in the hands: both long guns on the back (%s)" % p)
	# Nothing in the hands (falling, under the canopy, down, in a seat): all of them carried.
	p = CarriedGuns.places(0, RIFLE, SHOTGUN, true, true)
	check(p["right"] == RIFLE and p["left"] == SHOTGUN and p["holster"] == PISTOL, "nothing in the hands: every weapon is on him (%s)" % p)
	# No pistol at all, and a second gun's slot asked for with none carried: the first is in the hands.
	p = CarriedGuns.places(1, RIFLE, -1, false, false)
	check(p["right"] == -1 and p["holster"] == -1, "without a pistol the long gun stays in the hands (%s)" % p)
	p = CarriedGuns.places(2, RIFLE, -1, true, false)
	check(p["right"] == -1 and p["left"] == -1 and p["holster"] == PISTOL, "the second gun's slot with no second gun: the first is in the hands (%s)" % p)
	# Never the same weapon in the hands and on the body, whatever is asked.
	for slot in 3:
		for second: int in [-1, SHOTGUN]:
			p = CarriedGuns.places(slot, RIFLE, second, true, false)
			var held := second if slot == 2 and second >= 0 else (PISTOL if slot == 1 else RIFLE)
			check(p["right"] != held and p["left"] != held and p["holster"] != held, "what is in the hands is not also carried (slot %d, second %d)" % [slot, second])


func test_a_model_is_named_by_what_draws_it() -> void:
	check_eq(CarriedGuns.key(null), "", "no weapon: no model")
	check_eq(CarriedGuns.key(load("res://data/weapons/rifle.tres")), "carbine", "the rifle: the carbine")
	check_eq(CarriedGuns.key(load("res://data/weapons/shotgun.tres")), "Shotgun", "the shotgun: ours")
	check_eq(CarriedGuns.key(load("res://data/weapons/pistol.tres")), "1911", "the pistol: the pack's")
	check_eq(CarriedGuns.key(load("res://data/weapons/dmr.tres")), "M14|scope", "the marksman rifle: the pack's, with its scope")


func test_a_long_gun_is_down_the_back_beside_the_pack() -> void:
	for place: String in ["back_right", "back_left"]:
		var t := CarriedGuns.rest(place)
		var muzzle := t.basis * Vector3.FORWARD
		var top := t.basis * Vector3.UP
		check(muzzle.y < -0.95, "%s: its muzzle down (%s)" % [place, muzzle])
		check(top.z < -0.9, "its top against him, the grip and the magazine away from him")
		check(t.origin.z > 0.15 and t.origin.z < 0.3, "behind him, no deeper than the pack (%.2f m)" % t.origin.z)
		# Its butt at about the neck's height, its muzzle clear of the knee, for a gun 0.84 to 1.02 m long.
		check(t.origin.y + 0.51 < 1.68 and t.origin.y - 0.51 > 0.5, "from the thigh to the shoulder (its middle %.2f m up)" % t.origin.y)
		check(t.basis.is_equal_approx(t.basis.orthonormalized()), "not stretched")
	var right := CarriedGuns.rest("back_right")
	var left := CarriedGuns.rest("back_left")
	check(right.origin.x > 0.0 and is_equal_approx(left.origin.x, -right.origin.x), "one on each side of the back")
	# Its butt leans out over its own shoulder.
	check((right.basis * Vector3.BACK).x > 0.02 and (left.basis * Vector3.BACK).x < -0.02, "each butt out over its own shoulder")
	# Clear of the pack's side, whatever its size (the pack is 0.35 m wide, 0.82 and 1.2 times that
	# at its smallest and its largest: Gear, SoldierModel.set_kit); beside the spine with none.
	var half := 0.175
	var widths := {1: 0.82, 2: 1.0, 3: 1.2, -1: 1.0}
	for pack: int in widths:
		var x := CarriedGuns.rest("back_right", pack).origin.x
		check(x > half * float(widths[pack]) + 0.02, "clear of a pack of level %d (%.3f m out for %.3f)" % [pack, x, half * float(widths[pack])])
		check(x < 0.26, "and not out past the shoulder")
	check(CarriedGuns.rest("back_right", 0).origin.x < CarriedGuns.rest("back_right", 1).origin.x, "nearer the spine with no pack")
	check(CarriedGuns.rest("back_right", 3).origin.x > CarriedGuns.rest("back_right", 2).origin.x, "further out beside the largest")
	check(is_equal_approx(CarriedGuns.rest("holster", 3).origin.x, CarriedGuns.rest("holster", 0).origin.x), "the holster is where it is, pack or no pack")


func test_the_pistol_is_in_a_holster_on_the_right_thigh() -> void:
	var t := CarriedGuns.rest("holster")
	check(t.origin.x > 0.2 and t.origin.x < 0.3, "outside the right thigh (%.3f m out)" % t.origin.x)
	check(t.origin.y > 0.6 and t.origin.y < 0.9, "between the hip and the knee (%.2f m up)" % t.origin.y)
	check((t.basis * Vector3.FORWARD).y < -0.95, "its muzzle down")
	var grip := t.basis * Vector3.DOWN
	check(grip.z > 0.9, "its grip to the rear, where the hand comes down on it (%s)" % grip)
	check(grip.y > 0.05 and (t.basis * Vector3.FORWARD).z > 0.05, "canted: the grip a little up, the muzzle a little to the rear")
	check(CarriedGuns.PLACES["holster"]["bone"] == "CC_Base_R_Thigh", "it goes with the thigh")
	check(CarriedGuns.PLACES["back_right"]["bone"] == CarriedGuns.PLACES["back_left"]["bone"], "and the long guns with the back")
	check(CarriedGuns.FAR_PISTOL < CarriedGuns.FAR_LONG, "a holstered pistol is let go of sooner than a long gun, far off")


func test_the_fingers_close_round_a_grip() -> void:
	for finger in range(1, 5):
		for joint in 3:
			check(BodyGrip.bend(finger, joint, false) > 0.6, "a finger's joint is well bent (finger %d, joint %d)" % [finger, joint])
	for joint in 3:
		check(BodyGrip.bend(1, joint, true) < BodyGrip.bend(2, joint, true), "the right forefinger, along the trigger guard, less than the others")
		check(is_equal_approx(BodyGrip.bend(1, joint, false), BodyGrip.bend(2, joint, false)), "the left forefinger as the rest")
		check(BodyGrip.bend(0, joint, true) > 0.0 and BodyGrip.bend(0, joint, true) < BodyGrip.bend(2, joint, true), "the thumb comes round a little")
	var total := 0.0
	for joint in 3:
		total += BodyGrip.bend(2, joint, true)
	check(total > 2.4 and total < 3.3, "closed round a grip, not into a fist's knot (%.2f rad over the three joints)" % total)
	check(is_equal_approx(BodyGrip.WITHIN, RigCopy.FINGERS_WITHIN), "as far as the fingers are copied to the body that is drawn")


func test_the_shotgun_is_held_with_its_butt_in_the_shoulder() -> void:
	var parent := Node3D.new()
	var g := ShotgunModel.build(parent)
	var centre := SoldierModel.SHOTGUN_CENTRE
	var butt_z := centre.z + 0.464
	check(butt_z < SoldierModel.SHOULDER.z + 0.08, "its butt is in the shoulder (%.3f m behind his middle, the shoulder %.2f)" % [butt_z, SoldierModel.SHOULDER.z])
	check(butt_z > SoldierModel.SHOULDER.z - 0.02, "not out ahead of it")
	# The right wrist behind and under the pistol grip: the hand comes up round it.
	var grip := centre + (g["grip"] as Vector3)
	var right := SoldierModel.SHOTGUN_RIGHT_HAND
	check(right.z > grip.z and right.y < grip.y and right.distance_to(grip) < 0.09, "the right wrist behind and under its grip (%s for %s)" % [right, grip])
	# The left wrist under the pump, within its length.
	var pump := centre + (g["fore"] as Vector3)
	var left := SoldierModel.SHOTGUN_LEFT_HAND
	check(left.y < pump.y and absf(left.z - pump.z) < 0.09 and left.distance_to(pump) < 0.1, "the left wrist under its pump (%s for %s)" % [left, pump])
	check(left.z < SoldierModel.LEFT_HAND.z - 0.05, "further forward than on the rifle's handguard")
	# The loading port, where the left hand brings each shell: under the receiver, behind the pump.
	var port := centre + SoldierModel.SHOTGUN_PORT
	check(port.y < centre.y - 0.05 and port.z > pump.z + 0.1, "the shells go in under the receiver, behind the pump")
	parent.free()
