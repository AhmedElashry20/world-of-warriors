class_name RangeMap
extends Node3D
## The range's ground and set dressing: a rolling desert heightmap that rises into dunes at the
## edge, Poly Haven rocks, concrete barriers, barrels, a stone fort backdrop, desert plants and
## grass. Everything that blocks movement or bullets is placed from fixed tables and a fixed-seed
## noise, so the server and every client build identical collision (prediction depends on it).
## A dedicated server builds only the collision.

const HALF := 75.0
const GRID := 1.0
const SEED := 7
## Zones kept flat for spawns, running lanes, targets and the platform: [x0, x1, z0, z1].
const FLAT_RECTS := [[-11.0, 11.0, 2.0, 31.0], [-9.0, 9.0, -37.0, -17.0]]
const FLAT_CIRCLES := [[5.0, -12.0, 3.0], [-3.0, 6.0, 3.0]]
const MODELS := "res://assets/models/%s/%s.gltf"
## Bullets that hit props kick up grey dust (RangeFx.Surface.CONCRETE).
const SURFACE_HARD := 2

## Cover and props: [model, mesh name or "", x, z, yaw degrees, collision].
## Collision: "box" (bounding box), "cyl" (upright cylinder), "hull" (convex hull), "mesh" (exact).
const PROPS := [
	["concrete_road_barrier", "", -9.6, 6.0, 0.0, "box"], ["concrete_road_barrier", "", -8.0, 6.05, 2.0, "box"],
	["concrete_road_barrier", "", -6.4, 6.0, -3.0, "box"], ["concrete_road_barrier", "", 6.4, 6.0, 2.0, "box"],
	["concrete_road_barrier", "", 8.0, 6.05, -1.0, "box"], ["concrete_road_barrier", "", 9.6, 6.0, 3.0, "box"],
	["namaqualand_boulder_04", "", 0.0, -2.6, 20.0, "hull"], ["namaqualand_boulder_02", "", 0.4, -5.6, 95.0, "hull"],
	["Barrel_01", "", -14.0, -10.0, 0.0, "cyl"], ["Barrel_01", "", -13.3, -10.7, 40.0, "cyl"],
	["barrel_03", "", -12.4, -9.8, 10.0, "cyl"], ["metal_jerrycan", "", -14.7, -9.2, 30.0, "box"],
	["ammo_box", "ammo_box", -12.9, -11.3, 15.0, "box"], ["ammo_box", "ammo_box", -12.6, -11.0, 70.0, "box"],
	["concrete_road_barrier_02", "", -11.6, -12.2, 80.0, "box"],
	["namaqualand_boulder_05", "", 14.0, -12.0, 35.0, "hull"], ["concrete_road_barrier_02", "", 15.6, -11.0, 10.0, "box"],
	["concrete_road_barrier_02", "", 16.0, 2.0, 0.0, "box"], ["concrete_road_barrier_02", "", 17.1, 3.0, 90.0, "box"],
	["namaqualand_boulder_04", "", -20.0, 12.0, 140.0, "hull"], ["namaqualand_boulder_02", "", -21.6, 9.9, 60.0, "hull"],
	["modular_fort_01", "modular_fort_01_wall_thin_straight_04", 22.0, -24.0, 90.0, "mesh"],
	["Barrel_01", "", 19.5, -22.5, 0.0, "cyl"], ["barrel_03", "", 24.4, -22.6, 0.0, "cyl"],
	["namaqualand_boulder_05", "", -30.0, -12.0, 200.0, "hull"], ["namaqualand_boulder_04", "", 32.0, 10.0, 75.0, "hull"],
	["concrete_road_barrier", "", -26.0, 24.0, 30.0, "box"], ["concrete_road_barrier", "", 27.0, 22.0, -25.0, "box"],
	# Fort backdrop on the north edge.
	["modular_fort_01", "modular_fort_01_tower_round", -38.0, -60.0, 0.0, "mesh"],
	["modular_fort_01", "modular_fort_01_wall_thick_straight_01", -24.0, -60.0, 90.0, "mesh"],
	["modular_fort_01", "modular_fort_01_wall_thick_straight_02", -9.5, -60.0, 90.0, "mesh"],
	["modular_fort_01", "modular_fort_01_wall_thin_gate_01", 1.0, -60.0, 90.0, "mesh"],
	["modular_fort_01", "modular_fort_01_wall_thick_straight_01", 12.0, -60.0, 90.0, "mesh"],
	["modular_fort_01", "modular_fort_01_wall_thick_corner_01", 22.0, -60.0, 0.0, "mesh"],
	["quiver_tree_01", "", -31.0, 21.0, 0.0, "cyl"], ["quiver_tree_01", "", 29.0, 31.0, 120.0, "cyl"],
	["quiver_tree_01", "", 36.0, -38.0, 230.0, "cyl"], ["dead_quiver_trunk", "", 12.0, 36.0, 0.0, "cyl"],
	["dead_quiver_trunk", "", -26.0, -34.0, 80.0, "cyl"],
]
## Scattered, no collision: [model, count, min distance from the centre lanes].
## Plants keep their LODs as separate meshes. Only the larger shrubs cast shadows.
const SCATTER := [
	["wild_rooibos_bush", 26, false], ["shrub_02", 10, true], ["dry_branches_medium_01", 12, false],
]
const STONES := ["namaqualand_stones_01", 50]

