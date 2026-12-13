## The modern Gulf districts' streets as they stand (Al-Olaya, Abu Dhabi's centre, Al-Hamra), where a
## player lands (the owner, Dec 13: "انت بس متوقفش تطوير"; the street-level pass): the real streets'
## name plates (white on blue, Arabic over English, tools/maps/gulf_street_signs.py), traffic lights
## where two wide streets cross, litter bins, electricity cabinets and fire hydrants along the
## pavements, bus shelters on the wide streets, and litter in the gutters and on the pavements.
## Only in the fighting area (and a little past it), on clients. One mesh and material per TILE
## square (the plates' atlas, tinted by vertex colours), so a draw call a square; none casts a shadow.
## Nothing here is solid: none stands in a doorway, a car, a palm's or a lamp's place or on a street.
extends RefCounted

const SIGN_DIR := "res://assets/textures/street_signs/%s"
## A plate's size (the atlas's cells are 256 x 80) and its bottom's height.
const PLATE := Vector2(0.96, 0.3)
const PLATE_Y := 2.55
## Along each named street: a plate every SIGN_EVERY metres (and at its ends in the area).
const SIGN_EVERY := 85.0
const BIN_EVERY := 38.0
const CABINET_EVERY := 105.0
const HYDRANT_EVERY := 90.0
const SHELTER_EVERY := 260.0
## Litter: about one bit every LITTER_EVERY metres along each side of a street.
const LITTER_EVERY := 2.6
## How far past the fighting area's edge.
const REACH := 30.0
## Drawn in squares this many metres a side, each to FAR (m) from its middle.
const TILE := 120.0
const WET_TILE := 100.0
## The play area's water while dress runs (wet_tiles).
static var _water := {}
const FAR := 160.0

const POLE := Color(0.42, 0.44, 0.46)
const SIGNAL := Color(0.12, 0.12, 0.13)
const CABINET := Color(0.76, 0.74, 0.68)
const BIN := {"abudhabi": Color(0.55, 0.57, 0.58), "riyadh_olaya": Color(0.16, 0.38, 0.26), "jeddah_hamra": Color(0.16, 0.38, 0.26)}
const LITTER := [Color(0.93, 0.93, 0.9), Color(0.9, 0.88, 0.82), Color(0.25, 0.42, 0.7), Color(0.7, 0.78, 0.82),
	Color(0.62, 0.46, 0.3), Color(0.75, 0.15, 0.12), Color(0.8, 0.8, 0.82), Color(0.3, 0.55, 0.35)]


