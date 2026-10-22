class_name NajdiHouse
extends RefCounted
## A procedural mud-brick house in the style of central-Arabian (Najdi) towns: plastered walls on
## a stone footing, a cornice, a parapet with stepped crenellations, small windows with wooden
## frames, a plank door with a beam lintel, wooden rain spouts and, on some houses, an outside
## stair to the roof. Geometry goes into a MeshBatch (clients); collision is built everywhere.
##
## Local space: origin at the middle of the footprint on the ground, door on the +Z face.

const FLOOR_H := 3.3
const PARAPET_H := 0.85
const PARAPET_T := 0.3
const RISE := 0.3
const RUN := 0.42
const STAIR_W := 1.1

## Materials used by build(); set once by the map (clients only).
static var plaster: Array[Material] = []
static var stone: Material
static var wood: Material


## Adds one house. `spec` = {w, d, floors, plaster (index), stairs (bool), door_x (offset),
## shared (faces against a neighbour's wall, as window faces: 1 = +X, 3 = -X; no windows there)}.
## Returns the StaticBody3D with the house's collision.
static func build(parent: Node3D, batch: MeshBatch, at: Transform3D, spec: Dictionary) -> StaticBody3D:
	var w: float = spec["w"]
	var d: float = spec["d"]
	var h: float = FLOOR_H * spec["floors"]
	var stairs: bool = spec.get("stairs", false)
	var body := StaticBody3D.new()
	body.transform = at
	body.set_meta("surface", 2)
	parent.add_child(body)
	_col_box(body, Vector3(0, h * 0.5, 0), Vector3(w, h, d))
	var stair_len := float(int(round(h / RISE))) * RUN if stairs else 0.0
	# Where the stair arrives on the -X side, the parapet has a 1.6 m opening.
	var gap_z := -d * 0.5 + stair_len + 0.6
	var segments := _left_parapet(d, gap_z if stairs else INF)
	_col_box(body, Vector3(0, h + PARAPET_H * 0.5, -d * 0.5 + PARAPET_T * 0.5), Vector3(w, PARAPET_H, PARAPET_T))
	_col_box(body, Vector3(0, h + PARAPET_H * 0.5, d * 0.5 - PARAPET_T * 0.5), Vector3(w, PARAPET_H, PARAPET_T))
	_col_box(body, Vector3(w * 0.5 - PARAPET_T * 0.5, h + PARAPET_H * 0.5, 0), Vector3(PARAPET_T, PARAPET_H, d))
	for seg: Vector2 in segments:
		_col_box(body, Vector3(-w * 0.5 + PARAPET_T * 0.5, h + PARAPET_H * 0.5, (seg.x + seg.y) * 0.5), Vector3(PARAPET_T, PARAPET_H, seg.y - seg.x))
	if stairs:
		# One smooth ramp for walking; the visible steps are separate.
		var ramp := CollisionShape3D.new()
		var rb := BoxShape3D.new()
		var slope_len := sqrt(stair_len * stair_len + h * h)
		rb.size = Vector3(STAIR_W, 0.2, slope_len)
		ramp.shape = rb
		ramp.position = Vector3(-w * 0.5 - STAIR_W * 0.5, h * 0.5 - 0.1, -d * 0.5 + stair_len * 0.5)
		ramp.rotation.x = -atan2(h, stair_len)
		body.add_child(ramp)
		_col_box(body, Vector3(-w * 0.5 - STAIR_W * 0.5, h - 0.15, -d * 0.5 + stair_len + 0.6), Vector3(STAIR_W, 0.3, 1.2))
	if batch == null:
		return body
	var p: Material = plaster[int(spec["plaster"]) % plaster.size()]
	var b := at.basis
	var o := at.origin
	# Each house's plaster is a little lighter or darker, warmer or cooler than its neighbours'.
	var shade := hash(o.snapped(Vector3.ONE * 0.1))
	var tint := Color(0.9 + (shade % 13) * 0.014, 0.9 + ((shade / 13) % 11) * 0.014, 0.88 + ((shade / 143) % 9) * 0.015)
	var put := func(mat: Material, centre: Vector3, size: Vector3, col := Color.WHITE, skip := 0) -> void:
		batch.add_box(mat, Transform3D(b, o + b * centre), size, tint if mat == p and col == Color.WHITE else col, skip)
	# Body, stone footing, cornice and parapet (the ground and the roof hide their bottoms).
	var under := MeshBatch.BOTTOM
	put.call(p, Vector3(0, h * 0.5, 0), Vector3(w, h, d), Color.WHITE, under)
	put.call(stone, Vector3(0, 0.32, 0), Vector3(w + 0.08, 0.64, d + 0.08), Color.WHITE, under)
	put.call(p, Vector3(0, h - 0.35, 0), Vector3(w + 0.14, 0.14, d + 0.14))
	put.call(p, Vector3(0, h + PARAPET_H * 0.5, -d * 0.5 + PARAPET_T * 0.5), Vector3(w, PARAPET_H, PARAPET_T), Color.WHITE, under)
	put.call(p, Vector3(0, h + PARAPET_H * 0.5, d * 0.5 - PARAPET_T * 0.5), Vector3(w, PARAPET_H, PARAPET_T), Color.WHITE, under)
	put.call(p, Vector3(w * 0.5 - PARAPET_T * 0.5, h + PARAPET_H * 0.5, 0), Vector3(PARAPET_T, PARAPET_H, d), Color.WHITE, under)
	for seg: Vector2 in segments:
		put.call(p, Vector3(-w * 0.5 + PARAPET_T * 0.5, h + PARAPET_H * 0.5, (seg.x + seg.y) * 0.5), Vector3(PARAPET_T, PARAPET_H, seg.y - seg.x), Color.WHITE, under)
	_crenellations(put, p, w, d, h + PARAPET_H, gap_z if stairs else INF)
	# Windows on every face not against a neighbour; the ground floor gets small, high ones.
	var shared: Array = spec.get("shared", [])
	for face in 4:
		if face in shared:
			continue
		var along := w if face % 2 == 0 else d
		for fl in int(spec["floors"]):
			var count := maxi(int(along / 3.4), 1)
			for k in count:
				var t := (k + 0.5) / count - 0.5
				if face == 0 and fl == 0 and absf(t * along - float(spec.get("door_x", 0.0))) < 1.4:
					continue
				if face == 3 and stairs:
					continue
				var small := fl == 0
				var y := fl * FLOOR_H + (2.2 if small else 1.75)
				var size := Vector2(0.55, 0.55) if small else Vector2(0.75, 1.05)
				_window(put, face, t * along, y, size, w, d)
	# Door with a beam lintel.
	var dx: float = spec.get("door_x", 0.0)
	put.call(wood, Vector3(dx, 1.12, d * 0.5 + 0.03), Vector3(1.15, 2.24, 0.08), Color(0.78, 0.72, 0.66), MeshBatch.FRONT | MeshBatch.BOTTOM)
	put.call(wood, Vector3(dx, 2.38, d * 0.5 + 0.08), Vector3(1.75, 0.18, 0.22))
	put.call(wood, Vector3(dx + 0.36, 1.1, d * 0.5 + 0.08), Vector3(0.06, 0.06, 0.06), Color(0.25, 0.22, 0.2))
	# Rain spouts at roof level.
	for sx: float in [-0.3, 0.3]:
		put.call(wood, Vector3(w * sx, h + 0.05, d * 0.5 + 0.35), Vector3(0.14, 0.14, 0.75))
		put.call(wood, Vector3(w * sx, h + 0.05, -d * 0.5 - 0.35), Vector3(0.14, 0.14, 0.75))
	# Outside stair on the -X side, rising towards +Z, with a solid stringer wall.
	if stairs:
		for s in int(round(h / RISE)):
			var top := (s + 1) * RISE
			put.call(p, Vector3(-w * 0.5 - STAIR_W * 0.5, top * 0.5, -d * 0.5 + (s + 0.5) * RUN), Vector3(STAIR_W, top, RUN), Color.WHITE, under)
		put.call(p, Vector3(-w * 0.5 - STAIR_W * 0.5, h - 0.15, -d * 0.5 + stair_len + 0.6), Vector3(STAIR_W, 0.3, 1.2))
	return body


