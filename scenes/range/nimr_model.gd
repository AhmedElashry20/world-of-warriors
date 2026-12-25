class_name NimrModel
extends RefCounted
## "النمر" (NIMR), the owner's first character (his character sheet: combat helmet, goggles and face
## mask, plate carrier with pouches, gloves, boots): DanlyVostok's "Soldier Full Tactical Gear"
## (Sketchfab, CC-BY, see CREDITS.md), on a Character Creator skeleton (CC_Base_*). The FBX names
## its maps as PNG; they are smaller JPEGs here, so each material is dressed in code from
## textures/<material>_albedo / _normal / _roughness / _AO.

const SCENE := "res://assets/characters/nimr/nimr.fbx"
## The merged body with its levels of detail, baked by tools/bake_nimr_lods.gd (merging here at
## run time would drop them: every soldier drew all ~61k triangles at any distance).
const BAKED := "res://assets/characters/nimr/nimr_body_lod.res"
const TEX := "res://assets/characters/nimr/textures/"
## The body as one surface on one atlas (the owner's soldier command, 2026-12-16): the eight body
## materials below, each a draw of its own and drawn again into every shadow split, are one
## surface (tools/nimr_atlas_bake.gd) on one material (nimr_atlas.gdshader) whose maps hold them
## all (tools/nimr_atlas_pack.py). The team, the kit's levels and the creation screen's tint are each
## soldier's own instance uniforms on it; an outfit is a material of its own, shared.
const ATLAS_BAKED := "res://assets/characters/nimr/nimr_body_atlas.res"
const ATLAS_DIR := "res://assets/characters/nimr/atlas/"
const ATLAS_NAME := "NimrAtlas"
const ATLAS_SHADER := preload("res://scenes/range/nimr_atlas.gdshader")
## The parts in the atlas's cells (left to right, the top row first): the shader's part indices.
const ATLAS_PARTS := ["Mark_Kitel_1", "Mark_Pants_1", "Mark_HeadMasked", "Mark_Helmet1",
	"Mark_Plate_1", "Mark_Gloves_1", "Mark_Pouches_1", "Mark_Boots_2"]
## Off: the eight materials as before (for comparing, and the tests of the old body).
static var use_atlas := true
## The material names in the file, and the maps they use (several use another's).
const MAPS := {"Mark_HeadMasked": "Mark_Head", "Mark_Helmet1": "Mark_Helmet1", "Mark_Plate_1": "Mark_Plate_1",
	"Mark_Gloves_1": "Mark_Gloves_1", "Mark_Pouches_1": "Mark_Pouches_1", "Mark_Boots_2": "Mark_Boots_2",
	"Mark_Kitel_1": "Mark_Kitel_1", "Mark_Pants_1": "Mark_Pants_1", "Mark_Eye": "Mark_Eye"}

## The two sides told apart at a glance (the owner's palette for ours: sand and tan over the
## olive cloth; the mercenaries in black, as his black-gear soldier). Only the cloth and kit are
## tinted, not the skin, eyes or lenses.
const TEAM_TINT := {0: Color(1.06, 0.98, 0.78), 1: Color(0.58, 0.57, 0.56)}
## The team's printed camo toned down: team 0's sand print read near white in the lobby's and the
## desert's sun (Dec 14, "washed out"); a darker, browner sand keeps it apart from team 1's grey.
const TEAM_CAMO_TONE := {0: Color(0.74, 0.68, 0.58), 1: Color.WHITE}
## The cloth that wears the team's camouflage print in a team match (the rest takes TEAM_TINT).
const CAMO := ["Mark_Kitel_1", "Mark_Pants_1"]
const CLOTH := ["Mark_Kitel_1", "Mark_Pants_1", "Mark_Plate_1", "Mark_Pouches_1", "Mark_Helmet1", "Mark_Gloves_1", "Mark_Boots_2"]

