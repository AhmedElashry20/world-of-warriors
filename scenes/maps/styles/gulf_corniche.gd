## The corniches of the modern Gulf districts (Abu Dhabi's Corniche Street, Jeddah's Corniche Road),
## as they are seen from the plane and from the towers: between the road and the sea a lawn, a
## paved promenade lined with palms, lamps and benches, and the beach with its shade umbrellas,
## loungers and now and then a kiosk (no names on any). Built along every street the map calls the
## corniche, on the side the sea is on, as far as the water or the first building or other street.
## On clients only, and nothing in it is solid: it lies far outside the fighting area.
## One mesh per TILE square (gulf_street.gd's _add), drawn to FAR; the palms are the city's own.
extends RefCounted

const STREET := preload("res://scenes/maps/styles/gulf_street.gd")
## Pieces along the road (m).
const STEP := 4.0
## The sea looked for this far from the road's edge (m).
const LOOK := 240.0
const TILE := 200.0
const FAR := 1400.0
## The bands' widths: the lawn (at most, and its share of the room), the promenade.
const LAWN := 32.0
const LAWN_SHARE := 0.4
const WALK := 9.0
const PALM_EVERY := 12.0
const LAMP_EVERY := 24.0
const BENCH_EVERY := 30.0
const SHADE_EVERY := 22.0
const KIOSK_EVERY := 260.0

const GRASS := [Color(0.11, 0.18, 0.055), Color(0.13, 0.2, 0.065), Color(0.1, 0.16, 0.05)]
## Abu Dhabi's and Jeddah's promenades: pale pinkish pavers, a darker band every few metres.
## (Dimmer than they were, 0.66 and 0.52 of red, and the lawn's greens with them: in the noon sun on
## Low the promenade washed out to white and only its shadows showed its colour, salmon pink, and the
## lawn a bright flat green; the textures now give the light and dark: corniche.gdshader.)
const PAVE := [Color(0.46, 0.38, 0.3), Color(0.36, 0.28, 0.22)]
const CORNICHE_SHADER := preload("res://scenes/maps/corniche.gdshader")
const PAVERS := "res://assets/textures/PavingStones071/PavingStones071_diff_1k.jpg"
const GRAIN := "res://assets/textures/dirt/dirt_diff_1k.jpg"
const KERB := Color(0.86, 0.84, 0.8)
const POLE := Color(0.82, 0.82, 0.8)
const LANTERN := Color(0.96, 0.92, 0.78)
const WOOD := Color(0.52, 0.36, 0.22)
const SHADES := [Color(0.95, 0.95, 0.93), Color(0.16, 0.42, 0.72), Color(0.95, 0.76, 0.2), Color(0.86, 0.3, 0.22)]
const LOUNGER := Color(0.92, 0.92, 0.9)
const KIOSK := Color(0.92, 0.88, 0.8)
const AWNING := Color(0.2, 0.5, 0.62)


static func is_corniche(s: Dictionary) -> bool:
	return String(s.get("name", "")).contains("orniche") or String(s.get("name_ar", "")).contains("كورنيش")


