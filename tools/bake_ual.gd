extends SceneTree
## Quaternius's Universal Animation Library clips (CC0, the owner's download) made into clips for
## the soldiers' Rocketbox skeleton (Bip01 ...), which drives NIMR through RigCopy. Each frame the
## library's rig is posed by its clip and RigCopy poses a Rocketbox body like it; the Rocketbox
## bones' turns (and the pelvis's place) are recorded, and the clip saved where SoldierModel loads
## it. The library's file is read from where it was unpacked (GLTFDocument), not imported into the
## game: only the made clips are.
##   godot --headless --path . --script res://tools/bake_ual.gd -- <library.glb> <Clip=name> [<Clip=name> ...]
## Either library: 1 (Rigify `DEF-*` bones) or 2 (Unreal-style `pelvis`, `thigh_l` ...), told by its bones.

const OUT := "res://assets/characters/animations/ual/%s.res"
const FPS := 30.0
const AVATAR := "res://assets/characters/military_male_01/military_male_01.fbx"
## Library bone -> Rocketbox bone, parents first.
const MAP := [
	["DEF-hips", "Bip01 Pelvis"], ["DEF-spine.001", "Bip01 Spine"], ["DEF-spine.002", "Bip01 Spine1"],
	["DEF-spine.003", "Bip01 Spine2"], ["DEF-neck", "Bip01 Neck"], ["DEF-head", "Bip01 Head"],
	["DEF-thigh.L", "Bip01 L Thigh"], ["DEF-shin.L", "Bip01 L Calf"], ["DEF-foot.L", "Bip01 L Foot"], ["DEF-toe.L", "Bip01 L Toe0"],
	["DEF-thigh.R", "Bip01 R Thigh"], ["DEF-shin.R", "Bip01 R Calf"], ["DEF-foot.R", "Bip01 R Foot"], ["DEF-toe.R", "Bip01 R Toe0"],
	["DEF-shoulder.L", "Bip01 L Clavicle"], ["DEF-upper_arm.L", "Bip01 L UpperArm"], ["DEF-forearm.L", "Bip01 L Forearm"], ["DEF-hand.L", "Bip01 L Hand"],
	["DEF-shoulder.R", "Bip01 R Clavicle"], ["DEF-upper_arm.R", "Bip01 R UpperArm"], ["DEF-forearm.R", "Bip01 R Forearm"], ["DEF-hand.R", "Bip01 R Hand"],
	["DEF-thumb.01.L", "Bip01 L Finger0"], ["DEF-thumb.02.L", "Bip01 L Finger01"], ["DEF-thumb.03.L", "Bip01 L Finger02"],
	["DEF-f_index.01.L", "Bip01 L Finger1"], ["DEF-f_index.02.L", "Bip01 L Finger11"], ["DEF-f_index.03.L", "Bip01 L Finger12"],
	["DEF-f_middle.01.L", "Bip01 L Finger2"], ["DEF-f_middle.02.L", "Bip01 L Finger21"], ["DEF-f_middle.03.L", "Bip01 L Finger22"],
	["DEF-f_ring.01.L", "Bip01 L Finger3"], ["DEF-f_ring.02.L", "Bip01 L Finger31"], ["DEF-f_ring.03.L", "Bip01 L Finger32"],
	["DEF-f_pinky.01.L", "Bip01 L Finger4"], ["DEF-f_pinky.02.L", "Bip01 L Finger41"], ["DEF-f_pinky.03.L", "Bip01 L Finger42"],
	["DEF-thumb.01.R", "Bip01 R Finger0"], ["DEF-thumb.02.R", "Bip01 R Finger01"], ["DEF-thumb.03.R", "Bip01 R Finger02"],
	["DEF-f_index.01.R", "Bip01 R Finger1"], ["DEF-f_index.02.R", "Bip01 R Finger11"], ["DEF-f_index.03.R", "Bip01 R Finger12"],
	["DEF-f_middle.01.R", "Bip01 R Finger2"], ["DEF-f_middle.02.R", "Bip01 R Finger21"], ["DEF-f_middle.03.R", "Bip01 R Finger22"],
	["DEF-f_ring.01.R", "Bip01 R Finger3"], ["DEF-f_ring.02.R", "Bip01 R Finger31"], ["DEF-f_ring.03.R", "Bip01 R Finger32"],
	["DEF-f_pinky.01.R", "Bip01 R Finger4"], ["DEF-f_pinky.02.R", "Bip01 R Finger41"], ["DEF-f_pinky.03.R", "Bip01 R Finger42"],
]
## A library bone's direction is towards this child (to line the two rests up).
const AIM := {
	"DEF-hips": "DEF-spine.001", "DEF-spine.001": "DEF-spine.002", "DEF-spine.002": "DEF-spine.003", "DEF-spine.003": "DEF-neck",
	"DEF-neck": "DEF-head", "DEF-thigh.L": "DEF-shin.L", "DEF-shin.L": "DEF-foot.L", "DEF-foot.L": "DEF-toe.L",
	"DEF-thigh.R": "DEF-shin.R", "DEF-shin.R": "DEF-foot.R", "DEF-foot.R": "DEF-toe.R",
	"DEF-shoulder.L": "DEF-upper_arm.L", "DEF-upper_arm.L": "DEF-forearm.L", "DEF-forearm.L": "DEF-hand.L", "DEF-hand.L": "DEF-f_middle.01.L",
	"DEF-shoulder.R": "DEF-upper_arm.R", "DEF-upper_arm.R": "DEF-forearm.R", "DEF-forearm.R": "DEF-hand.R", "DEF-hand.R": "DEF-f_middle.01.R",
	"DEF-thumb.01.L": "DEF-thumb.02.L", "DEF-thumb.02.L": "DEF-thumb.03.L", "DEF-f_index.01.L": "DEF-f_index.02.L", "DEF-f_index.02.L": "DEF-f_index.03.L",
	"DEF-f_middle.01.L": "DEF-f_middle.02.L", "DEF-f_middle.02.L": "DEF-f_middle.03.L", "DEF-f_ring.01.L": "DEF-f_ring.02.L", "DEF-f_ring.02.L": "DEF-f_ring.03.L",
	"DEF-f_pinky.01.L": "DEF-f_pinky.02.L", "DEF-f_pinky.02.L": "DEF-f_pinky.03.L",
	"DEF-thumb.01.R": "DEF-thumb.02.R", "DEF-thumb.02.R": "DEF-thumb.03.R", "DEF-f_index.01.R": "DEF-f_index.02.R", "DEF-f_index.02.R": "DEF-f_index.03.R",
	"DEF-f_middle.01.R": "DEF-f_middle.02.R", "DEF-f_middle.02.R": "DEF-f_middle.03.R", "DEF-f_ring.01.R": "DEF-f_ring.02.R", "DEF-f_ring.02.R": "DEF-f_ring.03.R",
	"DEF-f_pinky.01.R": "DEF-f_pinky.02.R", "DEF-f_pinky.02.R": "DEF-f_pinky.03.R",
}