static var _materials := {}
## The face mask's cloth toned down (multiplies its map): see material().
const HEAD_MASK_TONE := Color(0.74, 0.68, 0.66)
## The issued boots: their map is a pale grey suede that read as white trainers in the sun (the
## lobby, "the player looks old", the owner). Worn as coyote-brown boots, as soldiers' are.
const BOOT_TONE := Color(0.62, 0.52, 0.4)


## The creation screen's "outfit" choices as tints on the cloth: its own olive, our side's khaki,
## black, desert sand, urban grey, forest green.
const OUTFIT_TINTS := [Color.WHITE, Color(1.25, 1.15, 0.88), Color(0.45, 0.45, 0.48), Color(1.45, 1.32, 1.05),
	Color(0.85, 0.87, 0.9), Color(0.8, 1.02, 0.78)]
## Each tint's swatch on the creation screen (the cloth as it comes out under it).
const OUTFIT_SWATCH := [Color("5f6244"), Color("8a7d55"), Color("2a2b2c"), Color("b3a079"), Color("5b5e60"), Color("4b6340")]


## Whether a surface's material (by its name in the file) is NIMR's own. Everything else under
## him (the holster and the pistol on the thigh, the guns on the back: SoldierModel's carry mounts
## hang off his skeleton; his gear keeps its own override) is left as it is: dressed as a NIMR part
## of no name, the holster and the pistol came out a flat white (the owner's v28 picture, Dec 17,
## a white patch on the thigh, after any change of team, kit or outfit).
static func _own(name: String) -> bool:
	return name == ATLAS_NAME or name.begins_with("Mark_")


## Dresses NIMR under `node` with the cloth tinted `tint` (white: its own olive).
static func set_tint(node: Node3D, tint: Color) -> void:
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s)
			var name := String(src.resource_name) if src else ""
			if not _own(name):
				continue
			if name == ATLAS_NAME:
				mi.set_surface_override_material(s, atlas_material())
				var c := _rgb(tint)
				mi.set_instance_shader_parameter("cloth_tint", Vector4.ONE if tint == Color.WHITE else Vector4(c.x, c.y, c.z, 2.0))
				continue
			if not name in CLOTH or tint == Color.WHITE:
				mi.set_surface_override_material(s, material(name))
				continue
			var key := "%s|%s" % [name, tint]
			if not _materials.has(key):
				var m := (material(name) as StandardMaterial3D).duplicate() as StandardMaterial3D
				m.albedo_color = tint
				_materials[key] = m
			mi.set_surface_override_material(s, _materials[key])


## Dresses NIMR under `node` in the colours of team `team` (-1: the cloth's own olive).
static func set_team(node: Node3D, team: int) -> void:
	_wear_parts(node, [])
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s)
			var name := String(src.resource_name) if src else ""
			if _own(name):
				mi.set_surface_override_material(s, material(name, team))
	_atlas_own(node, team, 2, 2)


## The atlas body's own settings (instance uniforms): the team, the helmet's and vest's levels, and
## the cloth as it comes (set_tint's tint off).
static func _atlas_own(node: Node3D, team: int, helmet: int, vest: int) -> void:
	var body := node.find_child("NimrBody", true, false) as MeshInstance3D
	if body == null or body.mesh == null or body.mesh.get_surface_count() != 1:
		return
	body.set_instance_shader_parameter("team", float(team) if team == 0 or team == 1 else -1.0)
	body.set_instance_shader_parameter("kit", Vector4(helmet, vest, 1.0 if node.get_meta("civ", false) else 0.0, 0.0))
	body.set_instance_shader_parameter("cloth_tint", Vector4.ONE)


## The side `node`'s soldier is on for this screen's player: 1 with them, -1 against, 0 neither (no
## bands, no edge): blue and red-orange, told apart by any eye, as the match's names and scores are.
const SIDE_COLOUR := {1: Color(0.08, 0.38, 1.0), -1: Color(1.0, 0.2, 0.05)}
## (After dark, `side_night`, set by the Range with its light: the bands give next to no light of
## their own on a mate and none on a foe, whose colour then shows only where a lamp falls on him:
## who stands in a dark lane is hidden.)
static var side_night := false
const NIGHT_MATE := 0.3
const NIGHT_FOE := 0.004


