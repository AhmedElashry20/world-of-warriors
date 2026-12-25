class_name MapKit
extends RefCounted
## Building blocks shared by the online maps: heightmap terrain, Poly Haven meshes and their
## collision, PBR materials and generated grass. Everything that collides is built the same way on
## the server and on every client, because client prediction depends on identical collision.

const MODELS := "res://assets/models/%s/%s.gltf"
const TEXTURES := "res://assets/textures/%s/%s_%s_%s.jpg"

static var _mesh_cache := {}
static var _material_cache := {}
## A dedicated server's maps (set by CityMap.build while it builds): the materials are made bare,
## without their textures. A server draws nothing; it loaded every wall's and ground's pictures all
## the same, and asked for the 2K ones its own build leaves out (an engine error each).
static var bare := false


## Heightmap terrain from `height_fn(x, z)` over [-half, half]², with collision. The mesh (client
## only) carries UVs in 2.5 m tiles for the terrain shader.
## The ground round a map out to the horizon (drawn only, no collision: the play area's walls stop
## people first). A strip between the map's square edge, at `height_fn`'s heights sampled every
## `step` metres so it meets the terrain without a seam, and a square `outer` metres out at the
## edge's mean height. From the air, and from the plane before the drop, maps floated in a void.
static func apron(parent: Node3D, half: Vector2, height_fn: Callable, material: Material, outer := 3000.0, step := 4.0) -> MeshInstance3D:
	var inner := PackedVector3Array()
	var corners := [Vector2(-half.x, -half.y), Vector2(half.x, -half.y), Vector2(half.x, half.y), Vector2(-half.x, half.y)]
	for c in 4:
		var a: Vector2 = corners[c]
		var b: Vector2 = corners[(c + 1) % 4]
		var n := maxi(1, ceili(a.distance_to(b) / step))
		for k in n:
			var p := a.lerp(b, float(k) / n)
			inner.append(Vector3(p.x, float(height_fn.call(p.x, p.y)), p.y))
	var mean := 0.0
	for v in inner:
		mean += v.y
	mean /= inner.size()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Two rings: 40 m out the ground settles to the edge's mean height, then lies flat to `outer`.
	# Every point faces straight up: long thin triangles carrying the edge's own normals drew
	# streaks fanning out to the horizon.
	var big := maxf(half.x, half.y)
	var rings: Array[PackedVector3Array] = [inner, PackedVector3Array(), PackedVector3Array()]
	for scale_y: Array in [[(big + 40.0) / big, 1], [outer / big, 2]]:
		for v in inner:
			rings[scale_y[1]].append(Vector3(v.x * scale_y[0], mean, v.z * scale_y[0]))
	for r in 2:
		var near := rings[r]
		var far := rings[r + 1]
		for i in near.size():
			var j := (i + 1) % near.size()
			# (the inner perimeter runs clockwise seen from above: this order is clockwise too, facing up)
			for v: Vector3 in [near[i], far[i], far[j], near[i], far[j], near[j]]:
				st.set_normal(Vector3.UP)
				st.set_uv(Vector2(v.x, v.z) / 3.0)
				st.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func build_terrain(parent: Node3D, half: float, height_fn: Callable, server_only: bool, material: Material) -> StaticBody3D:
	var n := int(half * 2.0) + 1
	var heights := PackedFloat32Array()
	heights.resize(n * n)
	for j in n:
		for i in n:
			heights[j * n + i] = height_fn.call(-half + i, -half + j)
	var body := StaticBody3D.new()
	body.name = "Terrain"
	body.set_meta("surface", 1)
	var shape := HeightMapShape3D.new()
	shape.map_width = n
	shape.map_depth = n
	shape.map_data = heights
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	parent.add_child(body)
	if server_only:
		return body
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in n:
		for i in n:
			var x := -half + i
			var z := -half + j
			st.set_uv(Vector2(x, z) / 2.5)
			st.add_vertex(Vector3(x, heights[j * n + i], z))
	for j in n - 1:
		for i in n - 1:
			var a := j * n + i
			st.add_index(a)
			st.add_index(a + 1)
			st.add_index(a + n)
			st.add_index(a + 1)
			st.add_index(a + n + 1)
			st.add_index(a + n)
	st.generate_normals()
	st.generate_tangents()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = material
	# The ground only receives shadows; drawing it into the shadow map doubled its cost.
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mi)
	return body


