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
## The market's stalls (tools/assets/blender/make_props.py): its counter's front is 0.8 m before
## its middle, the collision box's 0.6 m.
## Two looks (souq_stall_02 in other cloth and goods), every other stall.
const STALL_MODELS := ["souq_stall_01", "souq_stall_02"]
const STALL_SHIFT := Vector3(0.0, 0.0, -0.27)
## The covered souq: the east-west street from x = SOUQ_X.x to SOUQ_X.y, roofed between the house
## fronts (|z| < SOUQ_Z) at SOUQ_H.
const SOUQ_X := Vector2(20.0, 44.0)
const SOUQ_Z := 5.6
const SOUQ_H := 3.5
## The width of each palm-frond mat on the souq's roof, one over each beam (1.5 m apart).
const SOUQ_MAT := 1.1

static var _noise: FastNoiseLite

var server_only := false
## Street waypoints for townspeople: centres of streets and the square (filled by build()).
var waypoints: PackedVector3Array = []
## Where townspeople can stand to shop or sit: [position, facing yaw] (a yaw of 0 faces -Z).
var stall_spots: Array = []
var bench_spots: Array = []
## Houses that can be entered: {"at": Transform3D, "w", "d", "door_x", "windows": [[face, offset]]}
## (house space as in NajdiHouse).
var open_houses: Array = []
## Where every house's door is (on the ground, in the doorway): kept clear by the souq's goods.
var doors: PackedVector3Array = []
## The doors of the open houses (same order as open_houses): {"pivot": Node3D at the hinge,
## "open": bool}. A door that is shut blocks people and bullets; set_door() swings it.
var doors_list: Array = []
var _door_leaves: MultiMeshInstance3D
var _door_rings: MultiMeshInstance3D
var _leaf_local := Transform3D.IDENTITY
var _ring_local: Array[Transform3D] = []
## Painted Najdi door models (make_props.py); a door's is chosen from its place.
const DOOR_MODELS := ["najdi_door_01", "najdi_door_02", "najdi_door_03"]
## With the door models: door i of doors_list is instance [1] of multimesh [0].
var _door_slots: Array = []
## Closed houses' doors, by model: Array of Transform3D (the leaf's middle).
var _closed_doors := {}
## Window and rain-spout models (make_props.py) and where they go: model name -> Array of Transform3D.
const WINDOW_MODELS := [["najdi_window_s01", "najdi_window_s02"], ["najdi_window_l01", "najdi_window_l02"]]
const SPOUT_MODEL := "najdi_spout_01"
var _facade := {}
## Walled yards behind houses: {"at": Transform3D (the house's), "w", "d", "depth", "gate_x"}.
var yards: Array = []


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
			# Old houses show what is under the plaster where it has fallen off: mud bricks under the
			# clay, rubble stone under the grey (2026-12-12; flat plaster everywhere before).
			MapKit.building("clay_plaster", 2.2, "2k", Color.WHITE, "clay_block_wall", 0.0, 0.03, Color(0.86, 0.78, 0.68)),
			MapKit.building("grey_plaster_03", 2.0, "1k", Color(0.95, 0.86, 0.72), "plaster_stone_wall_02", 0.0, 0.12, Color(0.9, 0.84, 0.74)),
			MapKit.building("beige_wall_002", 2.0, "1k", Color(0.93, 0.82, 0.66)),
		]
		NajdiHouse.stone = MapKit.pbr("large_sandstone_blocks_01", 1.6)
		NajdiHouse.wood = _wood_material()
	# The streets: cracked dry earth with grit and pebbles (dry_ground_rocks; a flat brown "dirt"
	# until 2026-12-12, which read as a smooth floor from eye height).
	MapKit.build_terrain(self, HALF, height_at, server_only, MapKit.terrain_material("dry_ground_rocks", WALL - 2.0))
	if not server_only:
		MapKit.apron(self, Vector2(HALF, HALF), height_at, MapKit.terrain_material())
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	_districts(rng, batch)
	_watchtower(batch)
	_town_wall(batch)
	_market(rng, batch)
	_souq(batch)
	_well(batch)
	_bounds()
	_trees()
	_gate_posts()
	_waypoints()
	if batch:
		batch.commit(self, 260.0)
		_draw_doors()
		_draw_facade()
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
					# Half the houses can be entered. Chosen from the place, not the random
					# stream, so the rest of the town is laid out as before.
					spec["open"] = posmod(int(round(cx * 3.0 + cz * 7.0)), 2) == 0
					# Two floors: the stair inside runs along the left wall; the way in from the door
					# must pass beside it.
					if floors > 1 and float(spec["door_x"]) - NajdiHouse.DOOR_W * 0.5 - 0.45 < -w * 0.5 + NajdiHouse.WALL_T + NajdiHouse.INNER_STAIR_W + 0.05:
						spec["open"] = false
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
				# The ground behind this row: an alley before the next row's fronts (their doors open
				# onto it, so it keeps 3 m), or the open ground before the town wall.
				var behind := 16.0 if z0 + 16.0 + 9.0 < TOWN else TOWN - z0
				var door_models := batch != null and MapKit.mesh(DOOR_MODELS[0]) != null
				var facade_models := batch != null and MapKit.mesh(WINDOW_MODELS[0][0]) != null
				for house: Array in row:
					house[1]["door_model"] = door_models
					if facade_models:
						house[1]["window_out"] = []
						house[1]["spout_out"] = []
					NajdiHouse.build(self, batch, house[0], house[1])
					if facade_models:
						_collect_facade(house[0], house[1])
					if door_models and not house[1]["open"]:
						var leaf_at := (house[0] as Transform3D) * Vector3(house[1]["door_x"], 1.12, float(house[1]["d"]) * 0.5 + 0.035)
						_closed_doors.get_or_add(door_variant(leaf_at), []).append(Transform3D((house[0] as Transform3D).basis, leaf_at))
					var hspec: Dictionary = house[1]
					var depth := minf(behind - float(hspec["d"]) - 3.0, 5.0)
					# Three houses in five have a yard (from the place, not the random stream).
					var o: Vector3 = (house[0] as Transform3D).origin
					if depth >= 1.5 and posmod(int(round(o.x * 5.0 + o.z * 11.0)), 5) < 3:
						NajdiHouse.yard(self, batch, house[0], hspec, depth)
						yards.append({"at": house[0], "w": hspec["w"], "d": hspec["d"], "depth": depth, "gate_x": NajdiHouse.gate_x(hspec["w"], o)})
					doors.append(house[0] * Vector3(house[1]["door_x"], 0.0, house[1]["d"] * 0.5))
					if house[1]["open"]:
						_add_door(house[0], house[1], batch != null)
						open_houses.append({"at": house[0], "w": house[1]["w"], "d": house[1]["d"], "door_x": house[1]["door_x"], "floors": house[1]["floors"],
							"windows": NajdiHouse._windows(house[1], house[1]["w"], house[1]["d"], house[1]["stairs"])})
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


