extends RefCounted
## Riyadh's main streets at eye level (the owner, Dec 13: "keep developing"; the lead's round: the
## streets of Al-Batha and the Dirah where a player comes down). Called from riyadh_city.gd's dress,
## client only, after the city's own streets, sidewalks, lamps, palms and parked cars:
##  - pavements with a kerb along the main streets past where the city lays its own (it lays them
##    only in and just round the fighting area), so Al-Batha and the avenues round it have them too;
##  - the city's green bins and grey electricity cabinets on the pavements of the main streets, a
##    little litter round them and along the walls (all of it outside the fighting area: none has
##    collision, and in the fighting area only what lies flat may stand where people walk);
##  - wear: oil stains in the parking lanes and blown sand along the edges of the streets and lanes
##    (flat, so in the fighting area too).
## Everything is merged into a few meshes per FLAT_CHUNK square (one draw each), none with shadows.

const RC := preload("res://scenes/maps/styles/riyadh_city.gd")

## A main street: this wide (m) or more, asphalt, not a motorway, trunk road or slip road.
const MAIN_W := 12.0
## How far past the fighting area the outer pavements, bins and cabinets reach (m).
const OUTER_REACH := 300.0
## The city's own pavements reach this far past the fighting area (CityMap._sidewalks).
const CITY_WALKS := 40.0
const WALK_W := [2.5, 1.5]
## The narrowest strip worth a kerb (m): less, and the street is left as it is.
const MIN_WALK := 0.6
## A service road that runs alongside a main street this close (m) has the pavement past it.
const SERVICE_REACH := 12.0
## The blue name plates: how far past the fighting area, how far they are seen (the plates and
## their names), how far apart one street's plates stand at least, how far into the street from the
## corner, at what height, and their blue.
const SIGNS_REACH := 300.0
const SIGNS_SEEN := 70.0
const SIGNS_GAP := 60.0
const SIGN_IN := 4.0
## (Above the houses' air conditioners, which CityMap hangs 2.3 m up.)
const SIGN_Y := 3.5
const SIGN_BLUE := Color(0.06, 0.24, 0.55)
const SIGN_FONT := 48
const SIGN_PIXEL := 0.0042
const PIECE := 3.0
const KERB_H := 0.14
const KERB := Color(0.72, 0.71, 0.68)
const WALK_EDGE := Color(0.6, 0.57, 0.52)
## One bin (or now and then a cabinet) every BIN_GAP metres of pavement, clear of lamps and palms.
const BIN_GAP := 34.0
const BIN_CLEAR := 2.5
const BIN_GREEN := Color(0.15, 0.34, 0.2)
const BIN_LID := Color(0.1, 0.24, 0.14)
const CABINET := Color(0.66, 0.67, 0.66)
const LITTER := [Color(0.92, 0.92, 0.9), Color(0.85, 0.86, 0.88), Color(0.22, 0.42, 0.7), Color(0.75, 0.2, 0.16), Color(0.9, 0.82, 0.55)]
const STUFF_FAR := 180.0
const WEAR_FAR := 140.0
const CHUNK := 400.0
const REACH := 283.0
## The wear's own squares (m), and how far past a square's middle its farthest corner lies.
const WEAR_CHUNK := 100.0
const WEAR_REACH := 71.0
const OIL := Color(0.1, 0.09, 0.08)
## (The sand's own colour as the ground is lit, not as it looks: at 0.86 the drifts shone white along
## the lanes at sunset and by moonlight, Dec 25.)
const SAND := Color(0.42, 0.3, 0.19)
## The asphalt's own wear on the main streets (phase 3, the owner's AAA brief: "ground detail"): the
## dark band down the middle of each lane where cars drip, patches where the road was dug up and
## filled (fresh, darker; or old, gone grey), and the iron covers of the drains and cables.
const LANE_BAND := Color(0.05, 0.05, 0.05)
## The height all the wear lies at: over CityMap's asphalt (0.03) and old lanes' paving (0.025),
## under its lane lines (0.038) and crossings (0.04). (Until Dec 14 it lay at 0.02 to 0.022, under the
## asphalt and the paving.)
const WEAR_Y := 0.036
const PATCH_NEW := Color(0.11, 0.11, 0.12)
const PATCH_OLD := Color(0.56, 0.54, 0.5)
const COVER_IRON := Color(0.2, 0.19, 0.18)
const COVER_RIM := Color(0.45, 0.44, 0.42)


