class_name NajdiHouse
extends RefCounted
## A procedural mud-brick house in the style of central-Arabian (Najdi) towns: plastered walls on
## a stone footing, a cornice, a parapet with stepped crenellations, small windows with wooden
## frames, a plank door with a beam lintel, wooden rain spouts and, on some houses, an outside
## stair to the roof. Geometry goes into a MeshBatch (clients); collision is built everywhere.
## An open house can be walked into: thick walls round a room on each floor, a doorway with the
## door standing open inside, packed-earth floors and ceilings of palm-trunk beams and frond mats,
## and on two floors a stair inside along the left wall with a rail round its opening above. The
## flat roof can still be walked on.
##
## Local space: origin at the middle of the footprint on the ground, door on the +Z face.

const FLOOR_H := 3.3
const PARAPET_H := 0.85
const PARAPET_T := 0.3
const RISE := 0.3
const RUN := 0.42
const STAIR_W := 1.1
## Open houses: wall thickness, the doorway, and the roof slab.
const WALL_T := 0.4
const DOOR_W := 1.15
const DOOR_H := 2.25
## How far an open door is swung inwards (radians).
const DOOR_OPEN := deg_to_rad(80.0)
const ROOF_T := 0.3
## Open houses' windows: real openings, wider and lower than the solid houses' small ones, so the
## sun falls in; a wooden lattice in each.
const WIN_W := 0.75
const WIN_SILL := 1.2
const WIN_TOP := 2.1
## The stair inside a two-floor open house: its width, and the room left in front of it.
const INNER_STAIR_W := 1.0
const INNER_STAIR_FRONT := 1.3
## Middle floor slab and the rail round the stair opening above it.
const SLAB_T := 0.3
const RAIL_H := 1.0
## Yard walls behind houses: high enough to stop a man walking, low enough to climb (1.9 m <
## FpsMovement.CLIMB_MAX), and the gate in the back wall.
const YARD_H := 1.9
const YARD_GATE := 1.2

## Materials used by build(); set once by the map (clients only).
static var plaster: Array[Material] = []
static var stone: Material
static var wood: Material
## Inside open houses: whitewashed walls, and the bounce light the renderer does not trace (see
## building.gdshader `bounce` and lit_inside()).
const WHITEWASH := Color(1.0, 0.96, 0.88, 0.0)
const BOUNCE := 0.3
static var _lit := {}