## A tall round watchtower at a corner of the square, tapering as the Najdi ones do, with a door.
func _watchtower(batch: MeshBatch) -> void:
	var at := Vector3(WATCHTOWER.x, 0.0, WATCHTOWER.y)
	_round_tower(batch, at, 3.1, 2.3, 14.0)
	if batch:
		batch.add_box(NajdiHouse.wood, Transform3D(Basis(), at + Vector3(0, 1.15, 3.07)), Vector3(1.2, 2.3, 0.1),
			Color(0.78, 0.72, 0.66), MeshBatch.FRONT | MeshBatch.BOTTOM)
		batch.add_box(NajdiHouse.wood, Transform3D(Basis(), at + Vector3(0, 2.4, 3.12)), Vector3(1.7, 0.18, 0.22))


## A round mud-brick tower on a stone footing, narrowing from `r0` to `r1` over `height` (like
## the towers of Masmak in Riyadh): a band under the top, a crenellated parapet and rows of
## loopholes. Collision is a cylinder.
func _round_tower(batch: MeshBatch, at: Vector3, r0: float, r1: float, height: float) -> void:
	var body := StaticBody3D.new()
	body.position = at
	body.set_meta("surface", 2)
	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = r0
	cyl.height = height + 1.0
	col.shape = cyl
	col.position.y = cyl.height * 0.5
	body.add_child(col)
	add_child(body)
	if batch == null:
		return
	var plaster: Material = NajdiHouse.plaster[0]
	var sides := 20
	batch.add_frustum(NajdiHouse.stone, at, r0 + 0.06, r0 + 0.02, 0.9, sides, Color.WHITE, false)
	batch.add_frustum(plaster, at, r0, r1, height, sides)
	# The band under the parapet and the parapet itself, a ring wall round the roof.
	var r := r1 + 0.08
	batch.add_frustum(plaster, at + Vector3(0, height - 0.75, 0), r + 0.1, r + 0.1, 0.2, sides, Color.WHITE, false)
	_ring(batch, plaster, at + Vector3(0, height, 0), r - 0.3, r, 0.9, sides)
	var teeth := int(TAU * r / 0.75)
	for k in teeth:
		var a := float(k) / teeth * TAU
		var basis := Basis(Vector3.UP, a)
		var c := at + basis * Vector3(0, height + 0.9, r - 0.15)
		batch.add_box(plaster, Transform3D(basis, c + Vector3(0, 0.12, 0)), Vector3(0.34, 0.24, 0.3), Color.WHITE, MeshBatch.BOTTOM)
		batch.add_box(plaster, Transform3D(basis, c + Vector3(0, 0.34, 0)), Vector3(0.16, 0.2, 0.3), Color.WHITE, MeshBatch.BOTTOM)
	# Loopholes in staggered rows: dark slots on the face only.
	var rows := int(height / 2.4)
	for row in rows:
		var y := 2.4 + row * 2.4
		if y > height - 1.2:
			break
		var radius := lerpf(r0, r1, y / height) + 0.01
		var count := 9
		for k in count:
			var a := (float(k) + 0.5 * (row % 2)) / count * TAU
			var basis := Basis(Vector3.UP, a)
			batch.add_box(NajdiHouse.wood, Transform3D(basis, at + basis * Vector3(0, y, radius)), Vector3(0.16, 0.26, 0.02),
				Color(0.07, 0.06, 0.05), 63 & ~MeshBatch.BACK)