static func dress(map: Node3D, play: Rect2) -> Dictionary:
	var walk_mat: Material = MapKit.ground(map.paving_set(), 1.2 * float(CityMap.PAVING_SCALE[map.paving_set()]), "1k", Color(0.93, 0.9, 0.84), 0.3, 0.2, Color(0.32, 0.29, 0.26), 1.0)
	var walks := {}
	var solid := {}
	var wear := {}
	var counts := {"riyadh_outer_walks": 0, "riyadh_bins": 0, "riyadh_cabinets": 0, "riyadh_litter": 0, "riyadh_oil_stains": 0, "riyadh_sand_drifts": 0, "riyadh_lane_bands": 0, "riyadh_road_patches": 0, "riyadh_road_covers": 0}
	var inner := play.grow(CITY_WALKS)
	var outer := play.grow(OUTER_REACH)
	var segs: Array = map._street_segs
	# Where bins can stand: [spot, along, out] on the pavements outside the fighting area.
	var spots: Array = []
	for wp: Array in map.sidewalk_pieces:
		var a: Vector2 = wp[0]
		var b: Vector2 = wp[1]
		var out: Vector2 = wp[2]
		if float(wp[4]) >= 1.5 and float(wp[3]) * 2.0 >= MAIN_W:
			spots.append([(a + b) * 0.5 + out * (float(wp[3]) + float(wp[4]) - 0.55), (b - a).normalized(), out])
	var k := -1
	for e: Array in segs:
		k += 1
		var a: Vector2 = e[0]
		var b: Vector2 = e[1]
		var half: float = e[2]
		var s: Dictionary = map.data["streets"][e[3]]
		var d := a.distance_to(b)
		var dir := (b - a) / d
		var mid_seg := (a + b) * 0.5
		if not outer.has_point(mid_seg):
			continue
		var main := _main(map, s, half)
		# Wear on every street near enough to be seen at eye level: oil in the parking lanes of the
		# main ones, sand blown along the edges of all of them.
		if play.grow(WEAR_FAR).has_point(mid_seg):
			var w: SurfaceTool = _tool(wear, mid_seg)
			counts["riyadh_oil_stains"] += _oil(map, w, a, dir, d, half, k) if main else 0
			counts["riyadh_sand_drifts"] += _sand(map, w, a, dir, d, half, k)
			if main:
				var worn := _asphalt_wear(map, w, a, dir, d, half, k)
				counts["riyadh_lane_bands"] += worn.x
				counts["riyadh_road_patches"] += worn.y
				counts["riyadh_road_covers"] += worn.z
		if not main or inner.has_point(mid_seg):
			continue
		var top: SurfaceTool = _tool(walks, mid_seg, walk_mat)
		var kerb: SurfaceTool = _tool(solid, mid_seg)
		for side: float in [-1.0, 1.0]:
			var out := dir.orthogonal() * side
			var t := 0.0
			while t < d - 0.5:
				var t1 := minf(t + PIECE, d)
				var mid := a + dir * ((t + t1) * 0.5)
				# As wide as the ground allows up to the widest pavement, measured at both ends and the
				# middle. Al-Batha is two carriageways with a service road either side: the pavement
				# runs past the service road, and between a carriageway and its service road it is a
				# raised strip.
				var start := 0.0
				var w := WALK_W[0] as float
				for end_t: float in [t + 0.2, (t + t1) * 0.5, t1 - 0.2]:
					var band := _band(map, a + dir * end_t, out, half, k)
					start = maxf(start, band.x)
					w = minf(w, band.y)
				w = floorf(w * 4.0) / 4.0 - 0.1 if w < WALK_W[0] else w
				if w >= MIN_WALK:
					_walk(top, kerb, a + dir * t, a + dir * t1, out, half + start, w)
					counts["riyadh_outer_walks"] += 1
					if w >= 2.0:
						spots.append([mid + out * (half + start + w - 0.55), dir, out])
				t = t1
	# The bins, cabinets and litter, outside the fighting area and clear of lamps, palms and doors.
	var taken: Array[Vector2] = []
	# (Our own bin, OwnWares, in one multimesh a square; the plain boxes where it is not there.)
	var own_bin: Mesh = OwnWares.street_mesh("cairene_bin")
	var bins: Array[Transform3D] = []
	for sp: Array in spots:
		var at: Vector2 = sp[0]
		var dir: Vector2 = sp[1]
		var out: Vector2 = sp[2]
		if play.grow(2.0).has_point(at) or not outer.has_point(at):
			continue
		var cell := Vector2i(floori(at.x / BIN_GAP), floori(at.y / BIN_GAP))
		var h := posmod(hash(cell), 1000)
		if h % 3 == 2 or not _clear(at, taken, BIN_GAP * 0.6) or not _clear(at, map.lamp_spots, BIN_CLEAR) or not _clear(at, map.palm_spots, BIN_CLEAR):
			continue
		if map._by_a_door(at) or map._in_building(at + out * 0.5) or map._in_building(at - out * 0.5):
			continue
		taken.append(at)
		var st: SurfaceTool = _tool(solid, at)
		var yaw := -dir.angle()
		var base := Vector3(at.x, KERB_H, at.y)
		if h % 7 == 0:
			RC._box(st, base, Vector3(0.45, 1.3, 0.2), yaw, CABINET, true)
			RC._box(st, base + Vector3(0, 1.3, 0), Vector3(0.48, 0.04, 0.23), yaw, CABINET * Color(0.85, 0.85, 0.85), true)
			counts["riyadh_cabinets"] += 1
		elif own_bin != null:
			bins.append(Transform3D(Basis(Vector3.UP, atan2(out.x, out.y)), base))
			counts["riyadh_bins"] += 1
		else:
			# A 1100-litre wheelie bin: its body on four small wheels, its lid a shade darker.
			RC._box(st, base + Vector3(0, 0.12, 0), Vector3(0.62, 0.95, 0.5), yaw, BIN_GREEN, true)
			RC._box(st, base + Vector3(0, 1.07, 0), Vector3(0.66, 0.06, 0.55), yaw, BIN_LID, true)
			for c: Vector2 in [Vector2(-0.5, -0.38), Vector2(0.5, -0.38), Vector2(-0.5, 0.38), Vector2(0.5, 0.38)]:
				var wv := Vector2(c.x, c.y).rotated(-yaw)
				RC._box(st, base + Vector3(wv.x, 0.0, wv.y), Vector3(0.06, 0.12, 0.06), yaw, Color(0.12, 0.12, 0.12), true)
			counts["riyadh_bins"] += 1
		# Litter round it and a little along the pavement.
		for i in 3 + h % 4:
			var p := at + dir * (float(posmod(h * (i + 3), 50)) / 10.0 - 2.5) + out * (float(posmod(h / (i + 1), 13)) / 10.0 - 0.9)
			if map._in_building(p):
				continue
			var col: Color = LITTER[(h + i) % LITTER.size()]
			RC._box(st, Vector3(p.x, KERB_H + 0.01, p.y), Vector3(0.08 + float(i % 3) * 0.05, 0.01, 0.06 + float(i % 2) * 0.05), float(posmod(h * 7 + i * 41, 314)) / 100.0, col, false)
			counts["riyadh_litter"] += 1
	if not bins.is_empty():
		map._instances(own_bin, bins, STUFF_FAR, false, 0.0, [] as Array[Color], 100.0)
	_commit(map, walks, null, STUFF_FAR + REACH)
	_commit(map, solid, _vertex_material(false), STUFF_FAR + REACH)
	# (The wear in its own smaller squares, each piece where it lies: in CHUNK squares, kept to
	# WEAR_FAR + REACH from a square's middle, the stains and drifts were drawn some 420 m out, see-
	# through, 34k triangles in Batha's street on the low tier for marks no one makes out that far.)
	_commit(map, _rechunk(wear, WEAR_CHUNK), _vertex_material(true), WEAR_FAR + WEAR_REACH, WEAR_CHUNK)
	return counts