## Adds one house. `spec` = {w, d, floors, plaster (index), stairs (bool), door_x (offset),
## shared (faces against a neighbour's wall, as window faces: 1 = +X, 3 = -X; no windows there),
## open (bool: rooms inside)}.
## Returns the StaticBody3D with the house's collision.
static func build(parent: Node3D, batch: MeshBatch, at: Transform3D, spec: Dictionary) -> StaticBody3D:
	var w: float = spec["w"]
	var d: float = spec["d"]
	var h: float = FLOOR_H * spec["floors"]
	var stairs: bool = spec.get("stairs", false)
	var open: bool = spec.get("open", false)
	var floors := int(spec["floors"])
	var dx: float = spec.get("door_x", 0.0)
	var body := StaticBody3D.new()
	body.transform = at
	body.set_meta("surface", 2)
	parent.add_child(body)
	var windows := _windows(spec, w, d, stairs) if open else []
	if open:
		for piece: Array in _shell_pieces(w, d, h, dx, windows):
			_col_box(body, piece[0], piece[1])
		var m := _majlis(w, d)
		_col_box(body, m[0], m[1])
		if floors > 1:
			for piece: Array in _upper_pieces(w, d):
				_col_box(body, piece[0], piece[1])
			_inner_stair_collision(body, w, d)
	else:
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
	var tint := tint_at(o)
	var put := func(mat: Material, centre: Vector3, size: Vector3, col := Color.WHITE, skip := 0) -> void:
		batch.add_box(mat, Transform3D(b, o + b * centre), size, tint if mat == p and col == Color.WHITE else col, skip)
	# Body, stone footing, cornice and parapet (the ground and the roof hide their bottoms).
	var under := MeshBatch.BOTTOM
	if open:
		_open_inside(batch, put, p, at, w, d, h, dx, tint, windows, floors)
	else:
		put.call(p, Vector3(0, h * 0.5, 0), Vector3(w, h, d), Color.WHITE, under)
		put.call(stone, Vector3(0, 0.32, 0), Vector3(w + 0.08, 0.64, d + 0.08), Color.WHITE, under)
		put.call(p, Vector3(0, h - 0.35, 0), Vector3(w + 0.14, 0.14, d + 0.14))
	put.call(p, Vector3(0, h + PARAPET_H * 0.5, -d * 0.5 + PARAPET_T * 0.5), Vector3(w, PARAPET_H, PARAPET_T), Color.WHITE, under)
	put.call(p, Vector3(0, h + PARAPET_H * 0.5, d * 0.5 - PARAPET_T * 0.5), Vector3(w, PARAPET_H, PARAPET_T), Color.WHITE, under)
	put.call(p, Vector3(w * 0.5 - PARAPET_T * 0.5, h + PARAPET_H * 0.5, 0), Vector3(PARAPET_T, PARAPET_H, d), Color.WHITE, under)
	for seg: Vector2 in segments:
		put.call(p, Vector3(-w * 0.5 + PARAPET_T * 0.5, h + PARAPET_H * 0.5, (seg.x + seg.y) * 0.5), Vector3(PARAPET_T, PARAPET_H, seg.y - seg.x), Color.WHITE, under)
	_crenellations(put, p, w, d, h + PARAPET_H, gap_z if stairs else INF)
	# Windows on every face not against a neighbour; the ground floor gets small, high ones. An
	# open house's are openings (framed, with a lattice).
	for win: Array in windows:
		_window(put, win[0], win[1], win[2] * FLOOR_H + (WIN_SILL + WIN_TOP) * 0.5, Vector2(WIN_W, WIN_TOP - WIN_SILL), w, d, true)
	# With "window_out" / "spout_out" (arrays) the map draws models for the closed windows and
	# the rain spouts: their house-local transforms are appended there instead of boxes drawn.
	var out_windows = spec.get("window_out")
	var out_spouts = spec.get("spout_out")
	var shared: Array = spec.get("shared", []) if not open else [0, 1, 2, 3]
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
				if out_windows != null:
					# The map draws a window model here: [large, house-local transform].
					out_windows.append([not small, Transform3D(Basis(Vector3.UP, FACE_YAW[face]), _face_point(face, t * along, y, w, d))])
				else:
					_window(put, face, t * along, y, size, w, d)
	# Door (closed; an open house's stands open inside) with a beam lintel. With "door_model" the
	# map draws a painted door model there instead of the plain leaf and knob.
	if not open and not spec.get("door_model", false):
		put.call(wood, Vector3(dx, 1.12, d * 0.5 + 0.03), Vector3(1.15, 2.24, 0.08), Color(0.78, 0.72, 0.66), MeshBatch.FRONT | MeshBatch.BOTTOM)
		put.call(wood, Vector3(dx + 0.36, 1.1, d * 0.5 + 0.08), Vector3(0.06, 0.06, 0.06), Color(0.25, 0.22, 0.2))
	put.call(wood, Vector3(dx, 2.38, d * 0.5 + 0.08), Vector3(1.75, 0.18, 0.22))
	# Rain spouts at roof level.
	for sx: float in [-0.3, 0.3]:
		if out_spouts != null:
			out_spouts.append(Transform3D(Basis.IDENTITY, Vector3(w * sx, h + 0.05, d * 0.5)))
			out_spouts.append(Transform3D(Basis(Vector3.UP, PI), Vector3(w * sx, h + 0.05, -d * 0.5)))
			continue
		put.call(wood, Vector3(w * sx, h + 0.05, d * 0.5 + 0.35), Vector3(0.14, 0.14, 0.75))
		put.call(wood, Vector3(w * sx, h + 0.05, -d * 0.5 - 0.35), Vector3(0.14, 0.14, 0.75))
	# Outside stair on the -X side, rising towards +Z, with a solid stringer wall.
	if stairs:
		for s in int(round(h / RISE)):
			var top := (s + 1) * RISE
			put.call(p, Vector3(-w * 0.5 - STAIR_W * 0.5, top * 0.5, -d * 0.5 + (s + 0.5) * RUN), Vector3(STAIR_W, top, RUN), Color.WHITE, under)
		put.call(p, Vector3(-w * 0.5 - STAIR_W * 0.5, h - 0.15, -d * 0.5 + stair_len + 0.6), Vector3(STAIR_W, 0.3, 1.2))
	return body