## A ring wall standing on `base`: outer and inner faces and the top, `height` tall.
func _ring(batch: MeshBatch, mat: Material, base: Vector3, r_in: float, r_out: float, height: float, sides: int) -> void:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var up := Vector3.UP * height
	for i in sides:
		var d0 := Vector3(sin(float(i) / sides * TAU), 0.0, cos(float(i) / sides * TAU))
		var d1 := Vector3(sin(float(i + 1) / sides * TAU), 0.0, cos(float(i + 1) / sides * TAU))
		for side: Array in [[r_out, 1.0], [r_in, -1.0]]:
			var rr: float = side[0]
			var n0: Vector3 = d0 * side[1]
			var n1: Vector3 = d1 * side[1]
			points.append_array([base + d0 * rr, base + d1 * rr, base + up + d1 * rr, base + d0 * rr, base + up + d1 * rr, base + up + d0 * rr])
			normals.append_array([n0, n1, n1, n0, n1, n0])
		var o0 := base + up + d0 * r_out
		var o1 := base + up + d1 * r_out
		var i0 := base + up + d0 * r_in
		var i1 := base + up + d1 * r_in
		points.append_array([o0, o1, i1, o0, i1, i0])
		for k in 6:
			normals.append(Vector3.UP)
	batch.add_triangles(mat, points, normals)


## The town wall with round corner towers and a gate (two round towers) where each street leaves
## town, with a row of loopholes along the top of each wall.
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
			var tower := Vector3(half * (gate + 2.2), 0.0, s) if horizontal else Vector3(s, 0.0, half * (gate + 2.2))
			_round_tower(batch, tower, 2.4, 1.95, 8.6)
			if batch:
				_wall_loopholes(batch, c, length, horizontal)
	for cx: float in [-WALL, WALL]:
		for cz: float in [-WALL, WALL]:
			_round_tower(batch, Vector3(cx, 0.0, cz), 3.4, 2.75, 10.0)