## The pavement beside a street's edge at `p` on the side `out`: where it starts (m past the edge,
## past a service road that runs alongside) and how wide the open ground is there (up to the
## widest pavement), before a building or another street.
static func _band(map: Node3D, p: Vector2, out: Vector2, half: float, k: int) -> Vector2:
	var start := 0.0
	var d := 0.25
	while d <= SERVICE_REACH + WALK_W[0]:
		var q := p + out * (half + d)
		if map._in_building(q):
			break
		var on := _street_at(map, q, k)
		if on >= 0:
			if d - start >= MIN_WALK or d > SERVICE_REACH or String(map.data["streets"][on]["kind"]) != "service":
				break
			start = d + 0.25
		elif d - start >= WALK_W[0]:
			return Vector2(start, WALK_W[0])
		d += 0.25
	return Vector2(start, maxf(d - 0.25 - start, 0.0))


## The street (its index in the data) at `p`, or -1; not counting segment `skip`.
static func _street_at(map: Node3D, p: Vector2, skip: int) -> int:
	for j: int in map._street_grid.get(Vector2i(floori(p.x / CityMap.GRID), floori(p.y / CityMap.GRID)), []):
		if j == skip:
			continue
		var e: Array = map._street_segs[j]
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, e[0], e[1])) < float(e[2]):
			return int(e[3])
	return -1