## Each house's plaster is a little lighter or darker, warmer or cooler than its neighbours'
## (from its place, so it is the same on every machine).
static func tint_at(o: Vector3) -> Color:
	var shade := hash(o.snapped(Vector3.ONE * 0.1))
	return Color(0.9 + (shade % 13) * 0.014, 0.9 + ((shade / 13) % 11) * 0.014, 0.88 + ((shade / 143) % 9) * 0.015)


## A walled yard behind a house (house space, behind its back wall at -Z): side walls and a back
## wall YARD_H high (a jump and the hands get over them), a gate in the back wall with its door
## standing open, a stone footing and a coping along the tops. Returns the yard's collision body.
static func yard(parent: Node3D, batch: MeshBatch, at: Transform3D, spec: Dictionary, depth: float) -> StaticBody3D:
	var w: float = spec["w"]
	var d: float = spec["d"]
	var body := StaticBody3D.new()
	body.transform = at
	body.set_meta("surface", 2)
	parent.add_child(body)
	var pieces := yard_pieces(w, d, depth, gate_x(w, at.origin))
	for piece: Array in pieces:
		_col_box(body, piece[0], piece[1])
	if batch == null:
		return body
	var p: Material = plaster[int(spec["plaster"]) % plaster.size()]
	var tint := tint_at(at.origin)
	var put := func(mat: Material, centre: Vector3, size: Vector3, col := Color.WHITE, skip := 0) -> void:
		batch.add_box(mat, Transform3D(at.basis, at.origin + at.basis * centre), size, col, skip)
	for piece: Array in pieces:
		var c: Vector3 = piece[0]
		var size: Vector3 = piece[1]
		put.call(p, c, size, tint, MeshBatch.BOTTOM)
		put.call(stone, Vector3(c.x, 0.2, c.z), size + Vector3(0.06, 0.4 - size.y, 0.06), Color.WHITE, MeshBatch.BOTTOM)
		put.call(p, Vector3(c.x, YARD_H + 0.04, c.z), size + Vector3(0.08, 0.08 - size.y, 0.08), tint)
	# The gate's door, swung open into the yard.
	var gx := gate_x(w, at.origin)
	var hinge := Vector3(gx - YARD_GATE * 0.5 + 0.05, 0.0, -d * 0.5 - depth + 0.3)
	var swing := Basis(Vector3.UP, deg_to_rad(-65.0))
	batch.add_box(wood, Transform3D(at.basis * swing, at.origin + at.basis * (hinge + swing * Vector3(YARD_GATE * 0.45, 0.85, 0.0))), Vector3(YARD_GATE * 0.9, 1.7, 0.06), Color(0.72, 0.62, 0.5))
	return body


## Where an open house's door hangs (house space): the hinge on the left of the doorway, in the
## middle of the wall; the leaf runs along +X from it when shut and turns DOOR_OPEN inwards to open.
static func door_hinge(w: float, d: float, dx: float) -> Vector3:
	return Vector3(dx - DOOR_W * 0.5 + 0.04, 0.0, d * 0.5 - WALL_T * 0.5)


## Where the yard's gate is along the back wall (house-space x), from the house's place.
static func gate_x(w: float, o: Vector3) -> float:
	var room := maxf(w * 0.5 - YARD_GATE, 0.0)
	return (float(posmod(hash(o.snapped(Vector3.ONE * 0.1)), 1000)) / 1000.0 * 2.0 - 1.0) * room


## A yard's walls: [centre, size] each (house space).
static func yard_pieces(w: float, d: float, depth: float, gx := 0.0) -> Array:
	var t := 0.3
	var back := -d * 0.5 - depth + t * 0.5
	var out := [
		[Vector3(-w * 0.5 + t * 0.5, YARD_H * 0.5, -d * 0.5 - depth * 0.5), Vector3(t, YARD_H, depth)],
		[Vector3(w * 0.5 - t * 0.5, YARD_H * 0.5, -d * 0.5 - depth * 0.5), Vector3(t, YARD_H, depth)],
	]
	var left := gx - YARD_GATE * 0.5 + w * 0.5
	var right := w * 0.5 - gx - YARD_GATE * 0.5
	if left > 0.05:
		out.append([Vector3(-w * 0.5 + left * 0.5, YARD_H * 0.5, back), Vector3(left, YARD_H, t)])
	if right > 0.05:
		out.append([Vector3(w * 0.5 - right * 0.5, YARD_H * 0.5, back), Vector3(right, YARD_H, t)])
	return out