static func _window(put: Callable, face: int, offset: float, y: float, size: Vector2, w: float, d: float) -> void:
	# face 0: +Z, 1: +X, 2: -Z, 3: -X
	var normal := [Vector3.BACK, Vector3.RIGHT, Vector3.FORWARD, Vector3.LEFT][face] as Vector3
	var side := [Vector3.RIGHT, Vector3.FORWARD, Vector3.LEFT, Vector3.BACK][face] as Vector3
	var depth := d * 0.5 if face % 2 == 0 else w * 0.5
	var c := normal * depth + side * offset + Vector3(0, y, 0)
	# The glass shows only its outer face; the frame's back is inside the wall.
	var outer: int = [MeshBatch.BACK, MeshBatch.RIGHT, MeshBatch.FRONT, MeshBatch.LEFT][face]
	var inner: int = [MeshBatch.FRONT, MeshBatch.LEFT, MeshBatch.BACK, MeshBatch.RIGHT][face]
	var thin := Vector3(absf(side.x) * size.x + absf(normal.x) * 0.03, size.y, absf(side.z) * size.x + absf(normal.z) * 0.03)
	put.call(wood, c + normal * 0.02, thin, Color(0.08, 0.07, 0.06), 63 & ~outer)
	var frame := 0.09
	var horiz := Vector3(absf(side.x) * (size.x + frame * 2.0) + absf(normal.x) * 0.1, frame, absf(side.z) * (size.x + frame * 2.0) + absf(normal.z) * 0.1)
	var vert := Vector3(absf(side.x) * frame + absf(normal.x) * 0.1, size.y, absf(side.z) * frame + absf(normal.z) * 0.1)
	put.call(wood, c + normal * 0.05 + Vector3(0, size.y * 0.5 + frame * 0.5, 0), horiz, Color.WHITE, inner)
	put.call(wood, c + normal * 0.05 - Vector3(0, size.y * 0.5 + frame * 0.5, 0), horiz, Color.WHITE, inner)
	put.call(wood, c + normal * 0.05 + side * (size.x * 0.5 + frame * 0.5), vert, Color.WHITE, inner)
	put.call(wood, c + normal * 0.05 - side * (size.x * 0.5 + frame * 0.5), vert, Color.WHITE, inner)


