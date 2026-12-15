class_name RigCopy
extends Node
## Poses one skeleton like another every frame: the soldiers' animation, IK, crawl and ragdoll all
## work on the Rocketbox skeleton (Bip01 ...); a character on another rig (the owner's NIMR, on
## Character Creator's CC_Base ... bones) is drawn by turning each of its mapped bones as the
## matching Rocketbox bone turns from its rest, after first lining the two rests up (Rocketbox
## stands in a T, CC in an A: at rest each CC bone is swung onto the direction of its Rocketbox
## bone). The hips also move as the Rocketbox hips move, scaled by the legs' lengths. Bones not in
## MAP (twists, toes, face) keep their rest under their parent.

## Rocketbox bone -> CC bone, parents before children.
const MAP := [
	["Bip01 Pelvis", "CC_Base_Hip"], ["Bip01 Spine", "CC_Base_Waist"], ["Bip01 Spine1", "CC_Base_Spine01"],
	["Bip01 Spine2", "CC_Base_Spine02"], ["Bip01 Neck", "CC_Base_NeckTwist01"], ["Bip01 Head", "CC_Base_Head"],
	["Bip01 L Thigh", "CC_Base_L_Thigh"], ["Bip01 L Calf", "CC_Base_L_Calf"], ["Bip01 L Foot", "CC_Base_L_Foot"],
	["Bip01 L Toe0", "CC_Base_L_ToeBase"],
	["Bip01 R Thigh", "CC_Base_R_Thigh"], ["Bip01 R Calf", "CC_Base_R_Calf"], ["Bip01 R Foot", "CC_Base_R_Foot"],
	["Bip01 R Toe0", "CC_Base_R_ToeBase"],
	["Bip01 L Clavicle", "CC_Base_L_Clavicle"], ["Bip01 L UpperArm", "CC_Base_L_Upperarm"],
	["Bip01 L Forearm", "CC_Base_L_Forearm"], ["Bip01 L Hand", "CC_Base_L_Hand"],
	["Bip01 R Clavicle", "CC_Base_R_Clavicle"], ["Bip01 R UpperArm", "CC_Base_R_Upperarm"],
	["Bip01 R Forearm", "CC_Base_R_Forearm"], ["Bip01 R Hand", "CC_Base_R_Hand"],
	["Bip01 L Finger0", "CC_Base_L_Thumb1"], ["Bip01 L Finger01", "CC_Base_L_Thumb2"], ["Bip01 L Finger02", "CC_Base_L_Thumb3"],
	["Bip01 L Finger1", "CC_Base_L_Index1"], ["Bip01 L Finger11", "CC_Base_L_Index2"], ["Bip01 L Finger12", "CC_Base_L_Index3"],
	["Bip01 L Finger2", "CC_Base_L_Mid1"], ["Bip01 L Finger21", "CC_Base_L_Mid2"], ["Bip01 L Finger22", "CC_Base_L_Mid3"],
	["Bip01 L Finger3", "CC_Base_L_Ring1"], ["Bip01 L Finger31", "CC_Base_L_Ring2"], ["Bip01 L Finger32", "CC_Base_L_Ring3"],
	["Bip01 L Finger4", "CC_Base_L_Pinky1"], ["Bip01 L Finger41", "CC_Base_L_Pinky2"], ["Bip01 L Finger42", "CC_Base_L_Pinky3"],
	["Bip01 R Finger0", "CC_Base_R_Thumb1"], ["Bip01 R Finger01", "CC_Base_R_Thumb2"], ["Bip01 R Finger02", "CC_Base_R_Thumb3"],
	["Bip01 R Finger1", "CC_Base_R_Index1"], ["Bip01 R Finger11", "CC_Base_R_Index2"], ["Bip01 R Finger12", "CC_Base_R_Index3"],
	["Bip01 R Finger2", "CC_Base_R_Mid1"], ["Bip01 R Finger21", "CC_Base_R_Mid2"], ["Bip01 R Finger22", "CC_Base_R_Mid3"],
	["Bip01 R Finger3", "CC_Base_R_Ring1"], ["Bip01 R Finger31", "CC_Base_R_Ring2"], ["Bip01 R Finger32", "CC_Base_R_Ring3"],
	["Bip01 R Finger4", "CC_Base_R_Pinky1"], ["Bip01 R Finger41", "CC_Base_R_Pinky2"], ["Bip01 R Finger42", "CC_Base_R_Pinky3"],
]
## A bone's direction is towards this child (for the rest line-up); bones not here keep their own
## turn (the head, the toes, the finger tips).
const AIM := {
	"Bip01 Pelvis": "Bip01 Spine", "Bip01 Spine": "Bip01 Spine1", "Bip01 Spine1": "Bip01 Spine2", "Bip01 Spine2": "Bip01 Neck",
	"Bip01 Neck": "Bip01 Head", "Bip01 L Thigh": "Bip01 L Calf", "Bip01 L Calf": "Bip01 L Foot", "Bip01 L Foot": "Bip01 L Toe0",
	"Bip01 R Thigh": "Bip01 R Calf", "Bip01 R Calf": "Bip01 R Foot", "Bip01 R Foot": "Bip01 R Toe0",
	"Bip01 L Clavicle": "Bip01 L UpperArm", "Bip01 L UpperArm": "Bip01 L Forearm", "Bip01 L Forearm": "Bip01 L Hand",
	"Bip01 L Hand": "Bip01 L Finger2", "Bip01 R Clavicle": "Bip01 R UpperArm", "Bip01 R UpperArm": "Bip01 R Forearm",
	"Bip01 R Forearm": "Bip01 R Hand", "Bip01 R Hand": "Bip01 R Finger2",
	"Bip01 L Finger0": "Bip01 L Finger01", "Bip01 L Finger01": "Bip01 L Finger02", "Bip01 L Finger1": "Bip01 L Finger11",
	"Bip01 L Finger11": "Bip01 L Finger12", "Bip01 L Finger2": "Bip01 L Finger21", "Bip01 L Finger21": "Bip01 L Finger22",
	"Bip01 L Finger3": "Bip01 L Finger31", "Bip01 L Finger31": "Bip01 L Finger32", "Bip01 L Finger4": "Bip01 L Finger41",
	"Bip01 L Finger41": "Bip01 L Finger42",
	"Bip01 R Finger0": "Bip01 R Finger01", "Bip01 R Finger01": "Bip01 R Finger02", "Bip01 R Finger1": "Bip01 R Finger11",
	"Bip01 R Finger11": "Bip01 R Finger12", "Bip01 R Finger2": "Bip01 R Finger21", "Bip01 R Finger21": "Bip01 R Finger22",
	"Bip01 R Finger3": "Bip01 R Finger31", "Bip01 R Finger31": "Bip01 R Finger32", "Bip01 R Finger4": "Bip01 R Finger41",
	"Bip01 R Finger41": "Bip01 R Finger42",
}