## An open house's window openings: [face, offset, floor] (faces and offsets as _window), on
## faces not against a neighbour, clear of the door (on every floor, so no window stands over it),
## of an outside stair and, on the ground floor of a two-floor house, of the stair inside.
static func _windows(spec: Dictionary, w: float, d: float, stairs: bool) -> Array:
	var out := []
	var shared: Array = spec.get("shared", [])
	var floors := int(spec.get("floors", 1))
	for fl in floors:
		for face in 4:
			if face in shared or (face == 3 and stairs) or (face == 3 and fl == 0 and floors > 1):
				continue
			var along := w if face % 2 == 0 else d
			var count := maxi(int(along / 3.4), 1)
			for k in count:
				var t := ((k + 0.5) / count - 0.5) * along
				if face == 0 and absf(t - float(spec.get("door_x", 0.0))) < 1.4:
					continue
				# Clear of the corners (the side walls run between the front and back walls).
				if absf(t) + WIN_W * 0.5 > along * 0.5 - WALL_T - 0.2:
					continue
				out.append([face, t, fl])
	return out


## An open house's walls cut round the doorway and the windows, and the roof slab:
## [centre, size, inner face (MeshBatch bit, 0: none), on the ground] each, in the house's space
## (shared by collision and drawing).
static func _shell_pieces(w: float, d: float, h: float, dx: float, windows: Array = []) -> Array:
	var t := WALL_T
	# Openings per face as [centre along the face, width, bottom, top].
	var holes := {0: [[dx, DOOR_W, 0.0, DOOR_H]], 1: [], 2: [], 3: []}
	for win: Array in windows:
		var face: int = win[0]
		# Along each face's own axis: x for the front and back, z for the sides.
		var u: float = win[1] if face == 0 or face == 3 else -float(win[1])
		var base: float = float(win[2]) * FLOOR_H if win.size() > 2 else 0.0
		holes[face].append([u, WIN_W, base + WIN_SILL, base + WIN_TOP])
	var out := []
	for face in 4:
		var length := w if face % 2 == 0 else d - t * 2.0
		for seg: Array in _cut(length, h, holes[face]):
			var u: float = (seg[0] + seg[1]) * 0.5
			var ln: float = seg[1] - seg[0]
			var y: float = (seg[2] + seg[3]) * 0.5
			var hy: float = seg[3] - seg[2]
			var grounded: bool = seg[2] < 0.001
			match face:
				0: out.append([Vector3(u, y, d * 0.5 - t * 0.5), Vector3(ln, hy, t), MeshBatch.FRONT, grounded])
				2: out.append([Vector3(u, y, -d * 0.5 + t * 0.5), Vector3(ln, hy, t), MeshBatch.BACK, grounded])
				1: out.append([Vector3(w * 0.5 - t * 0.5, y, u), Vector3(t, hy, ln), MeshBatch.LEFT, grounded])
				_: out.append([Vector3(-w * 0.5 + t * 0.5, y, u), Vector3(t, hy, ln), MeshBatch.RIGHT, grounded])
	out.append([Vector3(0, h - ROOF_T * 0.5, 0), Vector3(w - t * 2.0, ROOF_T, d - t * 2.0), 0, false])
	return out


## A wall `length` long and `h` high (centred on 0 along its length) cut round `holes`
## ([centre, width, bottom, top]): [from, to, bottom, top] rectangles that fill the rest.
## Holes with the same centre and width stack in one column (windows above windows); columns
## must not overlap one another.
static func _cut(length: float, h: float, holes: Array) -> Array:
	var columns := {}
	for hole: Array in holes:
		var key := "%.3f|%.3f" % [hole[0], hole[1]]
		columns.get_or_add(key, []).append(hole)
	var sorted: Array = columns.values()
	sorted.sort_custom(func(a: Array, b: Array) -> bool: return a[0][0] < b[0][0])
	var out := []
	var at := -length * 0.5
	for column: Array in sorted:
		column.sort_custom(func(a: Array, b: Array) -> bool: return a[2] < b[2])
		var l: float = maxf(column[0][0] - column[0][1] * 0.5, -length * 0.5)
		var r: float = minf(column[0][0] + column[0][1] * 0.5, length * 0.5)
		if l > at + 0.001:
			out.append([at, l, 0.0, h])
		var y := 0.0
		for hole: Array in column:
			if hole[2] > y + 0.001:
				out.append([l, r, y, hole[2]])
			y = hole[3]
		if y < h - 0.001:
			out.append([l, r, y, h])
		at = r
	if at < length * 0.5 - 0.001:
		out.append([at, length * 0.5, 0.0, h])
	return out


