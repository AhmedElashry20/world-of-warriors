class_name TownMap
extends Node3D
## A walled desert town in the central-Arabian style: four districts of attached mud-brick houses
## along two crossing streets, a market square with stalls and a well, a watchtower, a town wall
## with gate towers, and open desert outside. Built from a fixed seed, so the server and every
## client get identical collision. A dedicated server builds only the collision.

const HALF := 130.0
const TOWN := 74.0
const WALL := 78.0
const SQUARE := 17.0
const STREET := 4.0
const SEED := 11
const WATCHTOWER := Vector2(-23.0, -23.0)
## Areas kept free of houses: [x0, x1, z0, z1].
const RESERVED := [[-28.0, -17.5, -28.0, -17.5]]
const GOODS := ["ceramic_pot", "ceramic_vase_01", "ceramic_vase_03", "brass_pot_01", "jug_01"]

static var _noise: FastNoiseLite

var server_only := false
## Street waypoints for townspeople: centres of streets and the square (filled by build()).
var waypoints: PackedVector3Array = []
## Where townspeople can stand to shop or sit: [position, facing yaw] (a yaw of 0 faces -Z).
var stall_spots: Array = []
var bench_spots: Array = []


static func height_at(x: float, z: float) -> float:
	if _noise == null:
		_noise = FastNoiseLite.new()
		_noise.seed = SEED
		_noise.frequency = 0.025
		_noise.fractal_octaves = 3
	var r := maxf(absf(x), absf(z))
	var outside := smoothstep(WALL + 4.0, WALL + 14.0, r)
	var h := _noise.get_noise_2d(x, z) * 1.2 * outside
	h += smoothstep(100.0, 128.0, r) * (6.0 + _noise.get_noise_2d(x * 2.0, z * 2.0) * 3.0)
	return h


func spawn_point(i: int) -> Vector3:
	var a := float(i) * 2.399
	return Vector3(sin(a) * 6.5, 0.05, cos(a) * 6.5)


