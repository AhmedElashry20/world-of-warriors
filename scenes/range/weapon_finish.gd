class_name WeaponFinish
extends RefCounted
## The metal, the furniture and the gloves in the player's hands, toned for the eye's own distance.
##
## The guns' maps are photographs of worn steel, light grey and half polished. Half a metre from the
## eye, under a desert sun and an open sky, the phone's renderer drew them nearly white on top and
## pale blue down the sides (the sky in a polished face), the gloves and the camo beside them cream:
## one washed-out shape against a light street. Here each of the gun's own materials is copied once
## with its colour taken down and warmed a little, less of the sky in it and a duller face, so steel
## is black, the furniture brown and the worn edges are what catches the light. The maps are the
## same and no draw call is added. The guns the soldiers carry are toned the same (SoldierModel).

## The colour kept of a gun's map (a little warm: the sky's blue comes in on every face), its
## reflection, how much of its metal is taken as metal, and how much rougher.
const TONE := Color(0.62, 0.56, 0.47)
const SHEEN := 0.09
const METAL := 0.28
const ROUGHER := 1.2
## The Classic Weapons Pack's guns (ClassicGun), whose maps are darker: taken down less, the sky's
## blue taken out of it. And a part coloured in code (the scopes, the shotgun): its colour is its own.
const PACK_TONE := Color(0.74, 0.7, 0.64)
const PLAIN_TONE := Color(0.95, 0.9, 0.84)
const PLAIN_METAL := 0.4
## The gloves and the issued camo.
const ARM_TONE := Color(0.52, 0.5, 0.45)
## What a store paint is laid over (GunPaint): its own colour is the look sold, taken down less.
const PAINT_BASE := Color(0.82, 0.82, 0.8)

static var _made := {}


## Whether `m` is taken down: a lit, solid material (not glass, a glowing dot, or one already done).
static func takes(m: Material) -> bool:
	if not m is BaseMaterial3D or m.has_meta("finished"):
		return false
	var b := m as BaseMaterial3D
	return b.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED \
		and not b.emission_enabled and b.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED


## `m` toned by `tone` (made once a material).
static func toned(m: BaseMaterial3D, tone := TONE) -> BaseMaterial3D:
	var key := "%d|%s" % [m.get_instance_id(), tone.to_html()]
	if _made.has(key):
		return _made[key]
	var n := m.duplicate() as BaseMaterial3D
	var plain := m.albedo_texture == null
	if plain:
		tone = PLAIN_TONE
		# (Both mirror the sky again over the paint, whatever the paint is.)
		n.clearcoat_enabled = false
		n.rim_enabled = false
	n.albedo_color = Color(m.albedo_color.r * tone.r, m.albedo_color.g * tone.g, m.albedo_color.b * tone.b, m.albedo_color.a)
	n.metallic_specular = SHEEN
	n.metallic = m.metallic * (PLAIN_METAL if plain else METAL)
	n.roughness = minf(m.roughness * ROUGHER, 1.0) if plain else m.roughness * ROUGHER
	n.set_meta("finished", true)
	n.set_meta("paint_base", m.albedo_color * PAINT_BASE)
	# (Held: the key is its id, which another material could be given once it is freed.)
	n.set_meta("of", m)
	_made[key] = n
	return n


## Tones every mesh under `root` that shows its own maps. Done again after parts are added
## (attachments), what is done already is left.
static func apply(root: Node, tone := TONE) -> void:
	if root == null:
		return
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		# (A painted gun, GunPaint, keeps what it wears: its paint is laid over the toned copies.)
		if mi.mesh == null or mi.has_meta("gun_base"):
			continue
		if mi.material_override != null:
			if takes(mi.material_override):
				mi.material_override = toned(mi.material_override as BaseMaterial3D, tone)
			continue
		for s in mi.mesh.get_surface_count():
			var m := mi.get_active_material(s)
			if takes(m):
				mi.set_surface_override_material(s, toned(m as BaseMaterial3D, tone))
