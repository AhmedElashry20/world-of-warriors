class_name RangeMap
extends Node3D
## The range's ground and set dressing: a rolling desert heightmap that rises into dunes at the
## edge, Poly Haven rocks, concrete barriers, barrels, a stone fort backdrop, desert plants and
## grass. Everything that blocks movement or bullets is placed from fixed tables and a fixed-seed
## noise, so the server and every client build identical collision (prediction depends on it).
## A dedicated server builds only the collision.

const HALF := 75.0
const SEED := 7
## Zones kept flat for spawns, running lanes, targets and the platform: [x0, x1, z0, z1].
const FLAT_RECTS := [[-11.0, 11.0, 2.0, 31.0], [-9.0, 9.0, -37.0, -17.0]]
const FLAT_CIRCLES := [[5.0, -12.0, 3.0], [-3.0, 6.0, 3.0]]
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
	MapKit.build_terrain(self, HALF, height_at, server_only, MapKit.terrain_material())
	if not server_only:
		MapKit.apron(self, Vector2(HALF, HALF), height_at, MapKit.terrain_material())


func _build_props() -> void:
	for spec: Array in PROPS:
		var x: float = spec[2]
		var z: float = spec[3]
		MapKit.place_prop(self, spec[0], spec[1], Vector3(x, height_at(x, z) - 0.04, z), spec[4], spec[5], server_only, SURFACE_HARD)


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
		var meshes := MapKit.all_meshes(spec[0])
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
	var stones := MapKit.all_meshes(STONES[0])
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


## Dry grass tufts: thinner in the lanes, clumped by the noise elsewhere.
func _grass() -> void:
	MapKit.grass(self, SEED + 2, 4000, 60.0, height_at, func(x: float, z: float) -> float:
		return 0.25 if flatness(x, z) > 0.5 else 0.5 + _noise.get_noise_2d(x * 3.0, z * 3.0))
