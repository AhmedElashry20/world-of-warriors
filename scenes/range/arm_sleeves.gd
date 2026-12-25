class_name ArmSleeves
extends RefCounted
## The first-person arms' sleeves in the colour of what the player wears (Outfits' top: a plain
## colour or a civilian body), not always the issued multicam (the owner, Dec 18: civilian clothes;
## the arms in a white shirt showed camo sleeves). The arms (DJMaesen's "FP arms", CC BY) are one
## surface on one map, the gloves' leather and the sleeves' camo side by side: the mesh is split
## once into the gloves (surface 0, their own material) and the sleeves (surface 1), the sleeve's
## islands of the map found by their triangles (SLEEVE_ISLANDS). Worn in a colour, the sleeve
## keeps the cloth's folds and seams from the map's light and shade (sleeve.gdshader); in the
## issued uniform or a camouflage, the map as it is. No new draw call while the sleeves are the
## map's own: one more (the second surface) for the arms in any case. Presentation only.

## The sleeves' islands of the arms' map: [their triangles, the least corner of the box round
## their triangles' middles in UV]
## (checked against the map in tests/unit/test_arm_sleeves.gd: the camo's part, every one; the
## leather, none). The whole sleeve, the top of the shoulder, a patch at the cuff.
const SLEEVE_ISLANDS := [[1326, Vector2(0.0256, 0.3702)], [48, Vector2(0.2646, 0.2545)], [16, Vector2(0.3207, 0.8234)]]
const SHADER := preload("res://scenes/range/sleeve.gdshader")
## Bare arms (a T-shirt's short sleeves): the skin's colour, sRGB.
const SKIN := Color(0.74, 0.55, 0.43)
const BARE := ["civ_tee"]

static var _split := {}
static var _mats := {}


## `mesh` as two surfaces sharing its vertices: the gloves (0) and the sleeves (1), made once.
static func split(mesh: Mesh) -> Mesh:
	var key := mesh.get_instance_id()
	if _split.has(key):
		return _split[key]
	var a := mesh.surface_get_arrays(0)
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var sleeve := sleeve_triangles(a[Mesh.ARRAY_TEX_UV], idx)
	# (Another file, its islands not found: left whole, the sleeves as the map has them.)
	if sleeve.is_empty() or sleeve.size() * 3 >= idx.size():
		_split[key] = mesh
		return mesh
	var parts := [PackedInt32Array(), PackedInt32Array()]
	for t in idx.size() / 3:
		var to: PackedInt32Array = parts[1 if sleeve.has(t) else 0]
		to.append(idx[t * 3])
		to.append(idx[t * 3 + 1])
		to.append(idx[t * 3 + 2])
	var out := ArrayMesh.new()
	var mat := mesh.surface_get_material(0)
	for k in 2:
		var arrays := a.duplicate()
		arrays[Mesh.ARRAY_INDEX] = parts[k]
		# (The file's extra channels, which no material here reads, left out: a custom channel needs
		# its format given again, and the surface was refused without it.)
		for c in [Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2, Mesh.ARRAY_CUSTOM3]:
			arrays[c] = null
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, mesh.surface_get_format(0) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		out.surface_set_material(k, mat)
	_split[key] = out
	return out


## The triangles (by number) of the islands in SLEEVE_ISLANDS: the map's pieces, each made of the
## triangles that share corners.
static func sleeve_triangles(uv: PackedVector2Array, idx: PackedInt32Array) -> Dictionary:
	var parent := PackedInt32Array(range(uv.size()))
	for t in range(0, idx.size(), 3):
		for j in [1, 2]:
			var r1 := _root(parent, idx[t])
			var r2 := _root(parent, idx[t + j])
			if r1 != r2:
				parent[maxi(r1, r2)] = mini(r1, r2)
	var islands := {}
	for t in idx.size() / 3:
		var r := _root(parent, idx[t * 3])
		if not islands.has(r):
			islands[r] = [[], Vector2(INF, INF)]
		var isl: Array = islands[r]
		(isl[0] as Array).append(t)
		isl[1] = (isl[1] as Vector2).min((uv[idx[t * 3]] + uv[idx[t * 3 + 1]] + uv[idx[t * 3 + 2]]) / 3.0)
	var out := {}
	for r: int in islands:
		var isl: Array = islands[r]
		for s: Array in SLEEVE_ISLANDS:
			if (isl[0] as Array).size() == int(s[0]) and (isl[1] as Vector2).distance_to(s[1]) < 0.003:
				for t: int in isl[0]:
					out[t] = true
	return out


static func _root(parent: PackedInt32Array, x: int) -> int:
	while parent[x] != x:
		parent[x] = parent[parent[x]]
		x = parent[x]
	return x


## The sleeves' colour for outfit `o` (sRGB): a plain colour, a civilian body's or a city cloth's, or the skin's
## for bare arms; null for the map's own (the issued uniform and the camouflages).
static func colour_of(o: Dictionary) -> Variant:
	var top := String(o.get("top", "default"))
	if top in BARE:
		return SKIN
	if Outfits.BODIES.has(top) or top in Outfits.PLAIN or CityLooks.layer(top) >= 0.0:
		return Outfits.swatch("top", top)
	return null


## A sleeve's colour no lighter than SLEEVE_MOST (its brightness, hue kept): the arms are close to
## the eye, in the sun and the view's own fill light, and a light blue or a white shirt came out a
## plain white (the camo's own light parts too, but they are only a part of it).
const SLEEVE_MOST := 0.28
## A sleeve's cloth darker again, alpha kept: so near the eye and lit by the view's fill light, the
## blazer's dark taupe came out a light beige close to bare skin (the playtest, Dec 19).
const CLOTH_SHADE := Color(0.62, 0.62, 0.62, 1.0)
static func toned(c: Color) -> Color:
	var l := c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
	if l <= SLEEVE_MOST:
		return c
	var k := SLEEVE_MOST / l
	return Color(c.r * k, c.g * k, c.b * k, c.a)


## Dresses the arms `mi` (split by split()) in outfit `o`'s sleeves.
static func dress(mi: MeshInstance3D, o: Dictionary) -> void:
	if mi == null or mi.mesh == null or mi.mesh.get_surface_count() < 2:
		return
	var c: Variant = colour_of(o)
	var base := mi.mesh.surface_get_material(1) as BaseMaterial3D
	# The gloves, and the issued camo, toned as the gun in them is (WeaponFinish).
	if base:
		mi.set_surface_override_material(0, WeaponFinish.toned(base, WeaponFinish.ARM_TONE))
	if c == null:
		mi.set_surface_override_material(1, WeaponFinish.toned(base, WeaponFinish.ARM_TONE) if base else null)
		return
	var key := "%s|%s" % [base.get_instance_id() if base else 0, (c as Color).to_html()]
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = SHADER
		if base:
			m.set_shader_parameter("albedo_tex", base.albedo_texture)
			m.set_shader_parameter("normal_tex", base.normal_texture)
			m.set_shader_parameter("use_normal", base.normal_texture != null)
		var bare := String(o.get("top", "")) in BARE
		m.set_shader_parameter("tint", toned(c) if bare else toned(c) * CLOTH_SHADE)
		m.set_shader_parameter("bare", bare)
		_mats[key] = m
	mi.set_surface_override_material(1, _mats[key])