func build(dedicated: bool) -> void:
	server_only = dedicated
	var batch: MeshBatch = null
	if not server_only:
		batch = MeshBatch.new()
		NajdiHouse.plaster = [
			MapKit.pbr("clay_plaster", 2.2, "2k"),
			MapKit.pbr("grey_plaster_03", 2.0, "1k", Color(0.95, 0.86, 0.72)),
			MapKit.pbr("beige_wall_002", 2.0, "1k", Color(0.93, 0.82, 0.66)),
		]
		NajdiHouse.stone = MapKit.pbr("large_sandstone_blocks_01", 1.6)
		NajdiHouse.wood = _wood_material()
	MapKit.build_terrain(self, HALF, height_at, server_only, MapKit.terrain_material("dirt", WALL - 2.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	_districts(rng, batch)
	_watchtower(batch)
	_town_wall(batch)
	_market(rng, batch)
	_well(batch)
	_bounds()
	_trees()
	_waypoints()
	if batch:
		batch.commit(self, 260.0)
		_scatter()
		MapKit.grass(self, SEED + 2, 5000, 125.0, height_at, func(x: float, z: float) -> float:
			return 0.0 if maxf(absf(x), absf(z)) < WALL + 3.0 else 0.4 + _noise.get_noise_2d(x * 3.0, z * 3.0))


## Houses in bands along the streets of each quarter. Neighbours share walls; every few houses a
## narrow passage opens, and a house next to a passage may get an outside stair to its roof.
func _districts(rng: RandomNumberGenerator, batch: MeshBatch) -> void:
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var z0 := STREET + 2.0
			var row := []
			while z0 + 9.0 < TOWN:
				var x := STREET + 2.0
				var prev_gap := 3.0
				while x + 6.0 < TOWN:
					var w := minf(rng.randf_range(7.0, 12.0), TOWN - x)
					var d := rng.randf_range(9.0, 13.0)
					var near_square := x < SQUARE + 10.0 and z0 < SQUARE + 10.0
					var floors := 2 if rng.randf() < (0.6 if near_square else 0.35) else 1
					var passage := rng.randf() < 0.35
					var cx := sx * (x + w * 0.5)
					var cz := sz * (z0 + d * 0.5)
					if _blocked(cx, cz, w, d):
						x += w + 2.4
						prev_gap = 2.4
						continue
					# The front (+Z local) faces the main east-west street.
					var yaw := 0.0 if sz < 0.0 else PI
					# Local -X must point at the passage we just left, towards the town centre.
					var stair_side_ok := (yaw == 0.0 and sx > 0.0) or (yaw == PI and sx < 0.0)
					var stairs := stair_side_ok and prev_gap >= 2.4 and rng.randf() < 0.55 \
						and NajdiHouse.stair_length(floors) < d - 0.4
					var spec := {
						"w": w, "d": d, "floors": floors, "plaster": rng.randi() % 3, "stairs": stairs,
						"door_x": rng.randf_range(-w * 0.25, w * 0.25), "shared": [],
					}
					row.append([Transform3D(Basis(Vector3.UP, yaw), Vector3(cx, 0.0, cz)), spec, x, x + w])
					var gap := 2.4 if passage else 0.0
					x += w + gap
					prev_gap = gap
				# Walls against the next house in the row get no windows. Local +X points away from
				# the town centre (window face 1) when it matches sx with yaw 0, or -sx with yaw PI.
				for k in row.size() - 1:
					if absf(float(row[k][3]) - float(row[k + 1][2])) < 0.01:
						var outward := 1 if (sx > 0.0) == (row[k][0].basis.x.x > 0.0) else 3
						row[k][1]["shared"].append(outward)
						row[k + 1][1]["shared"].append(4 - outward)
				for house: Array in row:
					NajdiHouse.build(self, batch, house[0], house[1])
				row.clear()
				z0 += 16.0


func _blocked(cx: float, cz: float, w: float, d: float) -> bool:
	var x0 := cx - w * 0.5
	var x1 := cx + w * 0.5
	var z0 := cz - d * 0.5
	var z1 := cz + d * 0.5
	# The market square and its edge.
	if x1 > -SQUARE - 2.0 and x0 < SQUARE + 2.0 and z1 > -SQUARE - 2.0 and z0 < SQUARE + 2.0:
		return true
	for r: Array in RESERVED:
		if x1 > r[0] and x0 < r[1] and z1 > r[2] and z0 < r[3]:
			return true
	return false


## A tapered mud-brick watchtower on a stone base at a corner of the square.
func _watchtower(batch: MeshBatch) -> void:
	var at := Vector3(WATCHTOWER.x, 0.0, WATCHTOWER.y)
	var body := StaticBody3D.new()
	body.position = at
	body.set_meta("surface", 2)
	add_child(body)
	var parts := [[Vector3(0, 4.0, 0), Vector3(6.4, 8.0, 6.4)], [Vector3(0, 11.0, 0), Vector3(5.2, 6.0, 5.2)]]
	for p: Array in parts:
		NajdiHouse._col_box(body, p[0], p[1])
	if batch == null:
		return
	var plaster: Material = NajdiHouse.plaster[0]
	batch.add_box(NajdiHouse.stone, Transform3D(Basis(), at + Vector3(0, 0.6, 0)), Vector3(6.8, 1.2, 6.8))
	for p: Array in parts:
		batch.add_box(plaster, Transform3D(Basis(), at + p[0]), p[1])
	batch.add_box(plaster, Transform3D(Basis(), at + Vector3(0, 8.05, 0)), Vector3(6.6, 0.2, 6.6))
	var put := func(mat: Material, centre: Vector3, size: Vector3, col := Color.WHITE, skip := 0) -> void:
		batch.add_box(mat, Transform3D(Basis(), at + centre), size, col, skip)
	NajdiHouse._crenellations(put, plaster, 5.2, 5.2, 14.0, INF)
	# Arrow-slit windows and the door.
	for face in 4:
		NajdiHouse._window(put, face, 0.0, 6.0, Vector2(0.22, 0.9), 6.4, 6.4)
		NajdiHouse._window(put, face, 0.0, 11.5, Vector2(0.22, 0.9), 5.2, 5.2)
	put.call(NajdiHouse.wood, Vector3(0, 1.15, 3.23), Vector3(1.2, 2.3, 0.08), Color(0.78, 0.72, 0.66))


## The town wall with corner towers and a gate (two towers) where each street leaves town.
func _town_wall(batch: MeshBatch) -> void:
	var plaster: Material = NajdiHouse.plaster[0] if batch else null
	var put := func(centre: Vector3, size: Vector3) -> void:
		var body := StaticBody3D.new()
		body.position = centre
		body.set_meta("surface", 2)
		NajdiHouse._col_box(body, Vector3.ZERO, size)
		add_child(body)
		if batch:
			batch.add_box(plaster, Transform3D(Basis(), centre), size, Color.WHITE, MeshBatch.BOTTOM)
			batch.add_box(NajdiHouse.stone, Transform3D(Basis(), centre + Vector3(0, -size.y * 0.5 + 0.4, 0)), size + Vector3(0.1, -size.y + 0.8, 0.1), Color.WHITE, MeshBatch.BOTTOM)
			# Stepped crenellations along the top, like the houses.
			var top := Vector3(centre.x, 0.0, centre.z)
			var put_top := func(mat: Material, c: Vector3, sz: Vector3, col := Color.WHITE, skip := 0) -> void:
				batch.add_box(mat, Transform3D(Basis(), top + c), sz, col, skip)
			NajdiHouse._crenellations(put_top, plaster, size.x + NajdiHouse.PARAPET_T * 2.0 - 0.6, size.z + NajdiHouse.PARAPET_T * 2.0 - 0.6, size.y, INF)
	var gate := 5.0
	for side in 4:
		var horizontal := side < 2
		var s := WALL if side % 2 == 0 else -WALL
		for half: float in [-1.0, 1.0]:
			var mid := half * (gate + (WALL - gate) * 0.5)
			var length := WALL - gate
			var c := Vector3(mid, 2.75, s) if horizontal else Vector3(s, 2.75, mid)
			put.call(c, Vector3(length, 5.5, 1.4) if horizontal else Vector3(1.4, 5.5, length))
			var tower := Vector3(half * (gate + 2.2), 4.0, s) if horizontal else Vector3(s, 4.0, half * (gate + 2.2))
			put.call(tower, Vector3(4.4, 8.0, 4.4))
	for cx: float in [-WALL, WALL]:
		for cz: float in [-WALL, WALL]:
			put.call(Vector3(cx, 4.5, cz), Vector3(6.0, 9.0, 6.0))


## Stalls around the square: posts, a table, a sloping hessian awning and goods for sale.
func _market(rng: RandomNumberGenerator, batch: MeshBatch) -> void:
	var cloth: Material = MapKit.pbr("hessian_230", 0.8, "1k", Color(0.95, 0.85, 0.7)) if batch else null
	# Goods and sacks: transforms per mesh, drawn as one MultiMesh per kind.
	var goods := {}
	for side in 4:
		for off: float in [-12.0, -7.0, 7.0, 12.0]:
			var yaw := side * PI * 0.5
			var basis := Basis(Vector3.UP, yaw)
			# Stalls stand 2 m inside the square edge and face its centre.
			var at := basis * Vector3(off, 0.0, -(SQUARE - 2.0))
			var body := StaticBody3D.new()
			body.transform = Transform3D(basis, at)
			body.set_meta("surface", 2)
			add_child(body)
			NajdiHouse._col_box(body, Vector3(0, 0.45, 0), Vector3(2.6, 0.9, 1.2))
			if batch == null:
				continue
			var put := func(mat: Material, centre: Vector3, size: Vector3, tilt := 0.0, col := Color.WHITE) -> void:
				batch.add_box(mat, Transform3D(basis * Basis(Vector3.RIGHT, tilt), at + basis * centre), size, col)
			for px: float in [-1.35, 1.35]:
				for pz: float in [-0.9, 0.7]:
					put.call(NajdiHouse.wood, Vector3(px, 1.15 + (0.15 if pz < 0 else 0.0), pz), Vector3(0.09, 2.3 + (0.3 if pz < 0 else 0.0), 0.09))
			put.call(NajdiHouse.wood, Vector3(0, 0.86, 0), Vector3(2.6, 0.07, 1.2))
			put.call(NajdiHouse.wood, Vector3(0, 0.45, 0.58), Vector3(2.6, 0.8, 0.05), 0.0, Color(0.8, 0.75, 0.7))
			put.call(cloth, Vector3(0, 2.42, -0.1), Vector3(3.0, 0.04, 2.1), -0.16)
			for g in rng.randi_range(3, 5):
				var m := MapKit.mesh(GOODS[rng.randi() % GOODS.size()])
				if m:
					var pos := at + basis * Vector3(rng.randf_range(-1.1, 1.1), 0.9, rng.randf_range(-0.4, 0.4))
					goods.get_or_add(m, []).append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), pos))
			if rng.randf() < 0.6:
				var bag := MapKit.mesh("cement_bag" if rng.randf() < 0.5 else "compost_bags")
				if bag:
					var pos := at + basis * Vector3(rng.randf_range(-1.2, 1.2), 0.0, 1.0)
					goods.get_or_add(bag, []).append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), pos))
	for m: Mesh in goods:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = m
		mm.instance_count = goods[m].size()
		for k in mm.instance_count:
			mm.set_instance_transform(k, goods[m][k])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		# Small goods: no shadows, gone beyond 45 m.
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = 45.0
		add_child(mmi)
	if batch:
		for i in 6:
			var a := float(i) / 6.0 * TAU + 0.4
			MapKit.place_prop(self, "painted_wooden_bench", "", Vector3(sin(a) * 10.5, 0.0, cos(a) * 10.5), rad_to_deg(a) + 90.0, "none", server_only)


