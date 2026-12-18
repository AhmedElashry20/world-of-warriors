class_name CarriedGuns
extends RefCounted
## The weapons a soldier carries when they are not in his hands (PUBG's and Call of Duty's: seen on
## every other player, and on one's own back in the third person view): a long gun down his back
## beside the pack, butt up behind the shoulder and muzzle down; a second one on the other side;
## the pistol in a holster on his right thigh. Each is the weapon's own model, as it lies on the
## ground (Range._pickup_visual), fixed to one of his bones so it moves with him.
## (Until Nov 27 a weapon not in the hands was nowhere: a soldier with a rifle had no pistol on
## him, and one with his pistol out had no rifle.)

## Each place: the bone it goes with (NIMR's), where the weapon's middle is and how the weapon is
## turned (the soldier's own frame at rest: X to his right, Y up, -Z the way he faces). A weapon is
## built with its muzzle along -Z and its top along Y: `turn`'s columns are where its right side,
## its top and its butt end point.
## Down the back: the muzzle down, the top of the weapon against him and its grip and magazine
## away from him, beside the pack (0.6 m tall and 0.35 m wide on the middle of his back: Gear) and
## no deeper than it; the butt leans out over the shoulder a little.
## The holster: on the outside of the right thigh, the muzzle down and a little to the rear, the
## grip to the rear and a little up, where the hand comes down on it.
const PLACES := {
	"back_right": {"bone": "CC_Base_Spine02", "at": Vector3(0.2, 1.1, 0.21), "lean": Vector3(0.0, 0.0, -0.1)},
	"back_left": {"bone": "CC_Base_Spine02", "at": Vector3(-0.2, 1.1, 0.21), "lean": Vector3(0.0, 0.0, 0.1)},
	"holster": {"bone": "CC_Base_R_Thigh", "at": Vector3(0.245, 0.77, 0.005), "lean": Vector3(-0.12, 0.0, 0.0)},
}
## A weapon's turn carried, before its place's lean: its right side to the soldier's right, its top
## the way he faces, its butt end up (so its muzzle is down).
const DOWN := Basis(Vector3(1.0, 0.0, 0.0), Vector3(0.0, 0.0, -1.0), Vector3(0.0, 1.0, 0.0))
## Beyond this (m) a carried weapon is not drawn: a long gun on a back is some pixels at 80 m, a
## holstered pistol at 40.
const FAR_LONG := 80.0
const FAR_PISTOL := 40.0


## Which weapons are carried where (catalog indices, -1 none): {"right", "left", "holster"}. The
## first long gun's place is the right of the back, the second's the left, whichever is in the
## hands, so that neither changes sides when the other is taken up; the pistol's is the holster.
## `slot` 0 the first long gun in the hands, 1 the pistol, 2 the second long gun (Loadout);
## `hands_empty`: nothing is in the hands (falling, under the canopy, down, in a seat), and all of
## them are carried.
static func places(slot: int, primary: int, primary2: int, has_pistol: bool, hands_empty: bool) -> Dictionary:
	var held := primary
	if slot == 2 and primary2 >= 0:
		held = primary2
	elif slot == 1 and has_pistol:
		held = 1
	if hands_empty:
		held = -1
	return {
		"right": primary if primary >= 0 and primary != held else -1,
		"left": primary2 if primary2 >= 0 and primary2 != held and primary2 != primary else -1,
		"holster": 1 if has_pistol and held != 1 else -1,
	}


## A name for the model `data` is drawn with ("" for none): two weapons of one name are one model.
static func key(data: WeaponData) -> String:
	if data == null:
		return ""
	if data.id == "shotgun" or data.model == "Shotgun":
		return "Shotgun"
	if ClassicGun.FOR_WEAPON.has(data.id) or data.model in ClassicGun.NAMES:
		return String(ClassicGun.FOR_WEAPON.get(data.id, data.model)) + ("|scope" if data.scope else "")
	return "carbine" + ("|scope" if data.scope else "")


## How far out from the middle of the back a long gun is carried, by the backpack's level (0 none:
## beside the spine, on the vest; -1 and 2 the usual pack; 3 the largest, 1.2 times as wide): just
## clear of the pack's side.
const BACK_OUT := {0: 0.15, 1: 0.185, 2: 0.2, 3: 0.245}


