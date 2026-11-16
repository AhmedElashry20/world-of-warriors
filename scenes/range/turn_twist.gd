class_name TurnTwist
extends SkeletonModifier3D
## Turning on the spot (the owner, Nov 1: "natural, not like a robot"): a body standing still that
## looks round turns its chest first, the feet staying put, until the twist grows past what the
## waist gives and the feet step round after it. The legs' clip has no turn, so this turns the
## spine after the clips play: `twist` radians (positive: the chest to the left of the hips),
## shared out over the spine's bones. Runs first, so the hands' IK on the weapon works on the
## turned chest. Presentation only.
##
## `bend` (radians, positive: leaning back to look up) does the same for the look's pitch: a body
## aiming up or down bends at the spine, not only at the arms (the chest stayed upright and only the
## rifle and arms swung, like a turret). Shared over the same bones, about the body's right axis.

const SPINE := ["Bip01 Spine", "Bip01 Spine1", "Bip01 Spine2"]
const SHARES := [0.3, 0.35, 0.35]

var twist := 0.0
var bend := 0.0
## Leaning round a corner (radians, positive: to the body's right): the spine bends sideways, the
## legs staying under the body (the whole body tipped over stiff from the feet, like a post).
var side := 0.0
## The head on its own (radians): `head_pitch` up +, `head_roll` towards the right shoulder +. Aiming,
## the cheek goes down onto the stock and the eye looks along the sight (it stayed upright, looking
## over the rifle, the eyes level whatever the aim).
var head_pitch := 0.0
var head_roll := 0.0
## The head turned back (radians, left +) against the chest's blading, so the face stays to the sight.
var head_yaw := 0.0
const HEAD := "Bip01 Head"


func _process_modification() -> void:
	var frame_t0 := Time.get_ticks_usec()
	_modify_timed()
	FrameCost.add("mod: twist", frame_t0)


func _modify_timed() -> void:
	var sk := get_skeleton()
	if sk == null or (absf(twist) < 0.001 and absf(bend) < 0.001 and absf(side) < 0.001 and absf(head_pitch) < 0.001 and absf(head_roll) < 0.001 and absf(head_yaw) < 0.001):
		return
	var model: Node3D = sk.get_parent()
	while model and not model.has_method("animate"):
		model = model.get_parent()
	var up: Vector3 = (sk.global_transform.basis.inverse() * (model.global_basis.y if model else Vector3.UP)).normalized()
	var right: Vector3 = (sk.global_transform.basis.inverse() * (model.global_basis.x if model else Vector3.RIGHT)).normalized()
	var ahead: Vector3 = (sk.global_transform.basis.inverse() * (-model.global_basis.z if model else Vector3.FORWARD)).normalized()
	for i in SPINE.size():
		var b := sk.find_bone(SPINE[i])
		if b < 0:
			continue
		var pose := sk.get_bone_global_pose(b)
		pose.basis = Basis(up, twist * float(SHARES[i])) * Basis(right, bend * float(SHARES[i])) * Basis(ahead, side * float(SHARES[i])) * pose.basis
		sk.set_bone_global_pose(b, pose)
	var h := sk.find_bone(HEAD)
	if h >= 0 and (absf(head_pitch) > 0.001 or absf(head_roll) > 0.001 or absf(head_yaw) > 0.001):
		var fwd: Vector3 = (sk.global_transform.basis.inverse() * (-model.global_basis.z if model else Vector3.FORWARD)).normalized()
		var pose := sk.get_bone_global_pose(h)
		pose.basis = Basis(up, head_yaw) * Basis(fwd, head_roll) * Basis(right, head_pitch) * pose.basis
		sk.set_bone_global_pose(h, pose)