## Stone well at the centre of the square, with a wooden frame.
func _well(batch: MeshBatch) -> void:
	var body := StaticBody3D.new()
	body.set_meta("surface", 2)
	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 1.35
	cyl.height = 0.95
	col.shape = cyl
	col.position.y = 0.475
	body.add_child(col)
	add_child(body)
	if batch == null:
		return
	var ring := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.35
	cm.bottom_radius = 1.4
	cm.height = 0.95
	cm.radial_segments = 24
	ring.mesh = cm
	ring.position.y = 0.475
	ring.material_override = NajdiHouse.stone
	add_child(ring)
	var water := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 1.1
	disc.bottom_radius = 1.1
	disc.height = 0.02
	water.mesh = disc
	water.position.y = 0.9
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.05, 0.05, 0.05)
	water.material_override = dark
	add_child(water)
	for px: float in [-1.2, 1.2]:
		batch.add_box(NajdiHouse.wood, Transform3D(Basis(), Vector3(px, 1.3, 0)), Vector3(0.14, 2.6, 0.14))
	batch.add_box(NajdiHouse.wood, Transform3D(Basis(), Vector3(0, 2.55, 0)), Vector3(2.6, 0.14, 0.14))


func _bounds() -> void:
	for side: Vector3 in [Vector3(0, 0, -1), Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(1, 0, 0)]:
		var body := StaticBody3D.new()
		body.position = side * (HALF - 1.0) + Vector3(0, 15, 0)
		NajdiHouse._col_box(body, Vector3.ZERO, Vector3(HALF * 2.0, 30.0, 1.0) if side.z != 0.0 else Vector3(1.0, 30.0, HALF * 2.0))
		add_child(body)


