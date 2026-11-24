extends SceneTree
## A looping motion-capture cycle (tools/animation/bvh_loops.py's JSON, from 100STYLE's BVH takes,
## CC BY 4.0, Ian Mason) made into a clip for the soldiers' Rocketbox skeleton, as tools/bake_ual.gd
## does for Quaternius's library: a skeleton is built from the take's own joints and rests, posed
## frame by frame, and RigCopy poses a Rocketbox body like it; the Rocketbox bones' turns and the
## pelvis's place are recorded.
##
## Optionally the cycle is played in `period` seconds instead of its own length (all the clips of one
## gait then take as long, so blended they step together). Each clip is started at the left foot's
## planting, measured on the Rocketbox body, so the set's clips are in step as well as in time.
##
## Recorded on the clip (meta): "feet", the ground velocity (x to the body's left, y ahead; m/s) at
## which its planted foot stays where it is put, measured on the Rocketbox body; "speed", its length;
## "source", where it came from.
##   godot --headless --path . --script res://tools/animation/bake_bvh.gd -- <loop.json> <name> [period]

const OUT := "res://assets/characters/animations/style100/%s.res"
const AVATAR := "res://assets/characters/military_male_01/military_male_01.fbx"
## The take's joints (100STYLE's Xsens skeleton) -> Rocketbox's, parents first. Its four chest
## joints over Rocketbox's three: Chest3's turn is carried in Chest4's (the copy works on each
## bone's turn in the skeleton, not in its parent).
const MAP := [
	["Hips", "Bip01 Pelvis"], ["Chest", "Bip01 Spine"], ["Chest2", "Bip01 Spine1"], ["Chest4", "Bip01 Spine2"],
	["Neck", "Bip01 Neck"], ["Head", "Bip01 Head"],
	["LeftHip", "Bip01 L Thigh"], ["LeftKnee", "Bip01 L Calf"], ["LeftAnkle", "Bip01 L Foot"], ["LeftToe", "Bip01 L Toe0"],
	["RightHip", "Bip01 R Thigh"], ["RightKnee", "Bip01 R Calf"], ["RightAnkle", "Bip01 R Foot"], ["RightToe", "Bip01 R Toe0"],
	["LeftCollar", "Bip01 L Clavicle"], ["LeftShoulder", "Bip01 L UpperArm"], ["LeftElbow", "Bip01 L Forearm"], ["LeftWrist", "Bip01 L Hand"],
	["RightCollar", "Bip01 R Clavicle"], ["RightShoulder", "Bip01 R UpperArm"], ["RightElbow", "Bip01 R Forearm"], ["RightWrist", "Bip01 R Hand"],
]
## A take joint's direction is towards this child (to line the two rests up).
const AIM := {
	"Hips": "Chest", "Chest": "Chest2", "Chest2": "Chest4", "Chest4": "Neck", "Neck": "Head",
	"LeftHip": "LeftKnee", "LeftKnee": "LeftAnkle", "LeftAnkle": "LeftToe",
	"RightHip": "RightKnee", "RightKnee": "RightAnkle", "RightAnkle": "RightToe",
	"LeftCollar": "LeftShoulder", "LeftShoulder": "LeftElbow", "LeftElbow": "LeftWrist",
	"RightCollar": "RightShoulder", "RightShoulder": "RightElbow", "RightElbow": "RightWrist",
}
## Within this of its lowest a foot is planted (metres).
const PLANTED := 0.015


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		print("BAKE usage: <loop.json> <name> [period]")
		quit(1)
		return
	var loop: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	if loop == null or not loop.has("frames"):
		print("BAKE cannot read %s" % args[0])
		quit(1)
		return
	var name := args[1]
	var take := Skeleton3D.new()
	for j: Dictionary in loop["skeleton"]:
		var b := take.add_bone(j["name"])
		if int(j["parent"]) >= 0:
			take.set_bone_parent(b, int(j["parent"]))
		var o: Array = j["offset"]
		take.set_bone_rest(b, Transform3D(Basis.IDENTITY, Vector3(o[0], o[1], o[2])))
	take.reset_bone_poses()
	root.add_child(take)
	var body: Node3D = (load(AVATAR) as PackedScene).instantiate()
	root.add_child(body)
	var sk: Skeleton3D = body.find_children("*", "Skeleton3D", true, false)[0]
	var copy := RigCopy.new()
	root.add_child(copy)
	copy.setup(take, sk, MAP, AIM, ["Hips", "Bip01 Pelvis"], ["LeftHip", "LeftAnkle", "Bip01 L Thigh", "Bip01 L Foot"], false)
	var frames: Array = loop["frames"]
	var n := frames.size() - 1
	var own := n / float(loop["fps"])
	var period := float(args[2]) if args.size() > 2 else own
	var mapped := []
	for pair: Array in MAP:
		mapped.append(sk.find_bone(pair[1]))
	var pelvis := sk.find_bone("Bip01 Pelvis")
	var foot_bones := [sk.find_bone("Bip01 L Foot"), sk.find_bone("Bip01 R Foot")]
	# The Rocketbox foot's height standing at rest: the planted feet are put back at it (the take's
	# hips stand at their own height over a rest at the ground, so the body was a metre up).
	var rest_foot := sk.get_bone_global_rest(foot_bones[0]).origin.y
	# Twice: once as the take is, to measure which way and how high its feet go; then turned so
	# the planted feet go straight ahead, back or to a side (the take's head looked ahead, but its
	# feet went 5 to 13 degrees off it: the feet would slip sideways), and lifted or lowered onto
	# the ground.
	var pass_out := {}
	var yaw := 0.0
	var lift := 0.0
	for pass_no in 2:
		pass_out = _pose_all(take, sk, body, copy, frames, n, mapped, pelvis, foot_bones, yaw, lift, period)
		var ground: Vector2 = pass_out["ground"]
		if pass_no == 0:
			if ground.length() > 0.2:
				var at := atan2(ground.x, ground.y)
				yaw = snappedf(at, PI / 2.0) - at
			lift = (rest_foot - float(pass_out["lowest"])) / maxf(copy._hip_scale, 0.01)
	var turns: Array = pass_out["turns"]
	var hips: Array = pass_out["hips"]
	var feet: Array = pass_out["feet"]
	var ground: Vector2 = pass_out["ground"]
	var lowest: float = pass_out["lowest"]
	# Started where the left foot is lowest (mid-stance), so a set's clips step together.
	var start := 0
	var low_l := INF
	for i in n:
		var y: float = (feet[0][i] as Vector3).y
		if y < low_l:
			low_l = y
			start = i
	var out := Animation.new()
	out.length = period
	out.loop_mode = Animation.LOOP_LINEAR
	var tracks := []
	for pair: Array in MAP:
		var t := out.add_track(Animation.TYPE_ROTATION_3D)
		out.track_set_path(t, "Skeleton3D:%s" % pair[1])
		tracks.append(t)
	var pos_t := out.add_track(Animation.TYPE_POSITION_3D)
	out.track_set_path(pos_t, "Skeleton3D:Bip01 Pelvis")
	for i in n + 1:
		var src := (start + i) % n
		var at := period * i / n
		for k in tracks.size():
			out.rotation_track_insert_key(tracks[k], at, turns[src][k])
		out.position_track_insert_key(pos_t, at, hips[src])
	# How the clip carries the upper body, on average over its cycle: the chest's and the head's
	# turn off the body's facing (radians, + left; from the line across the collarbones and from
	# the head's turn off its rest) and the neck's height (body space). The game squares the chest
	# and the head to the aim by these and sets the rifle at the shoulder's height (SoldierModel).
	var upper := _upper_body(take, sk, copy, frames, n, yaw, lift)
	out.set_meta("chest_yaw", upper.x)
	out.set_meta("head_yaw", upper.y)
	out.set_meta("neck_y", upper.z)
	out.set_meta("feet", ground)
	out.set_meta("speed", ground.length())
	out.set_meta("source", "100STYLE (Ian Mason, CC BY 4.0): %s frames %d-%d" % [loop["source"], loop["first"], loop["last"]])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT.get_base_dir()))
	var path := OUT % name
	var err := ResourceSaver.save(out, path)
	print("BAKE %s -> %s: %.2f s (its own %.2f), %d keys, turned %.1f deg, feet (%.2f left, %.2f ahead) m/s = %.2f at %.0f deg, lowest foot %.3f m (rest %.3f); chest %.1f deg, head %.1f deg, neck %.3f m; saved %s" % [
		loop["source"], path, period, own, n + 1, rad_to_deg(yaw), ground.x, ground.y, ground.length(), rad_to_deg(atan2(ground.x, ground.y)), lowest, rest_foot,
		rad_to_deg(upper.x), rad_to_deg(upper.y), upper.z, error_string(err)])
	quit(0 if err == OK else 1)