var src: Skeleton3D
var dst: Skeleton3D
## The pairs and aims used (MAP and AIM, or another rig's: setup's `map` and `aim`).
var _map: Array = MAP
var _aim: Dictionary = AIM
## Per mapped pair: [src bone, dst bone, the rest line-up (src space) times the dst rest (src space)].
var _pairs: Array = []
var _hip_src := -1
var _hip_dst := -1
var _hip_scale := 1.0
## [src's IK, dst's IK]: dst's is on, and as strong, as src's (the arms on the weapon).
var follow_ik: Array = []
## dst skeleton space -> src skeleton space (they move together).
var _to_src := Transform3D.IDENTITY
## Worked out once at setup, so a frame's copy is a product and a set per bone (it was 0.2 ms a
## soldier a frame, recomputing the rests and searching each bone's parents in a new Dictionary):
## per pair, src's rest turned back and the line-up (`_k`), the nearest mapped dst ancestor's pair
## (`_anc`, -1: none) and the rest turns of the unmapped bones between it and the bone's parent
## (`_between`); dst space's turn into src's, undone (`_to_dst`); and this frame's global turns.
var _k: Array[Basis] = []
var _anc := PackedInt32Array()
var _between: Array[Basis] = []
var _to_dst := Basis.IDENTITY
var _now: Array[Basis] = []


