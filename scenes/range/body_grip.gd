class_name BodyGrip
extends SkeletonModifier3D
## A soldier seen from outside closes his fingers round what he holds. Runs on the body that is
## animated (the Rocketbox skeleton, Bip01 ...), after its clips: RigCopy then turns NIMR's fingers
## the same way. Presentation only.
## (Until Nov 27 the hands were as the clips leave them, open and flat: a soldier aiming held his
## rifle between two open palms, the left one's fingers straight up beside the handguard.)
##
## The body's finger bones: each runs along its own X, its joints bend about its own Z towards the
## palm (its Y), on both hands (the left is the right's mirror, axes and all).

## A finger's three joints, from the knuckle out, and the thumb's.
const JOINTS: Array[String] = ["", "1", "2"]
## The fingers closed round a grip (radians a joint, from the knuckle out); the forefinger of the
## right hand lies along the trigger guard, less bent; the thumb comes round a little.
const CURL: Array[float] = [0.95, 1.15, 0.7]
const TRIGGER: Array[float] = [0.3, 0.45, 0.3]
const THUMB: Array[float] = [0.25, 0.35, 0.3]
## Past this (m) from the eye the fingers are left alone: RigCopy does not copy them to NIMR
## beyond it (RigCopy.FINGERS_WITHIN), and a finger there is under a pixel.
const WITHIN := 8.0

## How far each hand is closed (0 as the clip leaves it .. 1 round a grip).
var right := 0.0
var left := 0.0
## Per hand ("R", "L"): [bone, its rest turn, its bend closed] for each joint.
var _joints := {}


## A joint's bend closed (radians): `finger` 0 the thumb .. 4 the little finger, `joint` 0 the
## knuckle .. 2 the last, on the right hand or the left.
static func bend(finger: int, joint: int, right_hand: bool) -> float:
	if finger == 0:
		return THUMB[joint]
	if finger == 1 and right_hand:
		return TRIGGER[joint]
	return CURL[joint]


func setup(skel: Skeleton3D) -> void:
	for side: String in ["R", "L"]:
		var list: Array = []
		for finger in 5:
			for joint in 3:
				var bone := skel.find_bone("Bip01 %s Finger%d%s" % [side, finger, JOINTS[joint]])
				if bone >= 0:
					list.append([bone, skel.get_bone_rest(bone).basis.get_rotation_quaternion(), bend(finger, joint, side == "R")])
		_joints[side] = list


func _process_modification() -> void:
	if right <= 0.0 and left <= 0.0:
		return
	var skel := get_skeleton()
	if skel == null or not skel.is_inside_tree():
		return
	var cam := skel.get_viewport().get_camera_3d()
	if cam and cam.global_position.distance_squared_to(skel.global_position) > WITHIN * WITHIN:
		return
	var frame_t0 := Time.get_ticks_usec()
	for side: String in _joints:
		var closed := right if side == "R" else left
		if closed <= 0.0:
			continue
		for j: Array in _joints[side]:
			var want: Quaternion = (j[1] as Quaternion) * Quaternion(Vector3.BACK, float(j[2]))
			skel.set_bone_pose_rotation(j[0], want if closed >= 1.0 else skel.get_bone_pose_rotation(j[0]).slerp(want, closed))
	FrameCost.add("mod: body grip", frame_t0)
