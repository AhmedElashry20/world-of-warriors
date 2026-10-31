class_name NimrModel
extends RefCounted
## "النمر" (NIMR), the owner's first character (his character sheet: combat helmet, goggles and face
## mask, plate carrier with pouches, gloves, boots): DanlyVostok's "Soldier Full Tactical Gear"
## (Sketchfab, CC-BY, see CREDITS.md), on a Character Creator skeleton (CC_Base_*). The FBX names
## its maps as PNG; they are smaller JPEGs here, so each material is dressed in code from
## textures/<material>_albedo / _normal / _roughness / _AO.

const SCENE := "res://assets/characters/nimr/nimr.fbx"
const TEX := "res://assets/characters/nimr/textures/"
## The material names in the file, and the maps they use (several use another's).
const MAPS := {"Mark_HeadMasked": "Mark_Head", "Mark_Helmet1": "Mark_Helmet1", "Mark_Plate_1": "Mark_Plate_1",
	"Mark_Gloves_1": "Mark_Gloves_1", "Mark_Pouches_1": "Mark_Pouches_1", "Mark_Boots_2": "Mark_Boots_2",
	"Mark_Kitel_1": "Mark_Kitel_1", "Mark_Pants_1": "Mark_Pants_1", "Mark_Eye": "Mark_Eye"}

## The two sides told apart at a glance (the owner's palette for ours: sand and tan over the
## olive cloth; the mercenaries in black, as his black-gear soldier). Only the cloth and kit are
## tinted, not the skin, eyes or lenses.
const TEAM_TINT := {0: Color(1.25, 1.15, 0.88), 1: Color(0.45, 0.45, 0.48)}
const CLOTH := ["Mark_Kitel_1", "Mark_Pants_1", "Mark_Plate_1", "Mark_Pouches_1", "Mark_Helmet1", "Mark_Gloves_1", "Mark_Boots_2"]

static var _materials := {}


## The creation screen's "outfit" choices as tints on the cloth: its own olive, our side's khaki,
## black, desert sand, urban grey, forest green.
const OUTFIT_TINTS := [Color.WHITE, Color(1.25, 1.15, 0.88), Color(0.45, 0.45, 0.48), Color(1.45, 1.32, 1.05),
	Color(0.85, 0.87, 0.9), Color(0.8, 1.02, 0.78)]
## Each tint's swatch on the creation screen (the cloth as it comes out under it).
const OUTFIT_SWATCH := [Color("5f6244"), Color("8a7d55"), Color("2a2b2c"), Color("b3a079"), Color("5b5e60"), Color("4b6340")]


## Dresses NIMR under `node` with the cloth tinted `tint` (white: its own olive).
static func set_tint(node: Node3D, tint: Color) -> void:
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s)
			var name := String(src.resource_name) if src else ""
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
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s)
			mi.set_surface_override_material(s, material(String(src.resource_name) if src else "", team))


## For measuring only (Settings.perf_off "nimr_skins"): each part on its own Skin, as in the file.
static var own_skins := false


static func instantiate() -> Node3D:
	var scene: Node3D = (load(SCENE) as PackedScene).instantiate()
	# Its 23 parts come on 11 Skins, all the same binds (checked: names, bones and poses alike):
	# each Skin is posed apart every frame (113 bones each), so all share the first.
	var skin: Skin = null
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		if own_skins:
			break
		if skin == null:
			skin = mi.skin
		elif mi.skin and mi.skin.get_bind_count() == skin.get_bind_count():
			mi.skin = skin
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s)
			var name := String(src.resource_name) if src else ""
			mi.set_surface_override_material(s, material(name))
	return scene


static func material(name: String, team := -1) -> Material:
	var key := "%s|%d" % [name, team]
	if _materials.has(key):
		return _materials[key]
	if team >= 0 and name in CLOTH:
		var tinted := (material(name) as StandardMaterial3D).duplicate() as StandardMaterial3D
		tinted.albedo_color = TEAM_TINT.get(team, Color.WHITE)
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
				var p := TEX + base + "_" + k + ".jpg"
				if ResourceLoader.exists(p):
					return load(p)
			return null
		m.albedo_texture = tex.call(["albedo"])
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
	_materials[key] = m
	return m