## Poses `to` like `from` from now on (each time `from` is updated). Another pair of rigs gives its
## own `map` (src bone -> dst bone, parents first), `aim` (src bone -> the src child it points to),
## `hips` ([src, dst]) and `legs` ([src thigh, src foot, dst thigh, dst foot], for the hips' scale);
## `follow` false: copied only when copy() is called (tools/bake_ual.gd).
func setup(from: Skeleton3D, to: Skeleton3D, map: Array = MAP, aim: Dictionary = AIM,
		hips := ["Bip01 Pelvis", "CC_Base_Hip"], legs := ["Bip01 L Thigh", "Bip01 L Foot", "CC_Base_L_Thigh", "CC_Base_L_Foot"], follow := true) -> void:
	src = from
	dst = to
	_map = map
	_aim = aim
	_to_src = src.global_transform.affine_inverse() * dst.global_transform
	var rot := _to_src.basis.orthonormalized()
	for pair: Array in _map:
		var s := src.find_bone(pair[0])
		var d := dst.find_bone(pair[1])
		if s < 0 or d < 0:
			continue
		var d_rest := rot * dst.get_bone_global_rest(d).basis.orthonormalized()
		var align := Basis.IDENTITY
		if _aim.has(pair[0]):
			var sc := src.find_bone(_aim[pair[0]])
			var dc := _dst_child(pair[0], _aim[pair[0]])
			if sc >= 0 and dc >= 0:
				var want := src.get_bone_global_rest(sc).origin - src.get_bone_global_rest(s).origin
				var have := _to_src * dst.get_bone_global_rest(dc).origin - _to_src * dst.get_bone_global_rest(d).origin
				align = _swing(have, want)
		_pairs.append([s, d, align * d_rest])
	_prepare()
	_hip_src = src.find_bone(hips[0])
	_hip_dst = dst.find_bone(hips[1])
	var s_leg := src.get_bone_global_rest(src.find_bone(legs[0])).origin.distance_to(src.get_bone_global_rest(src.find_bone(legs[1])).origin)
	var d_leg := (_to_src * dst.get_bone_global_rest(dst.find_bone(legs[2])).origin).distance_to(_to_src * dst.get_bone_global_rest(dst.find_bone(legs[3])).origin)
	_hip_scale = d_leg / maxf(s_leg, 0.001)
	if follow:
		src.skeleton_updated.connect(copy)


const FINGERS_WITHIN := 8.0
const EVERY_OTHER_FROM := 22.0
## Past these (m) every third and every fourth frame (as SoldierModel.anim_every advances the clips).
const EVERY_THIRD_FROM := 60.0
const EVERY_FOURTH_FROM := 120.0
## Whose turn the frames are (SoldierModel sets its own id, so the body is posed on the frames its
## clips advance); 0: this copy's own id.
var turn := 0


## Every how many frames a body `away` metres from the eye is posed.
static func every_for(away: float) -> int:
	if away > EVERY_FOURTH_FROM:
		return 4
	if away > EVERY_THIRD_FROM:
		return 3
	if away > EVERY_OTHER_FROM:
		return 2
	return 1
static var _eye := Vector3.INF
static var _eye_frame := -1
## The first pair that is a finger (they come last in the map); -1: none.
var _first_finger := -1
var _posed_once := false
var _fingers_once := false


func _prepare() -> void:
	_to_dst = _to_src.basis.orthonormalized().inverse()
	_first_finger = -1
	for i in _pairs.size():
		if src.get_bone_name(int(_pairs[i][0])).contains("Finger"):
			_first_finger = i
			break
	var pair_of := {}
	for i in _pairs.size():
		pair_of[int(_pairs[i][1])] = i
	_k.clear()
	_between.clear()
	_anc.resize(_pairs.size())
	_now.resize(_pairs.size())
	for i in _pairs.size():
		var pair: Array = _pairs[i]
		_k.append(src.get_bone_global_rest(pair[0]).basis.orthonormalized().inverse() * (pair[2] as Basis))
		# Up from the bone's parent through unmapped bones (they keep their rest) to a mapped one.
		var between := Basis.IDENTITY
		var b := dst.get_bone_parent(pair[1])
		while b >= 0 and not pair_of.has(b):
			between = dst.get_bone_rest(b).basis.orthonormalized() * between
			b = dst.get_bone_parent(b)
		_anc[i] = pair_of[b] if b >= 0 else -1
		_between.append(between)