## Stepped teeth along the parapet top, the signature of Najdi roofs.
static func _crenellations(put: Callable, mat: Material, w: float, d: float, top: float, gap_z: float) -> void:
	var pitch := 0.75
	for edge in 4:
		var along := w if edge % 2 == 0 else d
		var n := int(along / pitch)
		for k in n:
			var t := (k + 0.5) * along / n - along * 0.5
			var pos: Vector3
			match edge:
				0: pos = Vector3(t, top, d * 0.5 - PARAPET_T * 0.5)
				1: pos = Vector3(w * 0.5 - PARAPET_T * 0.5, top, t)
				2: pos = Vector3(t, top, -d * 0.5 + PARAPET_T * 0.5)
				_: pos = Vector3(-w * 0.5 + PARAPET_T * 0.5, top, t)
			if edge == 3 and absf(t - gap_z) < 0.8:
				continue
			var across := Vector3(0.34, 0.24, PARAPET_T) if edge % 2 == 0 else Vector3(PARAPET_T, 0.24, 0.34)
			var tip := Vector3(0.16, 0.2, PARAPET_T) if edge % 2 == 0 else Vector3(PARAPET_T, 0.2, 0.16)
			put.call(mat, pos + Vector3(0, 0.12, 0), across, Color.WHITE, MeshBatch.BOTTOM)
			put.call(mat, pos + Vector3(0, 0.34, 0), tip, Color.WHITE, MeshBatch.BOTTOM)


## The -X parapet as [z0, z1] segments, leaving 1.6 m open around `gap_z` (INF: no opening).
static func _left_parapet(d: float, gap_z: float) -> Array[Vector2]:
	var z0 := -d * 0.5
	var z1 := d * 0.5
	if gap_z == INF:
		return [Vector2(z0, z1)]
	var out: Array[Vector2] = []
	if gap_z - 0.8 > z0 + 0.05:
		out.append(Vector2(z0, gap_z - 0.8))
	if gap_z + 0.8 < z1 - 0.05:
		out.append(Vector2(gap_z + 0.8, z1))
	return out


## The stair needs this much wall along the -X side (steps plus the landing).
static func stair_length(floors: int) -> float:
	return round(FLOOR_H * floors / RISE) * RUN + 1.2


static func _col_box(body: StaticBody3D, centre: Vector3, size: Vector3) -> void:
	var col := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	col.shape = b
	col.position = centre
	body.add_child(col)