## Riyadh's blue street-name plates: at each end of a named street where it meets another, one
## on the corner building's wall (3 m up, out of reach and flat against it), in Arabic over
## English as the city writes them, within SIGNS_REACH of the fighting area. The plates are merged
## per square with the rest; each name is a Label3D seen only from SIGNS_SEEN metres.
static func signs(map: Node3D, play: Rect2) -> Dictionary:
	var font: Font = load("res://assets/fonts/IBMPlexSansArabic-Bold.ttf")
	var plates := {}
	var area := play.grow(SIGNS_REACH)
	var streets: Array = map.data["streets"]
	# Where streets meet: a point two or more streets share.
	var uses := {}
	for i in streets.size():
		for q: Array in streets[i]["pts"]:
			var key := Vector2i(roundi(float(q[0]) * 2.0), roundi(float(q[1]) * 2.0))
			if not uses.has(key):
				uses[key] = {}
			(uses[key] as Dictionary)[i] = true
	var placed: Array = []
	var spots := PackedVector2Array()
	var n := 0
	for i in streets.size():
		var s: Dictionary = streets[i]
		var ar := String(s.get("name_ar", ""))
		if ar == "" or String(s["kind"]) in ["motorway", "trunk", "motorway_link", "trunk_link", "steps", "footway", "path"]:
			continue
		var en := String(s.get("name", ""))
		var pts: Array = s["pts"]
		var half := float(s["width"]) * 0.5
		for j in pts.size():
			var at := Vector2(pts[j][0], pts[j][1])
			var key := Vector2i(roundi(at.x * 2.0), roundi(at.y * 2.0))
			if (uses.get(key, {}) as Dictionary).size() < 2 or not area.has_point(at):
				continue
			# Into this street from the corner.
			var k := j + 1 if j + 1 < pts.size() else j - 1
			var into := (Vector2(pts[k][0], pts[k][1]) - at).normalized()
			if into == Vector2.ZERO:
				continue
			var near := false
			for e: Array in placed:
				near = near or (int(e[0]) == i and (e[1] as Vector2).distance_to(at) < SIGNS_GAP)
			if near:
				continue
			for side: float in [1.0, -1.0]:
				var out := into.orthogonal() * side
				var wall := _wall(map, at + into * SIGN_IN, out, half)
				if wall == Vector2.INF:
					continue
				placed.append([i, at])
				spots.append(wall)
				var text := _sign_ar(ar) + ("\n" + _sign_en(en) if en != "" else "")
				# As wide as its longer line, with a margin.
				var wide := 0.0
				for line: String in text.split("\n"):
					wide = maxf(wide, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, SIGN_FONT).x * SIGN_PIXEL)
				var hw := maxf(0.45, wide * 0.7 + 0.15)
				var face := wall - out * 0.04
				var st: SurfaceTool = _tool(plates, face)
				var yaw := -into.angle()
				RC._box(st, Vector3(face.x, SIGN_Y - 0.03, face.y), Vector3(hw + 0.04, 0.56, 0.035), yaw, Color(0.95, 0.95, 0.95), true)
				RC._box(st, Vector3(face.x - out.x * 0.04, SIGN_Y, face.y - out.y * 0.04), Vector3(hw, 0.5, 0.01), yaw, SIGN_BLUE, true)
				var label := Label3D.new()
				label.text = text
				label.font = font
				label.font_size = SIGN_FONT
				label.line_spacing = -14.0
				label.pixel_size = SIGN_PIXEL
				label.modulate = Color(0.97, 0.97, 0.97)
				label.outline_size = 0
				label.shaded = true
				label.double_sided = false
				label.visibility_range_end = SIGNS_SEEN
				var front := face - out * 0.065
				label.transform = Transform3D(Basis(Vector3.UP, atan2(-out.x, -out.y)), Vector3(front.x, SIGN_Y + 0.25, front.y))
				map.add_child(label)
				n += 1
				break
	_commit(map, plates, _vertex_material(false), SIGNS_SEEN + REACH)
	# (So the window units keep off them: riyadh_city.gd's dress puts those up after.)
	var grid := {}
	for q in spots:
		var key := Vector2i(floori(q.x / 4.0), floori(q.y / 4.0))
		if not grid.has(key):
			grid[key] = PackedVector2Array()
		(grid[key] as PackedVector2Array).append(q)
	map.set_meta("riyadh_sign_spots", grid)
	return {"riyadh_street_signs": n}


## How the plates write a street: "شارع" before a bare name (as CityMap.place_name does).
static func _sign_ar(ar: String) -> String:
	for w: String in ["شارع", "طريق", "سوق", "حارة", "ممر", "ساحة", "ميدان"]:
		if ar.begins_with(w):
			return ar
	return "شارع " + ar


static func _sign_en(en: String) -> String:
	for w: String in [" St", " Street", " Rd", " Road", " Square", " Sq", " Ave"]:
		if en.ends_with(w) or en.contains(w + " "):
			return en
	return en + " St"


