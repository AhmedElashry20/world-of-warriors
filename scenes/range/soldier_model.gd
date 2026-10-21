class_name SoldierModel
extends Node3D
## Third-person soldier: a Microsoft Rocketbox military avatar (MIT) with Rocketbox motion-capture
## locomotion, blended by ground speed, and both hands held on the rifle by two-bone IK. The
## upper body leans with the aim pitch. Presentation only: hits use Hitscan, not this mesh.

const AVATAR := "res://assets/characters/military_male_01/military_male_01.fbx"
const TEX := "res://assets/characters/military_male_01/%s_%s.%s"
const ANIMS := {
	"idle": "res://assets/characters/animations/m_idle_neutral_01.fbx",
	"walk": "res://assets/characters/animations/m_walk_neutral_01.fbx",
	"run": "res://assets/characters/animations/m_run_neutral_01.fbx",
	"sprint": "res://assets/characters/animations/m_run_fast_01.fbx",
	"crouch": "res://assets/characters/animations/m_crouch_idle.fbx",
}
## Ground speed (m/s) at which each clip plays at its natural rate.
const CLIP_SPEED := {"walk": 1.4, "run": 3.6, "sprint": 6.0}
## Low-ready hold, in the model's space (metres, facing -Z): stock at the right shoulder, right
## hand on the grip, left hand on the handguard.
const RIGHT_HAND := Vector3(0.13, 1.29, -0.13)
const LEFT_HAND := Vector3(0.03, 1.31, -0.4)
const RIFLE_CENTRE := Vector3(0.13, 1.33, -0.3)

static var _library: AnimationLibrary

var skeleton: Skeleton3D
var _player: AnimationPlayer
var _tree: AnimationTree
var _aim_pivot: Node3D
var _rifle: Node3D


func _ready() -> void:
	var avatar: Node3D = (load(AVATAR) as PackedScene).instantiate()
	add_child(avatar)
	# The avatar faces +Z; our players face -Z (checked with tools/soldier_preview.gd).
	avatar.rotation.y = PI
	skeleton = avatar.find_children("*", "Skeleton3D", true, false)[0]
	for mi: MeshInstance3D in avatar.find_children("*", "MeshInstance3D", true, false):
		_apply_materials(mi)
	_player = avatar.find_children("*", "AnimationPlayer", true, false)[0]
	_player.add_animation_library("soldier", _load_library())
	_build_tree()
	_build_rifle_and_ik(avatar)


func muzzle_global() -> Vector3:
	return _rifle.global_transform * (RIFLE_CENTRE - Vector3(0.0, 1.4, 0.0) + Vector3(0.0, 0.0, -0.41))


## Speed in m/s along the ground, crouch 0..1, aim pitch in radians.
func animate(speed: float, crouch: float, pitch: float) -> void:
	var blend := 0.0
	if speed > 0.15:
		blend = clampf(remap(speed, 0.15, CLIP_SPEED["walk"], 0.0, 1.0), 0.0, 1.0)
		if speed > CLIP_SPEED["walk"]:
			blend = 1.0 + clampf(remap(speed, CLIP_SPEED["walk"], CLIP_SPEED["run"], 0.0, 1.0), 0.0, 1.0)
		if speed > CLIP_SPEED["run"]:
			blend = 2.0 + clampf(remap(speed, CLIP_SPEED["run"], CLIP_SPEED["sprint"], 0.0, 1.0), 0.0, 1.0)
	_tree.set("parameters/move/blend_position", blend)
	var ref := 1.0
	if blend > 0.5:
		ref = CLIP_SPEED["walk"] if blend < 1.5 else (CLIP_SPEED["run"] if blend < 2.5 else CLIP_SPEED["sprint"])
	_tree.set("parameters/rate/scale", clampf(speed / ref, 0.6, 1.5) if blend > 0.5 else 1.0)
	_tree.set("parameters/crouch/blend_amount", crouch)
	# The rifle (and the hands on it) follow the aim.
	_aim_pivot.rotation.x = pitch


func _apply_materials(mi: MeshInstance3D) -> void:
	var parts := ["body", "head", "helmet", "equipment"]
	for s in mi.mesh.get_surface_count():
		var m := mi.mesh.surface_get_material(s)
		var surface_name: String = m.resource_name if m else ""
		var part := ""
		for p in parts:
			if surface_name.ends_with(p):
				part = p
		if part == "":
			# The combat knife has no textures in this pack; hide it.
			mi.set_surface_override_material(s, _invisible())
			continue
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = load(TEX % [part, "albedo", "jpg"])
		mat.normal_enabled = true
		mat.normal_texture = load(TEX % [part, "normal", "png"])
		mat.roughness_texture = load(TEX % [part, "rough", "jpg"])
		mat.roughness = 1.0
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		mi.set_surface_override_material(s, mat)


func _invisible() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0, 0, 0, 0)
	return m


