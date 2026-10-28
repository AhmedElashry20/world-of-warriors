class_name ClassicGun
extends RefCounted
## The Classic Weapons Pack (Stein Games, CC0; assets/weapons/classic/): seven real firearms, each a
## skinned mesh in metres, its long axis along +Z (the muzzle), with bones marking its parts (the
## muzzle's FX_FIRE, the MAGAZINE, the SLIDE or BOLT, the IRONSIGHT). The FBX files do not carry
## their textures, so each is dressed here from its own maps: colour (_C), normal (_N) and one map
## holding roughness, metal and occlusion in its red, green and blue (_RMAO).

const DIR := "res://assets/weapons/classic/"
const NAMES := ["AK47", "MP5", "M14", "M700", "1911", "Mac10", "Tec9"]
## The normal map of the pistol is misnamed in the pack.
const NORMAL_FILE := {"1911": "T_1991_N.jpg"}

## Which model each of the game's weapons (WeaponData.id) is drawn with.
const FOR_WEAPON := {"pistol": "1911", "dmr": "M14"}

static var _materials := {}


## The weapon `name` (one of NAMES), dressed, as a new node tree (not yet in the scene).
static func instantiate(name: String) -> Node3D:
	var scene: Node3D = (load(DIR + name + "/SKM_" + name + ".fbx") as PackedScene).instantiate()
	var mat := material(name)
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s)
			# (A glowing sight dot keeps its own.)
			if src and String(src.resource_name).contains("Glow"):
				continue
			mi.set_surface_override_material(s, mat)
	return scene


## The material of weapon `name`, made once.
static func material(name: String) -> StandardMaterial3D:
	if _materials.has(name):
		return _materials[name]
	var m := StandardMaterial3D.new()
	var d := DIR + name + "/"
	m.albedo_texture = load(d + "T_%s_C.jpg" % name)
	var n_path := d + String(NORMAL_FILE.get(name, "T_%s_N.jpg" % name))
	if ResourceLoader.exists(n_path):
		m.normal_enabled = true
		m.normal_texture = load(n_path)
	var rmao := d + "T_%s_RMAO.png" % name
	if ResourceLoader.exists(rmao):
		var t: Texture2D = load(rmao)
		m.roughness = 1.0
		m.roughness_texture = t
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		m.metallic = 1.0
		m.metallic_texture = t
		m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		m.ao_enabled = true
		m.ao_texture = t
		m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	else:
		m.roughness = 0.6
		m.metallic = 0.4
	_materials[name] = m
	return m


## Where bone `bone` of the weapon under `scene` is, in `space`'s coordinates (null if it has none).
static func bone_at(scene: Node3D, bone: String, space: Node3D) -> Variant:
	for sk: Skeleton3D in scene.find_children("*", "Skeleton3D", true, false):
		var i := sk.find_bone(bone)
		if i >= 0:
			return space.global_transform.affine_inverse() * (sk.global_transform * sk.get_bone_global_pose(i))
	return null


## The gun's length along its barrel (m, as modelled).
static func length(scene: Node3D) -> float:
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var b := scene.global_transform.affine_inverse() * mi.global_transform * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box.size.z


## Named bone of the gun's magazine (the MP5's is spelt the other way).
static func mag_bone(scene: Node3D) -> String:
	for sk: Skeleton3D in scene.find_children("*", "Skeleton3D", true, false):
		for n in ["MAGAZINE", "MAGASINE"]:
			if sk.find_bone(n) >= 0:
				return n
	return ""


## A node standing where the magazine bone is: moving it moves the magazine (the mesh is skinned
## to the bone, so a reload moves this node, as it moves any weapon's magazine part), and hiding it
## folds the magazine away.
static func mag_driver(scene: Node3D) -> Node3D:
	var bone := mag_bone(scene)
	for sk: Skeleton3D in scene.find_children("*", "Skeleton3D", true, false):
		var i := sk.find_bone(bone)
		if i < 0:
			continue
		var d := MagDriver.new()
		d.skeleton = sk
		d.bone = i
		sk.add_child(d)
		d.global_transform = sk.global_transform * sk.get_bone_global_pose(i)
		return d
	return null


class MagDriver extends Node3D:
	var skeleton: Skeleton3D
	var bone := -1

	func _ready() -> void:
		# After the weapon's pose is set each frame.
		process_priority = 100

	func _process(_dt: float) -> void:
		if skeleton == null or bone < 0:
			return
		var parent := skeleton.get_bone_parent(bone)
		var want := skeleton.global_transform.affine_inverse() * global_transform
		var local := (skeleton.get_bone_global_pose(parent).affine_inverse() * want) if parent >= 0 else want
		skeleton.set_bone_pose_position(bone, local.origin)
		skeleton.set_bone_pose_rotation(bone, local.basis.get_rotation_quaternion())
		skeleton.set_bone_pose_scale(bone, Vector3.ONE if is_visible_in_tree() else Vector3.ONE * 0.001)


## Weapon model `model` (NAMES) lying under `root`: its muzzle along -Z, centred, a long gun at
## most 0.9 m (as in the hands); `scoped`, with its scope.
static func on_ground(root: Node3D, model: String, scoped := false) -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	holder.rotation.y = PI
	var gun := instantiate(model)
	holder.add_child(gun)
	var length := length(gun)
	if length > 0.9:
		holder.scale = Vector3.ONE * (0.9 / length)
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in gun.find_children("*", "MeshInstance3D", true, false):
		var b := root.global_transform.affine_inverse() * mi.global_transform * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	holder.position -= box.get_center()
	if scoped:
		var mount: Variant = bone_at(gun, "ATTACH_SCOPE", root)
		if mount != null:
			Viewmodel.build_scope(root, (mount as Transform3D).origin + Vector3(0.0, 0.04, 0.0))