## Library 2's rig (Unreal-style names) -> Rocketbox, and its aims.
const MAP_UE := [
	["pelvis", "Bip01 Pelvis"], ["spine_01", "Bip01 Spine"], ["spine_02", "Bip01 Spine1"], ["spine_03", "Bip01 Spine2"],
	["neck_01", "Bip01 Neck"], ["Head", "Bip01 Head"],
	["thigh_l", "Bip01 L Thigh"], ["calf_l", "Bip01 L Calf"], ["foot_l", "Bip01 L Foot"], ["ball_l", "Bip01 L Toe0"],
	["thigh_r", "Bip01 R Thigh"], ["calf_r", "Bip01 R Calf"], ["foot_r", "Bip01 R Foot"], ["ball_r", "Bip01 R Toe0"],
	["clavicle_l", "Bip01 L Clavicle"], ["upperarm_l", "Bip01 L UpperArm"], ["lowerarm_l", "Bip01 L Forearm"], ["hand_l", "Bip01 L Hand"],
	["clavicle_r", "Bip01 R Clavicle"], ["upperarm_r", "Bip01 R UpperArm"], ["lowerarm_r", "Bip01 R Forearm"], ["hand_r", "Bip01 R Hand"],
	["thumb_01_l", "Bip01 L Finger0"], ["thumb_02_l", "Bip01 L Finger01"], ["thumb_03_l", "Bip01 L Finger02"],
	["index_01_l", "Bip01 L Finger1"], ["index_02_l", "Bip01 L Finger11"], ["index_03_l", "Bip01 L Finger12"],
	["middle_01_l", "Bip01 L Finger2"], ["middle_02_l", "Bip01 L Finger21"], ["middle_03_l", "Bip01 L Finger22"],
	["ring_01_l", "Bip01 L Finger3"], ["ring_02_l", "Bip01 L Finger31"], ["ring_03_l", "Bip01 L Finger32"],
	["pinky_01_l", "Bip01 L Finger4"], ["pinky_02_l", "Bip01 L Finger41"], ["pinky_03_l", "Bip01 L Finger42"],
	["thumb_01_r", "Bip01 R Finger0"], ["thumb_02_r", "Bip01 R Finger01"], ["thumb_03_r", "Bip01 R Finger02"],
	["index_01_r", "Bip01 R Finger1"], ["index_02_r", "Bip01 R Finger11"], ["index_03_r", "Bip01 R Finger12"],
	["middle_01_r", "Bip01 R Finger2"], ["middle_02_r", "Bip01 R Finger21"], ["middle_03_r", "Bip01 R Finger22"],
	["ring_01_r", "Bip01 R Finger3"], ["ring_02_r", "Bip01 R Finger31"], ["ring_03_r", "Bip01 R Finger32"],
	["pinky_01_r", "Bip01 R Finger4"], ["pinky_02_r", "Bip01 R Finger41"], ["pinky_03_r", "Bip01 R Finger42"],
]
const AIM_UE := {
	"pelvis": "spine_01", "spine_01": "spine_02", "spine_02": "spine_03", "spine_03": "neck_01", "neck_01": "Head",
	"thigh_l": "calf_l", "calf_l": "foot_l", "foot_l": "ball_l", "thigh_r": "calf_r", "calf_r": "foot_r", "foot_r": "ball_r",
	"clavicle_l": "upperarm_l", "upperarm_l": "lowerarm_l", "lowerarm_l": "hand_l", "hand_l": "middle_01_l",
	"clavicle_r": "upperarm_r", "upperarm_r": "lowerarm_r", "lowerarm_r": "hand_r", "hand_r": "middle_01_r",
	"thumb_01_l": "thumb_02_l", "thumb_02_l": "thumb_03_l", "index_01_l": "index_02_l", "index_02_l": "index_03_l",
	"middle_01_l": "middle_02_l", "middle_02_l": "middle_03_l", "ring_01_l": "ring_02_l", "ring_02_l": "ring_03_l",
	"pinky_01_l": "pinky_02_l", "pinky_02_l": "pinky_03_l",
	"thumb_01_r": "thumb_02_r", "thumb_02_r": "thumb_03_r", "index_01_r": "index_02_r", "index_02_r": "index_03_r",
	"middle_01_r": "middle_02_r", "middle_02_r": "middle_03_r", "ring_01_r": "ring_02_r", "ring_02_r": "ring_03_r",
	"pinky_01_r": "pinky_02_r", "pinky_02_r": "pinky_03_r",
}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if args.is_empty() or doc.append_from_file(args[0], state) != OK:
		print("BAKE cannot read %s" % (args[0] if not args.is_empty() else "(no file)"))
		quit(1)
		return
	var lib: Node3D = doc.generate_scene(state)
	root.add_child(lib)
	var lib_ap: AnimationPlayer = lib.find_children("*", "AnimationPlayer", true, false)[0]
	var lib_sk: Skeleton3D = lib.find_children("*", "Skeleton3D", true, false)[0]
	var body: Node3D = (load(AVATAR) as PackedScene).instantiate()
	root.add_child(body)
	var sk: Skeleton3D = body.find_children("*", "Skeleton3D", true, false)[0]
	var copy := RigCopy.new()
	root.add_child(copy)
	# Library 1 (Rigify names) or library 2 (Unreal-style names), by its bones.
	var ue := lib_sk.find_bone("pelvis") >= 0
	var map: Array = MAP_UE if ue else MAP
	copy.setup(lib_sk, sk, map, AIM_UE if ue else AIM, ["pelvis" if ue else "DEF-hips", "Bip01 Pelvis"],
		["thigh_l" if ue else "DEF-thigh.L", "foot_l" if ue else "DEF-foot.L", "Bip01 L Thigh", "Bip01 L Foot"], false)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT.get_base_dir()))
	for spec: String in args.slice(1):
		var parts := spec.split("=")
		var clip := parts[0]
		var name := parts[1] if parts.size() > 1 else clip.to_snake_case()
		if not lib_ap.has_animation(clip):
			print("BAKE no clip %s (has: %s)" % [clip, ", ".join(lib_ap.get_animation_list())])
			continue
		var src_anim := lib_ap.get_animation(clip)
		var out := Animation.new()
		out.length = src_anim.length
		out.loop_mode = Animation.LOOP_LINEAR if clip.ends_with("_Loop") else Animation.LOOP_NONE
		var tracks := {}
		for pair: Array in map:
			var b := sk.find_bone(pair[1])
			if b < 0:
				continue
			var t := out.add_track(Animation.TYPE_ROTATION_3D)
			out.track_set_path(t, "Skeleton3D:%s" % pair[1])
			tracks[b] = t
		var pelvis := sk.find_bone("Bip01 Pelvis")
		var pos_t := out.add_track(Animation.TYPE_POSITION_3D)
		out.track_set_path(pos_t, "Skeleton3D:Bip01 Pelvis")
		lib_ap.play(clip)
		var foot := sk.find_bone("Bip01 L Foot")
		var lo := INF
		var hi := -INF
		var frames := maxi(int(src_anim.length * FPS), 1)
		for f in frames + 1:
			var at := minf(f / FPS, src_anim.length)
			lib_ap.seek(at, true)
			copy.copy()
			for b: int in tracks:
				out.rotation_track_insert_key(tracks[b], at, sk.get_bone_pose_rotation(b))
			out.position_track_insert_key(pos_t, at, sk.get_bone_pose_position(pelvis))
			# The left foot fore and aft of the pelvis (the body faces +Z): its sweep over a step.
			var fz := (sk.get_bone_global_pose(foot).origin - sk.get_bone_global_pose(pelvis).origin).z
			lo = minf(lo, fz)
			hi = maxf(hi, fz)
		# Ground speed at which the clip's feet do not slide: a foot sweeps its whole reach back
		# while planted, about half the cycle.
		var speed := 2.0 * (hi - lo) / maxf(out.length, 0.01) if clip.contains("Fwd") or clip.contains("Walk") else 0.0
		out.set_meta("speed", speed)
		out.set_meta("source", "Quaternius Universal Animation Library: %s (CC0)" % clip)
		var path := OUT % name
		var err := ResourceSaver.save(out, path)
		print("BAKE %s -> %s: %.2f s, %d frames, %d tracks, speed %.2f m/s, saved %s" % [clip, path, out.length, frames + 1, out.get_track_count(), speed, err == OK])
	quit()