## Builds and adds the street's things; their counts (for tests and the showcase).
static func dress(map: Node3D) -> Dictionary:
	var counts := {"plates": 0, "lights": 0, "bins": 0, "cabinets": 0, "hydrants": 0, "shelters": 0, "litter": 0}
	if map.server_only:
		return counts
	map._index_streets()
	var pc: Vector2 = map.play_centre()
	var area := Rect2(pc - map.play_half(), map.play_half() * 2.0).grow(REACH)
	_water = wet_tiles(map, area.grow(2.0))
	var stuff := SurfaceTool.new()
	stuff.begin(Mesh.PRIMITIVE_TRIANGLES)
	var plates := SurfaceTool.new()
	plates.begin(Mesh.PRIMITIVE_TRIANGLES)
	var city := String(map.city)
	var index := {}
	var atlas: Texture2D = null
	if ResourceLoader.exists(SIGN_DIR % (city + ".png")):
		atlas = load(SIGN_DIR % (city + ".png"))
		var f := FileAccess.open(SIGN_DIR % (city + ".json"), FileAccess.READ)
		if f:
			var j: Variant = JSON.parse_string(f.get_as_text())
			if j is Dictionary:
				index = j
	var taken: Array[Vector2] = []
	# (Where the plates and the lights stand, with their street's way: for the showcase's views.)
	var spots := {"plates": [], "lights": []}
	var si := -1
	for s: Dictionary in map.data["streets"]:
		si += 1
		var kind := String(s["kind"])
		if kind in ["footway", "path", "steps", "pedestrian"] or kind.begins_with("motorway"):
			continue
		var half := float(s["width"]) * 0.5
		var pts: Array = s["pts"]
		var key := "%s|%s" % [s.get("name", ""), s.get("name_ar", "")]
		var cell: int = int((index.get("cells", {}) as Dictionary).get(key, -1)) if not index.is_empty() else -1
		var walked := 0.0
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var d := a.distance_to(b)
			if d < 0.5:
				continue
			var dir := (b - a) / d
			if not area.has_point(a) and not area.has_point(b):
				walked += d
				continue
			var t := 0.0
			while t < d:
				var m := walked + t
				var at := a + dir * t
				var hh := posmod(hash(Vector2i(roundi(at.x * 10.0), roundi(at.y * 10.0))), 100000)
				var side := 1.0 if hh % 2 == 0 else -1.0
				var out := dir.orthogonal() * side
				if area.has_point(at):
					# Litter in the gutter, and now and then on the pavement.
					for k in 2:
						var lh := posmod(hh / (7 + k * 13), 1000)
						if lh % 4 != 0:
							continue
						var lo := dir.orthogonal() * (1.0 if k == 0 else -1.0)
						var on_walk := lh % 5 == 0
						var lp := at + dir * float(lh % 23) * 0.1 + lo * (half - 0.25 - float(lh % 7) * 0.05 + (1.2 if on_walk else 0.0))
						if _clear(map, lp, 0.2, si, on_walk):
							_litter(stuff, lp, 0.17 if on_walk else 0.015, lh)
							counts["litter"] += 1
					var walk := at + out * (half + 0.7)
					if cell >= 0 and _every(m, SIGN_EVERY, LITTER_EVERY) and _clear(map, walk, 0.6, si, true) and _spaced(taken, walk, 4.0):
						_sign(plates, stuff, walk, dir, cell, index)
						spots["plates"].append([walk, dir, at])
						taken.append(walk)
						counts["plates"] += 1
					elif _every(m + 11.0, BIN_EVERY, LITTER_EVERY) and _clear(map, walk, 0.5, si, true) and _spaced(taken, walk, 3.0):
						_bin(stuff, walk, BIN.get(city, BIN["riyadh_olaya"]))
						taken.append(walk)
						counts["bins"] += 1
					elif _every(m + 29.0, HYDRANT_EVERY, LITTER_EVERY) and _clear(map, at + out * (half + 0.45), 0.4, si, true) and _spaced(taken, walk, 3.0):
						_hydrant(stuff, at + out * (half + 0.45))
						taken.append(walk)
						counts["hydrants"] += 1
					elif _every(m + 53.0, CABINET_EVERY, LITTER_EVERY):
						var cab := at + out * (half + 1.25)
						if _clear(map, cab, 0.9, si, true) and _spaced(taken, cab, 3.0):
							_box(stuff, Vector3(cab.x, 0.14 + 0.65, cab.y), Vector3(0.5, 0.65, 0.22), dir, CABINET)
							_box(stuff, Vector3(cab.x, 0.14 + 1.32, cab.y), Vector3(0.54, 0.03, 0.26), dir, CABINET * 0.85)
							taken.append(cab)
							counts["cabinets"] += 1
					elif half >= 6.5 and _every(m + 97.0, SHELTER_EVERY, LITTER_EVERY):
						var sh := at + out * (half + 1.3)
						if _clear(map, sh, 1.7, si, true) and _clear(map, sh + out * 0.9, 1.7, si, true) and _spaced(taken, sh, 6.0):
							_shelter(stuff, sh, dir, out)
							taken.append(sh)
							counts["shelters"] += 1
				t += LITTER_EVERY
			walked += d
	counts["lights"] = _signals(map, stuff, area, taken, spots["lights"])
	map.set_meta("street_spots", spots)
	# One material for the lot: the plates' atlas, tinted by the vertex colours; the plain things
	# sample its white cell (tools/maps/gulf_street_signs.py), the plates are tinted white.
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.6
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var white_uv := Vector2.ZERO
	if atlas and index.has("white"):
		mat.albedo_texture = atlas
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		var cols := int(index.get("cols", 4))
		var rows := int(index.get("rows", 1))
		var w := int(index["white"])
		white_uv = Vector2((w % cols + 0.5) / cols, (w / cols + 0.5) / rows)
	stuff.generate_normals()
	var parts: Array = [[stuff.commit_to_arrays(), null, white_uv]]
	if mat.albedo_texture and counts["plates"] > 0:
		plates.generate_normals()
		parts.append([plates.commit_to_arrays(), Color.WHITE, null])
	_add(map, parts, "StreetThings", mat)
	return counts


