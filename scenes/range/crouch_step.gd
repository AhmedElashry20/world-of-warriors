class_name CrouchStep
extends SkeletonModifier3D
## Walking crouched (the owner: "crouched, it moves as if sliding"): there is no crouch-walk clip
## (Rocketbox has crouch idle, in and out only), and the crouch idle laid over the walk held the
## feet still. So the walk plays on; this lowers the pelvis by `drop` metres, after noting where
## the walk puts each foot, and the two leg IKs after it put the feet back there: the knees bend
## and the feet still step. Runs before the hands' IK on the weapon, which goes down with the body.

const FEET := ["Bip01 L Foot", "Bip01 R Foot"]
const PELVIS := "Bip01 Pelvis"
const SPINE := "Bip01 Spine"
## How far the back leans forward over a full drop (radians), as a crouched walk carries it.
const LEAN := 0.25

## Metres the body is lowered (0: nothing done, the legs' IKs off), and the drop that is "full".
var drop := 0.0
var full_drop := 0.32
## Where each foot is to stay (the leg IKs' targets).
var targets: Array[Marker3D] = []


func _process_modification() -> void:
	var frame_t0 := Time.get_ticks_usec()
	_modify_timed()
	FrameCost.add("mod: crouch step", frame_t0)


func _modify_timed() -> void:
	var sk := get_skeleton()
	if sk == null or drop <= 0.0 or targets.size() < 2:
		return
	for k in 2:
		var foot := sk.find_bone(FEET[k])
		if foot >= 0:
			targets[k].global_position = sk.global_transform * sk.get_bone_global_pose(foot).origin
	var pelvis := sk.find_bone(PELVIS)
	if pelvis < 0:
		return
	var to_sk := sk.global_transform.basis.inverse()
	var pose := sk.get_bone_global_pose(pelvis)
	pose.origin += to_sk * Vector3(0.0, -drop, 0.0)
	sk.set_bone_global_pose(pelvis, pose)
	# The back leans forward about the body's right (the model's +X), the arms and head with it.
	var spine := sk.find_bone(SPINE)
	if spine >= 0:
		var model: Node3D = sk.get_parent()
		while model and not model.has_method("animate"):
			model = model.get_parent()
		var right: Vector3 = (to_sk * (model.global_basis.x if model else sk.global_basis.x)).normalized()
		var sp := sk.get_bone_global_pose(spine)
		sp.basis = Basis(right, -LEAN * drop / full_drop) * sp.basis
		sk.set_bone_global_pose(spine, sp)