## Desert ground shader with an optional second (town) ground inside `town_radius`.
static func terrain_material(town_set := "", town_radius := 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://scenes/range/terrain.gdshader")
	# The open desert (no settled ground laid over it) is the wind-rippled sand scanned from the
	# outskirts of Riyadh (desert_sand_ripples, its brightness matched to gravelly_sand); the town's
	# own terrain keeps the walked gravel sand under its dirt.
	var sand := "desert_sand_ripples" if town_set == "" else "gravelly_sand"
	var p := "res://assets/textures/%s/%s_%%s_2k.jpg" % [sand, sand]
	m.set_shader_parameter("albedo_tex", load(MobileRes.pick(p % "diff")))
	m.set_shader_parameter("normal_tex", load(MobileRes.pick(p % "nor_gl")))
	m.set_shader_parameter("rough_tex", load(MobileRes.pick(p % "rough")))
	m.set_shader_parameter("rock_albedo", load(TEXTURES % ["dry_riverbed_rock", "dry_riverbed_rock", "diff", "1k"]))
	m.set_shader_parameter("rock_normal", load(TEXTURES % ["dry_riverbed_rock", "dry_riverbed_rock", "nor_gl", "1k"]))
	m.set_shader_parameter("use_rock", true)
	if town_set != "":
		m.set_shader_parameter("town_albedo", load(TEXTURES % [town_set, town_set, "diff", "1k"]))
		m.set_shader_parameter("town_normal", load(TEXTURES % [town_set, town_set, "nor_gl", "1k"]))
		m.set_shader_parameter("town_radius", town_radius)
	return m


## The resolution a texture set is drawn at: 2k on a computer at the High and Ultra graphics levels
## when the set has it (the owner, Nov 9: "the texture of the houses and things is weak"; most asked
## for 1k, though 2k lay beside it), else as asked. Phones keep 1k (their builds leave 2k out).
static func sharpest(set_name: String, res: String) -> String:
	if res != "1k" or OS.has_feature("mobile"):
		return res
	var loop := Engine.get_main_loop() as SceneTree
	var settings: Node = loop.root.get_node_or_null("Settings") if loop else null
	if settings == null or int(settings.graphics) < 2:
		return res
	return "2k" if ResourceLoader.exists(TEXTURES % [set_name, set_name, "diff", "2k"]) else res


## Plastered walls of the old town (scenes/maps/building.gdshader): world-aligned plaster with a
## dust band at the foot of the walls, sand on faces looking up, and each house's tint from the
## vertex colour. Cached per set, scale and tint.
## `bricks`: a second set shown where the plaster has worn off, in patches (none when empty); `patch_shift`
## raises their threshold (fewer patches), `brick_tint` is their colour.
static func building(set_name: String, metres: float, res := "1k", tint := Color.WHITE, bricks := "", whitewash := 0.0, patch_shift := 0.0, brick_tint := Color(0.88, 0.88, 0.88), chroma := 1.0, chroma_sun := 1.0) -> ShaderMaterial:
	if bare:
		return _bare_shader()
	res = sharpest(set_name, res)
	var key := "building/%s/%s/%s/%s/%s/%s/%s/%s/%s/%s" % [set_name, metres, res, tint, bricks, whitewash, patch_shift, brick_tint, chroma, chroma_sun]
	if _material_cache.has(key):
		return _material_cache[key]
	var m := ShaderMaterial.new()
	m.shader = load("res://scenes/maps/building.gdshader")
	for map: String in ["diff", "nor_gl", "rough", "ao"]:
		var path := MobileRes.pick(TEXTURES % [set_name, set_name, map, res])
		if ResourceLoader.exists(path):
			m.set_shader_parameter({"diff": "albedo_tex", "nor_gl": "normal_tex", "rough": "rough_tex", "ao": "ao_tex"}[map], load(path))
	m.set_shader_parameter("sand_tex", load(MobileRes.pick("res://assets/textures/gravelly_sand/gravelly_sand_diff_2k.jpg")))
	m.set_shader_parameter("metres", metres)
	m.set_shader_parameter("bounce", InteriorLight.bounce(0.45))
	m.set_shader_parameter("inside_sky", InteriorLight.inside_sky())
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("whitewash", whitewash)
	m.set_shader_parameter("patch_shift", patch_shift)
	m.set_shader_parameter("chroma", chroma)
	m.set_shader_parameter("chroma_sun", chroma_sun)
	m.set_shader_parameter("brick_tint", Vector3(brick_tint.r, brick_tint.g, brick_tint.b))
	if not bricks.is_empty():
		m.set_shader_parameter("brick_tex", load(MobileRes.pick(TEXTURES % [bricks, bricks, "diff", "2k"])))
		m.set_shader_parameter("brick_normal_tex", load(MobileRes.pick(TEXTURES % [bricks, bricks, "nor_gl", "2k"])))
		m.set_shader_parameter("worn", 1.0)
	# (On every wall, not only those with bricks under the plaster: the streaks under the ledges and
	# the whitewash's coats read this noise too, and without it, black, neither showed.)
	m.set_shader_parameter("wear_tex", wear_noise())
	_material_cache[key] = m
	return m


static var _wear: NoiseTexture2D
## A seamless soft noise for where old plaster has fallen off the walls (cached).
static func wear_noise() -> NoiseTexture2D:
	if _wear:
		return _wear
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.012
	n.fractal_octaves = 4
	n.seed = 7
	_wear = NoiseTexture2D.new()
	_wear.width = 256
	_wear.height = 256
	_wear.seamless = true
	_wear.noise = n
	return _wear


## The ground's and streets' material (scenes/maps/ground.gdshader): a Poly Haven set laid flat,
## its repeat broken up, with `sand` (0-1) drifted over it and `stains` (0-1) of `stain` colour.
## `variety` (0-1): old paving's own wear (stone shades, missing and cracked stones, drifts, trodden lanes).
static func ground(set_name: String, metres: float, res := "1k", tint := Color.WHITE, sand := 0.0, stains := 0.0, stain := Color(0.32, 0.29, 0.26), variety := 0.0) -> ShaderMaterial:
	if bare:
		return _bare_shader()
	res = sharpest(set_name, res)
	var key := "ground/%s/%s/%s/%s/%s/%s/%s/%s" % [set_name, metres, res, tint, sand, stains, stain, variety]
	if _material_cache.has(key):
		return _material_cache[key]
	var m := ShaderMaterial.new()
	m.shader = load("res://scenes/maps/ground.gdshader")
	for map: String in ["diff", "nor_gl", "rough"]:
		var path := MobileRes.pick(TEXTURES % [set_name, set_name, map, res])
		if ResourceLoader.exists(path):
			m.set_shader_parameter({"diff": "albedo_tex", "nor_gl": "normal_tex", "rough": "rough_tex"}[map], load(path))
	m.set_shader_parameter("sand_tex", load(MobileRes.pick("res://assets/textures/gravelly_sand/gravelly_sand_diff_2k.jpg")))
	m.set_shader_parameter("noise_tex", wear_noise())
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("metres", metres)
	m.set_shader_parameter("sand_amount", sand)
	m.set_shader_parameter("stain_amount", stains)
	m.set_shader_parameter("stain_color", stain)
	m.set_shader_parameter("variety", variety)
	m.set_shader_parameter("gloss", 0.55 if set_name.contains("asphalt") else 0.16 if variety > 0.0 else 0.0)
	_material_cache[key] = m
	return m


## Open desert ground: gravelly sand with the wind's work on it (ground.gdshader's `desert`).
static func desert(res := "2k", stains := 0.2) -> ShaderMaterial:
	if bare:
		return _bare_shader()
	var key := "desert/%s/%s" % [res, stains]
	if not _material_cache.has(key):
		var m := ground("gravelly_sand", 3.0, res, Color.WHITE, 0.0, stains).duplicate() as ShaderMaterial
		m.set_shader_parameter("desert", 1.0)
		_material_cache[key] = m
	return _material_cache[key]


## World-aligned PBR material from a Poly Haven texture set (cached).
static func _bare_shader() -> ShaderMaterial:
	if not _material_cache.has("bare/shader"):
		_material_cache["bare/shader"] = ShaderMaterial.new()
	return _material_cache["bare/shader"]


static func pbr(set_name: String, metres: float, res := "1k", tint := Color.WHITE) -> StandardMaterial3D:
	if bare:
		if not _material_cache.has("bare/pbr"):
			_material_cache["bare/pbr"] = StandardMaterial3D.new()
		return _material_cache["bare/pbr"]
	var key := "%s/%s/%s/%s" % [set_name, metres, res, tint]
	if _material_cache.has(key):
		return _material_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(MobileRes.pick(TEXTURES % [set_name, set_name, "diff", res]))
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_texture = load(MobileRes.pick(TEXTURES % [set_name, set_name, "nor_gl", res]))
	m.roughness_texture = load(MobileRes.pick(TEXTURES % [set_name, set_name, "rough", res]))
	m.roughness = 1.0
	# Ambient occlusion from the set's AO map, when it has one (cracks and crevices darker).
	var ao := MobileRes.pick(TEXTURES % [set_name, set_name, "ao", res])
	if ResourceLoader.exists(ao):
		m.ao_enabled = true
		m.ao_texture = load(ao)
		m.ao_light_affect = 0.0
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / metres
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_material_cache[key] = m
	return m


## One mesh from a Poly Haven glTF; `node_name` picks one part of a multi-part model.
static func mesh(model: String, node_name := "") -> Mesh:
	var key := model + "/" + node_name
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var ps: PackedScene = load(MODELS % [model, model])
	if ps == null:
		return null
	var root := ps.instantiate()
	var found: Mesh = null
	for m: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if node_name == "" or m.name == node_name:
			found = m.mesh
			break
	root.free()
	_mesh_cache[key] = found
	return found


## A date palm model with its leaves in one surface: the live fronds, the dry fronds and the
## dates (one colour) share date_palm_fronds_atlas.png (the two frond pictures side by side and a
## patch of the dates' colour, each with clear space around it), so a palm is two surfaces, the
## trunk and the leaves, in place of three or four. Each square of palms is one draw a surface and
## one a surface again in each shadow split: Batha's street palms were 52 draws, 31 of them shadows
## (Dec 16). The model itself where the atlas or a part is missing. Cached.
const PALM_ATLAS := "res://assets/textures/date_palm_frond/date_palm_fronds_atlas.png"
## Each leaf material's column in the atlas: where its u of 0 to 1 goes (start, width).
const PALM_COLUMNS := {"frond_live": [0.0, 0.25], "frond_dry": [0.25, 0.25], "dates_pal": [0.625, 0.25]}
static func palm(model: String) -> Mesh:
	var key := "palm/" + model
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var src := mesh(model)
	var out: Mesh = src
	if src != null and ResourceLoader.exists(PALM_ATLAS):
		# (Through an ImporterMesh, which makes the lower details again as the import does: an
		# ArrayMesh of the bare arrays has none, and Batha drew a million triangles, twice the
		# palms' share.)
		var joined := ImporterMesh.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var leaves := 0
		for i in src.get_surface_count():
			var mat := src.surface_get_material(i)
			var col: Array = PALM_COLUMNS.get(String(mat.resource_name) if mat else "", [])
			if col.is_empty():
				joined.add_surface(Mesh.PRIMITIVE_TRIANGLES, src.surface_get_arrays(i), [], {}, mat)
				continue
			var a := src.surface_get_arrays(i)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
			var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var order := idx if not idx.is_empty() else PackedInt32Array(range(v.size()))
			for j in order:
				st.set_normal(n[j])
				st.set_uv(Vector2(col[0] + clampf(uv[j].x, 0.0, 1.0) * col[1], uv[j].y))
				st.add_vertex(v[j])
			leaves += 1
		if leaves > 0:
			st.index()
			var m := StandardMaterial3D.new()
			m.resource_name = "palm_leaves"
			m.albedo_texture = load(PALM_ATLAS)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			m.alpha_scissor_threshold = 0.5
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.roughness = 0.7
			joined.add_surface(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays(), [], {}, m)
			joined.generate_lods(25.0, 60.0, [])
			out = joined.get_mesh()
	_mesh_cache[key] = out
	return out


## A Poly Haven glTF's parts merged into one mesh (each part's surfaces moved by its place in the
## model, materials kept), lifted so it stands on y = 0; parts whose names end in one of `skip`
## left out (a model's second variant beside the first). `centre`: the parts kept also moved so
## their middle is over the origin (the variant kept stood half a metre off it). Cached. For MultiMesh
## drawing.
static func merged_mesh(model: String, skip: Array = [], centre := false) -> ArrayMesh:
	var key := "merged/%s/%s/%s" % [model, skip, centre]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var ps: PackedScene = load(MODELS % [model, model])
	if ps == null:
		return null
	var root: Node3D = ps.instantiate()
	var out := ArrayMesh.new()
	var parts: Array = []
	var low := INF
	var bounds := AABB()
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var skipped := false
		for s: String in skip:
			skipped = skipped or String(mi.name).ends_with(s)
		if skipped or mi.mesh == null:
			continue
		var xf := Transform3D.IDENTITY
		var n: Node = mi
		while n != root and n is Node3D:
			xf = (n as Node3D).transform * xf
			n = n.get_parent()
		parts.append([mi, xf])
		var box := xf * mi.mesh.get_aabb()
		low = minf(low, box.position.y)
		bounds = box if parts.size() == 1 else bounds.merge(box)
	var mid := bounds.get_center() if centre and not parts.is_empty() else Vector3.ZERO
	var lift := Transform3D(Basis.IDENTITY, Vector3(-mid.x, -low if low != INF else 0.0, -mid.z))
	_merge_parts(out, parts, lift)
	root.free()
	out = lighten(out)
	_mesh_cache[key] = out
	return out


## Scanned props carry far more triangles than a street needs: a jerrycan 20,022, a cardboard box
## 16,952, a military crate 20,952 (Poly Haven, measured Dec 13), drawn in full at every distance
## in every multimesh (Cairo's street views: the cairene pass). Each surface over LIGHT_FROM
## triangles is simplified (meshoptimizer, through ImporterMesh) to its coarsest level whose error
## is within LIGHT_ERROR of the mesh's size (a few millimetres on a jerrycan), and keeps the coarser
## levels as its LODs for the renderer to pick further off.
const LIGHT_FROM := 1500
const LIGHT_ERROR := 0.005
static func lighten(mesh: ArrayMesh) -> ArrayMesh:
	var heavy := false
	for s in mesh.get_surface_count():
		var idx: Variant = mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX]
		heavy = heavy or (idx is PackedInt32Array and (idx as PackedInt32Array).size() / 3 > LIGHT_FROM)
	if not heavy or mesh.get_blend_shape_count() > 0:
		return mesh
	var out := ArrayMesh.new()
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var mat := mesh.surface_get_material(s)
		var lods := {}
		var idx: Variant = arrays[Mesh.ARRAY_INDEX]
		if idx is PackedInt32Array and (idx as PackedInt32Array).size() / 3 > LIGHT_FROM and mesh.surface_get_primitive_type(s) == Mesh.PRIMITIVE_TRIANGLES:
			var im := ImporterMesh.new()
			im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
			im.generate_lods(25.0, 60.0, [])
			var base := -1
			for l in im.get_surface_lod_count(0):
				if im.get_surface_lod_size(0, l) <= LIGHT_ERROR:
					base = l
			if base >= 0:
				arrays[Mesh.ARRAY_INDEX] = im.get_surface_lod_indices(0, base)
			for l in range(base + 1, im.get_surface_lod_count(0)):
				lods[im.get_surface_lod_size(0, l)] = im.get_surface_lod_indices(0, l)
		out.add_surface_from_arrays(mesh.surface_get_primitive_type(s), arrays, [], lods)
		out.surface_set_material(out.get_surface_count() - 1, mat)
	return out