static func set_side(node: Node3D, side: int) -> void:
	var body := node.find_child("NimrBody", true, false) as MeshInstance3D
	if body == null or body.mesh == null or body.mesh.get_surface_count() != 1:
		return
	var c: Color = SIDE_COLOUR.get(side, Color(0, 0, 0))
	body.set_instance_shader_parameter("side", Vector4(c.r, c.g, c.b, side_light(side)))


static func side_light(side: int) -> float:
	if side == 0:
		return 0.0
	return 1.0 if not side_night else (NIGHT_MATE if side > 0 else NIGHT_FOE)


## In civilian clothes (`on`, SoldierModel._wear_civilian): only the helmet, the vest and its
## pouches drawn of him (his shirt, trousers, head, gloves and boots folded away in the atlas
## shader; the eyes and the glasses not drawn), the civilian body under them.
static func set_civilian(node: Node3D, on: bool) -> void:
	node.set_meta("civ", on)
	var body := node.find_child("NimrBody", true, false) as MeshInstance3D
	if body and body.mesh and body.mesh.get_surface_count() == 1:
		var k: Variant = body.get_instance_shader_parameter("kit")
		var kit: Vector4 = k if k is Vector4 else Vector4(2.0, 2.0, 0.0, 0.0)
		kit.z = 1.0 if on else 0.0
		body.set_instance_shader_parameter("kit", kit)
	var detail := node.find_child("NimrDetail", true, false) as GeometryInstance3D
	if detail:
		detail.visible = not on


## The kit worn shown by its level (the owner: "the helmet, the vest and the backpack in three
## levels", seen on the body as PUBG's): `helmet` 0 none (the helmet and its glasses' lenses not
## drawn: the face mask shows), 1 a plain steel grey, 2 his own, 3 darker and harder; `vest` 0 none
## (the plates and pouches not drawn: the shirt shows), 1 a soft black vest without pouches, 2 his
## own, 3 a sand-coloured heavy carrier. On top of the team's tint, per body (its own materials).
const LEVEL_TINT := {1: Color(0.62, 0.64, 0.66), 2: Color.WHITE, 3: Color(1.18, 1.05, 0.78)}
const VEST_TINT := {1: Color(0.32, 0.32, 0.34), 2: Color.WHITE, 3: Color(1.3, 1.16, 0.86)}
static var _clear: StandardMaterial3D


## The parts the kit leaves off (set_kit): the helmet and its lenses, the vest, the pouches.
static func _kit_off(helmet: int, vest: int) -> Array:
	var off := []
	if helmet <= 0:
		off.append_array(["Mark_Helmet1", "Mark_SunGlusses_Glus"])
	if vest <= 0:
		off.append("Mark_Plate_1")
	if vest < 2:
		off.append("Mark_Pouches_1")
	return off


## The body (NimrBody, NimrDetail) without the parts in `off`. A part only made clear was still
## drawn, and in the transparent pass: some 4 draws for each bot with no helmet or vest.
static var _worn := {}
static func _wear_parts(node: Node3D, off: Array) -> void:
	if _main_part == null:
		return
	for mi: MeshInstance3D in node.find_children("Nimr*", "MeshInstance3D", true, false):
		var base: ArrayMesh = _main_part if mi.name == "NimrBody" else _detail_part if mi.name == "NimrDetail" else null
		# (The atlas body as one surface: the parts the kit leaves off are folded away in its shader.)
		if base == null or base.get_surface_count() == 1 and mi.name == "NimrBody":
			continue
		var key := "%s|%s" % [mi.name, off]
		if not _worn.has(key):
			_worn[key] = base if off.is_empty() else surfaces_of(base, off, false)
		if mi.mesh != _worn[key]:
			mi.mesh = _worn[key]