static var _noise: FastNoiseLite
static var _edge_noise: FastNoiseLite

var server_only := false


## Ground height at a point. Pure and deterministic: the same on every machine.
static func height_at(x: float, z: float) -> float:
	if _noise == null:
		_noise = FastNoiseLite.new()
		_noise.seed = SEED
		_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_noise.frequency = 0.03
		_noise.fractal_octaves = 3
		_edge_noise = FastNoiseLite.new()
		_edge_noise.seed = SEED + 1
		_edge_noise.frequency = 0.05
	var h := _noise.get_noise_2d(x, z) * 0.9
	var r := maxf(absf(x), absf(z))
	h += smoothstep(46.0, 74.0, r) * (5.0 + _edge_noise.get_noise_2d(x, z) * 2.5)
	return h * (1.0 - flatness(x, z))


## 1 inside the flat zones, easing to 0 over 6 m around them.
static func flatness(x: float, z: float) -> float:
	var f := 0.0
	for r: Array in FLAT_RECTS:
		var dx := maxf(maxf(r[0] - x, x - r[1]), 0.0)
		var dz := maxf(maxf(r[2] - z, z - r[3]), 0.0)
		f = maxf(f, 1.0 - smoothstep(0.0, 6.0, sqrt(dx * dx + dz * dz)))
	for c: Array in FLAT_CIRCLES:
		var d := maxf(Vector2(x - c[0], z - c[1]).length() - c[2], 0.0)
		f = maxf(f, 1.0 - smoothstep(0.0, 4.0, d))
	return f


func build(dedicated: bool) -> void:
	server_only = dedicated
	_build_terrain()
	_build_props()
	_build_bounds()
	if not server_only:
		_scatter()
		_grass()


func _build_terrain() -> void:
	var n := int(HALF * 2.0 / GRID) + 1
	var heights := PackedFloat32Array()
	heights.resize(n * n)
	for j in n:
		for i in n:
			heights[j * n + i] = height_at(-HALF + i * GRID, -HALF + j * GRID)
	var body := StaticBody3D.new()
	body.name = "Terrain"
	body.set_meta("surface", 1)
	var shape := HeightMapShape3D.new()
	shape.map_width = n
	shape.map_depth = n
	shape.map_data = heights
	var col := CollisionShape3D.new()
	col.shape = shape
	col.scale = Vector3(GRID, 1.0, GRID)
	body.add_child(col)
	add_child(body)
	if server_only:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in n:
		for i in n:
			var x := -HALF + i * GRID
			var z := -HALF + j * GRID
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
	mi.material_override = _terrain_material()
	body.add_child(mi)


func _terrain_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://scenes/range/terrain.gdshader")
	var p := "res://assets/textures/gravelly_sand/gravelly_sand_%s_2k.jpg"
	m.set_shader_parameter("albedo_tex", load(p % "diff"))
	m.set_shader_parameter("normal_tex", load(p % "nor_gl"))
	m.set_shader_parameter("rough_tex", load(p % "rough"))
	return m


func _build_props() -> void:
	for spec: Array in PROPS:
		var mesh := _mesh(spec[0], spec[1])
		if mesh == null:
			push_warning("Range prop missing: %s" % spec[0])
			continue
		var x: float = spec[2]
		var z: float = spec[3]
		var body := StaticBody3D.new()
		body.set_meta("surface", SURFACE_HARD)
		body.position = Vector3(x, height_at(x, z) - 0.04, z)
		body.rotation.y = deg_to_rad(spec[4])
		body.add_child(_collision(mesh, spec[5]))
		add_child(body)
		if not server_only:
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			mi.visibility_range_end = 220.0
			body.add_child(mi)


## Invisible walls at the edge; the dunes make the edge look natural.
func _build_bounds() -> void:
	for side: Vector3 in [Vector3(0, 0, -1), Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(1, 0, 0)]:
		var body := StaticBody3D.new()
		body.position = side * (HALF - 1.0) + Vector3(0, 10, 0)
		var box := BoxShape3D.new()
		box.size = Vector3(HALF * 2.0, 20.0, 1.0) if side.z != 0.0 else Vector3(1.0, 20.0, HALF * 2.0)
		var col := CollisionShape3D.new()
		col.shape = box
		body.add_child(col)
		add_child(body)