## Small dark loopholes every 3.2 m along both faces of a wall piece, near the top.
func _wall_loopholes(batch: MeshBatch, centre: Vector3, length: float, horizontal: bool) -> void:
	var along := Vector3.RIGHT if horizontal else Vector3.BACK
	var out := Vector3.BACK if horizontal else Vector3.RIGHT
	var n := int(length / 3.2)
	for k in n:
		var t := (k + 0.5) * length / n - length * 0.5
		for side: float in [-1.0, 1.0]:
			# Local +Z of the slot points away from the wall.
			var basis := Basis.looking_at(-out * side, Vector3.UP)
			var c := Vector3(centre.x, 4.3, centre.z) + along * t + out * side * 0.705
			batch.add_box(NajdiHouse.wood, Transform3D(basis, c), Vector3(0.16, 0.24, 0.02), Color(0.07, 0.06, 0.05), 63 & ~MeshBatch.BACK)


## Stalls around the square (the souq stall model, one MultiMesh for all sixteen), with sacks
## before some of them. The collision is a box over each counter, the same on the server.
func _market(rng: RandomNumberGenerator, batch: MeshBatch) -> void:
	var stall_meshes: Array = STALL_MODELS.map(func(m: String) -> Mesh: return MapKit.mesh(m)) if batch else []
	var stalls: Array = [[], []]
	# Sacks on the ground: transforms per mesh, drawn as one MultiMesh per kind.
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
			# The stall made in Blender (posts, counter, a sagging hessian awning, crates of oranges,
			# dates and lemons), set back so its counter's front is the collision box's.
			stalls[posmod(side + roundi(off), 2)].append(Transform3D(basis, at + basis * STALL_SHIFT))
			if rng.randf() < 0.6:
				var bag := MapKit.mesh("spice_sacks_01" if rng.randf() < 0.5 else "grain_sacks_01")
				if bag:
					var pos := at + basis * Vector3(rng.randf_range(-1.2, 1.2), 0.0, 1.0)
					goods.get_or_add(bag, []).append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), pos))
	for v in stall_meshes.size():
		if stall_meshes[v] == null or (stalls[v] as Array).is_empty():
			continue
		var smm := MultiMesh.new()
		smm.transform_format = MultiMesh.TRANSFORM_3D
		smm.mesh = stall_meshes[v]
		smm.instance_count = (stalls[v] as Array).size()
		for k in smm.instance_count:
			smm.set_instance_transform(k, stalls[v][k])
		var smi := MultiMeshInstance3D.new()
		smi.multimesh = smm
		add_child(smi)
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
			MapKit.place_prop(self, "najdi_bench_0%d" % (i % 2 + 1), "", Vector3(sin(a) * 10.5, 0.0, cos(a) * 10.5), rad_to_deg(a) + 90.0, "none", server_only)


## An open house's door on its hinge: a plank leaf with a collision box (layer 1, so it stops
## people and bullets), standing open at first.
func _add_door(at: Transform3D, spec: Dictionary, drawn: bool) -> void:
	var pivot := Node3D.new()
	pivot.transform = Transform3D(at.basis, at * NajdiHouse.door_hinge(spec["w"], spec["d"], spec["door_x"]))
	add_child(pivot)
	var body := StaticBody3D.new()
	body.set_meta("surface", RangeFx.Surface.WOOD)
	pivot.add_child(body)
	var leaf_w := NajdiHouse.DOOR_W - 0.08
	NajdiHouse._col_box(body, Vector3(leaf_w * 0.5, 1.12, 0), Vector3(leaf_w, 2.24, 0.07))
	# (Drawn all together by _draw_doors: one draw for every leaf, one for every ring.)
	pivot.rotation.y += NajdiHouse.DOOR_OPEN
	doors_list.append({"pivot": pivot, "open": true, "base_yaw": pivot.rotation.y - NajdiHouse.DOOR_OPEN})


## Every door leaf in one multimesh and every iron ring (two a door, one on each face) in
## another: 45 doors cost two draws instead of 135. A door that swings moves its instances.
func _draw_doors() -> void:
	var leaf_w := NajdiHouse.DOOR_W - 0.08
	_leaf_local = Transform3D(Basis.IDENTITY, Vector3(leaf_w * 0.5, 1.12, 0))
	if _draw_door_models():
		return
	var leaf := BoxMesh.new()
	leaf.size = Vector3(leaf_w, 2.24, 0.07)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.035
	ring.outer_radius = 0.05
	# A 10 cm ring: the default torus is about 4000 triangles; this is 120.
	ring.rings = 12
	ring.ring_segments = 5
	_door_leaves = _multi(leaf, NajdiHouse.lit_inside(NajdiHouse.wood), doors_list.size())
	_door_rings = _multi(ring, NajdiHouse.stone, doors_list.size() * 2)
	_door_rings.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for side: float in [-1.0, 1.0]:
		_ring_local.append(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(leaf_w - 0.15, 1.05, side * 0.05)))
	for i in doors_list.size():
		_place_door_mesh(i)