static func set_kit(node: Node3D, team: int, helmet: int, vest: int) -> void:
	_wear_parts(node, _kit_off(helmet, vest))
	if _clear == null:
		_clear = StandardMaterial3D.new()
		_clear.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_clear.albedo_color = Color(0, 0, 0, 0)
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s)
			var name := String(src.resource_name) if src else ""
			if not _own(name):
				continue
			var base := material(name, team)
			if name == ATLAS_NAME:
				mi.set_surface_override_material(s, base)
				continue
			var on := true
			var tint := Color.WHITE
			if name == "Mark_Helmet1":
				on = helmet > 0
				tint = LEVEL_TINT.get(helmet, Color.WHITE)
			elif name.ends_with("_Glus"):
				on = helmet > 0
			elif name == "Mark_Plate_1":
				on = vest > 0
				tint = VEST_TINT.get(vest, Color.WHITE)
			elif name == "Mark_Pouches_1":
				on = vest >= 2
				tint = VEST_TINT.get(vest, Color.WHITE)
			if not on:
				mi.set_surface_override_material(s, _clear)
			elif tint == Color.WHITE:
				mi.set_surface_override_material(s, base)
			else:
				var mine := (base as StandardMaterial3D).duplicate() as StandardMaterial3D
				mine.albedo_color = mine.albedo_color * tint
				mi.set_surface_override_material(s, mine)
	_atlas_own(node, team, helmet, vest)


## Dresses NIMR under `node` in the wardrobe's outfit `o` (Outfits): the shirt, trousers, boots
## and helmet in their chosen colours over whatever set_team / set_kit put on (a part taken off
## by the kit stays off).
static func dress(node: Node3D, o: Dictionary) -> void:
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s)
			var name := String(src.resource_name) if src else ""
			if name == ATLAS_NAME:
				mi.set_surface_override_material(s, atlas_material(Outfits.worn(o)))
				continue
			if not Outfits.NIMR_SLOTS.has(name) or mi.get_surface_override_material(s) == _clear and _clear != null:
				continue
			var m := Outfits.nimr_material(name, material(name) as StandardMaterial3D, Outfits.worn(o))
			if m:
				mi.set_surface_override_material(s, m)


## For measuring only (Settings.perf_off "nimr_parts"): the 23 parts on their 11 Skins, as in the file.
static var as_file := false
## The parts merged (built once, shared by every NIMR).
static var _merged: ArrayMesh
## The merged body split in two (built once): the small surfaces of the face, the eyes and the
## glasses' lenses (DETAIL), drawn only near (NimrDetail: SoldierModel.DETAIL_FAR), and the rest
## (NimrBody). Far off each was a draw call of its own for a few pixels.
const DETAIL := ["Mark_Eye", "Mark_SunGlusses_Glus"]
## The file is in centimetres (the body 182 units tall) under a 0.01 scale: its levels of detail were
## picked as if he stood 182 m tall (some 64k triangles at 300 m). Scaled back here.
const LOD_BIAS := 0.01
static var _main_part: ArrayMesh
static var _detail_part: ArrayMesh


## `mesh` without the surfaces whose material is (`keep` false) or is not (`keep` true) in `names`;
## each kept surface with its levels of detail and material.
static func surfaces_of(mesh: ArrayMesh, names: Array, keep: bool) -> ArrayMesh:
	var out := mesh.duplicate() as ArrayMesh
	for s in range(out.get_surface_count() - 1, -1, -1):
		var mat := out.surface_get_material(s)
		var named := mat != null and String(mat.resource_name) in names
		if named != keep:
			out.surface_remove(s)
	return out


static func instantiate() -> Node3D:
	var scene: Node3D = (load(SCENE) as PackedScene).instantiate()
	if not as_file:
		_merge(scene)
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s)
			var name := String(src.resource_name) if src else ""
			mi.set_surface_override_material(s, material(name))
	return scene


