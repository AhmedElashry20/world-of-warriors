class_name ProneCrawl
extends SkeletonModifier3D
## Crawling on the belly (the owner: "prone, it moves as if swimming": the walk clip played on a
## body lying down, its legs kicking in the air). Lying, the soldier now holds the idle pose and
## this draws each knee up to the side in turn and pushes it back straight, the hips and back
## swaying a little with it, at a pace that follows the speed (`phase` advanced by the model).
## Runs before the hands' IK on the weapon.

const LEGS := [["Bip01 L Thigh", "Bip01 L Calf"], ["Bip01 R Thigh", "Bip01 R Calf"]]
const SPINE := "Bip01 Spine"
## How far a knee comes up (the thigh turned out on its length and swung out) and bends, at most.
const THIGH_TURN := 1.25
const THIGH_OUT := 0.55
const KNEE_BEND := 1.35
const SWAY := 0.14
## Lying still (`rest`): the legs a little apart and turned out, the feet's insides to the ground,
## as a soldier lies to shoot (not side by side and straight, like a plank).
const REST_SPLAY := 0.2
const REST_TURN := 0.5

## 0..1: how much of it shows (0: off); the crawl's phase (radians).
var amount := 0.0
var phase := 0.0
## 0..1: how far he lies settled (the legs apart and turned out); the stroke's lift takes over from it.
var rest := 0.0


func _process_modification() -> void:
	var frame_t0 := Time.get_ticks_usec()
	_modify_timed()
	FrameCost.add("mod: crawl", frame_t0)


func _modify_timed() -> void:
	var sk := get_skeleton()
	if sk == null or (amount <= 0.0 and rest <= 0.0):
		return
	var model: Node3D = sk.get_parent()
	while model and not model.has_method("animate"):
		model = model.get_parent()
	if model == null:
		return
	var to_sk := sk.global_transform.basis.inverse()
	var right: Vector3 = (to_sk * model.global_basis.x).normalized()
	var up: Vector3 = (to_sk * model.global_basis.y).normalized()
	for k in 2:
		# One leg drawn up while the other lies straight, then the other.
		var lift := maxf(sin(phase + k * PI), 0.0) * amount
		var side := -1.0 if k == 0 else 1.0
		var thigh := sk.find_bone(LEGS[k][0])
		var calf := sk.find_bone(LEGS[k][1])
		if thigh < 0 or calf < 0:
			continue
		var settled := rest * (1.0 - lift)
		if settled > 0.0:
			var bk: Vector3 = (to_sk * model.global_basis.z).normalized()
			var rp := sk.get_bone_global_pose(thigh)
			rp.basis = Basis(bk, side * REST_SPLAY * settled) * Basis(up, -side * REST_TURN * settled) * rp.basis
			sk.set_bone_global_pose(thigh, rp)
		if lift <= 0.0:
			continue
		# Turned out on its own length (the knee to the side), out from the hip, and the knee bent
		# about its turned hinge: the knee comes up along the ground beside the body (forward, as
		# first tried, drove it into the ground under a body lying face down).
		var back: Vector3 = (to_sk * model.global_basis.z).normalized()
		var turn_out := Basis(up, -side * THIGH_TURN * lift)
		var swing_out := Basis(back, side * THIGH_OUT * lift)
		var tp := sk.get_bone_global_pose(thigh)
		tp.basis = swing_out * turn_out * tp.basis
		sk.set_bone_global_pose(thigh, tp)
		var hinge: Vector3 = swing_out * turn_out * right
		var cp := sk.get_bone_global_pose(calf)
		cp.basis = Basis(hinge.normalized(), -KNEE_BEND * lift) * cp.basis
		sk.set_bone_global_pose(calf, cp)
	var spine := sk.find_bone(SPINE)
	if spine >= 0:
		var sp := sk.get_bone_global_pose(spine)
		sp.basis = Basis(up, sin(phase) * SWAY * amount) * sp.basis
		sk.set_bone_global_pose(spine, sp)
