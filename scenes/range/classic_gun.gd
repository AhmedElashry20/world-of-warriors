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

## Models from elsewhere (glTF, no bones): their parts' places by hand, in metres in the model's
## own frame (muzzle along +Z, as the pack's), read off its side view. The light machine gun is
## DJMaesen's "LMG" (Sketchfab, CC BY 4.0, the owner's chosen link): 1.01 m long.
const GLB := {
	# (Measured from its vertices, the top and bottom every 5 cm along it: the barrel 2 cm thick
	# out to +0.70, the front sight's top 0.146 at 0.475, the feed cover's 0.148 over 0.0-0.25,
	# the grip down to -0.065 just behind 0, the ammo box down to -0.086 at 0.05-0.20. The eye
	# goes 1.2 cm over the front sight, clear of the cover.)
	# Its look: the model's colour map is far darker than the pack's guns' (mean 0.11 of 1 against
	# their 0.21 to 0.27) and three quarters of it is metal (theirs a tenth to a fifth), and this
	# renderer shows a metal only what it mirrors: in the hands it was a black shape with nothing
	# of its parts to see. "lift": its colour drawn this many times brighter (in light); "metal":
	# its metal map held down to this (lit_material).
	"LMG": {"path": "res://assets/weapons/lmg/lmg.glb", "points": {"FX_FIRE": Vector3(0.0, 0.084, 0.70),
		"IRONSIGHT": Vector3(0.0, 0.158, 0.475), "TRIGGER": Vector3(0.0, 0.02, 0.0),
		"MAGAZINE": Vector3(0.0, -0.02, 0.12), "ATTACH_SCOPE": Vector3(0.0, 0.148, 0.12)},
		"lift": 4.0, "metal": 0.3},
}

## Which model each of the game's weapons (WeaponData.id) is drawn with.
const FOR_WEAPON := {"pistol": "1911", "dmr": "M14"}

static var _materials := {}
## A glTF model's materials as they are drawn here (lit_material), by the model's own.
static var _lit := {}


## The weapon `name` (one of NAMES), dressed, as a new node tree (not yet in the scene).
static func instantiate(name: String) -> Node3D:
	if GLB.has(name):
		var g: Node3D = (load(GLB[name]["path"]) as PackedScene).instantiate()
		g.set_meta("points", GLB[name]["points"])
		for mi: MeshInstance3D in g.find_children("*", "MeshInstance3D", true, false):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for s in mi.mesh.get_surface_count():
				var lit := lit_material(name, mi.mesh.surface_get_material(s))
				if lit:
					mi.set_surface_override_material(s, lit)
		return g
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


## Material `src` of the glTF model `name` as it is drawn here: null to keep the model's own, or
## (GLB[name] has a "lift") a copy of it, made once, with its colour map drawn "lift" times
## brighter and its metal held to "metal"; its maps are the model's.
static func lit_material(name: String, src: Material) -> Material:
	var look: Dictionary = GLB.get(name, {})
	if not (src is BaseMaterial3D) or not look.has("lift"):
		return null
	if not _lit.has(src):
		var m := src.duplicate() as BaseMaterial3D
		m.albedo_color = lift_color(float(look["lift"]))
		m.metallic = float(look.get("metal", m.metallic))
		_lit[src] = m
	return _lit[src]


## The material colour that draws a colour map `factor` times brighter: a material's colour is
## written in sRGB and multiplies the map in light, so it is `factor` taken from light to sRGB (more
## than 1 for a factor over 1).
static func lift_color(factor: float) -> Color:
	return Color(factor, factor, factor).linear_to_srgb()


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
	if scene.has_meta("points"):
		var pts: Dictionary = scene.get_meta("points")
		if not pts.has(bone):
			return null
		return space.global_transform.affine_inverse() * scene.global_transform * Transform3D(Basis.IDENTITY, pts[bone])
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
	if scene.has_meta("points"):
		return "MAGAZINE"
	for sk: Skeleton3D in scene.find_children("*", "Skeleton3D", true, false):
		for n in ["MAGAZINE", "MAGASINE"]:
			if sk.find_bone(n) >= 0:
				return n
	return ""


## A node standing where the magazine bone is: moving it moves the magazine (the mesh is skinned
## to the bone, so a reload moves this node, as it moves any weapon's magazine part), and hiding it
## folds the magazine away.
static func mag_driver(scene: Node3D) -> Node3D:
	# (A model with no bones: a marker where its magazine is, moving nothing.)
	if scene.has_meta("points"):
		var marker := Node3D.new()
		scene.add_child(marker)
		marker.position = (scene.get_meta("points") as Dictionary)["MAGAZINE"]
		return marker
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