## Adds `parts` ([arrays, the colour for vertices with none, the UV for those with none]) as one
## mesh per TILE square, each drawn to FAR from its middle: a range is measured from the middle of
## what a mesh holds, and one mesh for the whole area went out of sight at its edges.
static func _add(map: Node3D, parts: Array, name: String, mat: Material, far := FAR, tile := TILE) -> void:
	var tiles := {}
	for part: Array in parts:
		var arrays: Array = part[0]
		var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var cs := PackedColorArray(arrays[Mesh.ARRAY_COLOR]) if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		var us := PackedVector2Array(arrays[Mesh.ARRAY_TEX_UV]) if arrays[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		var ix := PackedInt32Array(arrays[Mesh.ARRAY_INDEX]) if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var count := ix.size() if not ix.is_empty() else vs.size()
		for i in range(0, count - 2, 3):
			var j := [ix[i], ix[i + 1], ix[i + 2]] if not ix.is_empty() else [i, i + 1, i + 2]
			var mid := (vs[j[0]] + vs[j[1]] + vs[j[2]]) / 3.0
			var key := Vector2i(floori(mid.x / tile), floori(mid.z / tile))
			if not tiles.has(key):
				tiles[key] = [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedVector2Array()]
			# (Packed arrays are copied out of an Array: filled here and put back.)
			var t: Array = tiles[key]
			var tv: PackedVector3Array = t[0]
			var tn: PackedVector3Array = t[1]
			var tc: PackedColorArray = t[2]
			var tu: PackedVector2Array = t[3]
			# (Let go of the Array's copies first, or each append copies the whole array.)
			t.fill(null)
			for k: int in j:
				tv.append(vs[k])
				tn.append(ns[k])
				tc.append(cs[k] if not cs.is_empty() else (part[1] as Color))
				tu.append(us[k] if not us.is_empty() else (part[2] as Vector2))
			tiles[key] = [tv, tn, tc, tu]
	for key: Vector2i in tiles:
		var t: Array = tiles[key]
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = t[0]
		a[Mesh.ARRAY_NORMAL] = t[1]
		a[Mesh.ARRAY_COLOR] = t[2]
		a[Mesh.ARRAY_TEX_UV] = t[3]
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		mesh.surface_set_material(0, mat)
		var mi := MeshInstance3D.new()
		mi.name = "%s_%d_%d" % [name, key.x, key.y]
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = far
		mi.visibility_range_end_margin = 10.0
		map.add_child(mi)


## The map's deep water within `area`, cut into `tile` metre squares: {square: [[box, piece], ...]}.
## A sea outline can run to thousands of points; tested at every probe, it is most of a step's time.
static func wet_tiles(map: Node3D, area: Rect2, tile := WET_TILE) -> Dictionary:
	var tiles := {}
	for e: Array in map._deep_water:
		var box: Rect2 = e[0]
		if not box.intersects(area):
			continue
		var cut := box.intersection(area)
		for x in range(floori(cut.position.x / tile), ceili(cut.end.x / tile)):
			for y in range(floori(cut.position.y / tile), ceili(cut.end.y / tile)):
				var o := Vector2(x, y) * tile
				var square := PackedVector2Array([o, o + Vector2(tile, 0), o + Vector2(tile, tile), o + Vector2(0, tile)])
				# (Outlines without holes: their pieces in a square have none either.)
				for piece: PackedVector2Array in Geometry2D.intersect_polygons(e[1], square):
					var key := Vector2i(x, y)
					if not tiles.has(key):
						tiles[key] = []
					(tiles[key] as Array).append([CityMap._ring_box(piece), piece])
	return tiles


## Whether `p` is in the water of `wet_tiles` (built with the same `tile`).
static func wet(tiles: Dictionary, p: Vector2, tile := WET_TILE) -> bool:
	for e: Array in tiles.get(Vector2i(floori(p.x / tile), floori(p.y / tile)), []):
		if (e[0] as Rect2).has_point(p) and Geometry2D.is_point_in_polygon(p, e[1]):
			return true
	return false


## True once every `every` metres along a street walked in `step` metre steps.
static func _every(m: float, every: float, step: float) -> bool:
	return fposmod(m, every) < step


static func _spaced(taken: Array[Vector2], p: Vector2, r: float) -> bool:
	for q in taken:
		if q.distance_squared_to(p) < r * r:
			return false
	return true


## Whether `p` is open ground off the way: no building, doorway, car, palm or lamp within `r`;
## off every street (`walk`) or off every other street (litter in this one's gutter).
static func _clear(map: Node3D, p: Vector2, r: float, street: int, walk: bool) -> bool:
	if map._in_building(p) or map._in_building(p + Vector2(r, 0)) or map._in_building(p - Vector2(r, 0)) \
			or map._in_building(p + Vector2(0, r)) or map._in_building(p - Vector2(0, r)):
		return false
	if map._by_a_door(p) or map._in_a_car(p, r) or map._by_a_prop(p, r + 0.6):
		return false
	if wet(_water, p):
		return false
	if walk:
		return not map._on_street(p)
	for k: int in map._street_grid.get(Vector2i(floori(p.x / CityMap.GRID), floori(p.y / CityMap.GRID)), []):
		var e: Array = map._street_segs[k]
		if int(e[3]) == street:
			continue
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, e[0], e[1])) < float(e[2]) + 0.2:
			return false
	return true


