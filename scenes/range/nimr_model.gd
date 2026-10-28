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


## Dresses NIMR under `node` in the colours of team `team` (-1: the cloth's own olive).
static func set_team(node: Node3D, team: int) -> void:
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s)
			mi.set_surface_override_material(s, material(String(src.resource_name) if src else "", team))


static func instantiate() -> Node3D:
	var scene: Node3D = (load(SCENE) as PackedScene).instantiate()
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