## The painted door models: closed houses' doors in one multimesh per model, the doors that open
## in another per model (their materials lit as indoors, since that face is seen inside). False
## when the models are missing (the plain leaves and rings are drawn instead).
func _draw_door_models() -> bool:
	var models: Array[Mesh] = []
	for n: String in DOOR_MODELS:
		var m := MapKit.mesh(n)
		if m == null:
			return false
		models.append(m)
	for v: int in _closed_doors:
		var mi := _multi(models[v], null, (_closed_doors[v] as Array).size())
		for k in mi.multimesh.instance_count:
			mi.multimesh.set_instance_transform(k, _closed_doors[v][k])
		mi.visibility_range_end = 160.0
	var by_model := {}
	_door_slots.resize(doors_list.size())
	for i in doors_list.size():
		var v := door_variant((doors_list[i]["pivot"] as Node3D).position)
		var list: Array = by_model.get_or_add(v, [])
		_door_slots[i] = [v, list.size()]
		list.append(i)
	var multis := {}
	for v: int in by_model:
		var lit := models[v].duplicate() as Mesh
		if lit is ArrayMesh:
			for s in lit.get_surface_count():
				(lit as ArrayMesh).surface_set_material(s, NajdiHouse.lit_inside(lit.surface_get_material(s)))
		multis[v] = _multi(lit, null, (by_model[v] as Array).size()).multimesh
	for i in doors_list.size():
		_door_slots[i][0] = multis[_door_slots[i][0]]
		_place_door_mesh(i)
	return true


## A house's window and spout places (from NajdiHouse.build) into _facade, in town space. A
## house's closed windows share one of the two shutter washes, chosen from its place.
func _collect_facade(at: Transform3D, spec: Dictionary) -> void:
	var wash := posmod(int(round(at.origin.x * 5.0 + at.origin.z * 3.0)), 2)
	for win: Array in spec["window_out"]:
		var model: String = WINDOW_MODELS[1 if win[0] else 0][wash]
		_facade.get_or_add(model, []).append(at * (win[1] as Transform3D))
	for t: Transform3D in spec["spout_out"]:
		_facade.get_or_add(SPOUT_MODEL, []).append(at * t)
	spec.erase("window_out")
	spec.erase("spout_out")


## The windows and spouts: one multimesh per model, gone beyond 120 m.
func _draw_facade() -> void:
	for model: String in _facade:
		var m := MapKit.mesh(model)
		if m == null:
			continue
		var mi := _multi(m, null, (_facade[model] as Array).size())
		for k in mi.multimesh.instance_count:
			mi.multimesh.set_instance_transform(k, _facade[model][k])
		mi.visibility_range_end = 120.0
	_facade.clear()


## Which door model goes at `p` (the same on every machine).
static func door_variant(p: Vector3) -> int:
	return posmod(int(round(p.x * 13.0 + p.z * 7.0)), DOOR_MODELS.size())


func _multi(mesh: Mesh, mat: Material, count: int) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	add_child(mi)
	return mi


func _place_door_mesh(i: int) -> void:
	_show_door(i, (doors_list[i]["pivot"] as Node3D).rotation.y)


## Draws door `i`'s leaf and rings turned to `yaw` on its hinge (the doors only turn about Y).
func _show_door(i: int, yaw: float) -> void:
	var at := Transform3D(Basis(Vector3.UP, yaw), (doors_list[i]["pivot"] as Node3D).position)
	if not _door_slots.is_empty():
		(_door_slots[i][0] as MultiMesh).set_instance_transform(_door_slots[i][1], at * _leaf_local)
		return
	if _door_leaves == null:
		return
	_door_leaves.multimesh.set_instance_transform(i, at * _leaf_local)
	for k in 2:
		_door_rings.multimesh.set_instance_transform(i * 2 + k, at * _ring_local[k])