## A street's name plate on its post, facing along the street both ways.
static func _sign(plates: SurfaceTool, stuff: SurfaceTool, at: Vector2, dir: Vector2, cell: int, index: Dictionary) -> void:
	_cyl(stuff, Vector3(at.x, 0.0, at.y), 0.045, PLATE_Y + PLATE.y + 0.12, 6, POLE)
	var cols := int(index.get("cols", 4))
	var rows := int(index.get("rows", 1))
	var u0 := float(cell % cols) / cols
	var v0 := float(cell / cols) / rows
	var u1 := u0 + 1.0 / cols
	var v1 := v0 + 1.0 / rows
	var across := dir.orthogonal()
	for face: float in [1.0, -1.0]:
		# Read from up the street: its left end on the viewer's left (a quad per face, a little off
		# the post on the side it faces).
		# (`across` is the left hand of one walking along `dir`: the face toward -dir has its left
		# end there.) In front of the post (0.045 thick), so the post does not cut the name.
		var o := at + dir * (-0.06 * face)
		var l := o + across * (PLATE.x * 0.5) * face
		var r := o - across * (PLATE.x * 0.5) * face
		var y0 := PLATE_Y
		var y1 := PLATE_Y + PLATE.y
		var q := [Vector3(l.x, y1, l.y), Vector3(r.x, y1, r.y), Vector3(r.x, y0, r.y), Vector3(l.x, y0, l.y)]
		var uv := [Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1)]
		for k: int in [0, 1, 2, 0, 2, 3]:
			plates.set_uv(uv[k])
			plates.add_vertex(q[k])
	# The plate's frame and back strip.
	_box(stuff, Vector3(at.x, PLATE_Y + PLATE.y * 0.5, at.y), Vector3(PLATE.x * 0.5 + 0.02, PLATE.y * 0.5 + 0.02, 0.05), across, POLE * 0.8)


## A municipal litter bin.
static func _bin(st: SurfaceTool, at: Vector2, col: Color) -> void:
	_cyl(st, Vector3(at.x, 0.14, at.y), 0.28, 0.82, 10, col)
	_cyl(st, Vector3(at.x, 0.96, at.y), 0.3, 0.06, 10, col * 0.8)


## A fire hydrant: red, its cap yellow.
static func _hydrant(st: SurfaceTool, at: Vector2) -> void:
	_cyl(st, Vector3(at.x, 0.14, at.y), 0.12, 0.62, 8, Color(0.72, 0.1, 0.08))
	_cyl(st, Vector3(at.x, 0.76, at.y), 0.14, 0.1, 8, Color(0.86, 0.7, 0.1))
	_box(st, Vector3(at.x, 0.52, at.y), Vector3(0.22, 0.05, 0.05), Vector2.RIGHT, Color(0.72, 0.1, 0.08))