## Builds the corniche; its counts {"corniche_m", "corniche_palms", ...} (props keys of their own).
static func dress(map: Node3D) -> Dictionary:
	var counts := {"corniche_m": 0, "corniche_palms": 0, "corniche_lamps": 0, "corniche_benches": 0, "corniche_shades": 0, "corniche_kiosks": 0}
	if map.server_only:
		return counts
	map._index_streets()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Flat faces: smoothed, the lawn's and the promenade's normals leaned into their dropped edges,
	# the lawn lit in big light and dark triangles and the promenade turned to the sun and washed out
	# white (the QA look review on Low, Dec 21).
	st.set_smooth_group(0xFFFFFFFF)
	var palms: Array[Transform3D] = []
	# (The water within LOOK of any corniche, cut up once: see STREET.wet_tiles.)
	var line := PackedVector2Array()
	for s: Dictionary in map.data["streets"]:
		if is_corniche(s):
			for q: Array in s["pts"]:
				line.append(Vector2(q[0], q[1]))
	if line.is_empty():
		return counts
	var reach := CityMap._ring_box(line)
	var water := STREET.wet_tiles(map, reach.grow(LOOK + 40.0))
	# (Every 150 m of promenade, [where, the road's way, the sea's]: for the showcase's views.)
	var walks: Array = []
	var si := -1
	for s: Dictionary in map.data["streets"]:
		si += 1
		if not is_corniche(s):
			continue
		var half := float(s["width"]) * 0.5 + 2.0
		var pts: Array = s["pts"]
		var walked := 0.0
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var d := a.distance_to(b)
			if d < STEP:
				walked += d
				continue
			var dir := (b - a) / d
			var sea := _sea_side(water, a.lerp(b, 0.5), dir, half)
			if sea == Vector2.ZERO:
				walked += d
				continue
			var t := 0.0
			while t + 0.5 < d:
				var len := minf(STEP, d - t)
				var at := a + dir * (t + len * 0.5)
				var m := walked + t
				var room := _room(map, water, at, sea, half, si)
				if room > 6.0:
					counts["corniche_m"] += len
					_piece(map, st, at, dir, sea, half, room, len, m, counts, palms)
					var lawn := minf(LAWN, room * LAWN_SHARE)
					if room > 30.0 and fposmod(m, 150.0) < STEP:
						walks.append([at + sea * (half + lawn + 3.0), dir, sea])
				t += STEP
			walked += d
	if counts["corniche_m"] == 0:
		return counts
	var spots: Dictionary = map.get_meta("walk_spots", {})
	spots["corniche"] = walks
	map.set_meta("walk_spots", spots)
	var mat := ShaderMaterial.new()
	mat.shader = CORNICHE_SHADER
	mat.set_shader_parameter("pavers", load(PAVERS))
	mat.set_shader_parameter("grain", load(GRAIN))
	st.generate_normals()
	STREET._add(map, [[st.commit_to_arrays(), null, Vector2.ZERO]], "Corniche", mat, FAR, TILE)
	if not palms.is_empty():
		map._draw_palms(palms)
	counts["corniche_m"] = roundi(counts["corniche_m"])
	return counts


## Which way the sea lies from the road at `p` (its edge `half` out): the side whose water is
## nearer, within LOOK; ZERO with none on either side.
static func _sea_side(water: Dictionary, p: Vector2, dir: Vector2, half: float) -> Vector2:
	var best := Vector2.ZERO
	var near := LOOK
	for side: float in [1.0, -1.0]:
		var n := dir.orthogonal() * side
		var r := half
		while r < near:
			if STREET.wet(water, p + n * r):
				near = r
				best = n
				break
			r += 3.0
	return best


## How far from the road's edge the open ground goes toward the sea: to the water, or to the first
## building or other street.
static func _room(map: Node3D, water: Dictionary, at: Vector2, sea: Vector2, half: float, si: int) -> float:
	var r := 1.0
	while r < LOOK:
		var q := at + sea * (half + r)
		if STREET.wet(water, q) or map._in_building(q) or _other_street(map, q, si):
			return r - 1.5
		r += 1.5
	return LOOK


## Whether `p` is on a street that is not street `si`, nor a path (the promenade's own paths are
## under it).
static func _other_street(map: Node3D, p: Vector2, si: int) -> bool:
	for k: int in map._street_grid.get(Vector2i(floori(p.x / CityMap.GRID), floori(p.y / CityMap.GRID)), []):
		var e: Array = map._street_segs[k]
		if int(e[3]) == si:
			continue
		var kind := String((map.data["streets"][int(e[3])] as Dictionary).get("kind", ""))
		if kind in ["footway", "path", "cycleway", "steps", "pedestrian", "service"]:
			continue
		var a: Vector2 = e[0]
		var b: Vector2 = e[1]
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) < float(e[2]) + 0.5:
			return true
	return false