## The file's 23 skinned parts as one, a surface per material (10): each part was a draw of its own,
## and its 11 Skins (all the same binds: checked, names, bones and poses alike) were each posed
## apart every frame, all 113 bones. The parts all sit at the skeleton's origin, unmoved.
static func _merge(scene: Node3D) -> void:
	var parts: Array[MeshInstance3D] = []
	parts.assign(scene.find_children("*", "MeshInstance3D", true, false))
	if parts.is_empty():
		return
	if _merged == null:
		if use_atlas and ResourceLoader.exists(ATLAS_BAKED):
			_merged = load(ATLAS_BAKED) as ArrayMesh
		elif ResourceLoader.exists(BAKED):
			_merged = load(BAKED) as ArrayMesh
		if _merged == null:
			_merged = _merged_mesh(parts)
	if _main_part == null:
		_main_part = surfaces_of(_merged, DETAIL, false)
		_detail_part = surfaces_of(_merged, DETAIL, true)
	for k in 2:
		var one := MeshInstance3D.new()
		one.name = "NimrBody" if k == 0 else "NimrDetail"
		one.mesh = _main_part if k == 0 else _detail_part
		one.skin = parts[0].skin
		one.lod_bias = LOD_BIAS
		# (The eyes and the lenses: too small for a shadow of their own, the face's covers them.)
		if k == 1:
			one.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parts[0].get_parent().add_child(one)
		one.skeleton = one.get_path_to(parts[0].get_node(parts[0].skeleton))
	for mi in parts:
		mi.get_parent().remove_child(mi)
		mi.free()


static func _merged_mesh(parts: Array[MeshInstance3D]) -> ArrayMesh:
	# Material name -> [the material, its parts' arrays].
	var groups := {}
	for mi in parts:
		var m := mi.mesh
		for s in m.get_surface_count():
			var mat := m.surface_get_material(s)
			var key := String(mat.resource_name) if mat else ""
			if not groups.has(key):
				groups[key] = [mat, []]
			(groups[key][1] as Array).append(m.surface_get_arrays(s))
	var out := ArrayMesh.new()
	for key: String in groups:
		var lists: Array = groups[key][1]
		# Some parts weigh 8 bones a vertex, some 4: all 8 if any is (the other 4 weighed nothing).
		var eight := false
		for a: Array in lists:
			eight = eight or (a[Mesh.ARRAY_BONES] as PackedInt32Array).size() == (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() * 8
		var verts := PackedVector3Array()
		var normals := PackedVector3Array()
		var tangents := PackedFloat32Array()
		var uvs := PackedVector2Array()
		var bones := PackedInt32Array()
		var weights := PackedFloat32Array()
		var index := PackedInt32Array()
		for a: Array in lists:
			var base := verts.size()
			var n := (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			verts.append_array(a[Mesh.ARRAY_VERTEX])
			normals.append_array(a[Mesh.ARRAY_NORMAL])
			tangents.append_array(a[Mesh.ARRAY_TANGENT])
			uvs.append_array(a[Mesh.ARRAY_TEX_UV])
			var b: PackedInt32Array = a[Mesh.ARRAY_BONES]
			var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
			if eight and b.size() == n * 4:
				for v in n:
					for k in 4:
						bones.append(b[v * 4 + k])
						weights.append(w[v * 4 + k])
					for k in 4:
						bones.append(0)
						weights.append(0.0)
			else:
				bones.append_array(b)
				weights.append_array(w)
			for i: int in a[Mesh.ARRAY_INDEX]:
				index.append(base + i)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TANGENT] = tangents
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_BONES] = bones
		arrays[Mesh.ARRAY_WEIGHTS] = weights
		arrays[Mesh.ARRAY_INDEX] = index
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
			Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if eight else 0)
		out.surface_set_material(out.get_surface_count() - 1, groups[key][0])
	return out