func _dst_child(src_bone: String, src_child: String) -> int:
	for pair: Array in _map:
		if pair[0] == src_child:
			return dst.find_bone(pair[1])
	return -1


## The shortest turn taking direction `a` onto `b`.
static func _swing(a: Vector3, b: Vector3) -> Basis:
	if a.length() < 1e-6 or b.length() < 1e-6:
		return Basis.IDENTITY
	var an := a.normalized()
	var bn := b.normalized()
	var axis := an.cross(bn)
	if axis.length() < 1e-6:
		return Basis.IDENTITY
	return Basis(axis.normalized(), an.signed_angle_to(bn, axis.normalized()))


## For measuring only (Settings.perf_off "nimr_copy"): no copying at all, dst left at rest.
static var skip_all := false
## Time spent copying, all copies (microseconds), and how many: for tools/cost_probe.gd.
static var spent_usec := 0
static var copies := 0


## Poses dst like src (each time src's pose is final: after its animation, IK and physics).
func copy() -> void:
	if not is_instance_valid(dst) or not dst.is_visible_in_tree() or skip_all:
		return
	var t0 := Time.get_ticks_usec()
	_copy_now()
	spent_usec += Time.get_ticks_usec() - t0
	copies += 1
	FrameCost.add("rig copy", t0)


func _copy_now() -> void:
	if follow_ik.size() == 2:
		var a: SkeletonModifier3D = follow_ik[0]
		var b: SkeletonModifier3D = follow_ik[1]
		b.active = a.active
		b.influence = a.influence
	# How far the body is from the eye, looked up once a frame for every copy. Past FINGERS_WITHIN
	# the fingers keep their last pose (30 of the 52 bones: nobody sees a finger move at ten
	# metres); past EVERY_OTHER_FROM the body is posed every other frame (each body its own turn), every
	# third past EVERY_THIRD_FROM and every fourth past EVERY_FOURTH_FROM.
	var frame := Engine.get_process_frames()
	if frame != _eye_frame:
		_eye_frame = frame
		var cam := dst.get_viewport().get_camera_3d() if dst.is_inside_tree() else null
		_eye = cam.global_position if cam else Vector3.INF
	var away := dst.global_position.distance_to(_eye) if _eye != Vector3.INF else 0.0
	var every := every_for(away)
	# (A source posed only on its own turns (SoldierModel._pose_by_turns) calls only on them.)
	if src.modifier_callback_mode_process == Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL:
		every = 1
	if every > 1 and (frame + (turn if turn != 0 else get_instance_id())) % every != 0 and _posed_once:
		return
	_posed_once = true
	# (Near, the fingers every other frame too: each keeps its turn on the hand, which is posed every
	# frame, and a grip's curl a frame late is not seen.)
	var fingers := away <= FINGERS_WITHIN and (frame + (turn if turn != 0 else get_instance_id())) % 2 == 0
	var count := _pairs.size() if fingers or _first_finger < 0 or not _fingers_once else _first_finger
	_fingers_once = _fingers_once or fingers
	for i in count:
		var pair: Array = _pairs[i]
		var want := _to_dst * (src.get_bone_global_pose(pair[0]).basis.orthonormalized() * _k[i])
		_now[i] = want
		var parent_rot: Basis = _now[_anc[i]] * _between[i] if _anc[i] >= 0 else _between[i]
		dst.set_bone_pose_rotation(pair[1], (parent_rot.inverse() * want).get_rotation_quaternion())
	_copy_hips()


func _copy_hips() -> void:
	if _hip_src >= 0 and _hip_dst >= 0:
		var moved := src.get_bone_global_pose(_hip_src).origin - src.get_bone_global_rest(_hip_src).origin
		var parent := dst.get_bone_parent(_hip_dst)
		var p_global := dst.get_bone_global_pose(parent) if parent >= 0 else Transform3D.IDENTITY
		var want_pos := dst.get_bone_global_rest(_hip_dst).origin + _to_src.affine_inverse().basis * (moved * _hip_scale)
		dst.set_bone_pose_position(_hip_dst, p_global.affine_inverse() * want_pos)