## Loads the clips once, loops them and removes the forward root motion: the server moves the
## body, the clip only animates it in place.
static func _load_library() -> AnimationLibrary:
	if _library:
		return _library
	_library = AnimationLibrary.new()
	for clip in ANIMS:
		var scene: Node = (load(ANIMS[clip]) as PackedScene).instantiate()
		var ap: AnimationPlayer = scene.find_children("*", "AnimationPlayer", true, false)[0]
		var anim: Animation = ap.get_animation(ap.get_animation_list()[0]).duplicate(true)
		anim.loop_mode = Animation.LOOP_LINEAR
		_strip_root_motion(anim)
		_library.add_animation(clip, anim)
		scene.free()
	return _library


static func _strip_root_motion(anim: Animation) -> void:
	# 3ds Max export helper bone that our skeleton does not have.
	for t in range(anim.get_track_count() - 1, -1, -1):
		if String(anim.track_get_path(t)).contains("MotionExtractionHelper"):
			anim.remove_track(t)
	for t in anim.get_track_count():
		if anim.track_get_type(t) != Animation.TYPE_POSITION_3D or not String(anim.track_get_path(t)).ends_with(":Bip01"):
			continue
		var n := anim.track_get_key_count(t)
		if n < 2:
			return
		var first: Vector3 = anim.track_get_key_value(t, 0)
		var last: Vector3 = anim.track_get_key_value(t, n - 1)
		var drift := (last - first).abs()
		for k in n:
			var v: Vector3 = anim.track_get_key_value(t, k)
			# Pin every axis that travels over the clip; keep the bob on the vertical one.
			for axis in 3:
				if drift[axis] > 0.15:
					v[axis] = first[axis]
			anim.track_set_key_value(t, k, v)


func _build_tree() -> void:
	var move := AnimationNodeBlendSpace1D.new()
	var clips := ["idle", "walk", "run", "sprint"]
	for i in clips.size():
		var a := AnimationNodeAnimation.new()
		a.animation = "soldier/" + clips[i]
		move.add_blend_point(a, float(i), -1, StringName(clips[i]))
	move.min_space = 0.0
	move.max_space = 3.0
	var rate := AnimationNodeTimeScale.new()
	var crouch_clip := AnimationNodeAnimation.new()
	crouch_clip.animation = "soldier/crouch"
	var crouch := AnimationNodeBlend2.new()
	var bt := AnimationNodeBlendTree.new()
	bt.add_node("move", move, Vector2(0, 0))
	bt.add_node("rate", rate, Vector2(200, 0))
	bt.add_node("crouch_clip", crouch_clip, Vector2(200, 150))
	bt.add_node("crouch", crouch, Vector2(400, 0))
	bt.connect_node("rate", 0, "move")
	bt.connect_node("crouch", 0, "rate")
	bt.connect_node("crouch", 1, "crouch_clip")
	bt.connect_node("output", 0, "crouch")
	_tree = AnimationTree.new()
	_tree.tree_root = bt
	_player.get_parent().add_child(_tree)
	_tree.anim_player = _tree.get_path_to(_player)
	_tree.active = true


## A rifle held at the chest. The pivot turns with the aim; IK puts the hands on the rifle.
func _build_rifle_and_ik(avatar: Node3D) -> void:
	_aim_pivot = Node3D.new()
	_aim_pivot.position = Vector3(0.0, 1.4, 0.0)
	add_child(_aim_pivot)
	_rifle = Node3D.new()
	_aim_pivot.add_child(_rifle)
	var gun := MeshInstance3D.new()
	var gb := BoxMesh.new()
	gb.size = Vector3(0.05, 0.09, 0.82)
	gun.mesh = gb
	gun.position = RIFLE_CENTRE - _aim_pivot.position
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color("1e1f20")
	gm.roughness = 0.6
	gun.material_override = gm
	_rifle.add_child(gun)
	var right_target := Marker3D.new()
	right_target.position = RIGHT_HAND - _aim_pivot.position
	_aim_pivot.add_child(right_target)
	var left_target := Marker3D.new()
	left_target.position = LEFT_HAND - _aim_pivot.position
	_aim_pivot.add_child(left_target)
	var right_pole := Marker3D.new()
	right_pole.position = Vector3(0.5, 0.85, 0.15)
	add_child(right_pole)
	var left_pole := Marker3D.new()
	left_pole.position = Vector3(-0.45, 0.85, -0.15)
	add_child(left_pole)
	var ik := TwoBoneIK3D.new()
	ik.setting_count = 2
	ik.set_root_bone_name(0, "Bip01 R UpperArm")
	ik.set_middle_bone_name(0, "Bip01 R Forearm")
	ik.set_end_bone_name(0, "Bip01 R Hand")
	ik.set_root_bone_name(1, "Bip01 L UpperArm")
	ik.set_middle_bone_name(1, "Bip01 L Forearm")
	ik.set_end_bone_name(1, "Bip01 L Hand")
	skeleton.add_child(ik)
	ik.set_target_node(0, ik.get_path_to(right_target))
	ik.set_pole_node(0, ik.get_path_to(right_pole))
	ik.set_target_node(1, ik.get_path_to(left_target))
	ik.set_pole_node(1, ik.get_path_to(left_pole))