## Poses every frame of the take (turned by `yaw` about the vertical, its hips raised `lift`) and
## the Rocketbox body like it: the Rocketbox turns, the pelvis's places, both feet (body space), the
## lowest a foot goes and the planted feet's ground velocity.
func _pose_all(take: Skeleton3D, sk: Skeleton3D, body: Node3D, copy: RigCopy, frames: Array, n: int, mapped: Array,
		pelvis: int, foot_bones: Array, yaw: float, lift: float, period: float) -> Dictionary:
	var turn := Quaternion(Vector3.UP, yaw)
	var turns := []
	var hips := []
	var feet := [[], []]
	for i in n:
		var fr: Dictionary = frames[i]
		var p: Array = fr["pos"]
		take.set_bone_pose_position(0, turn * Vector3(p[0], p[1], p[2]) + Vector3(0.0, lift, 0.0))
		var rots: Array = fr["rot"]
		for b in rots.size():
			var q: Array = rots[b]
			var r := Quaternion(q[0], q[1], q[2], q[3]).normalized()
			take.set_bone_pose_rotation(b, (turn * r).normalized() if b == 0 else r)
		copy.copy()
		var t := []
		for b: int in mapped:
			t.append(sk.get_bone_pose_rotation(b))
		turns.append(t)
		hips.append(sk.get_bone_pose_position(pelvis))
		for k in 2:
			feet[k].append(body.global_transform.affine_inverse() * (sk.global_transform * sk.get_bone_global_pose(foot_bones[k]).origin))
	# The planted foot's velocity under the body (the body does not travel: the ground does, the
	# other way), the middle of each axis over the frames a foot is planted.
	var lowest := INF
	for k in 2:
		for v: Vector3 in feet[k]:
			lowest = minf(lowest, v.y)
	var vx := []
	var vz := []
	var dt := period / n
	for k in 2:
		for i in n:
			var a: Vector3 = feet[k][i]
			var b: Vector3 = feet[k][(i + 1) % n]
			if a.y < lowest + PLANTED and b.y < lowest + PLANTED:
				vx.append(-(b.x - a.x) / dt)
				vz.append(-(b.z - a.z) / dt)
	vx.sort()
	vz.sort()
	var ground := Vector2(vx[vx.size() / 2], vz[vz.size() / 2]) if not vx.is_empty() else Vector2.ZERO
	return {"turns": turns, "hips": hips, "feet": feet, "lowest": lowest, "ground": ground}