## Opens or shuts door `i`. The collision moves at once; `animate` swings the leaf there.
func set_door(i: int, open: bool, animate := false) -> void:
	if i < 0 or i >= doors_list.size():
		return
	var door: Dictionary = doors_list[i]
	door["open"] = open
	var pivot: Node3D = door["pivot"]
	var target: float = door["base_yaw"] + (NajdiHouse.DOOR_OPEN if open else 0.0)
	if animate:
		# The collision is there at once; only the drawn leaf swings.
		var from := pivot.rotation.y
		pivot.rotation.y = target
		var tw := pivot.create_tween()
		tw.tween_method(func(y: float) -> void: _show_door(i, y), from, target, 0.35).set_trans(Tween.TRANS_SINE)
	else:
		pivot.rotation.y = target
		_place_door_mesh(i)


## The door whose doorway is nearest `at` within `reach` metres (-1: none).
func door_near(at: Vector3, reach: float) -> int:
	var best := -1
	var best_d := reach
	for i in doors_list.size():
		var hs: Dictionary = open_houses[i]
		var mid: Vector3 = (hs["at"] as Transform3D) * Vector3(hs["door_x"], 0.0, hs["d"] * 0.5 - NajdiHouse.WALL_T * 0.5)
		var dd := Vector2(mid.x - at.x, mid.z - at.z).length()
		if dd < best_d and absf(mid.y - at.y) < 1.5:
			best = i
			best_d = dd
	return best


## The middle of door `i`'s doorway (on the ground).
func door_middle(i: int) -> Vector3:
	var hs: Dictionary = open_houses[i]
	return (hs["at"] as Transform3D) * Vector3(hs["door_x"], 0.0, hs["d"] * 0.5 - NajdiHouse.WALL_T * 0.5)


