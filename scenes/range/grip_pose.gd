class_name GripPose
extends SkeletonModifier3D
## Runs after the arm IK: turns each hand to its target's orientation (target +Y = from wrist
## along the fingers, target +X = the hand bone's local +X) and curls the fingers and thumb round
## the grip. Presentation only.

## One entry per hand: {"bone": int, "target": Node3D, "fingers": PackedInt32Array,
## "thumb": PackedInt32Array, "curl": float, "thumb_curl": float}
var hands: Array = []


func add_hand(skel: Skeleton3D, hand: String, fingers: PackedStringArray, thumb: PackedStringArray, target: Node3D, curl: float, thumb_curl: float) -> void:
	var f := PackedInt32Array()
	for n in fingers:
		f.append(skel.find_bone(n))
	var t := PackedInt32Array()
	for n in thumb:
		t.append(skel.find_bone(n))
	hands.append({"bone": skel.find_bone(hand), "target": target, "fingers": f, "thumb": t, "curl": curl, "thumb_curl": thumb_curl})


func _process_modification() -> void:
	var skel := get_skeleton()
	if skel == null:
		return
	var inv := skel.global_transform.affine_inverse()
	for h: Dictionary in hands:
		var target: Node3D = h["target"]
		if target == null or not target.is_inside_tree():
			continue
		var i: int = h["bone"]
		var pose := skel.get_bone_global_pose(i)
		pose.basis = (inv * target.global_transform).basis.orthonormalized()
		skel.set_bone_global_pose(i, pose)
		for b in h["fingers"]:
			_curl(skel, b, h["curl"])
		for b in h["thumb"]:
			_curl(skel, b, h["thumb_curl"])


func _curl(skel: Skeleton3D, bone: int, angle: float) -> void:
	if bone < 0:
		return
	var rest := skel.get_bone_rest(bone).basis.get_rotation_quaternion()
	skel.set_bone_pose_rotation(bone, rest * Quaternion(Vector3.RIGHT, angle))