## The wall of the building at a street's side: from `p` on the street's middle, out along `out`
## past its edge, the first point inside a building (within 9 m of the edge), or INF.
static func _wall(map: Node3D, p: Vector2, out: Vector2, half: float) -> Vector2:
	var d := half
	while d <= half + 9.0:
		var q := p + out * d
		if map._in_building(q):
			# Back to the wall itself, to a few centimetres.
			var lo := d - 0.25
			var hi := d
			for _r in 5:
				var m := (lo + hi) * 0.5
				if map._in_building(p + out * m):
					hi = m
				else:
					lo = m
			return p + out * hi
		d += 0.25
	return Vector2.INF


## Whether the street a segment belongs to is a main one (see MAIN_W).
static func _main(map: Node3D, s: Dictionary, half: float) -> bool:
	var kind := String(s["kind"])
	return half * 2.0 >= MAIN_W and map._asphalt(s) and not kind.begins_with("motorway") and not kind.begins_with("trunk") and not kind.ends_with("_link")


## Whether a wall's middle `mid`, facing `out`, looks onto a main street across open ground (a shop
## row's ground floor in Riyadh: Al-Batha's, Imam Turki's, the avenues').
static func faces_main(map: Node3D, mid: Vector2, out: Vector2) -> bool:
	for dd: float in [2.0, 5.0, 8.0, 11.0, 14.0, 17.0, 20.0]:
		var p := mid + out * dd
		if map._in_building(p):
			return false
		var on := _street_at(map, p, -1)
		if on < 0:
			continue
		if String(map.data["streets"][on]["kind"]) != "service":
			return _main_at(map, p)
	return false


## Whether the street under `p` is a main one, by its segment's own width.
static func _main_at(map: Node3D, p: Vector2) -> bool:
	for j: int in map._street_grid.get(Vector2i(floori(p.x / CityMap.GRID), floori(p.y / CityMap.GRID)), []):
		var e: Array = map._street_segs[j]
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, e[0], e[1])) < float(e[2]):
			return _main(map, map.data["streets"][e[3]], float(e[2]))
	return false


## A piece of pavement from `a` to `b` on the side `out`: its paving at kerb height, the kerb's face
## to the road and the pavement's outer edge (seen, not walked on: nobody goes out here).
static func _walk(top: SurfaceTool, kerb: SurfaceTool, a: Vector2, b: Vector2, out: Vector2, half: float, w: float) -> void:
	var i0 := a + out * half
	var i1 := b + out * half
	var o0 := a + out * (half + w)
	var o1 := b + out * (half + w)
	var v := func(p: Vector2, y: float) -> Vector3: return Vector3(p.x, y, p.y)
	for tri: Array in [[i0, i1, o1], [i0, o1, o0]]:
		var p0: Vector3 = v.call(tri[0], KERB_H)
		var p1: Vector3 = v.call(tri[1], KERB_H)
		var p2: Vector3 = v.call(tri[2], KERB_H)
		if (p1 - p0).cross(p2 - p0).dot(Vector3.UP) > 0.0:
			var t := p1
			p1 = p2
			p2 = t
		for p: Vector3 in [p0, p1, p2]:
			top.set_normal(Vector3.UP)
			top.add_vertex(p)
	var n_in := Vector3(-out.x, 0.0, -out.y)
	RC._tri(kerb, v.call(i0, 0.0), v.call(i1, 0.0), v.call(i1, KERB_H), n_in, KERB)
	RC._tri(kerb, v.call(i0, 0.0), v.call(i1, KERB_H), v.call(i0, KERB_H), n_in, KERB)
	var n_out := Vector3(out.x, 0.0, out.y)
	RC._tri(kerb, v.call(o0, 0.0), v.call(o1, 0.0), v.call(o1, KERB_H), n_out, WALK_EDGE)
	RC._tri(kerb, v.call(o0, 0.0), v.call(o1, KERB_H), v.call(o0, KERB_H), n_out, WALK_EDGE)


## Oil stains in the parking lanes of a main street (where the parked cars stand, a metre or two in
## from each kerb): soft dark blobs now and then. Returns how many.
static func _oil(map: Node3D, w: SurfaceTool, a: Vector2, dir: Vector2, d: float, half: float, k: int) -> int:
	var n := 0
	var t := 4.0
	var i := 0
	while t < d - 2.0:
		var h := posmod(hash(Vector2i(k, i)), 10000)
		var side := 1.0 if h % 2 == 0 else -1.0
		var at := a + dir * t + dir.orthogonal() * side * (half - 1.4 - float(h % 9) / 10.0)
		if not map._on_street(at, -1) or map._in_building(at):
			t += 6.0
			i += 1
			continue
		_blob(w, at, 0.5 + float(h / 10 % 9) / 10.0, 0.6 + float(h / 100 % 4) / 10.0, float(h % 314) / 100.0, Color(OIL, 0.3 + float(h / 7 % 3) / 10.0), WEAR_Y + 0.001)
		n += 1
		t += 7.0 + float(h % 15)
		i += 1
	return n