## How each part takes the light, on top of its maps (part 14, "the graphics are weak", the owner):
## normal: how deep its normal map reads (the weave, seams, stitching); spec: how much it shines
## (cloth hardly does, leather and plastic more); rim: a soft sheen at its edges against the light
## (cloth fuzz, the outline that keeps a soldier off the background); rough: its roughness where it
## has no map. Folds and creases keep some shade in the sun too (AO_LIGHT). All of it lives in the
## part's one shader: no texture, pass or draw is added.
const LOOK := {
	"Mark_Kitel_1": {"normal": 1.5, "spec": 0.25, "rim": 0.2, "tint": 0.5},
	"Mark_Pants_1": {"normal": 1.5, "spec": 0.25, "rim": 0.2, "tint": 0.5},
	"Mark_HeadMasked": {"normal": 1.4, "spec": 0.2, "rim": 0.0, "tint": 0.0},
	"Mark_Plate_1": {"normal": 1.4, "spec": 0.3, "rim": 0.3, "tint": 0.5},
	"Mark_Pouches_1": {"normal": 1.4, "spec": 0.3, "rim": 0.3, "tint": 0.5, "metal": true},
	"Mark_Helmet1": {"normal": 1.25, "spec": 0.45, "rim": 0.2, "tint": 0.4},
	"Mark_Gloves_1": {"normal": 1.3, "spec": 0.4, "rim": 0.2, "tint": 0.4},
	"Mark_Boots_2": {"normal": 1.3, "spec": 0.3, "rim": 0.15, "tint": 0.3, "rough": 0.75},
}
const AO_LIGHT := 0.35
## A little of the cloth's own colour given back as the light bounced up off the sunlit street and
## walls (outfit.gdshader shade_lift): out of the sun the olive trousers and boots read near black
## against walls in the same shade (Dec 13).
const SHADE_LIFT := 0.12


static func material(name: String, team := -1) -> Material:
	if name == ATLAS_NAME:
		return atlas_material()
	var key := "%s|%d" % [name, team]
	if _materials.has(key):
		return _materials[key]
	if team >= 0 and name in CAMO and (team == 0 or team == 1):
		# The shirt and trousers in the team's camouflage print (tools/nimr_camo.py), untinted.
		var printed := (material(name) as StandardMaterial3D).duplicate() as StandardMaterial3D
		printed.albedo_texture = load(_sharp(TEX + name + "_albedo_team%d" % team))
		printed.albedo_color = TEAM_CAMO_TONE.get(team, Color.WHITE)
		if printed.emission_enabled:
			printed.emission_texture = printed.albedo_texture
		_materials[key] = printed
		return printed
	if team >= 0 and name in CLOTH:
		var tinted := (material(name) as StandardMaterial3D).duplicate() as StandardMaterial3D
		# (Over the part's own tone: the boots stay boots-coloured, BOOT_TONE.)
		tinted.albedo_color = tinted.albedo_color * TEAM_TINT.get(team, Color.WHITE)
		tinted.emission = tinted.albedo_color
		_materials[key] = tinted
		return tinted
	if team >= 0:
		return material(name)
	var m := StandardMaterial3D.new()
	if name.contains("Glus"):
		# The goggles' lenses: dark, glossy.
		m.albedo_color = Color(0.05, 0.05, 0.06)
		m.metallic = 0.6
		m.roughness = 0.08
	else:
		var base := String(MAPS.get(name, name))
		var tex := func(kinds: Array) -> Texture2D:
			for k: String in kinds:
				var p := _sharp(TEX + base + "_" + k)
				if ResourceLoader.exists(p):
					return load(p)
			return null
		m.albedo_texture = tex.call(["albedo"])
		if m.albedo_texture:
			m.emission_enabled = true
			m.emission = Color.WHITE
			m.emission_texture = m.albedo_texture
			m.emission_energy_multiplier = SHADE_LIFT
		var n: Texture2D = tex.call(["normal"])
		if n:
			m.normal_enabled = true
			m.normal_texture = n
		var r: Texture2D = tex.call(["roughness"])
		m.roughness = 1.0 if r else 0.8
		m.roughness_texture = r
		var ao: Texture2D = tex.call(["ao"])
		if ao:
			m.ao_enabled = true
			m.ao_texture = ao
		var look: Dictionary = LOOK.get(name, {})
		if not look.is_empty():
			if n:
				m.normal_scale = look["normal"]
			m.metallic_specular = look["spec"]
			m.rim_enabled = look["rim"] > 0.0
			m.rim = look["rim"]
			m.rim_tint = look["tint"]
			if not r and look.has("rough"):
				m.roughness = look["rough"]
			if ao:
				m.ao_light_affect = AO_LIGHT
			if look.get("metal", false):
				# The buckles, clips and rings: metal where the pouches' metallic map says so.
				var mt: Texture2D = tex.call(["metallic"])
				if mt:
					m.metallic = 1.0
					m.metallic_texture = mt
		if name == "Mark_HeadMasked":
			# The face mask's cloth: its map is a bright, yellowish olive with no roughness map, and
			# in the sun it read as a green plastic face ("the player does not look real", the
			# owner). Toned down to the shirt's dull olive, and as matt as cloth.
			m.albedo_color = HEAD_MASK_TONE
			m.roughness = 1.0
		if name == "Mark_Boots_2":
			m.albedo_color = BOOT_TONE
			m.emission = BOOT_TONE
	_materials[key] = m
	return m