## The stair inside a two-floor open house, along the left (-X) wall rising towards the back:
## {"x0", "x1" (its sides), "z0" (its foot), "z1" (its head, at the upper floor), "run"}.
static func _inner_stair(w: float, d: float) -> Dictionary:
	var x0 := -w * 0.5 + WALL_T
	var z0 := d * 0.5 - WALL_T - INNER_STAIR_FRONT
	var run := round(FLOOR_H / RISE) * RUN
	return {"x0": x0, "x1": x0 + INNER_STAIR_W, "z0": z0, "z1": z0 - run, "run": run}


## The upper floor slab with the opening over the stair, and the rail along the opening's open
## sides: [centre, size] each (shared by collision and drawing; the slab pieces first, then the rails).
static func _upper_pieces(w: float, d: float) -> Array:
	var st := _inner_stair(w, d)
	var iw := w - WALL_T * 2.0
	var id := d - WALL_T * 2.0
	var y := FLOOR_H - SLAB_T * 0.5
	var ox: float = st["x1"] + 0.05
	var z0: float = st["z0"]
	var z1: float = st["z1"]
	var out := [
		[Vector3((ox + iw * 0.5) * 0.5, y, 0), Vector3(iw * 0.5 - ox, SLAB_T, id)],
		[Vector3((-iw * 0.5 + ox) * 0.5, y, (-id * 0.5 + z1) * 0.5), Vector3(ox + iw * 0.5, SLAB_T, z1 + id * 0.5)],
		[Vector3((-iw * 0.5 + ox) * 0.5, y, (z0 + id * 0.5) * 0.5), Vector3(ox + iw * 0.5, SLAB_T, id * 0.5 - z0)],
		# Rails: along the long side of the opening, and across its foot end.
		[Vector3(ox + 0.04, FLOOR_H + RAIL_H * 0.5, (z0 + z1) * 0.5), Vector3(0.08, RAIL_H, z0 - z1)],
		[Vector3((-iw * 0.5 + ox) * 0.5, FLOOR_H + RAIL_H * 0.5, z0 - 0.04), Vector3(ox + iw * 0.5, RAIL_H, 0.08)],
	]
	return out


## The inside stair's collision: one smooth ramp to walk on, and blocks under it so nobody walks
## into the steps from the side.
static func _inner_stair_collision(body: StaticBody3D, w: float, d: float) -> void:
	var st := _inner_stair(w, d)
	var run: float = st["run"]
	var cx: float = (st["x0"] + st["x1"]) * 0.5
	var ramp := CollisionShape3D.new()
	var rb := BoxShape3D.new()
	rb.size = Vector3(INNER_STAIR_W, 0.2, sqrt(run * run + FLOOR_H * FLOOR_H))
	ramp.shape = rb
	ramp.position = Vector3(cx, FLOOR_H * 0.5 - 0.1, (st["z0"] + st["z1"]) * 0.5)
	ramp.rotation.x = atan2(FLOOR_H, run)
	body.add_child(ramp)
	for k in 4:
		# Each quarter of the run, filled up to just under the ramp at its low end.
		var za: float = st["z0"] - run * k / 4.0
		var top := FLOOR_H * k / 4.0 - 0.3
		if top > 0.1:
			_col_box(body, Vector3(cx, top * 0.5, za - run / 8.0), Vector3(INNER_STAIR_W, top, run / 4.0))