## Sand blown along a street's edges: soft strips a little over the edge, a few metres long, with
## gaps (the old lanes of the Dirah, the residential streets, the avenues' kerbs alike).
static func _sand(map: Node3D, w: SurfaceTool, a: Vector2, dir: Vector2, d: float, half: float, k: int) -> int:
	var n := 0
	for side: float in [-1.0, 1.0]:
		var out := dir.orthogonal() * side
		var t := 0.0
		var i := 0
		while t < d - 1.0:
			var h := posmod(hash(Vector2i(k * 2 + int(side > 0.0), i)), 10000)
			var length := minf(2.0 + float(h % 50) / 10.0, d - t)
			if h % 5 < 3 and length > 1.2:
				var c := a + dir * (t + length * 0.5) + out * (half - 0.15)
				if not map._on_street(c + out * 0.9, k) and not map._in_building(c - out * 0.6):
					_strip(w, a + dir * t + out * (half - 0.15), dir, length, out, 0.45 + float(h / 50 % 6) / 10.0, Color(SAND, 0.4 + float(h / 300 % 3) / 10.0))
					n += 1
			t += length + 0.5 + float(h / 7 % 40) / 10.0
			i += 1
	return n


## The asphalt of a main street worn as a real one is: a faint dark band down each lane's middle in
## long runs, now and then a patch across a lane where it was dug up (most of them fresh and dark,
## some gone grey), and an iron cover in a lane every few dozen metres. Flat, so in the fighting area
## too. Returns how many of each (bands, patches, covers).
static func _asphalt_wear(map: Node3D, w: SurfaceTool, a: Vector2, dir: Vector2, d: float, half: float, k: int) -> Vector3i:
	var made := Vector3i.ZERO
	var across := dir.orthogonal()
	# The lanes' middles, as CityMap._lane_lines divides the street (its dashes at half the half-width
	# on the widest, the centre line between the carriageways).
	var lanes: Array = [half * 0.25, half * 0.75, -half * 0.25, -half * 0.75] if half * 2.0 >= CityMap.LANES_WIDE else [half * 0.5, -half * 0.5]
	var lane_w := half * (0.5 if half * 2.0 >= CityMap.LANES_WIDE else 1.0)
	var i := 0
	for off: float in lanes:
		var t := 1.0
		while t < d - 3.0:
			var h := posmod(hash(Vector3i(k, i, 17)), 10000)
			var length := minf(10.0 + float(h % 160) / 10.0, d - t - 1.0)
			var c := a + dir * (t + length * 0.5) + across * off
			if length > 3.0 and h % 4 != 0 and map._on_street(c, -1) and not map._in_building(c):
				_strip(w, a + dir * t + across * off, dir, length, across, minf(1.3, lane_w * 0.4), Color(LANE_BAND, 0.1 + float(h / 160 % 3) / 25.0))
				made.x += 1
			t += length + 2.0 + float(h / 7 % 60) / 10.0
			i += 1
	# Patches: one lane wide or a trench right across, every 30 to 70 m.
	var t := 8.0 + float(posmod(hash(Vector2i(k, 91)), 200)) / 10.0
	while t < d - 4.0:
		var h := posmod(hash(Vector3i(k, i, 29)), 10000)
		var old := h % 3 == 0
		var col := Color(PATCH_OLD, 0.22) if old else Color(PATCH_NEW, 0.42 + float(h / 3 % 3) / 20.0)
		if h % 5 == 0:
			# A trench across the street, under a metre wide.
			var c := a + dir * t
			if map._on_street(c, -1):
				_patch(w, c, dir, 0.6 + float(h / 5 % 4) / 10.0, half * 2.0 - 0.8, col, WEAR_Y)
				made.y += 1
		else:
			var off: float = lanes[h / 5 % lanes.size()]
			var c := a + dir * t + across * off
			var length := 1.5 + float(h / 20 % 35) / 10.0
			if map._on_street(c, -1) and not map._in_building(c):
				_patch(w, c, dir, length, minf(lane_w * 0.8, 1.2 + float(h / 700 % 8) / 5.0), col, WEAR_Y)
				made.y += 1
		t += 30.0 + float(h % 400) / 10.0
		i += 1
	# Iron covers in the lanes, every 25 to 55 m, a few square (cables), most round (drains).
	t = 6.0 + float(posmod(hash(Vector2i(k, 53)), 150)) / 10.0
	while t < d - 2.0:
		var h := posmod(hash(Vector3i(k, i, 41)), 10000)
		var off: float = lanes[h % lanes.size()] + (float(h / 4 % 9) / 10.0 - 0.4)
		var c := a + dir * t + across * off
		if map._on_street(c, -1) and not map._in_building(c):
			_cover(w, c, dir, h % 4 == 0)
			made.z += 1
		t += 25.0 + float(h / 40 % 300) / 10.0
		i += 1
	return made