## A bus shelter, with no maker's name on it: four posts, a roof, a back of glass and a bench.
static func _shelter(st: SurfaceTool, at: Vector2, dir: Vector2, out: Vector2) -> void:
	var y := 0.14
	for sx: float in [-1.6, 1.6]:
		for sz: float in [-0.25, 0.85]:
			var p := at + dir * sx + out * sz
			_box(st, Vector3(p.x, y + 1.25, p.y), Vector3(0.04, 1.25, 0.04), dir, POLE)
	var c := at + out * 0.3
	_box(st, Vector3(c.x, y + 2.55, c.y), Vector3(1.85, 0.06, 0.8), dir, Color(0.86, 0.86, 0.84))
	var back := at + out * 0.85
	_box(st, Vector3(back.x, y + 1.25, back.y), Vector3(1.6, 1.05, 0.02), dir, Color(0.55, 0.66, 0.7))
	var bench := at + out * 0.55
	_box(st, Vector3(bench.x, y + 0.45, bench.y), Vector3(1.3, 0.03, 0.22), dir, Color(0.6, 0.62, 0.64))
	for sx: float in [-1.1, 1.1]:
		var p := bench + dir * sx
		_box(st, Vector3(p.x, y + 0.22, p.y), Vector3(0.03, 0.22, 0.18), dir, POLE)


## A bit of litter: a sheet of paper, a bag, a bottle or a can, flat on the ground at `y`.
static func _litter(st: SurfaceTool, at: Vector2, y: float, h: int) -> void:
	var col: Color = LITTER[h % LITTER.size()]
	var yaw := float(h % 360) * PI / 180.0
	var f := Vector2.from_angle(yaw)
	var kind := (h / 8) % 4
	if kind == 2:
		# A bottle lying on its side.
		var a := at - f * 0.11
		var b := at + f * 0.11
		_box(st, Vector3(at.x, y + 0.035, at.y), Vector3(0.035, 0.035, 0.11), f.orthogonal(), Color(0.72, 0.82, 0.86))
		_box(st, Vector3(b.x + f.x * 0.04, y + 0.03, b.y + f.y * 0.04), Vector3(0.015, 0.015, 0.03), f.orthogonal(), Color(0.2, 0.4, 0.75))
		return
	if kind == 3:
		_box(st, Vector3(at.x, y + 0.03, at.y), Vector3(0.03, 0.03, 0.06), f.orthogonal(), col)
		return
	var s := 0.1 + float(h % 11) * 0.02
	var g := f.orthogonal()
	var p := [at - f * s - g * s * 0.7, at + f * s - g * s * 0.8, at + f * s * 0.9 + g * s * 0.75, at - f * s * 0.8 + g * s * 0.7]
	for k: int in [0, 1, 2, 0, 2, 3]:
		st.set_color(col)
		var q: Vector2 = p[k]
		# (A bag or a sheet crumpled: its middle a little up.)
		st.add_vertex(Vector3(q.x, y + (0.02 if kind == 1 and k == 2 else 0.0), q.y))