## Where a weapon carried at `place` is, in the soldier's own frame at rest; `pack` the backpack's
## level (-1: the usual one).
static func rest(place: String, pack := -1) -> Transform3D:
	var p: Dictionary = PLACES[place]
	var at: Vector3 = p["at"]
	if place != "holster":
		at.x = signf(at.x) * float(BACK_OUT.get(pack, BACK_OUT[2]))
	return Transform3D(Basis.from_euler(p["lean"]) * DOWN, at)


## Builds the weapon `data` under `parent` (in the tree, not scaled) as it is carried: its muzzle
## along -Z, its top along Y, its middle at `parent`'s origin; drawn out to `far` metres, throwing
## no shadow of its own. Returns its node.
static func build(parent: Node3D, data: WeaponData, far: float) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	var name := key(data)
	if name == "Shotgun":
		ShotgunModel.build(root)
	elif name.begins_with("carbine"):
		var built := Viewmodel.build_rifle(root, 0.84)
		if data.scope:
			(built["scope_mesh"] as Node3D).visible = false
			var sc: AABB = built["scope"]
			Viewmodel.build_scope(root, Vector3(sc.get_center().x, sc.position.y + sc.size.y * 0.55, sc.get_center().z + 0.02))
	else:
		ClassicGun.on_ground(root, name.get_slice("|", 0), data.scope)
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = far
		if not mi.is_visible_in_tree() or mi.mesh == null:
			continue
		var b := root.global_transform.affine_inverse() * mi.global_transform * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	for child: Node in root.get_children():
		if child is Node3D:
			(child as Node3D).position -= box.get_center()
	root.set_meta("size", box.size)
	return root


## The holstered pistol on the low tiers (Quality.gear_far): its grip alone standing out of the
## holster, dull dark metal, one small mesh, no textures (the owner's v28 picture, Dec 17: a white
## patch where the pistol rides on the thigh, on his phone at Low; the full textured pistol there
## is also a draw call of its own on every soldier near). In the frame build() gives a pistol.
const GRIP_COLOUR := Color(0.07, 0.07, 0.075)
static var _grip_mesh: ArrayMesh
static func build_grip(parent: Node3D, far: float) -> Node3D:
	if _grip_mesh == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		# [size, middle]: the slide's back above the holster and the grip down behind it.
		for part: Array in [[Vector3(0.026, 0.03, 0.05), Vector3(0.0, 0.06, 0.06)], [Vector3(0.03, 0.11, 0.04), Vector3(0.0, 0.0, 0.085)]]:
			var box := BoxMesh.new()
			box.size = part[0]
			st.append_from(box, 0, Transform3D(Basis.IDENTITY, part[1]))
		_grip_mesh = st.commit()
		var mat := StandardMaterial3D.new()
		mat.albedo_color = GRIP_COLOUR
		mat.roughness = 0.7
		mat.metallic = 0.3
		_grip_mesh.surface_set_material(0, mat)
	var root := Node3D.new()
	parent.add_child(root)
	var mi := MeshInstance3D.new()
	mi.mesh = _grip_mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = far
	root.add_child(mi)
	root.set_meta("size", Vector3(0.04, 0.16, 0.23))
	return root


## The holster's colour: dark nylon.
const HOLSTER_COLOUR := Color(0.1, 0.105, 0.085)
static var _holster_mesh: ArrayMesh


## The pistol's holster, in the pistol's own frame (its muzzle along -Z, its top along Y, its
## middle at the origin; a pistol 0.23 m long, 0.16 m tall and 0.04 m thick): a sleeve over its
## slide and frame from the muzzle to the trigger guard, a cover over the guard, and a plate behind
## it against the thigh (the pistol's left side). The grip stands clear above it for the hand. One
## mesh, built once.
static func build_holster(parent: Node3D) -> MeshInstance3D:
	if _holster_mesh == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		# [size, middle]
		for part: Array in [[Vector3(0.05, 0.075, 0.15), Vector3(0.0, 0.045, -0.05)], [Vector3(0.046, 0.05, 0.07), Vector3(0.0, -0.015, -0.02)],
				[Vector3(0.008, 0.125, 0.18), Vector3(-0.028, 0.02, -0.035)]]:
			var box := BoxMesh.new()
			box.size = part[0]
			st.append_from(box, 0, Transform3D(Basis.IDENTITY, part[1]))
		_holster_mesh = st.commit()
		var mat := StandardMaterial3D.new()
		mat.albedo_color = HOLSTER_COLOUR
		mat.roughness = 0.9
		_holster_mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.name = "Holster"
	mi.mesh = _holster_mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = FAR_PISTOL
	parent.add_child(mi)
	return mi