## Draws an open house: its walls, a stone footing and a cornice round the outside only, a
## packed-earth floor, palm-trunk beams with frond mats between them under the roof, and the door
## standing open against the inside of the front wall.
static func _open_inside(batch: MeshBatch, put: Callable, p: Material, at: Transform3D, w: float, d: float, h: float, dx: float, tint: Color, windows: Array, floors := 1) -> void:
	var t := WALL_T
	var under := MeshBatch.BOTTOM
	# Each piece twice: its outside faces (and the edges of the openings) in the house's plaster,
	# the face into the room whitewashed and lit by the bounce.
	for piece: Array in _shell_pieces(w, d, h, dx, windows):
		var inner: int = piece[2]
		put.call(p, piece[0], piece[1], tint, (under if piece[3] else 0) | inner)
		if inner != 0:
			batch.add_box(p, Transform3D(at.basis, at.origin + at.basis * (piece[0] as Vector3)), piece[1], WHITEWASH, 63 & ~inner)
	# Footing and cornice as bands round the outside faces (the front band broken by the door).
	var left := dx - DOOR_W * 0.5 + w * 0.5
	var right := w * 0.5 - dx - DOOR_W * 0.5
	for band: Array in [
		[Vector3(0, 0.32, -d * 0.5 - 0.02), Vector3(w + 0.08, 0.64, 0.04)],
		[Vector3(-w * 0.5 - 0.02, 0.32, 0), Vector3(0.04, 0.64, d)],
		[Vector3(w * 0.5 + 0.02, 0.32, 0), Vector3(0.04, 0.64, d)],
		[Vector3(-w * 0.5 + left * 0.5 - 0.02, 0.32, d * 0.5 + 0.02), Vector3(left + 0.04, 0.64, 0.04)],
		[Vector3(w * 0.5 - right * 0.5 + 0.02, 0.32, d * 0.5 + 0.02), Vector3(right + 0.04, 0.64, 0.04)]]:
		put.call(stone, band[0], band[1], Color.WHITE, under)
	for band: Array in [
		[Vector3(0, h - 0.35, -d * 0.5 - 0.035), Vector3(w + 0.14, 0.14, 0.07)],
		[Vector3(0, h - 0.35, d * 0.5 + 0.035), Vector3(w + 0.14, 0.14, 0.07)],
		[Vector3(-w * 0.5 - 0.035, h - 0.35, 0), Vector3(0.07, 0.14, d)],
		[Vector3(w * 0.5 + 0.035, h - 0.35, 0), Vector3(0.07, 0.14, d)]]:
		put.call(p, band[0], band[1])
	var iw := w - t * 2.0
	var id := d - t * 2.0
	var lit_wood := lit_inside(wood)
	# Packed-earth floor.
	put.call(lit_inside(_earth()), Vector3(0, 0.03, 0), Vector3(iw, 0.06, id), Color.WHITE, under)
	# A majlis along the back wall: floor cushions with back rests in red with woven sadu bands
	# (red, white and black), bolsters at the ends, and a rug in front.
	var cl := _cloth()
	var majlis := _majlis(w, d)
	var mc: Vector3 = majlis[0]
	var ms: Vector3 = majlis[1]
	var back_z := -d * 0.5 + t
	put.call(cl, Vector3(mc.x, 0.13, back_z + 0.31), Vector3(ms.x, 0.14, 0.62), Color(0.52, 0.1, 0.07), under)
	put.call(cl, Vector3(mc.x, 0.4, back_z + 0.08), Vector3(ms.x, 0.4, 0.16), Color(0.46, 0.08, 0.06), under)
	for band: Array in [[0.31, Color(0.9, 0.86, 0.76)], [0.4, Color(0.08, 0.07, 0.06)], [0.49, Color(0.9, 0.86, 0.76)]]:
		put.call(cl, Vector3(mc.x, band[0], back_z + 0.163), Vector3(ms.x, 0.035, 0.008), band[1], under)
	for sx: float in [-1.0, 1.0]:
		put.call(cl, Vector3(mc.x + sx * (ms.x * 0.5 - 0.13), 0.32, back_z + 0.4), Vector3(0.22, 0.24, 0.42), Color(0.12, 0.1, 0.09), under)
	var rw := minf(iw - 1.4, 3.2)
	var rd := minf(id - 0.62 - 1.8, 2.2)
	if rw > 1.2 and rd > 1.0:
		var rz := back_z + 0.62 + 0.25 + rd * 0.5
		put.call(cl, Vector3(0, 0.066, rz), Vector3(rw, 0.012, rd), Color(0.3, 0.06, 0.05), under)
		put.call(cl, Vector3(0, 0.068, rz), Vector3(rw - 0.24, 0.012, rd - 0.24), Color(0.72, 0.52, 0.24), under)
		put.call(cl, Vector3(0, 0.07, rz), Vector3(rw - 0.4, 0.012, rd - 0.4), Color(0.55, 0.12, 0.09), under)
		var med := Transform3D(at.basis * Basis(Vector3.UP, PI * 0.25), at.origin + at.basis * Vector3(0, 0.072, rz))
		batch.add_box(cl, med, Vector3(0.55, 0.012, 0.55), Color(0.14, 0.13, 0.2), under)
	# Ceiling: a mat of palm fronds, and trunks across the shorter span every 0.55 m.
	_ceiling(put, lit_wood, iw, id, h - ROOF_T - 0.01, Rect2())
	if floors > 1:
		var st := _inner_stair(w, d)
		var opening := Rect2(st["x0"], st["z1"], st["x1"] + 0.05 - st["x0"], st["z0"] - st["z1"])
		var pieces := _upper_pieces(w, d)
		# The upper floor: packed earth on top of the slab, the ground floor's ceiling under it.
		for i in 3:
			put.call(lit_inside(_earth()), pieces[i][0], pieces[i][1], Color.WHITE)
		_ceiling(put, lit_wood, iw, id, FLOOR_H - SLAB_T - 0.01, opening)
		# Rails: a top bar on posts.
		for i in [3, 4]:
			var c: Vector3 = pieces[i][0]
			var size: Vector3 = pieces[i][1]
			put.call(lit_wood, Vector3(c.x, FLOOR_H + RAIL_H - 0.04, c.z), Vector3(maxf(size.x, 0.08), 0.08, maxf(size.z, 0.08)), Color(0.55, 0.42, 0.3))
			var long := maxf(size.x, size.z)
			var posts := int(long / 0.5) + 1
			for k in posts:
				var o := -long * 0.5 + long * k / maxf(posts - 1, 1)
				var pc := c + (Vector3(o, 0, 0) if size.x > size.z else Vector3(0, 0, o))
				put.call(lit_wood, Vector3(pc.x, FLOOR_H + RAIL_H * 0.5, pc.z), Vector3(0.05, RAIL_H, 0.05), Color(0.55, 0.42, 0.3))
		# The stair: solid steps of the house's plaster, rising towards the back.
		var steps := int(round(FLOOR_H / RISE))
		var cx: float = (st["x0"] + st["x1"]) * 0.5
		for k in steps:
			var top := (k + 1) * RISE
			put.call(p, Vector3(cx, top * 0.5, st["z0"] - (k + 0.5) * RUN), Vector3(INNER_STAIR_W, top, RUN), WHITEWASH, MeshBatch.BOTTOM)
	# (The door itself is a moving part: TownMap makes it, see door_hinge.)