## The atlas body's material in the outfit `o` (Outfits.worn's slots; empty or all "default": as
## issued), shared by every soldier wearing it. Its per-part arrays are the eight materials' own
## (material(), LOOK), the outfit's slots as Outfits.nimr_material sets them.
static func atlas_material(o: Dictionary = {}) -> ShaderMaterial:
	var key := "atlas|%s" % _outfit_key(o)
	if _materials.has(key):
		return _materials[key]
	var m := ShaderMaterial.new()
	m.shader = ATLAS_SHADER
	_atlas_defaults(m)
	var wear := PackedFloat32Array([0, 0, 0, 0, 0, 0, 0, 0])
	var amount := PackedFloat32Array([1, 1, 1, 1, 1, 1, 1, 1])
	var scale := PackedFloat32Array([2, 2, 2, 2, 2, 2, 2, 2])
	var lum := PackedFloat32Array([0.2, 0.2, 0.2, 0.2, 0.2, 0.2, 0.2, 0.2])
	# (The city collection's print, CityLooks: its layer, -1 the camouflage's own blobs.)
	var layer := PackedFloat32Array([-1, -1, -1, -1, -1, -1, -1, -1])
	var stops := PackedVector3Array()
	stops.resize(32)
	for name: String in Outfits.NIMR_SLOTS:
		var i := ATLAS_PARTS.find(name)
		var slot: String = Outfits.NIMR_SLOTS[name][0]
		var choice := String(o.get(slot, "default"))
		var s := Outfits.stops(slot, choice)
		if i < 0 or s.is_empty():
			continue
		wear[i] = 2.0 if choice in Outfits.PATTERNED else 1.0
		amount[i] = 0.0 if slot in ["shoes", "face"] or choice in Outfits.PLAIN else 1.0
		scale[i] = Outfits.print_scale(slot, choice)
		layer[i] = CityLooks.layer(choice)
		lum[i] = float(Outfits.NIMR_SLOTS[name][1])
		var v := Outfits.stop_vectors(s)
		for k in 4:
			stops[i * 4 + k] = v[k]
	m.set_shader_parameter("wear", wear)
	m.set_shader_parameter("print_amount", amount)
	m.set_shader_parameter("print_scale", scale)
	m.set_shader_parameter("city_layer", layer)
	m.set_shader_parameter("lum_mid", lum)
	m.set_shader_parameter("stops", stops)
	_materials[key] = m
	return m