## One STEP of the corniche: the lawn, the promenade (and its things), the beach's.
static func _piece(map: Node3D, st: SurfaceTool, at: Vector2, dir: Vector2, sea: Vector2, half: float, room: float, len: float, m: float, counts: Dictionary, palms: Array[Transform3D]) -> void:
	var e0 := half
	var lawn := minf(LAWN, room * LAWN_SHARE)
	var walk := minf(WALK, maxf(room - lawn - 2.0, 0.0))
	var e1 := e0 + lawn
	var e2 := e1 + walk
	var beach := room - lawn - walk
	var h := posmod(hash(Vector2i(roundi(at.x), roundi(at.y))), 1000)
	var along := len * 0.5 + 0.15
	_strip(st, at, dir, sea, e0, e1, along, 0.06, GRASS[h % GRASS.size()])
	if walk >= 3.0:
		_strip(st, at, dir, sea, e1, e2, along, 0.08, PAVE[1 if fposmod(m, 12.0) < STEP else 0])
		_strip(st, at, dir, sea, e2, e2 + 0.35, along, 0.2, KERB)
		var mid := at + sea * ((e1 + e2) * 0.5)
		if _every(m, PALM_EVERY):
			var p := at + sea * (e1 + 0.8)
			var turn := float(h) / 1000.0 * TAU
			var size := 0.9 + float(h % 7) * 0.04
			palms.append(Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * size), Vector3(p.x, 0.08, p.y)))
			counts["corniche_palms"] += 1
			# (And a row down the middle of a wide lawn, between them.)
			if lawn >= 20.0:
				var q := at + sea * (e0 + lawn * 0.45) + dir * (PALM_EVERY * 0.5)
				palms.append(Transform3D(Basis(Vector3.UP, turn + 1.3).scaled(Vector3.ONE * (size * 0.95)), Vector3(q.x, 0.06, q.y)))
				counts["corniche_palms"] += 1
		if _every(m + 6.0, LAMP_EVERY):
			_lamp(st, at + sea * (e2 - 0.6))
			counts["corniche_lamps"] += 1
		elif _every(m + 15.0, BENCH_EVERY):
			_bench(st, mid + sea * (walk * 0.25), dir, sea)
			counts["corniche_benches"] += 1
	if beach >= 10.0:
		# (Two rows of shades near the promenade, where people sit; the rest of the beach open.)
		if _every(m + 3.0, SHADE_EVERY * 0.5):
			var row := 1 if fposmod(m + 3.0, SHADE_EVERY) >= SHADE_EVERY * 0.5 else 0
			var sand := at + sea * (e2 + 7.0 + row * 6.0)
			_shade(st, sand, dir, sea, SHADES[(h + row) % SHADES.size()])
			counts["corniche_shades"] += 1
		elif _every(m + 130.0, KIOSK_EVERY) and beach >= 16.0:
			_kiosk(st, at + sea * (e2 + 5.0), dir, sea)
			counts["corniche_kiosks"] += 1


static func _every(m: float, every: float) -> bool:
	return fposmod(m, every) < STEP


## A band across the corniche from `r0` to `r1` out, `along` either way of `at`, its top at `y`
## (its seaward side dropped to the ground).
static func _strip(st: SurfaceTool, at: Vector2, dir: Vector2, sea: Vector2, r0: float, r1: float, along: float, y: float, col: Color) -> void:
	if r1 - r0 < 0.1:
		return
	var p := [at + sea * r0 - dir * along, at + sea * r0 + dir * along, at + sea * r1 + dir * along, at + sea * r1 - dir * along]
	var q: Array[Vector3] = []
	for v: Vector2 in p:
		q.append(Vector3(v.x, y, v.y))
	for k: int in [0, 1, 2, 0, 2, 3]:
		st.set_color(col)
		st.add_vertex(q[k])
	# Its seaward edge.
	var lo := [Vector3(p[3].x, 0.0, p[3].y), Vector3(p[2].x, 0.0, p[2].y)]
	for v: Vector3 in [q[3], q[2], lo[1], q[3], lo[1], lo[0]]:
		st.set_color(col * 0.85)
		st.add_vertex(v)