func _scatter() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	for spec: Array in SCATTER:
		var meshes := _all_meshes(spec[0])
		if meshes.is_empty():
			continue
		var placed := 0
		var tries := 0
		while placed < spec[1] and tries < spec[1] * 20:
			tries += 1
			var x := rng.randf_range(-HALF + 6.0, HALF - 6.0)
			var z := rng.randf_range(-HALF + 6.0, HALF - 6.0)
			# Keep plants out of the spawn lane and the firing lines to the targets.
			if flatness(x, z) > 0.2:
				continue
			var mi := MeshInstance3D.new()
			mi.mesh = meshes[rng.randi() % meshes.size()]
			mi.scale = Vector3.ONE * rng.randf_range(0.8, 1.35)
			mi.position = Vector3(x, height_at(x, z) - 0.03, z)
			mi.rotation.y = rng.randf() * TAU
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if spec[2] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = 80.0
			add_child(mi)
			placed += 1
	# Stones: separate instances so each one drops to a low LOD when small on screen (a stone is
	# about 20k triangles at full detail; a MultiMesh would draw every copy at full detail).
	var stones := _all_meshes(STONES[0])
	for i in STONES[1]:
		var x := rng.randf_range(-HALF + 4.0, HALF - 4.0)
		var z := rng.randf_range(-HALF + 4.0, HALF - 4.0)
		var mi := MeshInstance3D.new()
		mi.mesh = stones[rng.randi() % stones.size()]
		mi.scale = Vector3.ONE * rng.randf_range(2.0, 4.5)
		mi.position = Vector3(x, height_at(x, z) - 0.02, z)
		mi.rotation.y = rng.randf() * TAU
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 30.0
		add_child(mi)


## Dry grass tufts: our own generated texture on crossed quads, drawn as one MultiMesh.
func _grass() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 2
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _tuft_mesh()
	var xforms: Array[Transform3D] = []
	for i in 4000:
		var x := rng.randf_range(-60.0, 60.0)
		var z := rng.randf_range(-60.0, 60.0)
		# Thinner in the lanes, clumped by the noise elsewhere.
		var keep := 0.25 if flatness(x, z) > 0.5 else 0.5 + _noise.get_noise_2d(x * 3.0, z * 3.0)
		if rng.randf() > keep:
			continue
		var s := rng.randf_range(0.6, 1.3)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.8, 1.3), s))
		xforms.append(Transform3D(b, Vector3(x, height_at(x, z) - 0.02, z)))
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


func _tuft_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 3:
		var a := k * PI / 3.0
		var d := Vector3(cos(a), 0.0, sin(a)) * 0.32
		var n := Vector3(-sin(a), 0.0, cos(a))
		var quad := [[-d, Vector2(0, 1)], [d, Vector2(1, 1)], [d + Vector3(0, 0.45, 0), Vector2(1, 0)], [-d + Vector3(0, 0.45, 0), Vector2(0, 0)]]
		for idx in [0, 1, 2, 0, 2, 3]:
			st.set_normal(Vector3.UP.lerp(n, 0.3).normalized())
			st.set_uv(quad[idx][1])
			st.add_vertex(quad[idx][0])
	var mesh := st.commit()
	var m := ShaderMaterial.new()
	m.shader = load("res://scenes/range/grass.gdshader")
	m.set_shader_parameter("tuft", _tuft_texture())
	mesh.surface_set_material(0, m)
	return mesh


func _tuft_texture() -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 3
	var w := 128
	var img := Image.create(w, w, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.55, 0.47, 0.32, 0.0))
	for blade in 70:
		var x0 := rng.randf_range(0.3, 0.7) * w
		var lean := rng.randf_range(-0.45, 0.45) * w
		var height := rng.randf_range(0.45, 1.0) * w
		# Dry straw: low saturation, from grey-green to pale gold.
		var col := Color.from_hsv(rng.randf_range(0.1, 0.15), rng.randf_range(0.18, 0.38), rng.randf_range(0.4, 0.68))
		var steps := int(height)
		for s in steps:
			var t := float(s) / steps
			var px := int(x0 + lean * t * t)
			var py := w - 1 - s
			var width := 2 if t < 0.6 else 1
			for dx in width:
				var xx := clampi(px + dx, 0, w - 1)
				img.set_pixel(xx, py, Color(col.r * (0.7 + 0.3 * t), col.g * (0.7 + 0.3 * t), col.b * (0.7 + 0.3 * t), 1.0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _collision(mesh: Mesh, kind: String) -> CollisionShape3D:
	var col := CollisionShape3D.new()
	var aabb := mesh.get_aabb()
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
			var verts: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			var pts := PackedVector3Array()
			var step := maxi(verts.size() / 400, 1)
			for i in range(0, verts.size(), step):
				pts.append(verts[i])
			var h := ConvexPolygonShape3D.new()
			h.points = pts
			col.shape = h
		"mesh":
			col.shape = mesh.create_trimesh_shape()
	return col


static var _mesh_cache := {}


## A mesh from a Poly Haven glTF, with the node's own scale/rotation baked in, positioned so its
## local origin stays at the base. `node_name` picks one part of a multi-part model.
func _mesh(model: String, node_name: String) -> Mesh:
	var key := model + "/" + node_name
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var ps: PackedScene = load(MODELS % [model, model])
	if ps == null:
		return null
	var root := ps.instantiate()
	var found: MeshInstance3D = null
	for m: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if node_name == "" or m.name == node_name:
			found = m
			break
	var mesh: Mesh = found.mesh if found else null
	root.free()
	_mesh_cache[key] = mesh
	return mesh


func _all_meshes(model: String) -> Array[Mesh]:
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