## The upper body's mean turns and height over the cycle (see the meta above): chest yaw, head yaw,
## neck height.
func _upper_body(take: Skeleton3D, sk: Skeleton3D, copy: RigCopy, frames: Array, n: int, yaw: float, lift: float) -> Vector3:
	var turn := Quaternion(Vector3.UP, yaw)
	var lc := sk.find_bone("Bip01 L Clavicle")
	var rc := sk.find_bone("Bip01 R Clavicle")
	var head := sk.find_bone("Bip01 Head")
	var neck := sk.find_bone("Bip01 Neck")
	var chest_sum := Vector2.ZERO
	var head_sum := Vector2.ZERO
	var neck_y := 0.0
	for i in n:
		var fr: Dictionary = frames[i]
		var p: Array = fr["pos"]
		take.set_bone_pose_position(0, turn * Vector3(p[0], p[1], p[2]) + Vector3(0.0, lift, 0.0))
		var rots: Array = fr["rot"]
		for b in rots.size():
			var q: Array = rots[b]
			var r := Quaternion(q[0], q[1], q[2], q[3]).normalized()
			take.set_bone_pose_rotation(b, (turn * r).normalized() if b == 0 else r)
		copy.copy()
		var across := sk.get_bone_global_pose(lc).origin - sk.get_bone_global_pose(rc).origin
		var c := atan2(-across.z, across.x)
		chest_sum += Vector2(cos(c), sin(c))
		var fwd := (sk.get_bone_global_pose(head).basis * sk.get_bone_global_rest(head).basis.inverse()) * Vector3(0.0, 0.0, 1.0)
		var h := atan2(fwd.x, fwd.z)
		head_sum += Vector2(cos(h), sin(h))
		neck_y += sk.get_bone_global_pose(neck).origin.y
	return Vector3(atan2(chest_sum.y, chest_sum.x), atan2(head_sum.y, head_sum.x), neck_y / n)