## The covered souq along the east street: wooden posts along both sides carrying beams, a roof
## of palm-frond mats with gaps between them (the sun falls in in bars), lanterns hanging from the
## beams, and goods laid out along the house fronts: sacks, pots on low tables and rugs hung on
## the walls, clear of the doors. Its own random stream, so the rest of the town is as before.
func _souq(batch: MeshBatch) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 7
	var body := StaticBody3D.new()
	body.set_meta("surface", 2)
	add_child(body)
	var length := SOUQ_X.y - SOUQ_X.x
	var mid := (SOUQ_X.x + SOUQ_X.y) * 0.5
	var post_z := SOUQ_Z - 0.05
	var posts: Array[float] = []
	var x := SOUQ_X.x
	while x <= SOUQ_X.y + 0.01:
		posts.append(x)
		x += 4.0
	for px in posts:
		for sz: float in [-1.0, 1.0]:
			NajdiHouse._col_box(body, Vector3(px, SOUQ_H * 0.5, sz * post_z), Vector3(0.2, SOUQ_H, 0.2))
	# The roof, solid (bullets and grenades stop on it; it can be walked on from the roofs).
	NajdiHouse._col_box(body, Vector3(mid, SOUQ_H + 0.25, 0), Vector3(length, 0.08, SOUQ_Z * 2.0 + 0.1))
	# Displays along the fronts: [position on the ground, side (+1 / -1)], each with a block.
	var displays := []
	x = SOUQ_X.x + 1.6
	while x < SOUQ_X.y - 1.0:
		for sz: float in [-1.0, 1.0]:
			var spot := Vector3(x + rng.randf_range(-0.4, 0.4), 0.0, sz * (SOUQ_Z + 0.4) - sz * 0.75)
			var near_door := false
			for dp in doors:
				if signf(dp.z) == sz and absf(dp.x - spot.x) < 1.9 and absf(absf(dp.z) - SOUQ_Z - 0.4) < 1.0:
					near_door = true
			if not near_door and rng.randf() < 0.8:
				displays.append([spot, sz, rng.randi() % 3])
				NajdiHouse._col_box(body, spot + Vector3(0, 0.35, 0), Vector3(1.3, 0.7, 0.8))
		x += 2.6
	if batch == null:
		return
	# Under the mats the light from the open sky is mostly shut out, so the shade there is dimmer
	# than out in the street and the bars of sun stand out of it (Forward+ lit the whole souq with
	# the full sky: shade 128 of 255 against 81 in the compatibility renderer, 2026-12-12).
	InteriorLight.add(self, Transform3D(Basis(), Vector3(mid, SOUQ_H * 0.5, 0.0)), Vector3(length + 1.0, SOUQ_H + 0.6, SOUQ_Z * 2.0 + 2.4))
	var wood_col := Color(0.62, 0.5, 0.38)
	var put := func(mat: Material, centre: Vector3, size: Vector3, col := Color.WHITE) -> void:
		batch.add_box(mat, Transform3D(Basis(), centre), size, col)
	for px in posts:
		for sz: float in [-1.0, 1.0]:
			put.call(NajdiHouse.wood, Vector3(px, SOUQ_H * 0.5, sz * post_z), Vector3(0.18, SOUQ_H, 0.18), wood_col)
	for sz: float in [-1.0, 1.0]:
		put.call(NajdiHouse.wood, Vector3(mid, SOUQ_H + 0.1, sz * post_z), Vector3(length + 0.4, 0.2, 0.2), wood_col)
	var thatch := MapKit.pbr("ThatchedRoof001A", 1.6)
	var k := 0.0
	while k <= length:
		put.call(NajdiHouse.wood, Vector3(SOUQ_X.x + k, SOUQ_H + 0.22, 0), Vector3(0.14, 0.14, SOUQ_Z * 2.0 + 0.3), wood_col)
		# A mat laid over each beam, open halfway to the next: a hand's-breadth bar of sun falls in
		# between. (2026-12-12: the mats were 1.25 m between the beams with a 10 cm slit, 3 cm thick;
		# Forward+ drew the souq in flat shade with no sun at all, and the compatibility renderer
		# only leaked dashes of light through the thin mats. 1.1 m on 5 cm leaves 40 cm open.)
		var from := maxf(k - SOUQ_MAT * 0.5, 0.0)
		var to := minf(k + SOUQ_MAT * 0.5, length)
		put.call(thatch, Vector3(SOUQ_X.x + (from + to) * 0.5, SOUQ_H + 0.31, 0), Vector3(to - from, 0.05, SOUQ_Z * 2.0 + 0.3))
		k += 1.5
	var goods := {}
	for dsp: Array in displays:
		var at: Vector3 = dsp[0]
		var sz: float = dsp[1]
		match dsp[2]:
			0:
				# Open sacks of spice with the heaps showing, and closed sacks of grain beside them
				# (made in Blender: tools/assets/blender/make_props.py).
				var spice := MapKit.mesh("spice_sacks_01")
				if spice:
					goods.get_or_add(spice, []).append(Transform3D(Basis(Vector3.UP, rng.randf_range(-0.2, 0.2)), at + Vector3(-0.2, 0.0, 0.0)))
				var grain := MapKit.mesh("grain_sacks_01")
				if grain and rng.randf() < 0.6:
					goods.get_or_add(grain, []).append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), at + Vector3(0.75, 0.0, -sz * 0.15)))
			1:
				# A coffee seller's low table: brass coffee pots, a tray of cups and an incense burner
				# (made in Blender: tools/assets/blender/make_props.py), its front to the street.
				var table := MapKit.mesh("coffee_table_01")
				if table:
					goods.get_or_add(table, []).append(Transform3D(Basis(Vector3.UP, PI if sz < 0.0 else 0.0), at))
			_:
				# Rolled Sadu rugs tied on the ground, and one hung on the wall behind from its rod
				# (made in Blender, tools/assets/blender/make_props.py), facing into the souq.
				var rolls := MapKit.mesh("rolled_rugs_01")
				if rolls:
					goods.get_or_add(rolls, []).append(Transform3D(Basis(Vector3.UP, rng.randf_range(-0.1, 0.1)), at))
				var hung := MapKit.mesh("sadu_hanging_0%d" % (posmod(int(at.x), 2) + 1))
				if hung:
					var wall := Vector3(at.x, 0.87, sz * (SOUQ_Z + 0.37) - sz * 0.01)
					goods.get_or_add(hung, []).append(Transform3D(Basis(Vector3.UP, PI if sz > 0.0 else 0.0), wall))
	for m: Mesh in goods:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = m
		mm.instance_count = goods[m].size()
		for j in mm.instance_count:
			mm.set_instance_transform(j, goods[m][j])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = 45.0
		add_child(mmi)
	# Lanterns down the middle, each on a short chain from a beam.
	var lx := SOUQ_X.x + 3.0
	while lx < SOUQ_X.y:
		put.call(NajdiHouse.wood, Vector3(lx, SOUQ_H - 0.05, 0), Vector3(0.02, 0.5, 0.02), Color(0.15, 0.13, 0.11))
		MapKit.place_prop(self, "Lantern_01", "", Vector3(lx, SOUQ_H - 0.75, 0), 0.0, "none", server_only)
		lx += 6.0