## Every MeshInstance3D under `root` (built in code) merged into one mesh, materials kept (a
## part's material_override wins over its mesh's). For MultiMesh drawing.
static func merge_nodes(root: Node3D) -> ArrayMesh:
	var out := ArrayMesh.new()
	var parts: Array = []
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		var xf := Transform3D.IDENTITY
		var n: Node = mi
		while n != root and n is Node3D:
			xf = (n as Node3D).transform * xf
			n = n.get_parent()
		parts.append([mi, xf])
	_merge_parts(out, parts, Transform3D.IDENTITY)
	return out


## The parts into `out`, one surface per material (parts sharing a material are one draw call: a
## parked car was 20 surfaces, 20 draw calls each and as many again for its shadow).
static func _merge_parts(out: ArrayMesh, parts: Array, lift: Transform3D) -> void:
	var tools := {}
	var order: Array = []
	for part: Array in parts:
		var mi: MeshInstance3D = part[0]
		var xf: Transform3D = lift * (part[1] as Transform3D)
		for s in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(s)
			var key := mat.get_instance_id() if mat else 0
			# Parts with a different set of arrays (one with UVs, one without) are not mixed.
			var arrays := mi.mesh.surface_get_arrays(s)
			key = hash([key, arrays[Mesh.ARRAY_TEX_UV] != null, arrays[Mesh.ARRAY_TANGENT] != null, arrays[Mesh.ARRAY_COLOR] != null])
			var st: SurfaceTool = tools.get(key)
			if st == null:
				st = SurfaceTool.new()
				tools[key] = st
				order.append([key, mat])
			st.append_from(mi.mesh, s, xf)
	for o: Array in order:
		(tools[o[0]] as SurfaceTool).commit(out)
		out.surface_set_material(out.get_surface_count() - 1, o[1])