## A promenade lamp: a white pole 6 m tall, a pair of lanterns on a cross arm.
static func _lamp(st: SurfaceTool, p: Vector2) -> void:
	STREET._cyl(st, Vector3(p.x, 0.08, p.y), 0.08, 5.9, 6, POLE)
	STREET._box(st, Vector3(p.x, 5.9, p.y), Vector3(0.6, 0.04, 0.04), Vector2.RIGHT, POLE)
	for x: float in [-0.6, 0.6]:
		STREET._box(st, Vector3(p.x + x, 5.65, p.y), Vector3(0.14, 0.22, 0.14), Vector2.RIGHT, LANTERN)


## A bench facing the sea.
static func _bench(st: SurfaceTool, p: Vector2, dir: Vector2, sea: Vector2) -> void:
	STREET._box(st, Vector3(p.x, 0.48, p.y), Vector3(0.9, 0.04, 0.22), dir, WOOD)
	STREET._box(st, Vector3(p.x, 0.27, p.y), Vector3(0.8, 0.19, 0.16), dir, POLE * 0.6)
	var back := p - sea * 0.2
	STREET._box(st, Vector3(back.x, 0.78, back.y), Vector3(0.9, 0.22, 0.03), dir, WOOD)


## A beach shade: a pole, an eight-sided cone of cloth, two loungers under it.
static func _shade(st: SurfaceTool, p: Vector2, dir: Vector2, sea: Vector2, col: Color) -> void:
	STREET._cyl(st, Vector3(p.x, 0.0, p.y), 0.04, 2.5, 5, POLE)
	var top := Vector3(p.x, 2.75, p.y)
	for j in 8:
		var a0 := TAU * j / 8.0
		var a1 := TAU * (j + 1) / 8.0
		var r := 1.9
		var c0 := Vector3(p.x + cos(a0) * r, 2.2, p.y + sin(a0) * r)
		var c1 := Vector3(p.x + cos(a1) * r, 2.2, p.y + sin(a1) * r)
		for v: Vector3 in [top, c0, c1]:
			st.set_color(col if j % 2 == 0 else col * 0.92)
			st.add_vertex(v)
	for side: float in [-0.75, 0.75]:
		var l := p + dir * side + sea * 0.4
		STREET._box(st, Vector3(l.x, 0.28, l.y), Vector3(0.95, 0.05, 0.32), sea, LOUNGER)
		var head := l - sea * 0.75
		STREET._box(st, Vector3(head.x, 0.45, head.y), Vector3(0.22, 0.05, 0.31), sea, LOUNGER)


## A beach kiosk: a pale box with a shade awning on the sea side, no sign.
static func _kiosk(st: SurfaceTool, p: Vector2, dir: Vector2, sea: Vector2) -> void:
	STREET._box(st, Vector3(p.x, 1.4, p.y), Vector3(2.4, 1.4, 1.8), dir, KIOSK)
	STREET._box(st, Vector3(p.x, 2.86, p.y), Vector3(2.6, 0.08, 2.0), dir, KIOSK * 0.85)
	var a := p + sea * 2.6
	STREET._box(st, Vector3(a.x, 2.4, a.y), Vector3(2.4, 0.04, 0.9), dir, AWNING)
	for x: float in [-2.2, 2.2]:
		var leg := a + dir * x + sea * 0.8
		STREET._cyl(st, Vector3(leg.x, 0.0, leg.y), 0.04, 2.4, 5, POLE)