## The well at the centre of the square: a stone curb, posts and a beam with a pulley.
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
	# The well made in Blender (tools/assets/blender/make_props.py): stone curb with a plastered
	# coping, palm posts and beam, a pulley wheel, the rope and a leather bucket.
	var m := MapKit.mesh("najdi_well_01")
	if m:
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.visibility_range_end = 220.0
		body.add_child(mi)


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


## Palm groves outside the walls, as round a Najdi town's wells and gardens: a loose clump of
## date palms at each spot, tall ones, leaning ones with dates and young ones low down
## (tools/assets/blender/make_props.py). The trunks are solid, so the collision is built on the
## server too; the palms are drawn as one MultiMesh per model on clients.
const GROVES := [Vector3(-95, 0, 30), Vector3(92, 0, -60), Vector3(40, 0, 96), Vector3(-60, 0, -98), Vector3(100, 0, 70), Vector3(-100, 0, -40), Vector3(-30, 0, 100)]
const PALM_MODELS := ["date_palm_01", "date_palm_02", "date_palm_03"]


func _trees() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 9
	var xforms: Array = [[] as Array[Transform3D], [] as Array[Transform3D], [] as Array[Transform3D]]
	for g: Vector3 in GROVES:
		var n := rng.randi_range(5, 8)
		var spots: Array[Vector2] = []
		var tries := 0
		while spots.size() < n and tries < 60:
			tries += 1
			var q := Vector2(g.x, g.z) + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, 9.0)
			if maxf(absf(q.x), absf(q.y)) < WALL + 6.0 or maxf(absf(q.x), absf(q.y)) > HALF - 4.0:
				continue
			var crowded := false
			for o in spots:
				crowded = crowded or o.distance_to(q) < 3.2
			if crowded:
				continue
			spots.append(q)
			var kind := 2 if spots.size() % 4 == 0 else (1 if rng.randf() < 0.35 else 0)
			var p := Vector3(q.x, height_at(q.x, q.y) - 0.05, q.y)
			var s := rng.randf_range(0.85, 1.15)
			(xforms[kind] as Array[Transform3D]).append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), p))
			if kind != 2:
				MapKit.place_prop(self, PALM_MODELS[kind], "", p, 0.0, "cyl", true)
	if server_only:
		return
	for k in 3:
		var m := MapKit.palm(PALM_MODELS[k])
		if m == null or (xforms[k] as Array).is_empty():
			continue
		var mmi := _multi(m, null, (xforms[k] as Array).size())
		for i in (xforms[k] as Array).size():
			mmi.multimesh.set_instance_transform(i, xforms[k][i])
		mmi.visibility_range_end = 260.0


## A sandbag fighting position outside each gate (tools/assets/blender/make_props.py), 9 m out
## from the wall, beside the road with its bent end towards the road and the town: cover for
## whoever holds the gate and for whoever comes at it. Solid on the server too (its own mesh).
const GATE_POST := Vector3(7.0, 0.0, WALL + 9.0)


func _gate_posts() -> void:
	for k in 4:
		var p := Basis(Vector3.UP, k * PI * 0.5) * GATE_POST
		p.y = height_at(p.x, p.z)
		MapKit.place_prop(self, "sandbag_wall_01", "", p, 180.0 + k * 90.0, "mesh", server_only)


func _wood_material() -> StandardMaterial3D:
	# Weathered planks, tinted by vertex colour (dark window glass, door shade).
	var m := MapKit.pbr("old_planks_02", 1.2).duplicate() as StandardMaterial3D
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.albedo_color = Color(0.85, 0.74, 0.6)
	return m