static func all_meshes(model: String) -> Array[Mesh]:
	var out: Array[Mesh] = []
	var ps: PackedScene = load(MODELS % [model, model])
	if ps == null:
		return out
	var root := ps.instantiate()
	for m: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if m.mesh and m.mesh.get_aabb().size.length() > 0.05:
			out.append(m.mesh)
	root.free()
	return out


## Collision for a prop: "box" (bounding box), "cyl" (upright cylinder), "hull" (convex hull of a
## vertex sample) or "mesh" (exact triangles).
static func collision(m: Mesh, kind: String) -> CollisionShape3D:
	var col := CollisionShape3D.new()
	var aabb := m.get_aabb()
	match kind:
		"box":
			var b := BoxShape3D.new()
			b.size = aabb.size
			col.shape = b
			col.position = aabb.get_center()
		"cyl":
			var c := CylinderShape3D.new()
			c.radius = minf(aabb.size.x, aabb.size.z) * 0.5 if aabb.size.y < 1.5 else 0.25
			c.height = aabb.size.y
			col.shape = c
			col.position = Vector3(0, aabb.get_center().y, 0) if aabb.size.y < 1.5 else Vector3(0, aabb.size.y * 0.5, 0)
		"hull":
			var verts: PackedVector3Array = m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			var pts := PackedVector3Array()
			var step := maxi(verts.size() / 400, 1)
			for i in range(0, verts.size(), step):
				pts.append(verts[i])
			var h := ConvexPolygonShape3D.new()
			h.points = pts
			col.shape = h
		"mesh":
			col.shape = m.create_trimesh_shape()
	return col