## Palm-trunk beams across the shorter span every 0.55 m under a frond mat, at `mat_y`, leaving
## `opening` (an x/z rectangle in house space; empty: none) clear.
static func _ceiling(put: Callable, lit_wood: Material, iw: float, id: float, mat_y: float, opening: Rect2) -> void:
	if opening.has_area():
		# The mat round the opening, as the slab is cut.
		var ox := opening.end.x
		put.call(lit_wood, Vector3((ox + iw * 0.5) * 0.5, mat_y, 0), Vector3(iw * 0.5 - ox, 0.02, id), Color(0.86, 0.72, 0.5), MeshBatch.TOP)
		put.call(lit_wood, Vector3((-iw * 0.5 + ox) * 0.5, mat_y, (-id * 0.5 + opening.position.y) * 0.5), Vector3(ox + iw * 0.5, 0.02, opening.position.y + id * 0.5), Color(0.86, 0.72, 0.5), MeshBatch.TOP)
		put.call(lit_wood, Vector3((-iw * 0.5 + ox) * 0.5, mat_y, (opening.end.y + id * 0.5) * 0.5), Vector3(ox + iw * 0.5, 0.02, id * 0.5 - opening.end.y), Color(0.86, 0.72, 0.5), MeshBatch.TOP)
	else:
		put.call(lit_wood, Vector3(0, mat_y, 0), Vector3(iw, 0.02, id), Color(0.86, 0.72, 0.5), MeshBatch.TOP)
	var across_x := iw <= id
	var span := iw if across_x else id
	var run := id if across_x else iw
	var n := int(run / 0.55)
	for k in n:
		var o := (k + 0.5) * run / n - run * 0.5
		var c := Vector3(0, mat_y - 0.09, o) if across_x else Vector3(o, mat_y - 0.09, 0)
		var size := Vector3(span, 0.16, 0.16) if across_x else Vector3(0.16, 0.16, span)
		if opening.has_area():
			# Beams that would cross the opening stop at its side.
			if across_x and o > opening.position.y and o < opening.end.y:
				c.x = (opening.end.x + iw * 0.5) * 0.5
				size.x = iw * 0.5 - opening.end.x
			elif not across_x and o > opening.position.x and o < opening.end.x:
				continue
		put.call(lit_wood, c, size, Color(0.62, 0.5, 0.38), MeshBatch.TOP)