## A patch of asphalt at `c`, `length` along `dir` and `width` across, its edge softened over a hand's
## width (a cut road's edge, not a painted one).
static func _patch(st: SurfaceTool, c: Vector2, dir: Vector2, length: float, width: float, col: Color, y: float) -> void:
	var across := dir.orthogonal()
	var clear := Color(col, 0.0)
	var e := 0.12
	var hl := length * 0.5
	var hw := width * 0.5
	var inner := [c + dir * (hl - e) + across * (hw - e), c - dir * (hl - e) + across * (hw - e), c - dir * (hl - e) - across * (hw - e), c + dir * (hl - e) - across * (hw - e)]
	var outer := [c + dir * hl + across * hw, c - dir * hl + across * hw, c - dir * hl - across * hw, c + dir * hl - across * hw]
	_flat(st, [[inner[0], col], [inner[1], col], [inner[2], col]], y)
	_flat(st, [[inner[0], col], [inner[2], col], [inner[3], col]], y)
	for j in 4:
		var n := (j + 1) % 4
		_flat(st, [[inner[j], col], [outer[j], clear], [outer[n], clear]], y)
		_flat(st, [[inner[j], col], [outer[n], clear], [inner[n], col]], y)


## An iron cover at `c`: a dark disc (or square) in a lighter rim, a hair above the asphalt.
static func _cover(st: SurfaceTool, c: Vector2, dir: Vector2, square: bool) -> void:
	if square:
		_patch(st, c, dir, 0.78, 0.78, Color(COVER_RIM, 0.9), WEAR_Y + 0.001)
		_patch(st, c, dir, 0.62, 0.62, Color(COVER_IRON, 0.95), WEAR_Y + 0.001)
		return
	var sides := 12
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var u0 := Vector2(cos(a0), sin(a0))
		var u1 := Vector2(cos(a1), sin(a1))
		var rim := Color(COVER_RIM, 0.9)
		var iron := Color(COVER_IRON, 0.95)
		_flat(st, [[c + u0 * 0.34, rim], [c + u0 * 0.42, rim], [c + u1 * 0.42, rim]], WEAR_Y + 0.001)
		_flat(st, [[c + u0 * 0.34, rim], [c + u1 * 0.42, rim], [c + u1 * 0.34, rim]], WEAR_Y + 0.001)
		_flat(st, [[c, iron], [c + u0 * 0.34, iron], [c + u1 * 0.34, iron]], WEAR_Y + 0.001)


## A soft blob: a solid middle fading to nothing at an irregular rim (ten points), lying at `y`.
static func _blob(st: SurfaceTool, at: Vector2, rx: float, rz: float, turn: float, col: Color, y: float) -> void:
	var rim: Array[Vector2] = []
	for i in 10:
		var ang := TAU * i / 10.0
		var r := 1.0 + 0.25 * sin(ang * 3.0 + turn * 5.0)
		rim.append(at + Vector2(cos(ang) * rx * r, sin(ang) * rz * r).rotated(turn))
	var clear := Color(col, 0.0)
	for i in 10:
		var p0 := at
		var p1 := rim[i]
		var p2 := rim[(i + 1) % 10]
		var mid0 := at.lerp(p1, 0.55)
		var mid1 := at.lerp(p2, 0.55)
		_flat(st, [[p0, col], [mid0, col], [mid1, col]], y)
		_flat(st, [[mid0, col], [p1, clear], [p2, clear]], y)
		_flat(st, [[mid0, col], [p2, clear], [mid1, col]], y)