## Points along the two main streets and around the square, for townspeople to walk between.
func _waypoints() -> void:
	waypoints.clear()
	for t in range(-66, 67, 11):
		if absf(t) > SQUARE:
			waypoints.append(Vector3(t, 0.0, 0.0))
			waypoints.append(Vector3(0.0, 0.0, t))
	for i in 12:
		var a := float(i) / 12.0 * TAU
		waypoints.append(Vector3(sin(a) * 11.0, 0.0, cos(a) * 11.0))
	# In front of each market stall (they stand 2 m inside the square edge, facing the centre),
	# facing the stall.
	stall_spots.clear()
	for side in 4:
		for off: float in [-12.0, -7.0, 7.0, 12.0]:
			var spot := Basis(Vector3.UP, side * PI * 0.5) * Vector3(off, 0.0, -(SQUARE - 3.9))
			waypoints.append(spot)
			stall_spots.append([spot, side * PI * 0.5])
	# Benches on a 10.5 m circle; the seat faces the bench's local +Z.
	bench_spots.clear()
	for i in 6:
		var a := float(i) / 6.0 * TAU + 0.4
		var yaw := a + PI * 0.5
		var front := Vector3(sin(yaw), 0.0, cos(yaw))
		bench_spots.append([Vector3(sin(a) * 10.5, 0.0, cos(a) * 10.5) + front * 0.12, atan2(-front.x, -front.z)])


func _scatter() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 5
	var kinds := [["wild_rooibos_bush", 40, true], ["shrub_02", 14, true], ["dry_branches_medium_01", 16, false], ["namaqualand_stones_01", 60, false]]
	for k: Array in kinds:
		var meshes := MapKit.all_meshes(k[0])
		if meshes.is_empty():
			continue
		var placed := 0
		var tries := 0
		while placed < k[1] and tries < k[1] * 30:
			tries += 1
			var x := rng.randf_range(-HALF + 6.0, HALF - 6.0)
			var z := rng.randf_range(-HALF + 6.0, HALF - 6.0)
			if maxf(absf(x), absf(z)) < WALL + 4.0:
				continue
			var mi := MeshInstance3D.new()
			mi.mesh = meshes[rng.randi() % meshes.size()]
			var stone: bool = k[0] == "namaqualand_stones_01"
			mi.scale = Vector3.ONE * (rng.randf_range(2.0, 4.5) if stone else rng.randf_range(0.8, 1.35))
			mi.position = Vector3(x, height_at(x, z) - 0.03, z)
			mi.rotation.y = rng.randf() * TAU
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if k[2] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = 35.0 if stone else 90.0
			add_child(mi)
			placed += 1


## Quiver trees outside the walls. They collide, so they are built on the server too.
func _trees() -> void:
	var spots := [Vector3(-95, 0, 30), Vector3(92, 0, -60), Vector3(40, 0, 96), Vector3(-60, 0, -98), Vector3(100, 0, 70)]
	for i in spots.size():
		var p: Vector3 = spots[i]
		MapKit.place_prop(self, "quiver_tree_01", "", Vector3(p.x, height_at(p.x, p.z), p.z), i * 71.0, "cyl", server_only)


func _wood_material() -> StandardMaterial3D:
	# Weathered planks, tinted by vertex colour (dark window glass, door shade).
	var m := MapKit.pbr("old_planks_02", 1.2).duplicate() as StandardMaterial3D
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(0.85, 0.74, 0.6)
	return m
