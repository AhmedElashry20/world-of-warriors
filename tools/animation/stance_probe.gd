extends SceneTree
## How a clip carries the soldier's Rocketbox body, averaged over its cycle: which way the hips,
## chest and head face (degrees off the body's facing, + to its left), how low the pelvis is, how
## bent the knees are (degrees off straight) and how far the pelvis bobs. For comparing the tactical
## clips (tools/animation/style100.sh) with the walks they replace.
##   godot --headless --path . --script res://tools/animation/stance_probe.gd -- [clip ...]
## Clips are names in SoldierModel's library ("walk", "tac_walk", ...); none: the usual set.

const SET := ["idle", "walk", "run", "tac_idle", "tac_walk", "tac_walk_back", "tac_walk_left", "tac_walk_right",
	"tac_jog", "tac_jog_back", "tac_jog_left", "tac_jog_right", "crouch", "crouch_walk"]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var clips: Array = OS.get_cmdline_user_args()
	if clips.is_empty():
		clips = SET
	var body: Node3D = (load(SoldierModel.DIR % "military_male_01" + "military_male_01.fbx") as PackedScene).instantiate()
	root.add_child(body)
	var sk: Skeleton3D = body.find_children("*", "Skeleton3D", true, false)[0]
	var ap: AnimationPlayer = body.find_children("*", "AnimationPlayer", true, false)[0]
	ap.add_animation_library("soldier", SoldierModel._load_library(false))
	var bones := {}
	for n in ["Bip01 Pelvis", "Bip01 Spine2", "Bip01 Head", "Bip01 L Thigh", "Bip01 L Calf", "Bip01 L Foot", "Bip01 R Thigh", "Bip01 R Calf", "Bip01 R Foot",
			"Bip01 L Clavicle", "Bip01 R Clavicle"]:
		bones[n] = sk.find_bone(n)
	bones["Bip01 Neck"] = sk.find_bone("Bip01 Neck")
	for clip: String in clips:
		var name := "soldier/" + clip
		if not ap.has_animation(name):
			print("STANCE %s: no such clip" % clip)
			continue
		ap.play(name)
		var length := ap.get_animation(name).length
		var hips := 0.0
		var chest := 0.0
		var head := 0.0
		var knee := 0.0
		var low := INF
		var high := -INF
		var neck := 0.0
		var n := 60
		for i in n:
			# (From the rest each time: a clip without a track for a bone leaves it as the last clip
			# put it, as the game's blend leaves it at its rest.)
			sk.reset_bone_poses()
			ap.seek(length * i / n, true)
			var g := func(b: String) -> Vector3: return sk.get_bone_global_pose(bones[b]).origin
			# Facing from the line across a pair (+X the body's left, facing +Z).
			var across_hips: Vector3 = g.call("Bip01 L Thigh") - g.call("Bip01 R Thigh")
			var across_chest: Vector3 = g.call("Bip01 L Clavicle") - g.call("Bip01 R Clavicle")
			hips += atan2(-across_hips.z, across_hips.x)
			chest += atan2(-across_chest.z, across_chest.x)
			var head_basis := sk.get_bone_global_pose(bones["Bip01 Head"]).basis
			var rest_basis := sk.get_bone_global_rest(bones["Bip01 Head"]).basis
			var fwd := (head_basis * rest_basis.inverse()) * Vector3(0, 0, 1)
			head += atan2(fwd.x, fwd.z)
			for side in ["L", "R"]:
				var a: Vector3 = g.call("Bip01 %s Thigh" % side)
				var b: Vector3 = g.call("Bip01 %s Calf" % side)
				var c: Vector3 = g.call("Bip01 %s Foot" % side)
				knee += 180.0 - rad_to_deg((a - b).angle_to(c - b))
			neck += (g.call("Bip01 Neck") as Vector3).y
			var y: float = (g.call("Bip01 Pelvis") as Vector3).y
			low = minf(low, y)
			high = maxf(high, y)
		print("STANCE %-16s hips %5.1f deg, chest %5.1f, head %5.1f; knees bent %4.1f deg on average; pelvis %.3f m (bob %.3f), neck %.3f m" % [
			clip, rad_to_deg(hips / n), rad_to_deg(chest / n), rad_to_deg(head / n), knee / (2 * n), (low + high) / 2.0, high - low, neck / n])
	quit()