## The outfit's choices in a fixed order ("" for as issued throughout).
static func _outfit_key(o: Dictionary) -> String:
	var parts := []
	for name: String in Outfits.NIMR_SLOTS:
		var slot: String = Outfits.NIMR_SLOTS[name][0]
		var choice := String(o.get(slot, "default"))
		if not Outfits.stops(slot, choice).is_empty():
			parts.append("%s=%s" % [slot, choice])
	return ",".join(parts)


static func _rgb(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)


static func _atlas_defaults(m: ShaderMaterial) -> void:
	m.set_shader_parameter("color_map", load(ATLAS_DIR + "body_color.png"))
	m.set_shader_parameter("normal_map", load(ATLAS_DIR + "body_normal.png"))
	m.set_shader_parameter("orm_map", load(ATLAS_DIR + "body_orm_bands.png"))
	m.set_shader_parameter("camo_map", load(ATLAS_DIR + "body_camo.png"))
	m.set_shader_parameter("print_tex", Outfits.PRINT)
	m.set_shader_parameter("city_tex", CityLooks.prints())
	var tone := PackedVector3Array()
	var glow := PackedVector3Array()
	var depth := PackedFloat32Array()
	var spec := PackedFloat32Array()
	var rim := PackedFloat32Array()
	var rim_tint := PackedFloat32Array()
	var ao := PackedFloat32Array()
	for name: String in ATLAS_PARTS:
		var look: Dictionary = LOOK.get(name, {})
		tone.append(_rgb(HEAD_MASK_TONE if name == "Mark_HeadMasked" else BOOT_TONE if name == "Mark_Boots_2" else Color.WHITE))
		glow.append(_rgb(BOOT_TONE if name == "Mark_Boots_2" else Color.WHITE))
		depth.append(float(look.get("normal", 1.0)))
		spec.append(float(look.get("spec", 0.5)))
		rim.append(float(look.get("rim", 0.0)))
		rim_tint.append(float(look.get("tint", 0.5)))
		var has_ao := ResourceLoader.exists(TEX + String(MAPS.get(name, name)) + "_ao.jpg")
		ao.append(AO_LIGHT if has_ao and not look.is_empty() else 0.0)
	m.set_shader_parameter("tone", tone)
	m.set_shader_parameter("glow", glow)
	m.set_shader_parameter("normal_depth", depth)
	m.set_shader_parameter("specular", spec)
	m.set_shader_parameter("rim", rim)
	m.set_shader_parameter("rim_tint", rim_tint)
	m.set_shader_parameter("ao_light", ao)
	m.set_shader_parameter("shade_lift", SHADE_LIFT)
	m.set_shader_parameter("team_tint", PackedVector3Array([_rgb(TEAM_TINT[0]), _rgb(TEAM_TINT[1])]))
	m.set_shader_parameter("camo_tone", PackedVector3Array([_rgb(TEAM_CAMO_TONE[0]), _rgb(TEAM_CAMO_TONE[1])]))
	var helmet := PackedVector3Array()
	var vest := PackedVector3Array()
	for level in 4:
		helmet.append(_rgb(LEVEL_TINT.get(level, Color.WHITE)))
		vest.append(_rgb(VEST_TINT.get(level, Color.WHITE)))
	m.set_shader_parameter("helmet_tint", helmet)
	m.set_shader_parameter("vest_tint", vest)


## `stem`.jpg, or on the desktop its 2K copy `stem`_2k.jpg where there is one (the shirt,
## trousers, plates and head: the model's own 2K maps). The 1K maps keep their names, as the FBX
## points at them; the Android export leaves the 2K ones out.
static func _sharp(stem: String) -> String:
	var big := stem + "_2k.jpg"
	if not OS.has_feature("mobile") and ResourceLoader.exists(big):
		return big
	return stem + ".jpg"
