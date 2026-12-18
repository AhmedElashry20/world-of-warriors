class_name GunPaint
extends RefCounted
## A weapon's paint from the store (the owner, Dec 18: "اشكال اسلحه للبيع"): the outfit's "gun"
## slot (Outfits.GUNS) laid over every gun under a node, the carbine, the pack's guns, the pistol,
## in the hands and on the back alike. Each of the gun's own materials is copied once a paint, its
## colour times the paint's (lifted over the dark maps by Outfits.GUN_LIFT); its maps are kept, so
## the wear and the parts still read. Glass, glowing dots and see-through parts keep their own.
## Looks only: nothing of the weapon changes. No new draw call: a surface swaps its material.

## Copies made, by "<material id>|<paint>".
static var _made := {}


## The paint's colour as a material colour: the paint's light stop, taken into light, lifted, and
## back to sRGB (a material's colour multiplies its map in light). Black for "default" (no paint).
static func tint(paint: String) -> Color:
	var s := Outfits.stops("gun", paint)
	if s.size() != 4:
		return Color.WHITE
	var c := Color(String(s[2])).srgb_to_linear() * Outfits.GUN_LIFT
	return Color(c.r, c.g, c.b).linear_to_srgb()


## Whether `m` takes a paint: a lit, solid material of the gun's own.
static func paintable(m: Material) -> bool:
	if not m is BaseMaterial3D:
		return false
	var b := m as BaseMaterial3D
	return b.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and not b.emission_enabled \
		and b.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED and not b.has_meta("no_paint")


## `base` in `paint` (made once).
static func painted(base: BaseMaterial3D, paint: String) -> BaseMaterial3D:
	var key := "%d|%s" % [base.get_instance_id(), paint]
	if _made.has(key):
		return _made[key]
	var m := base.duplicate() as BaseMaterial3D
	var t := tint(paint)
	m.albedo_color = Color(base.albedo_color.r * t.r, base.albedo_color.g * t.g, base.albedo_color.b * t.b, base.albedo_color.a)
	_made[key] = m
	return m


## Lays `paint` over every gun mesh under `root` ("default": back to their own). A surface's own
## material is kept on the mesh instance (meta "gun_base") the first time, so a paint is never laid
## over another.
static func apply(root: Node, paint: String) -> void:
	if root == null:
		return
	var plain := Outfits.stops("gun", paint).size() != 4
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		if not mi.has_meta("gun_base"):
			if plain:
				continue
			var bases := []
			for s in mi.mesh.get_surface_count():
				bases.append(mi.get_surface_override_material(s))
			mi.set_meta("gun_base", bases)
		var kept: Array = mi.get_meta("gun_base")
		# (One material for the whole mesh, as a few parts are given: painted as itself.)
		if mi.material_override != null:
			if not mi.has_meta("gun_base_all"):
				mi.set_meta("gun_base_all", mi.material_override)
			var all: Material = mi.get_meta("gun_base_all")
			mi.material_override = all if plain or not paintable(all) else painted(all as BaseMaterial3D, paint)
			continue
		for s in mini(kept.size(), mi.mesh.get_surface_count()):
			var own: Material = kept[s] if kept[s] != null else mi.mesh.surface_get_material(s)
			if plain or not paintable(own):
				mi.set_surface_override_material(s, kept[s])
			else:
				mi.set_surface_override_material(s, painted(own as BaseMaterial3D, paint))