## A static prop with collision; the visible mesh is added on clients only.
static func place_prop(parent: Node3D, model: String, node_name: String, pos: Vector3, yaw_deg: float, kind: String, server_only: bool, surface := 2) -> StaticBody3D:
	var m := mesh(model, node_name)
	if m == null:
		push_warning("Map prop missing: %s" % model)
		return null
	var body := StaticBody3D.new()
	body.set_meta("surface", surface)
	body.position = pos
	body.rotation.y = deg_to_rad(yaw_deg)
	if kind != "none":
		body.add_child(collision(m, kind))
	parent.add_child(body)
	if not server_only:
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.visibility_range_end = 160.0
		body.add_child(mi)
	return body


## Dry grass tufts as one MultiMesh. `keep_fn(x, z) -> float` gives the chance to keep a tuft.
## `size` scales every tuft (1: the 0.45 m clumps of the maps).
static func grass(parent: Node3D, seed_value: int, count: int, extent: float, height_fn: Callable, keep_fn: Callable, size := 1.0) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _tuft_mesh(seed_value)
	var xforms: Array[Transform3D] = []
	var colours: Array[Color] = []
	mm.use_colors = true
	for i in count:
		var x := rng.randf_range(-extent, extent)
		var z := rng.randf_range(-extent, extent)
		if rng.randf() > keep_fn.call(x, z):
			continue
		var s := rng.randf_range(0.6, 1.3) * size
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.8, 1.3), s))
		var shade := rng.randf_range(0.82, 1.1)
		colours.append(Color(shade, shade, shade, plant_alpha([Plant.GRASS, Plant.GRASS, Plant.GRASS, Plant.THORN, Plant.SALTBUSH][rng.randi() % 5])))
		xforms.append(Transform3D(b, Vector3(x, height_fn.call(x, z) - 0.02, z)))
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_color(i, colours[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)


## The plants of the open ground, drawn (tools/textures/make_desert_plants.py, our own work): four to
## a picture, which one a plant is told by its colour's alpha (plant_alpha). (Until Dec 25 every one
## was a tuft of 128 px drawn in code: a few metres off its blades ran together into a yellow board.)
enum Plant { GRASS, SALTBUSH, THORN, RUSH }
const PLANTS := preload("res://assets/textures/plants/desert_plants.png")


## The alpha a plant's instance colour carries for its `kind` (1, a colour's own, is grass).
static func plant_alpha(kind: int) -> float:
	return 1.0 - kind * 0.25


## One plant: three cards about its foot, each tipped out a little and turned a little off the
## others (a clump spreads as it grows, and no two read as crossed boards). 0.45 m to the top of a
## picture, 0.6 m across it.
static func _tuft_mesh(seed_value: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 3:
		var a := k * PI / 3.0 + rng.randf_range(-0.15, 0.15)
		var along := Vector3(cos(a), 0.0, sin(a))
		var out := Vector3(-along.z, 0.0, along.x) * (1.0 if k % 2 == 0 else -1.0)
		var d := along * 0.31
		var foot := out * 0.03
		var top := Vector3(0, 0.5, 0) + out * 0.11
		var quad := [[-d + foot, Vector2(0, 1)], [d + foot, Vector2(1, 1)], [d + top, Vector2(1, 0)], [-d + top, Vector2(0, 0)]]
		for idx in [0, 1, 2, 0, 2, 3]:
			# Normals mostly up: lit like the ground under them, never a dark card edge-on; spread
			# to the sides, so that a plant has a lit side and a shaded one.
			var side := along * (-0.45 if quad[idx][1].x < 0.5 else 0.45)
			st.set_normal((Vector3.UP + side + out * 0.25).normalized())
			st.set_uv(quad[idx][1])
			st.add_vertex(quad[idx][0])
	var out_mesh := st.commit()
	var m := ShaderMaterial.new()
	m.shader = load("res://scenes/range/grass.gdshader")
	m.set_shader_parameter("plants", PLANTS)
	out_mesh.surface_set_material(0, m)
	return out_mesh
