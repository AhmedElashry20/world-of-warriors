class_name TurnTwist
extends SkeletonModifier3D
## Turning on the spot (the owner, Nov 1: "natural, not like a robot"): a body standing still that
## looks round turns its chest first, the feet staying put, until the twist grows past what the
## waist gives and the feet step round after it. The legs' clip has no turn, so this turns the
## spine after the clips play: `twist` radians (positive: the chest to the left of the hips),
## shared out over the spine's bones. Runs first, so the hands' IK on the weapon works on the
## turned chest. Presentation only.

const SPINE := ["Bip01 Spine", "Bip01 Spine1", "Bip01 Spine2"]
const SHARES := [0.3, 0.35, 0.35]

var twist := 0.0


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or absf(twist) < 0.001:
		return
	var model: Node3D = sk.get_parent()
	while model and not model.has_method("animate"):
		model = model.get_parent()
	var up: Vector3 = (sk.global_transform.basis.inverse() * (model.global_basis.y if model else Vector3.UP)).normalized()
	for i in SPINE.size():
		var b := sk.find_bone(SPINE[i])
		if b < 0:
			continue
		var pose := sk.get_bone_global_pose(b)
		pose.basis = Basis(up, twist * float(SHARES[i])) * pose.basis
		sk.set_bone_global_pose(b, pose)