## The majlis seating along the back wall: [centre, size] of its block (cushion and back rest),
## shared by collision and drawing.
static func _majlis(w: float, d: float) -> Array:
	var length := minf(w - WALL_T * 2.0 - 0.5, 4.2)
	return [Vector3(0, 0.33, -d * 0.5 + WALL_T + 0.31), Vector3(length, 0.54, 0.62)]


## Cloth for rugs and cushions (cloth.gdshader, colour from the vertex colour).
static func _cloth() -> Material:
	if not _lit.has("cloth"):
		var m := ShaderMaterial.new()
		m.shader = load("res://scenes/maps/cloth.gdshader")
		m.set_shader_parameter("bounce", InteriorLight.bounce(0.45))
		_lit["cloth"] = m
	return _lit["cloth"]


## Packed earth for floors: the stone texture, browned (it does not take vertex colour).
static func _earth() -> Material:
	if not _lit.has("earth") and stone is StandardMaterial3D:
		var m := (stone as StandardMaterial3D).duplicate() as StandardMaterial3D
		m.albedo_color = Color(0.66, 0.53, 0.4)
		_lit["earth"] = m
	return _lit.get("earth", stone)


## `mat` (a StandardMaterial3D) with the inside-of-a-house bounce light added (cached).
static func lit_inside(mat: Material) -> Material:
	if not mat is StandardMaterial3D:
		return mat
	if not _lit.has(mat):
		var m := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
		m.emission_enabled = true
		m.emission = m.albedo_color * InteriorLight.bounce(BOUNCE)
		m.emission_texture = m.albedo_texture
		# Colour times texture (the default adds the texture at full strength: a glow).
		m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		_lit[mat] = m
	return _lit[mat]


## `open`: an opening through the wall (no dark glass) with a wooden lattice in the middle of it.
## Turn about Y that brings a model's +Z onto wall face `face` (0: +Z, 1: +X, 2: -Z, 3: -X).
const FACE_YAW := [0.0, PI * 0.5, PI, -PI * 0.5]


## The point on wall face `face`, `offset` along it, at height `y` (house-local).
static func _face_point(face: int, offset: float, y: float, w: float, d: float) -> Vector3:
	var normal := [Vector3.BACK, Vector3.RIGHT, Vector3.FORWARD, Vector3.LEFT][face] as Vector3
	var side := [Vector3.RIGHT, Vector3.FORWARD, Vector3.LEFT, Vector3.BACK][face] as Vector3
	var depth := d * 0.5 if face % 2 == 0 else w * 0.5
	return normal * depth + side * offset + Vector3(0, y, 0)


static func _window(put: Callable, face: int, offset: float, y: float, size: Vector2, w: float, d: float, open := false) -> void:
	# face 0: +Z, 1: +X, 2: -Z, 3: -X
	var normal := [Vector3.BACK, Vector3.RIGHT, Vector3.FORWARD, Vector3.LEFT][face] as Vector3
	var side := [Vector3.RIGHT, Vector3.FORWARD, Vector3.LEFT, Vector3.BACK][face] as Vector3
	var depth := d * 0.5 if face % 2 == 0 else w * 0.5
	var c := normal * depth + side * offset + Vector3(0, y, 0)
	# The glass shows only its outer face; the frame's back is inside the wall.
	var outer: int = [MeshBatch.BACK, MeshBatch.RIGHT, MeshBatch.FRONT, MeshBatch.LEFT][face]
	var inner: int = [MeshBatch.FRONT, MeshBatch.LEFT, MeshBatch.BACK, MeshBatch.RIGHT][face]
	var thin := Vector3(absf(side.x) * size.x + absf(normal.x) * 0.03, size.y, absf(side.z) * size.x + absf(normal.z) * 0.03)
	if open:
		var mid := c - normal * WALL_T * 0.5
		var bar := Vector3(absf(side.x) * 0.035 + absf(normal.x) * 0.035, size.y, absf(side.z) * 0.035 + absf(normal.z) * 0.035)
		for k: float in [-1.0 / 6.0, 1.0 / 6.0]:
			put.call(lit_inside(wood), mid + side * size.x * k * 2.0, bar, Color(0.55, 0.42, 0.3))
		var cross := Vector3(absf(side.x) * size.x + absf(normal.x) * 0.035, 0.035, absf(side.z) * size.x + absf(normal.z) * 0.035)
		put.call(lit_inside(wood), mid, cross, Color(0.55, 0.42, 0.3))
	else:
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