## A soft strip from `a` along `dir`, `length` long and `width` across (centred on a, out to both
## sides): solid along its middle, fading at its sides and ends.
static func _strip(st: SurfaceTool, a: Vector2, dir: Vector2, length: float, out: Vector2, width: float, col: Color, y: float = WEAR_Y) -> void:
	var clear := Color(col, 0.0)
	var e := minf(0.8, length * 0.3)
	var hw := width * 0.5
	var rows := [[0.0, clear], [e, col], [length - e, col], [length, clear]]
	for r in 3:
		var t0: float = rows[r][0]
		var t1: float = rows[r + 1][0]
		var c0: Color = rows[r][1]
		var c1: Color = rows[r + 1][1]
		var pts := [[-hw, false], [0.0, true], [hw, false]]
		for j in 2:
			var s0: float = pts[j][0]
			var s1: float = pts[j + 1][0]
			var q00 := a + dir * t0 + out * s0
			var q01 := a + dir * t0 + out * s1
			var q10 := a + dir * t1 + out * s0
			var q11 := a + dir * t1 + out * s1
			var k00: Color = c0 if pts[j][1] else clear
			var k01: Color = c0 if pts[j + 1][1] else clear
			var k10: Color = c1 if pts[j][1] else clear
			var k11: Color = c1 if pts[j + 1][1] else clear
			_flat(st, [[q00, k00], [q10, k10], [q11, k11]], y)
			_flat(st, [[q00, k00], [q11, k11], [q01, k01]], y)


## One flat triangle of coloured points at height `y`, wound to face up.
static func _flat(st: SurfaceTool, tri: Array, y: float) -> void:
	var p0: Vector2 = tri[0][0]
	var p1: Vector2 = tri[1][0]
	var p2: Vector2 = tri[2][0]
	var order := [0, 1, 2]
	# (Godot's front faces are clockwise as seen: from above, (p1 - p0) x (p2 - p0) pointing down, as
	# RC._tri winds them. Until Dec 14 this test was the wrong way round and every flat piece here
	# faced down: the oil stains and the blown sand were drawn, but from below only, so never seen.)
	if (p2 - p0).cross(p1 - p0) > 0.0:
		order = [0, 2, 1]
	for o: int in order:
		var q: Vector2 = tri[o][0]
		st.set_color(tri[o][1])
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(q.x, y, q.y))


static func _clear(at: Vector2, others: Variant, d: float) -> bool:
	for o: Vector2 in others:
		if o.distance_to(at) < d:
			return false
	return true


static func _tool(tools: Dictionary, at: Vector2, mat: Material = null) -> SurfaceTool:
	var key := Vector2i(floori(at.x / CHUNK), floori(at.y / CHUNK))
	if not tools.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		if mat:
			st.set_material(mat)
		tools[key] = st
	return tools[key]


static func _vertex_material(see_through: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.9
	if see_through:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.render_priority = -4
		m.roughness = 1.0
	return m


## The triangles of `tools` (keyed by any square) dealt out again into squares of `size` metres,
## each by its middle (colours and normals kept): what a piece is drawn with goes where it lies.
static func _rechunk(tools: Dictionary, size: float) -> Dictionary:
	var out := {}
	for key: Variant in tools:
		var arrays := (tools[key] as SurfaceTool).commit_to_arrays()
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		if verts.is_empty():
			continue
		var normals: Variant = arrays[Mesh.ARRAY_NORMAL]
		var colors: Variant = arrays[Mesh.ARRAY_COLOR]
		var idx: Variant = arrays[Mesh.ARRAY_INDEX]
		var order: PackedInt32Array = idx if idx is PackedInt32Array and not (idx as PackedInt32Array).is_empty() else PackedInt32Array(range(verts.size()))
		for t in range(0, order.size() - 2, 3):
			var mid := (verts[order[t]] + verts[order[t + 1]] + verts[order[t + 2]]) / 3.0
			var sq := Vector2i(floori(mid.x / size), floori(mid.z / size))
			if not out.has(sq):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				out[sq] = st
			var st: SurfaceTool = out[sq]
			for j in 3:
				var v := order[t + j]
				if colors is PackedColorArray:
					st.set_color((colors as PackedColorArray)[v])
				if normals is PackedVector3Array:
					st.set_normal((normals as PackedVector3Array)[v])
				st.add_vertex(verts[v])
	return out


static func _commit(map: Node3D, tools: Dictionary, mat: Material, far: float, size := CHUNK) -> void:
	for key: Vector2i in tools:
		var mesh := (tools[key] as SurfaceTool).commit()
		if mesh.get_surface_count() == 0 or mesh.surface_get_array_len(0) == 0:
			continue
		# (Set at the square's middle, the mesh moved back by as much: a mesh's visible range is
		# measured to where it stands, and these would all stand at the map's middle.)
		var centre := Vector3((float(key.x) + 0.5) * size, 0.0, (float(key.y) + 0.5) * size)
		var arrays := mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in verts.size():
			verts[i] -= centre
		arrays[Mesh.ARRAY_VERTEX] = verts
		var moved := ArrayMesh.new()
		moved.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		moved.surface_set_material(0, mesh.surface_get_material(0))
		var mi := MeshInstance3D.new()
		mi.mesh = moved
		mi.position = centre
		if mat:
			mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = far
		map.add_child(mi)
