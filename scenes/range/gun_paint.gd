class_name GunPaint
extends RefCounted
## A weapon's paint from the store (the owner, Dec 18: "اشكال اسلحه للبيع"): the outfit's "gun"
## slot (Outfits.GUNS) laid over every gun under a node, the carbine, the pack's guns, the pistol,
## in the hands and on the back alike. Each of the gun's own materials is copied once a paint, its
## colour times the paint's (lifted over the dark maps by Outfits.GUN_LIFT); its maps are kept, so
## the wear and the parts still read. Glass, glowing dots and see-through parts keep their own.
## Looks only: nothing of the weapon changes. No new draw call: a surface swaps its material.
##
## A city's pattern (CityLooks, "gk_<city>") is a picture instead of one colour: gun_city.gdshader
## lays it over the same maps, measured on the whole gun. Its small black parts (a sight's body, a
## rubber pad: dark, with no map of their own) stay black, so the pattern has an edge to sit against.

const CITY_SHADER := preload("res://scenes/range/gun_city.gdshader")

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
	# (In the hands the gun's own colour is taken down, WeaponFinish; a paint less, or it was not
	# the paint that was bought.)
	var on: Color = base.get_meta("paint_base", base.albedo_color)
	m.albedo_color = Color(on.r * t.r, on.g * t.g, on.b * t.b, base.albedo_color.a)
	_made[key] = m
	return m


## A part with no picture of its own and darker than this is left as it is under a city's pattern.
const TRIM_DARK := 0.16


## `base` in the city pattern `paint`, for a part standing at `at` on its gun (made once: every gun
## of the kind shares it).
static func patterned(base: BaseMaterial3D, paint: String, at: Transform3D) -> Material:
	# (In the hands the gun's own colour is taken down, WeaponFinish: a pattern less, as a paint is, or
	# its colours were not the ones in the store; what is trim is told by the colour the part was made in.)
	var made: Color = (base.get_meta("of", base) as BaseMaterial3D).albedo_color
	var own: Color = base.get_meta("paint_base", base.albedo_color)
	if base.albedo_texture == null and not base.vertex_color_use_as_albedo and made.get_luminance() < TRIM_DARK:
		return base
	var key := "%d|%s|%s" % [base.get_instance_id(), paint, at.origin.snapped(Vector3.ONE * 0.002)]
	if _made.has(key):
		return _made[key]
	var m := ShaderMaterial.new()
	m.shader = CITY_SHADER
	m.set_shader_parameter("pattern", CityLooks.gun_pattern(paint))
	m.set_shader_parameter("tile", CityLooks.GUN_TILE)
	m.set_shader_parameter("to_gun", at)
	m.set_shader_parameter("turn_to_gun", at.basis.orthonormalized())
	m.set_shader_parameter("own", own)
	m.set_shader_parameter("vertex_colour", base.vertex_color_use_as_albedo)
	if base.albedo_texture:
		m.set_shader_parameter("albedo_tex", base.albedo_texture)
	if base.normal_enabled and base.normal_texture:
		m.set_shader_parameter("normal_tex", base.normal_texture)
		m.set_shader_parameter("normal_depth", base.normal_scale)
	m.set_shader_parameter("roughness", base.roughness)
	if base.roughness_texture:
		m.set_shader_parameter("rough_tex", base.roughness_texture)
		m.set_shader_parameter("rough_pick", _pick(base.roughness_texture_channel))
	m.set_shader_parameter("metallic", base.metallic)
	if base.metallic_texture:
		m.set_shader_parameter("metal_tex", base.metallic_texture)
		m.set_shader_parameter("metal_pick", _pick(base.metallic_texture_channel))
	if base.ao_enabled and base.ao_texture:
		m.set_shader_parameter("ao_tex", base.ao_texture)
		m.set_shader_parameter("ao_pick", _pick(base.ao_texture_channel))
	_made[key] = m
	return m


## The mix of a texture's channels that reads channel `c` (BaseMaterial3D.TextureChannel).
static func _pick(c: int) -> Vector4:
	return [Vector4(1, 0, 0, 0), Vector4(0, 1, 0, 0), Vector4(0, 0, 1, 0), Vector4(0, 0, 0, 1),
		Vector4(0.333, 0.334, 0.333, 0)][clampi(c, 0, 4)]


## Where `n` stands under `root` (without either needing to be in the scene yet).
static func _under(n: Node3D, root: Node) -> Transform3D:
	var at := Transform3D.IDENTITY
	var up: Node = n
	while up != null and up != root:
		if up is Node3D:
			at = (up as Node3D).transform * at
		up = up.get_parent()
	return at


## Lays `paint` over every gun mesh under `root` ("default": back to their own). A surface's own
## material is kept on the mesh instance (meta "gun_base") the first time, so a paint is never laid
## over another.
static func apply(root: Node, paint: String) -> void:
	if root == null:
		return
	var plain := Outfits.stops("gun", paint).size() != 4
	var city := CityLooks.city_of(paint) != ""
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
			mi.material_override = all if plain or not paintable(all) else (patterned(all as BaseMaterial3D, paint, _under(mi, root)) if city else painted(all as BaseMaterial3D, paint))
			continue
		for s in mini(kept.size(), mi.mesh.get_surface_count()):
			var own: Material = kept[s] if kept[s] != null else mi.mesh.surface_get_material(s)
			if plain or not paintable(own):
				mi.set_surface_override_material(s, kept[s])
			elif city:
				mi.set_surface_override_material(s, patterned(own as BaseMaterial3D, paint, _under(mi, root)))
			else:
				mi.set_surface_override_material(s, painted(own as BaseMaterial3D, paint))


## One look a kind of gun mesh under `guns` in a city's pattern, for the loading screen's warm-up
## (Range._warm_materials, warm_looks' form): the pattern's shader is built there, not in the middle
## of play when a player wearing one comes in sight. Which city does not matter to the shader.
static func warm_looks(guns: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen := {}
	for root: Node in guns:
		if root == null:
			continue
		for n in root.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if not mi.mesh is ArrayMesh:
				continue
			for s in mi.mesh.get_surface_count():
				var own := mi.mesh.surface_get_material(s)
				var fmt := (mi.mesh as ArrayMesh).surface_get_format(s) & 0xff
				if not paintable(own) or (own as BaseMaterial3D).albedo_texture == null or seen.has(fmt):
					continue
				seen[fmt] = true
				out.append({"mesh": mi.mesh, "material": patterned(own as BaseMaterial3D, "gk_" + CityLooks.CITIES[0], _under(mi, root)),
					"multi": false, "colors": false, "custom": false, "shadow": mi.cast_shadow})
	return out