## Traffic lights where two streets of 10 m or wider cross in the area: two poles at opposite
## corners, each with its lamps toward the traffic coming at it.
static func _signals(map: Node3D, st: SurfaceTool, area: Rect2, taken: Array[Vector2], spots: Array) -> int:
	var segs: Array = map._street_segs
	var wide: Array = []
	for e: Array in segs:
		if float(e[2]) >= 5.0 and (area.has_point(e[0]) or area.has_point(e[1])):
			wide.append(e)
	var done: Array[Vector2] = []
	var n := 0
	for i in wide.size():
		for j in range(i + 1, wide.size()):
			var e1: Array = wide[i]
			var e2: Array = wide[j]
			if int(e1[3]) == int(e2[3]):
				continue
			var x: Variant = Geometry2D.segment_intersects_segment(e1[0], e1[1], e2[0], e2[1])
			# (Most junctions are a shared point, or one street ending on the other: OpenStreetMap's.)
			if x == null:
				for q: Vector2 in [e1[0], e1[1]]:
					if q.distance_to(Geometry2D.get_closest_point_to_segment(q, e2[0], e2[1])) < 1.0:
						x = q
				for q: Vector2 in [e2[0], e2[1]]:
					if x == null and q.distance_to(Geometry2D.get_closest_point_to_segment(q, e1[0], e1[1])) < 1.0:
						x = q
			if x == null or not area.has_point(x):
				continue
			var u := ((e1[1] as Vector2) - (e1[0] as Vector2)).normalized()
			var v := ((e2[1] as Vector2) - (e2[0] as Vector2)).normalized()
			if absf(u.dot(v)) > 0.85:
				continue
			var near := false
			for q in done:
				if q.distance_to(x) < 25.0:
					near = true
			if near:
				continue
			done.append(x)
			# (Off both streets' surfaces at a slant crossing too: each half width over the sine.)
			var sine := maxf(absf(u.cross(v)), 0.5)
			var poles := 0
			for sv: Vector2 in [Vector2(1, 1), Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1)]:
				if poles == 2:
					break
				var s := sv.x
				var corner: Vector2 = x + u * sv.x * ((float(e2[2]) + 2.2) / sine) + v * sv.y * ((float(e1[2]) + 1.8) / sine)
				if not _clear(map, corner, 0.5, -1, true) or not _spaced(taken, corner, 2.0):
					continue
				poles += 1
				taken.append(corner)
				spots.append([corner, u * sv.x, x])
				# The pole, an arm out over the road along `v` (across street 2's way), the lamps
				# facing the traffic on street 1 coming toward the corner.
				_cyl(st, Vector3(corner.x, 0.0, corner.y), 0.09, 5.4, 8, POLE)
				var arm_to: Vector2 = corner - v * sv.y * minf(float(e1[2]) * 0.8, 5.0)
				var mid := (corner + arm_to) * 0.5
				_box(st, Vector3(mid.x, 5.3, mid.y), Vector3(0.05, 0.05, corner.distance_to(arm_to) * 0.5), v.orthogonal(), POLE)
				var face := u * s
				for head: Array in [[arm_to, 4.6], [corner, 2.6]]:
					var hp: Vector2 = head[0] + face * 0.16
					_box(st, Vector3(hp.x, float(head[1]) + 0.45, hp.y), Vector3(0.17, 0.48, 0.12), face.orthogonal(), SIGNAL)
					for k in 3:
						var lc := [Color(0.55, 0.06, 0.04), Color(0.5, 0.35, 0.04), Color(0.2, 0.9, 0.45)][k] as Color
						var lp: Vector2 = hp + face * 0.13
						_box(st, Vector3(lp.x, float(head[1]) + 0.78 - k * 0.32, lp.y), Vector3(0.1, 0.1, 0.012), face.orthogonal(), lc)
				n += 1
	return n


## A box round `c` (half sizes `h`: x along `dir`, y up, z across), in colour `col`.
static func _box(st: SurfaceTool, c: Vector3, h: Vector3, dir: Vector2, col: Color) -> void:
	var x := Vector3(dir.x, 0.0, dir.y) * h.x
	var z := Vector3(-dir.y, 0.0, dir.x) * h.z
	var y := Vector3.UP * h.y
	var p := [c - x - y - z, c + x - y - z, c + x - y + z, c - x - y + z, c - x + y - z, c + x + y - z, c + x + y + z, c - x + y + z]
	for f: Array in [[0, 1, 2, 3], [4, 7, 6, 5], [0, 4, 5, 1], [1, 5, 6, 2], [2, 6, 7, 3], [3, 7, 4, 0]]:
		for k: int in [0, 1, 2, 0, 2, 3]:
			st.set_color(col)
			st.add_vertex(p[f[k]])


## An upright cylinder from `at` up `h`, capped.
static func _cyl(st: SurfaceTool, at: Vector3, r: float, h: float, segs: int, col: Color) -> void:
	for j in segs:
		var a0 := TAU * j / segs
		var a1 := TAU * (j + 1) / segs
		var p0 := at + Vector3(cos(a0) * r, 0.0, sin(a0) * r)
		var p1 := at + Vector3(cos(a1) * r, 0.0, sin(a1) * r)
		var up := Vector3.UP * h
		for q: Vector3 in [p0, p1, p1 + up, p0, p1 + up, p0 + up, at + up, p0 + up, p1 + up]:
			st.set_color(col)
			st.add_vertex(q)
