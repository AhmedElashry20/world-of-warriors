extends RefCounted
## Baghdad's walls (the "baghdadi" style, Al-Rusafa and Al-Karkh round Al-Mutanabbi Street).
##
## Old Baghdad is bare yellow brick: the small fired-clay bricks, buff to ochre with a few burnt
## redder, laid in thick lime mortar, on the houses, the souqs, Al-Qishla and Al-Mustansiriya alike.
## Since the 1950s much of it has been built again in a neater buff brick, or in concrete
## plastered cream. Each building's wall is chosen when the map is imported ("look", by
## tools/maps/import_city.py's vary_baghdad): "old" (the old yellow brick), "brick" (the newer buff
## brick), "plaster" (cream plaster). Three materials, so up to three meshes a chunk.
##
## (Before 2026-12-12 Baghdad's wall was the sandstone blocks tinted buff, after the red-brick scan
## came out teal and orange like camouflage, 2026-12-04; the Poly Haven brick sets below are buff
## and ochre of their own and need little tint.)


## The style's materials, as CityMap._style_materials returns them: the old brick is also the
## "stone" of the mosques, the shrines and the public buildings (all brick in Baghdad), one
## material less to draw.
static func materials() -> Dictionary:
	var old := old_brick()
	return {"wall": old, "stone": old, "ground": "cobblestone_square"}


## The old yellow brick (Poly Haven's Brown Brick 02, CC0: rough hand-made bricks, buff, ochre and
## a few burnt ones, in a wide sandy mortar), one tile a metre square, its colour kept and a little
## lighter, the dust of the city on it.
static func old_brick() -> Material:
	return _courses(MapKit.building("brown_brick_02", 1.0, "1k", Color(0.97, 0.95, 0.8), "", 0.0, 0.0, Color(0.88, 0.88, 0.88), 0.78, 0.88))


## Its flat roofs, grey cement and tar sealing over the brick, under the dust.
const ROOF := Vector3(0.62, 0.62, 0.64)
## How far from a player's eyes Baghdad's windows, doors and shutters (the facades' meshes) are
## drawn, by the tier's view distance `d` (CityMap._facade_reach): its 10,931 houses' windows were
## 629k triangles within 260 m of Mutanabbi Street, drawn to the low tier's whole 260 m, where down
## the narrow lanes a window past 140 m is a pixel behind the houses (Dec 13). The walls go on to d.
const FACADE_REACH_MIN := 140.0
const FACADE_REACH_PART := 0.55
static func facade_reach(d: float) -> float:
	if d <= 0.0:
		return FACADE_REACH_MIN * 2.0
	return minf(d, maxf(FACADE_REACH_MIN, d * FACADE_REACH_PART))

## How far Baghdad's own buildings are drawn in full on a tier whose view distance is `d`, their far
## proxies (CityMap._proxies) beyond: the low tier's 260 m comes down to DETAIL_LOW, the others keep
## theirs (0: in full as far as the camera sees). Measured Dec 14 on the low tier over 26 views:
## 153 -> 144 draw calls on average (one view moves +-15 between identical runs), 1% fewer
## primitives, and the same picture: down Baghdad's lanes a house past 150 m is behind the near ones,
## and its proxy has the same walls and windows' rhythm.
const DETAIL_LOW := 150.0
static func detail_reach(d: float) -> float:
	if d <= 0.0 or d > 300.0:
		return d
	return minf(d, DETAIL_LOW)


## A brick wall keeps its courses level: no second look (the shader blends in, here and there, a
## copy of the texture turned a third of the way round, which on bricks laid them on a slant).
static func _courses(mat: Material) -> Material:
	if mat is ShaderMaterial:
		(mat as ShaderMaterial).set_shader_parameter("second_look", 0.0)
		(mat as ShaderMaterial).set_shader_parameter("roof_tint", ROOF)
	return mat


## A building's own wall, by its "look" (see above); any other look keeps `mat`.
static func look(name: String, mat: Material) -> Material:
	match name:
		"old":
			return old_brick()
		# The newer machine-made buff brick (Poly Haven's Brick Wall 12, CC0), its orange taken down
		# to the pale buff of Baghdad's yellow brick.
		"brick":
			return _courses(MapKit.building("brick_wall_12", 1.9, "1k", Color(1.08, 1.04, 0.92), "", 0.0, 0.0, Color(0.88, 0.88, 0.88), 0.6, 0.7))
		# Cream plaster over the concrete of the 1960s-80s blocks.
		"plaster":
			var m := MapKit.building("grey_plaster_03", 2.0, "1k", Color(0.98, 0.91, 0.78))
			if m is ShaderMaterial:
				(m as ShaderMaterial).set_shader_parameter("roof_tint", ROOF)
			return m
	return mat


# --- Landmarks ------------------------------------------------------------------

## Baghdad's landmarks drawn as themselves (the owner, Dec 12: landing in a city should feel like
## being there), not as the boxes of flats with air conditioners the import made of them:
## Al-Qishla (the Ottoman barracks by the river: two floors of pointed arches round its walls and
## its clock tower) and Al-Mustansiriya (the Abbasid college, 1233: one tall row of pointed-arch
## niches in its brick walls and a high gate front on its street). CityMap._buildings asks here first
## for each building of the style; true means it is drawn here (its faces into the map's collision,
## its meshes kept for dress) and not as a box. As DamasceneStyle.landmark: its kind becomes
## "landmark" (no flats' fronts, roof tanks or signs on it), not opened, no far proxy.
const QISHLA := "مبنى القشلة"
const MUSTANSIRIYA := "المدرسة المستنصرية"
## Its walls' height: two floors of 4.4 m and the parapet (the import gave both four floors).
const LANDMARK_H := 9.6
## An arch bay's width along a wall, and the arch's opening in it.
const BAY := 3.6
const ARCH_W := 2.5
## How far the landmarks' arch surrounds stand out of their walls (_arch's frame).
const ARCH_FRAME := 0.3
## The arches' dark (the shade inside an arcade or a niche), against the wall's tint.
const NICHE_DARK := 0.34
const CLOCK_WHITE := Color(0.93, 0.92, 0.86)
const CLOCK_HANDS := Color(0.08, 0.08, 0.09)


static func landmark(map: CityMap, b: Dictionary, poly: PackedVector2Array, faces: PackedVector3Array) -> bool:
	var name := String(b.get("name_ar", ""))
	if not name in [QISHLA, MUSTANSIRIYA]:
		return false
	var st: SurfaceTool = null
	var plain: SurfaceTool = null
	if not map.server_only:
		st = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		plain = SurfaceTool.new()
		plain.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := LANDMARK_H
	map._extrude(st, faces, poly, 0.0, h - 0.9, true)
	var dark := _lc(map, NICHE_DARK)
	var rim := _lc(map, 1.0)
	var c: Vector2 = map._centroid(poly)
	var n := poly.size()
	for i in n:
		var a := poly[i]
		var e := poly[(i + 1) % n]
		var length := a.distance_to(e)
		if length < BAY:
			continue
		var dir := (e - a) / length
		var out := Vector2(dir.y, -dir.x)
		if Geometry2D.is_point_in_polygon((a + e) * 0.5 + out * 0.3, poly):
			out = -out
		var bays := floori(length / BAY)
		var pad := (length - bays * BAY) * 0.5
		for k in bays:
			var s := pad + (k + 0.5) * BAY
			if name == QISHLA:
				# Two floors of arches, the arcade's shade in each.
				_arch(st, a, dir, out, s, ARCH_W, 0.0, 2.3, dark, ARCH_FRAME, rim)
				_arch(st, a, dir, out, s, ARCH_W, 4.4, 2.2, dark, ARCH_FRAME, rim)
			else:
				# One tall niche to a bay, a small window high in it.
				_arch(st, a, dir, out, s, ARCH_W, 0.6, 4.6, dark, ARCH_FRAME, rim)
		# The string course between the floors and the cornice under the parapet.
		_band(map, st, faces, a, e, out, 4.25, 0.3, 0.14)
		_band(map, st, faces, a, e, out, h - 1.25, 0.35, 0.2)
	if name == QISHLA:
		# The clock tower (1868), in its courtyard: here the middle of the roof, seen over it.
		_clock_tower(map, st, plain, faces, c)
	else:
		_gate(map, st, faces, poly, c, dark)
	if st:
		var list: Array = map.get_meta("landmark_meshes", [])
		list.append([name, st, plain])
		map.set_meta("landmark_meshes", list)
	b["kind"] = "landmark"
	b["levels"] = 2
	b["height"] = h
	var done: Array = map.get_meta("landmarks", [])
	done.append(name)
	map.set_meta("landmarks", done)
	return true


## The landmarks' meshes added (after CityMap._buildings): their brick in the old brick, the
## clock faces in plain paint.
static func dress(map: CityMap) -> void:
	map.set_meta("bridges", bridges(map))
	if map.server_only or MapKit.bare:
		map.remove_meta("landmark_meshes")
		return
	# (No visibility range: a mesh's range is from its middle, and these run the length of their
	# streets, so a range hid the books and cables at Mutanabbi's end.)
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.roughness = 0.7
	for e: Array in map.get_meta("landmark_meshes", []):
		var mi := MeshInstance3D.new()
		mi.name = "Landmark_%d" % map.get_child_count()
		mi.mesh = (e[1] as SurfaceTool).commit()
		mi.material_override = old_brick()
		map.add_child(mi)
		var pst := e[2] as SurfaceTool
		var pm := pst.commit()
		if pm.get_surface_count() > 0:
			var pi := MeshInstance3D.new()
			pi.name = mi.name + "_paint"
			pi.mesh = pm
			pi.material_override = paint
			pi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			map.add_child(pi)
	if map.has_meta("landmark_meshes"):
		map.remove_meta("landmark_meshes")


static func _lc(map: CityMap, k: float) -> Color:
	var t: Color = map._tint
	return Color(t.r * k, t.g * k, t.b * k, 1.0)


## A pointed arch's opening (its shade) on a wall: `s` metres along it from `a`, `w` wide, its foot at
## y0, springing `rise` metres up and pointed over that (two arcs, each of 0.62 of the span).
## `frame` > 0: a brick surround `frame` metres out of the wall round its sides and head, ARCH_RING
## wide, in `rim`, and the shade lighter low down where the ground's light comes in (Dec 14: the
## landmarks' arches were flat dark shapes on the wall, with no depth from any side).
const ARCH_RING := 0.24
static func _arch(st: SurfaceTool, a: Vector2, dir: Vector2, out: Vector2, s: float, w: float, y0: float, rise: float, col: Color,
		frame := 0.0, rim := Color.WHITE) -> void:
	if st == null:
		return
	var pts: Array[Vector2] = [Vector2(-w * 0.5, y0), Vector2(w * 0.5, y0)]
	var r := w * 0.62
	var cx := r - w * 0.5
	var apex := sqrt(r * r - cx * cx)
	for j in range(0, 7):
		# The right arc from its springing (w / 2) up to the apex (0), centred at -cx.
		var x := lerpf(w * 0.5, 0.0, j / 6.0)
		pts.append(Vector2(x, y0 + rise + sqrt(maxf(r * r - (x + cx) * (x + cx), 0.0))))
	pts[pts.size() - 1] = Vector2(0.0, y0 + rise + apex)
	for j in range(5, -1, -1):
		var x := -lerpf(w * 0.5, 0.0, j / 6.0)
		pts.append(Vector2(x, y0 + rise + sqrt(maxf(r * r - (x - cx) * (x - cx), 0.0))))
	var base := a + dir * s + out * 0.03
	var n3 := Vector3(out.x, 0.0, out.y)
	var mid := Vector2(0.0, y0 + rise * 0.6)
	var to3 := func(p: Vector2) -> Vector3:
		var q := base + dir * p.x
		return Vector3(q.x, p.y, q.y)
	var top := rise + apex
	for j in pts.size():
		var p := pts[j]
		var q := pts[(j + 1) % pts.size()]
		var tri: Array[Vector3] = [to3.call(mid), to3.call(p), to3.call(q)]
		if (tri[1] - tri[0]).cross(tri[2] - tri[0]).dot(n3) > 0.0:
			tri = [tri[0], tri[2], tri[1]]
		for v in tri:
			# (Framed: lighter at the foot, darker under the head.)
			var k := lerpf(1.5, 0.75, clampf((v.y - y0) / top, 0.0, 1.0)) if frame > 0.0 else 1.0
			st.set_color(Color(col.r * k, col.g * k, col.b * k, col.a))
			st.set_normal(n3)
			st.add_vertex(v)
	if frame <= 0.0:
		return
	var d3 := Vector3(dir.x, 0.0, dir.y)
	var at := func(p: Vector2, z: float) -> Vector3:
		var q := base + dir * p.x + out * z
		return Vector3(q.x, p.y, q.y)
	var spring := y0 + rise
	var ring: Array[Vector2] = []
	for p in pts:
		ring.append(p + (Vector2(signf(p.x) * ARCH_RING, 0.0) if p.y <= spring + 0.001 else (p - Vector2(0.0, spring)).normalized() * ARCH_RING))
	var side_c := Color(rim.r * 0.82, rim.g * 0.82, rim.b * 0.82, rim.a)
	# Round the sides and the head: edge 0 is the foot.
	for j in range(1, pts.size()):
		var p := pts[j]
		var q := pts[(j + 1) % pts.size()]
		var p2 := ring[j]
		var q2 := ring[(j + 1) % pts.size()]
		var e := q - p
		var inward := Vector2(-e.y, e.x).normalized()
		if inward.dot(mid - p) < 0.0:
			inward = -inward
		var n_in := d3 * inward.x + Vector3.UP * inward.y
		_quad(st, at.call(p, 0.0), at.call(q, 0.0), at.call(q, frame), at.call(p, frame), n_in, side_c)
		# (Its outer side left out: a sliver seen edge-on, a third of its triangles.)
		_quad(st, at.call(p, frame), at.call(q, frame), at.call(q2, frame), at.call(p2, frame), n3, rim)


## Two triangles a-b-c-d facing `n`, in `col`.
static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color) -> void:
	for t in 2:
		var tri: Array[Vector3] = [a, b, c]
		if t == 1:
			tri = [a, c, d]
		if (tri[1] - tri[0]).cross(tri[2] - tri[0]).dot(n) < 0.0:
			tri = [tri[0], tri[2], tri[1]]
		for v in tri:
			st.set_color(col)
			st.set_normal(n)
			st.add_vertex(v)


## A brick band standing `by` metres out of the wall a-e (outside `out`), `tall` high from `y`.
static func _band(map: CityMap, st: SurfaceTool, faces: PackedVector3Array, a: Vector2, e: Vector2, out: Vector2, y: float, tall: float, by: float) -> void:
	var none := PackedVector3Array()
	var a2 := a + out * by
	var e2 := e + out * by
	var col := _lc(map, 0.92)
	var o3 := Vector3(out.x, 0.0, out.y)
	map._quad_facing(st, none, Vector3(a2.x, y, a2.y), Vector3(e2.x, y, e2.y), Vector3(e2.x, y + tall, e2.y), Vector3(a2.x, y + tall, a2.y), o3, col)
	map._quad_facing(st, none, Vector3(a.x, y + tall, a.y), Vector3(e.x, y + tall, e.y), Vector3(e2.x, y + tall, e2.y), Vector3(a2.x, y + tall, a2.y), Vector3.UP, _lc(map, 1.05))
	map._quad_facing(st, none, Vector3(a.x, y, a.y), Vector3(e.x, y, e.y), Vector3(e2.x, y, e2.y), Vector3(a2.x, y, a2.y), Vector3.DOWN, _lc(map, 0.6))


## An upright box round `c` (`hu` along `u`, `hv` across), y0 to y1: sides and top.
static func _box(map: CityMap, st: SurfaceTool, faces: PackedVector3Array, c: Vector2, u: Vector2, hu: float, hv: float, y0: float, y1: float, col: Color) -> void:
	var v := Vector2(-u.y, u.x)
	var k: Array[Vector2] = [c - u * hu - v * hv, c + u * hu - v * hv, c + u * hu + v * hv, c - u * hu + v * hv]
	for i in 4:
		var p := k[i]
		var q := k[(i + 1) % 4]
		var o := ((p + q) * 0.5 - c).normalized()
		map._quad_facing(st, faces, Vector3(p.x, y0, p.y), Vector3(q.x, y0, q.y), Vector3(q.x, y1, q.y), Vector3(p.x, y1, p.y), Vector3(o.x, 0.0, o.y), col)
	map._quad_facing(st, faces, Vector3(k[0].x, y1, k[0].y), Vector3(k[1].x, y1, k[1].y), Vector3(k[2].x, y1, k[2].y), Vector3(k[3].x, y1, k[3].y), Vector3.UP, col)


## Al-Qishla's clock tower: a square brick shaft with arched windows, the clock stage with a face on
## each side, a cornice, a small open belvedere and its pointed cap (about 27 m to the finial).
static func _clock_tower(map: CityMap, st: SurfaceTool, plain: SurfaceTool, faces: PackedVector3Array, c: Vector2) -> void:
	var u := Vector2.RIGHT
	var col := _lc(map, 1.0)
	var dark := _lc(map, NICHE_DARK)
	_box(map, st, faces, c, u, 2.3, 2.3, 0.0, 19.0, col)
	_box(map, st, faces, c, u, 2.6, 2.6, 19.0, 19.4, _lc(map, 0.92))
	_box(map, st, faces, c, u, 2.2, 2.2, 19.4, 22.6, col)
	_box(map, st, faces, c, u, 2.55, 2.55, 22.6, 23.0, _lc(map, 0.92))
	# The belvedere: four corner posts and a roof slab.
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_box(map, st, faces, c + Vector2(sx, sz) * 1.55, u, 0.3, 0.3, 23.0, 25.0, col)
	_box(map, st, faces, c, u, 2.1, 2.1, 25.0, 25.35, _lc(map, 0.92))
	# The pointed cap.
	var none := PackedVector3Array()
	var top := Vector3(c.x, 28.4, c.y)
	var k: Array[Vector2] = [c + Vector2(-1.9, -1.9), c + Vector2(1.9, -1.9), c + Vector2(1.9, 1.9), c + Vector2(-1.9, 1.9)]
	for i in 4:
		var p := k[i]
		var q := k[(i + 1) % 4]
		var o := ((p + q) * 0.5 - c).normalized()
		var n3 := Vector3(o.x, 0.9, o.y).normalized()
		var tri: Array[Vector3] = [Vector3(p.x, 25.35, p.y), Vector3(q.x, 25.35, q.y), top]
		if (tri[1] - tri[0]).cross(tri[2] - tri[0]).dot(n3) > 0.0:
			tri = [tri[0], tri[2], tri[1]]
		if st:
			for v in tri:
				st.set_color(_lc(map, 0.85))
				st.set_normal(n3)
				st.add_vertex(v)
	# Windows up the shaft and the clock faces, on all four sides.
	for side: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]:
		var along := Vector2(-side.y, side.x)
		var a := c + side * 2.3 - along * 0.0
		for y0: float in [10.0, 14.5]:
			_arch(st, a, along, side, 0.0, 1.1, y0, 1.6, dark)
		_arch(st, c + side * 2.2, along, side, 0.0, 2.6, 23.0, 0.2, dark)
		_clock_face(plain, c + side * 2.23, along, side, 21.0)


## A clock face 1.2 m across at height y on a wall facing `out`, its hands at a quarter past ten.
static func _clock_face(plain: SurfaceTool, at: Vector2, along: Vector2, out: Vector2, y: float) -> void:
	if plain == null:
		return
	var n3 := Vector3(out.x, 0.0, out.y)
	var base := at + out * 0.02
	var p3 := func(x: float, yy: float, off: float) -> Vector3:
		var q := base + along * x + out * off
		return Vector3(q.x, y + yy, q.y)
	var segs := 20
	for j in segs:
		var t0 := TAU * j / segs
		var t1 := TAU * (j + 1) / segs
		_paint_tri(plain, p3.call(0.0, 0.0, 0.0), p3.call(cos(t0) * 1.2, sin(t0) * 1.2, 0.0), p3.call(cos(t1) * 1.2, sin(t1) * 1.2, 0.0), n3, CLOCK_WHITE)
	# The hands (hour to the ten, minute to the three) and the rim's dark ring.
	for hand: Array in [[deg_to_rad(120.0), 0.6, 0.07], [deg_to_rad(0.0), 0.95, 0.05]]:
		var d := Vector2(cos(float(hand[0])), sin(float(hand[0])))
		var s := Vector2(-d.y, d.x) * float(hand[2])
		var tip := d * float(hand[1])
		var q0: Vector3 = p3.call(s.x, s.y, 0.01)
		var q1: Vector3 = p3.call(-s.x, -s.y, 0.01)
		var q2: Vector3 = p3.call(tip.x - s.x, tip.y - s.y, 0.01)
		var q3: Vector3 = p3.call(tip.x + s.x, tip.y + s.y, 0.01)
		_paint_tri(plain, q0, q1, q2, n3, CLOCK_HANDS)
		_paint_tri(plain, q0, q2, q3, n3, CLOCK_HANDS)
	for j in segs:
		var t0 := TAU * j / segs
		var t1 := TAU * (j + 1) / segs
		var i0 := Vector2(cos(t0), sin(t0))
		var i1 := Vector2(cos(t1), sin(t1))
		_paint_tri(plain, p3.call(i0.x * 1.1, i0.y * 1.1, 0.005), p3.call(i0.x * 1.22, i0.y * 1.22, 0.005), p3.call(i1.x * 1.22, i1.y * 1.22, 0.005), n3, CLOCK_HANDS)
		_paint_tri(plain, p3.call(i0.x * 1.1, i0.y * 1.1, 0.005), p3.call(i1.x * 1.22, i1.y * 1.22, 0.005), p3.call(i1.x * 1.1, i1.y * 1.1, 0.005), n3, CLOCK_HANDS)


static func _paint_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, col: Color) -> void:
	if (b - a).cross(c - a).dot(n) > 0.0:
		var t := b
		b = c
		c = t
	for v: Vector3 in [a, b, c]:
		st.set_color(col)
		st.set_normal(n)
		st.add_vertex(v)


## Al-Mustansiriya's gate front: a high brick frame standing out of the wall at the middle of its
## longest side on a street, over the roof, with a tall pointed arch and the gate's shade in it.
static func _gate(map: CityMap, st: SurfaceTool, faces: PackedVector3Array, poly: PackedVector2Array, c: Vector2, dark: Color) -> void:
	var best := -1
	var best_len := 0.0
	for i in poly.size():
		var l := poly[i].distance_to(poly[(i + 1) % poly.size()])
		if l > best_len:
			best_len = l
			best = i
	if best < 0:
		return
	var a := poly[best]
	var e := poly[(best + 1) % poly.size()]
	var dir := (e - a) / best_len
	var out := Vector2(dir.y, -dir.x)
	if Geometry2D.is_point_in_polygon((a + e) * 0.5 + out * 0.3, poly):
		out = -out
	var m := (a + e) * 0.5
	_box(map, st, faces, m + out * 0.4 - out * 1.0, dir, 5.5, 1.4, 0.0, 13.5, _lc(map, 1.0))
	_arch(st, m + out * 0.8, dir, out, 0.0, 5.6, 0.0, 7.2, dark)
	_arch(st, m + out * 0.82, dir, out, 0.0, 2.2, 0.0, 2.6, _lc(map, 0.18))
	_band(map, st, faces, m - dir * 5.5 + out * 0.8, m + dir * 5.5 + out * 0.8, out, 12.6, 0.5, 0.15)


# --- Bridges --------------------------------------------------------------------

## The Tigris's bridges (Al-Shuhada, Al-Ahrar, Bab Al-Muadham) as bridges: the import gives each a
## street over the water, and the river's surface (CityMap._water, a hand above the ground and
## brought down to it under a street) covered the road, so from the bank a bridge was a row of lamps
## and parked cars on the water (2026-12-12). Here each street over the water (a road, not a footpath)
## gets its deck: the road's asphalt a few centimetres over the water, a raised pavement on both
## sides, the deck's concrete edge and a steel railing (solid: nobody walks off a bridge into the
## river). The lamps are the street's own (CityMap._street_props: lamps there, no palms). The
## collision (pavements and railings) is built on the server too, the meshes on clients only: three
## draw calls for all the bridges.
const DECK_Y := 0.07
const WALK_Y := 0.22
const RAIL_H := 1.2
const EDGE_H := 0.5
const POST_STEP := 2.0
const CONCRETE := Color(0.8, 0.78, 0.74)
const STEEL := Color(0.3, 0.36, 0.34)


static func bridges(map: CityMap) -> int:
	var faces := PackedVector3Array()
	var con: SurfaceTool = null
	var steel: SurfaceTool = null
	var road: SurfaceTool = null
	if not map.server_only and not MapKit.bare:
		con = SurfaceTool.new()
		con.begin(Mesh.PRIMITIVE_TRIANGLES)
		steel = SurfaceTool.new()
		steel.begin(Mesh.PRIMITIVE_TRIANGLES)
		road = SurfaceTool.new()
		road.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := 0
	for w: Dictionary in map.data["water"]:
		var ring: PackedVector2Array = map._water_ring(w)
		if ring.size() < 3:
			continue
		for s: Dictionary in map.data["streets"]:
			if String(s["kind"]) in ["footway", "path", "steps", "cycleway", "pedestrian"] or float(s["width"]) < 8.0:
				continue
			var line := PackedVector2Array()
			for q: Array in s["pts"]:
				line.append(Vector2(q[0], q[1]))
			for piece: PackedVector2Array in Geometry2D.intersect_polyline_with_polygon(line, ring):
				if piece.size() < 2:
					continue
				count += 1
				_bridge(map, con, steel, road, faces, piece, float(s["width"]) * 0.5)
	if count == 0:
		return 0
	var body := StaticBody3D.new()
	body.name = "Bridges"
	body.set_meta("surface", 2)
	map.add_child(body)
	var shape := CollisionShape3D.new()
	var trimesh := ConcavePolygonShape3D.new()
	trimesh.set_faces(faces)
	trimesh.backface_collision = true
	shape.shape = trimesh
	body.add_child(shape)
	if con:
		var paint := StandardMaterial3D.new()
		paint.vertex_color_use_as_albedo = true
		paint.metallic = 0.5
		paint.roughness = 0.45
		# (The streets' own asphalt, as CityMap._streets makes it.)
		var asphalt := MapKit.ground("aerial_asphalt_01", 8.0, "2k", Color(0.92, 0.9, 0.88), 0.25, 0.5, Color(0.12, 0.11, 0.1))
		for e: Array in [[con, MapKit.building("concrete_wall_008", 3.0, "1k", Color(0.95, 0.93, 0.9)), "BridgeConcrete"], [steel, paint, "BridgeSteel"], [road, asphalt, "BridgeRoad"]]:
			chunked(map, (e[0] as SurfaceTool).commit(), e[1], e[2], true, PIECE if e[2] == "BridgeSteel" else 0.0)
	return count


## One bridge along `piece` (the street's line over the water), its road `half` wide either way,
## a pavement past it on each side and the railing at the deck's edge. The deck stands over the
## river's surface: DECK_Y where the river comes down to the bank's level under a bridge (in and
## round the play area, CityMap._shore_depth; a phone's still water lies at 0.1), DECK_HIGH past
## that, where the river is drawn raised to the bank, and ramps from the street's own level at
## both ends and between the two.
const DECK_HIGH := 0.34
const STEP := 2.0
const SLOPE := 0.08
static func _bridge(map: CityMap, con: SurfaceTool, steel: SurfaceTool, road: SurfaceTool, faces: PackedVector3Array,
		piece: PackedVector2Array, half: float) -> void:
	var none := PackedVector3Array()
	var edge := half + CityMap.SIDEWALK_W + 0.3
	var reach: Vector2 = map.play_half() + Vector2.ONE * (60.0 + CityMap.SHORE_REACH - 8.0)
	var low := Rect2(map._play_centre - reach, reach * 2.0)
	# The deck's line in short steps, each with its height.
	var pts := PackedVector2Array()
	for i in piece.size() - 1:
		var n := maxi(1, ceili(piece[i].distance_to(piece[i + 1]) / STEP))
		for k in n:
			pts.append(piece[i].lerp(piece[i + 1], float(k) / float(n)))
	pts.append(piece[piece.size() - 1])
	var ys := PackedFloat32Array()
	for q in pts:
		ys.append(DECK_Y if low.has_point(q) else DECK_HIGH)
	ys[0] = 0.03
	ys[ys.size() - 1] = 0.03
	for pass_i in 2:
		var order := range(1, ys.size()) if pass_i == 0 else range(ys.size() - 2, -1, -1)
		for i: int in order:
			var j := i - 1 if pass_i == 0 else i + 1
			var lim := SLOPE * pts[i].distance_to(pts[j]) / STEP
			ys[i] = minf(ys[i], ys[j] + lim)
	var run := 0.0
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var l := a.distance_to(b)
		if l < 0.05:
			continue
		var ya := ys[i]
		var yb := ys[i + 1]
		var ym := (ya + yb) * 0.5
		var dir := (b - a) / l
		var side := Vector2(-dir.y, dir.x)
		# The road (drawn only: it is walked and driven on at the street's own height).
		_road_quad(road, Vector3(a.x - side.x * half, ya, a.y - side.y * half), Vector3(b.x - side.x * half, yb, b.y - side.y * half),
			Vector3(b.x + side.x * half, yb, b.y + side.y * half), Vector3(a.x + side.x * half, ya, a.y + side.y * half))
		# Its dashed centre line, as the streets have: 3 m in every 6.
		if steel and fposmod(run, 6.0) < 3.0:
			var w := side * 0.08
			_paint_quad(steel, Vector3(a.x - w.x, ya + 0.006, a.y - w.y), Vector3(b.x - w.x, yb + 0.006, b.y - w.y),
				Vector3(b.x + w.x, yb + 0.006, b.y + w.y), Vector3(a.x + w.x, ya + 0.006, a.y + w.y), Vector3.UP, Color(0.9, 0.9, 0.86))
		for sgn: float in [-1.0, 1.0]:
			var out := side * sgn
			var o3 := Vector3(out.x, 0.0, out.y)
			var ah := a + out * half
			var bh := b + out * half
			var a2 := a + out * edge
			var b2 := b + out * edge
			var wa := ya + WALK_Y
			var wb := yb + WALK_Y
			# The pavement: its kerb, its top (walked on) and the deck's outer edge.
			map._quad_facing(con, faces, Vector3(ah.x, ya - 0.05, ah.y), Vector3(bh.x, yb - 0.05, bh.y), Vector3(bh.x, wb, bh.y), Vector3(ah.x, wa, ah.y), -o3, CONCRETE)
			map._quad_facing(con, faces, Vector3(ah.x, wa, ah.y), Vector3(bh.x, wb, bh.y), Vector3(b2.x, wb, b2.y), Vector3(a2.x, wa, a2.y), Vector3.UP, CONCRETE)
			map._quad_facing(con, none, Vector3(a2.x, -0.3, a2.y), Vector3(b2.x, -0.3, b2.y), Vector3(b2.x, yb + EDGE_H, b2.y), Vector3(a2.x, ya + EDGE_H, a2.y), o3, _lc(map, 0.9) * CONCRETE)
			var ae := a + out * (edge - 0.25)
			var be := b + out * (edge - 0.25)
			map._quad_facing(con, none, Vector3(ae.x, wa, ae.y), Vector3(be.x, wb, be.y), Vector3(be.x, yb + EDGE_H, be.y), Vector3(ae.x, ya + EDGE_H, ae.y), -o3, CONCRETE)
			map._quad_facing(con, none, Vector3(ae.x, ya + EDGE_H, ae.y), Vector3(be.x, yb + EDGE_H, be.y), Vector3(b2.x, yb + EDGE_H, b2.y), Vector3(a2.x, ya + EDGE_H, a2.y), Vector3.UP, CONCRETE)
			# The railing: what stops feet (a plane to its top), its top and middle rails and posts.
			var ar := a + out * (edge - 0.12)
			var br := b + out * (edge - 0.12)
			map._quad_facing(null, faces, Vector3(ar.x, wa, ar.y), Vector3(br.x, wb, br.y), Vector3(br.x, yb + RAIL_H, br.y), Vector3(ar.x, ya + RAIL_H, ar.y), -o3)
			for rail: Array in [[RAIL_H - 0.08, RAIL_H], [0.82, 0.88]]:
				_bar(map, steel, ar, br, out, ym + float(rail[0]), ym + float(rail[1]), 0.05)
			if fposmod(run, POST_STEP) + l >= POST_STEP or i == 0:
				_post(map, steel, ar, dir, 0.04, ya + EDGE_H, ya + RAIL_H)
		run += l


## A piece of the deck's road, in the street's own asphalt (no vertex colour, as CityMap._streets).
static func _road_quad(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3) -> void:
	if st == null:
		return
	var q := [p0, p1, p2, p3]
	# (Seen from above: Godot draws a triangle's front where (b - a) x (c - a) points away.)
	var order: Array = [0, 2, 1, 0, 3, 2] if (p2 - p0).cross(p1 - p0).y < 0.0 else [0, 1, 2, 0, 2, 3]
	for k: int in order:
		st.set_normal(Vector3.UP)
		st.add_vertex(q[k])


static func _paint_quad(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, n: Vector3, col: Color) -> void:
	_paint_tri(st, p0, p1, p2, n, col)
	_paint_tri(st, p0, p2, p3, n, col)


## A steel bar from a to b, `out` its side, between heights y0 and y1, `t` thick (two faces and its top).
static func _bar(map: CityMap, st: SurfaceTool, a: Vector2, b: Vector2, out: Vector2, y0: float, y1: float, t: float) -> void:
	if st == null:
		return
	var none := PackedVector3Array()
	for sgn: float in [-1.0, 1.0]:
		var o := out * t * sgn
		map._quad_facing(st, none, Vector3(a.x + o.x, y0, a.y + o.y), Vector3(b.x + o.x, y0, b.y + o.y), Vector3(b.x + o.x, y1, b.y + o.y), Vector3(a.x + o.x, y1, a.y + o.y), Vector3(out.x, 0.0, out.y) * sgn, STEEL)
	map._quad_facing(st, none, Vector3(a.x - out.x * t, y1, a.y - out.y * t), Vector3(b.x - out.x * t, y1, b.y - out.y * t), Vector3(b.x + out.x * t, y1, b.y + out.y * t), Vector3(a.x + out.x * t, y1, a.y + out.y * t), Vector3.UP, STEEL)


## A square steel post `r` either way round p, from y0 to y1.
static func _post(map: CityMap, st: SurfaceTool, p: Vector2, dir: Vector2, r: float, y0: float, y1: float) -> void:
	if st == null:
		return
	var none := PackedVector3Array()
	var side := Vector2(-dir.y, dir.x)
	var k: Array[Vector2] = [p - dir * r - side * r, p + dir * r - side * r, p + dir * r + side * r, p - dir * r + side * r]
	for i in 4:
		var q0 := k[i]
		var q1 := k[(i + 1) % 4]
		var o := ((q0 + q1) * 0.5 - p).normalized()
		map._quad_facing(st, none, Vector3(q0.x, y0, q0.y), Vector3(q1.x, y0, q1.y), Vector3(q1.x, y1, q1.y), Vector3(q0.x, y1, q0.y), Vector3(o.x, 0.0, o.y), STEEL)


# --- Al-Rasheed Street ------------------------------------------------------------

## Al-Rasheed Street (2026-12-13), where players land: Baghdad's first modern street (1916), a row of
## yellow-brick buildings two to four floors high with their shops under an arcade, the floor above
## on a line of columns over the pavement; signs on the arcade's beam, generator cables slung across
## the street from side to side, cloth banners, the street's blue name plates, boxes and crates out
## in front of the shops, and lamps, no palms, along it. tools/maps/baghdad_rasheed.py filled its
## empty frontage with such buildings ("rasheed": each one's street front); the shops (shutters,
## glass and the painted band) are CityMap's (_shopfront, _shopfront_signs), through shops() and
## shop_building() below; the rest is drawn here (rasheed()), in four draws for the whole street:
## the arcades, the signs and banners (one picture, tools/assets/baghdad_sign_atlas.py), the cables
## and the boxes.
const RASHEED := ["Al Rasheed Street", "Rasheed Street"]
## The arcade: its columns this far out from the shops' fronts and this thick, about this far
## apart; its floor (the slab and the beam its signs hang on) and the parapet on top.
const ARCADE_OUT := 2.55
const COLUMN_W := 0.44
const COLUMN_STEP := 3.4
const BEAM_DOWN := 0.6
const SLAB_T := 0.35
const PARAPET := 0.95
## Signs: the atlas's grid (cells of 4 : 1, COLS x ROWS), how many are shop signs, the banners'
## row (two cells each) and the plates' row; Mutanabbi Street's the same from MUT_SIGNS_AT, then the
## books on a stall seen from above (BOOKS_ROW) and their spines in a pile (SPINES_ROW).
const SIGN_ATLAS := "res://assets/ui/street/baghdad_sign_atlas.png"
const ATLAS_COLS := 4
const ATLAS_ROWS := 16
const SHOP_SIGNS := 24
const BANNER_ROW := 6
const PLATE_ROW := 7
const MUT_SIGNS_AT := 32
const MUT_SIGNS := 16
const MUT_BANNER_ROW := 12
const MUT_PLATE_ROW := 13
const BOOKS_ROW := 14
const SPINES_ROW := 15
## Cables over the street: a crossing about this often, at these heights, sagging this much.
const CABLE_STEP := 11.0
const CABLE_SAG := 0.7
const CABLE_R := 0.018
const CABLE := Color(0.06, 0.06, 0.06)
## The street's detail (signs, cables, boxes) this far round the fighting area; the arcades all along.
const DETAIL_MARGIN := 80.0
## The cars parked on Baghdad's streets: most white or silver, the orange-and-white taxis (one paint
## for the instance: orange), a few dark ones; the Gulf's sand colour left out.
const CAR_PAINTS := [Color(0.93, 0.93, 0.91), Color(0.93, 0.93, 0.91), Color(0.93, 0.93, 0.91), Color(0.72, 0.73, 0.74),
	Color(0.92, 0.48, 0.12), Color(0.92, 0.48, 0.12), Color(0.14, 0.14, 0.15), Color(0.48, 0.12, 0.1), Color(0.22, 0.28, 0.4)]


## No palms along Al-Rasheed (lamps): it has none, and they cost a street view some thirty draws.
static func no_palms(st: Dictionary) -> bool:
	return String(st["name"]) in RASHEED


## The streets' lines, [a, b] segments, kept in the map's data at the first ask.
static func _rasheed_segs(map: Node) -> Array:
	var data: Dictionary = map.data
	if not data.has("rasheed_segs"):
		var segs := []
		for s: Dictionary in data["streets"]:
			if String(s["name"]) in RASHEED:
				var pts: Array = s["pts"]
				for i in pts.size() - 1:
					segs.append([Vector2(pts[i][0], pts[i][1]), Vector2(pts[i + 1][0], pts[i + 1][1])])
		data["rasheed_segs"] = segs
	return data["rasheed_segs"]


static func _to_rasheed(map: Node, p: Vector2) -> float:
	var best := INF
	for seg: Array in _rasheed_segs(map):
		var q := Geometry2D.get_closest_point_to_segment(p, seg[0], seg[1])
		best = minf(best, q.distance_squared_to(p))
	return sqrt(best)


## A building with shops on its ground floor: one of the street's own row, or a house or block of
## two floors or more on it (its middle within 18 m of the street's line).
static func shop_building(map: Node, b: Dictionary) -> bool:
	if b.has("rasheed"):
		return true
	if String(b.get("kind", "")) not in ["house", "commercial"] or int(b.get("levels", 1)) < 2:
		return false
	var s := Vector2.ZERO
	var pts: Array = b["poly"]
	for q: Array in pts:
		s += Vector2(q[0], q[1])
	var c := s / maxf(1.0, pts.size())
	return _to_rasheed(map, c) < 18.0 or _to_mutanabbi(map, c) < 14.0


## The same from the facade's outline (CityMap._facade, on other threads: the answers are kept in
## the map's data before, at the first ask from the main one).
static func shops(map: Node, poly: PackedVector2Array, floors: int, kind: String, floor_h: float) -> bool:
	if floors < 2 or floor_h < 2.9 or kind not in ["house", "commercial"]:
		return false
	var data: Dictionary = map.data
	if not data.has("rasheed_shop_keys"):
		_shop_keys(map)
	var s := Vector2.ZERO
	for q in poly:
		s += q
	return (data["rasheed_shop_keys"] as Dictionary).has(_key(s / poly.size()))


## Everything shops() asks of the map's data, kept there before the facades' threads start (they
## only read it then).
static func warm(map: Node) -> void:
	_segs_of(map, MUTANABBI, "mutanabbi_segs")
	_rasheed_segs(map)
	if not map.data.has("rasheed_shop_keys"):
		_shop_keys(map)


static func _shop_keys(map: Node) -> void:
	var keys := {}
	for b: Dictionary in map.data["buildings"]:
		if shop_building(map, b):
			var s := Vector2.ZERO
			for q: Array in b["poly"]:
				s += Vector2(q[0], q[1])
			keys[_key(s / maxf(1.0, (b["poly"] as Array).size()))] = true
	map.data["rasheed_shop_keys"] = keys


static func _key(p: Vector2) -> String:
	return "%d_%d" % [roundi(p.x * 4.0), roundi(p.y * 4.0)]


static func _hash01(p: Vector2, salt: int) -> float:
	return float(posmod(hash(Vector2i(roundi(p.x * 10.0) + salt * 7919, roundi(p.y * 10.0))), 10000)) / 10000.0


## The atlas cell `k` (0..) as a UV rectangle; `span` cells wide.
static func _cell(k: int, span := 1) -> Rect2:
	return Rect2(float(k % ATLAS_COLS) / ATLAS_COLS, float(k / ATLAS_COLS) / ATLAS_ROWS, float(span) / ATLAS_COLS, 1.0 / ATLAS_ROWS)


## A flat picture from the atlas, its middle at `c`, facing `n` (horizontal), w x h, both sides
## readable (its back drawn mirrored the right way round).
static func _picture(st: SurfaceTool, c: Vector3, n: Vector3, w: float, h: float, uv: Rect2, both := false) -> void:
	# (The viewer's right, facing the picture against `n`.)
	var right := Vector3.UP.cross(n).normalized()
	for side: int in ([1, -1] if both else [1]):
		var nn := n * side
		var r := right * side
		var p0 := c - r * w * 0.5 - Vector3.UP * h * 0.5 + nn * 0.01
		var p1 := c + r * w * 0.5 - Vector3.UP * h * 0.5 + nn * 0.01
		var p2 := c + r * w * 0.5 + Vector3.UP * h * 0.5 + nn * 0.01
		var p3 := c - r * w * 0.5 + Vector3.UP * h * 0.5 + nn * 0.01
		var uvs := [Vector2(uv.position.x, uv.end.y), Vector2(uv.end.x, uv.end.y), Vector2(uv.end.x, uv.position.y), Vector2(uv.position.x, uv.position.y)]
		var ps := [p0, p1, p2, p3]
		var order: Array = [0, 1, 2, 0, 2, 3] if (p1 - p0).cross(p2 - p0).dot(nn) < 0.0 else [0, 2, 1, 0, 3, 2]
		for k: int in order:
			st.set_normal(nn)
			st.set_uv(uvs[k])
			st.add_vertex(ps[k])


## The street: arcades (collision on the server too), then the rest on clients.
static func rasheed(map: CityMap) -> void:
	map._tint = Color.WHITE
	var faces := PackedVector3Array()
	var body := StaticBody3D.new()
	body.name = "RasheedArcades"
	map.add_child(body)
	var client := not map.server_only and not MapKit.bare
	var arc: SurfaceTool = null
	var signs: SurfaceTool = null
	var stuff: SurfaceTool = null
	var bank_st: SurfaceTool = null
	if client:
		bank_st = SurfaceTool.new()
		bank_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		arc = SurfaceTool.new()
		arc.begin(Mesh.PRIMITIVE_TRIANGLES)
		signs = SurfaceTool.new()
		signs.begin(Mesh.PRIMITIVE_TRIANGLES)
		stuff = SurfaceTool.new()
		stuff.begin(Mesh.PRIMITIVE_TRIANGLES)
	var detail := Rect2(map.play_centre() - map.play_half(), map.play_half() * 2.0).grow(DETAIL_MARGIN)
	var fronts := []
	var columns := 0
	for b: Dictionary in map.data["buildings"]:
		if not b.has("rasheed"):
			continue
		var f: Array = b["rasheed"]
		var a := Vector2(f[0][0], f[0][1])
		var e := Vector2(f[1][0], f[1][1])
		var poly := map._poly(b["poly"])
		var c := map._centroid(poly)
		var edge := a.distance_to(e)
		if edge < 3.0:
			continue
		var dir := (e - a) / edge
		var out := Vector2(-dir.y, dir.x)
		if out.dot(a - c) < 0.0:
			out = -out
		var floor_h: float = float(b["height"]) / maxi(1, int(b["levels"]))
		fronts.append([a, e, dir, out, floor_h, detail.has_point((a + e) * 0.5)])
		columns += _arcade(map, arc, faces, body, a, e, dir, out, floor_h)
	if faces.size() > 0:
		var shape := CollisionShape3D.new()
		var tri := ConcavePolygonShape3D.new()
		tri.set_faces(faces)
		shape.shape = tri
		body.add_child(shape)
	# The Tigris's quay round the fighting area (it collides on the server too).
	var bank := Rect2(map.play_centre() - map.play_half(), map.play_half() * 2.0).grow(BANK_MARGIN)
	var runs := _quay_runs(map, bank)
	var walk_st: SurfaceTool = null
	if client:
		walk_st = SurfaceTool.new()
		walk_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quay_m := quay(map, bank_st, body, runs, walk_st, arc)
	map.set_meta("rasheed", {"fronts": fronts.size(), "columns": columns, "quay_m": roundi(quay_m)})
	# Cover down Al-Rasheed and Mutanabbi's stalls and racks: solid on the server too.
	var jersey: Array[Transform3D] = []
	var goods := {}
	var cover := street_cover(map, body, stuff, jersey, goods)
	var mut_fronts := _mutanabbi_fronts(map, detail)
	var stalls := _mutanabbi_stalls(map, mut_fronts, detail)
	var solid_stalls := _stall_solids(body, stalls)
	map.set_meta("street_cover", {"checkpoints": cover[0], "carts": cover[1], "generators": cover[2], "solid_stalls": solid_stalls})
	if not client:
		return
	var hung := 0
	for fr: Array in fronts:
		if fr[5]:
			hung += _beam_signs(signs, fr)
			_shop_stuff(map, stuff, fr)
	var cables := _cables(map, stuff, signs, detail)
	map.set_meta("rasheed", {"fronts": fronts.size(), "columns": columns, "signs": hung, "cables": cables, "quay_m": roundi(quay_m)})
	var along := corniche(map, bank_st, runs)
	var mut := mutanabbi(map, signs, stuff, detail, mut_fronts, stalls)
	map.set_meta("tigris_bank", {"quay_m": roundi(quay_m), "runs": runs.size(), "benches": along[0], "lamps": along[1], "boats": along[2]})
	map.set_meta("mutanabbi", {"fronts": mut[0], "signs": mut[1], "stalls": mut[2], "cables": mut[3]})
	var sign_mat := StandardMaterial3D.new()
	sign_mat.albedo_texture = load(SIGN_ATLAS)
	sign_mat.roughness = 0.85
	sign_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.roughness = 0.9
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	# (The quay's walk in the pavements' paving: the same material as CityMap._sidewalks', one more
	# draw call where it is in view.)
	var walk_mat := MapKit.ground(map.paving_set(), 1.2 * float(CityMap.PAVING_SCALE[map.paving_set()]), "1k",
		paving_tint(Color(0.93, 0.9, 0.84)), 0.3, 0.2, Color(0.32, 0.29, 0.26), 1.0)
	# The quay cut into PIECE squares (Dec 14): as one mesh, its 697 m were drawn whole (and their
	# shadows) wherever a metre of it was in view, 40 thousand triangles in one view down Mutanabbi
	# Street.
	for e: Array in [[arc, old_brick(), "RasheedArcade", true, 0.0], [signs, sign_mat, "RasheedSigns", false, 0.0],
			[stuff, paint, "RasheedStuff", false, 0.0], [bank_st, paint, "TigrisBank", true, PIECE], [walk_st, walk_mat, "TigrisWalk", false, 0.0]]:
		chunked(map, (e[0] as SurfaceTool).commit(), e[1], e[2], e[3], e[4])
	# The checkpoints' concrete barriers: the scanned blocks of the squares' cover (CityMap's), drawn
	# a little further than those (a straight street is seen down its length).
	var settings: Node = map.get_tree().root.get_node_or_null("Settings") if map.is_inside_tree() else null
	var level := clampi(int(settings.graphics) if settings else 1, 0, 3)
	if not jersey.is_empty():
		map._instances(map._scanned_barrier(), jersey, float(CityMap.COVER_FAR[level]) * STREET_COVER_FAR, level >= 1, 0.0, [], CityMap.GRASS_CELL * 4.0)
	for m: String in goods:
		var mesh := OwnWares.street_mesh(m)
		if mesh == null:
			mesh = MapKit.merged_mesh(m)
		if mesh == null:
			continue
		var xforms: Array[Transform3D] = []
		xforms.assign(goods[m])
		map._instances(mesh, xforms, float(CityMap.COVER_FAR[level]), level >= 1, 0.0, [], CityMap.GRASS_CELL * 4.0)


## The squares the quay and the bridges' steel are cut into: each a draw call more (and one more
## in the shadows) where it is in view, so big ones: cut at 100 m (with the arcades, signs and the
## quay's walk), a view by the river drew up to 55 more, for 5-15% fewer triangles (Dec 14).
const PIECE := 250.0


## `mesh` (one surface, unindexed, as a SurfaceTool commits it) added to `map`: whole as `node_name`
## (`piece` 0), or as one MeshInstance3D per `piece` square its triangles' middles fall in, named
## `node_name`_x_z, so each is culled (from the view and from the sun's shadow) on its own. `shadow`
## false: casts none. Returns how many.
static func chunked(map: CityMap, mesh: ArrayMesh, mat: Material, node_name: String, shadow: bool, piece := 0.0) -> int:
	if mesh == null or mesh.get_surface_count() == 0:
		return 0
	if piece <= 0.0:
		var whole := MeshInstance3D.new()
		whole.name = node_name
		whole.mesh = mesh
		whole.material_override = mat
		if not shadow:
			whole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		map.add_child(whole)
		return 1
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var buckets := {}
	for t in range(0, verts.size() - 2, 3):
		var mid := (verts[t] + verts[t + 1] + verts[t + 2]) / 3.0
		var key := Vector2i(floori(mid.x / piece), floori(mid.z / piece))
		if not buckets.has(key):
			buckets[key] = []
		# (An Array, shared: a packed array taken out of the dictionary is a copy.)
		(buckets[key] as Array).append(t)
	for key: Vector2i in buckets:
		var tris: Array = buckets[key]
		var part := []
		part.resize(Mesh.ARRAY_MAX)
		for a in Mesh.ARRAY_MAX:
			var src: Variant = arrays[a]
			if src == null or a == Mesh.ARRAY_INDEX:
				continue
			var per := 1
			if a == Mesh.ARRAY_TANGENT:
				per = 4
			var out: Variant = src.duplicate()
			out.resize(tris.size() * 3 * per)
			var w := 0
			for t: int in tris:
				for k in 3 * per:
					out[w] = src[t * per + k]
					w += 1
			part[a] = out
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, part)
		var mi := MeshInstance3D.new()
		mi.name = "%s_%d_%d" % [node_name, key.x, key.y]
		mi.mesh = am
		mi.material_override = mat
		if not shadow:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		map.add_child(mi)
	return buckets.size()


## One building's arcade along its street front a..e: columns ARCADE_OUT out, the slab over them
## at the first floor's level, a beam down along its front for the signs, a parapet round its top.
## Returns how many columns.
static func _arcade(map: CityMap, st: SurfaceTool, faces: PackedVector3Array, body: StaticBody3D, a: Vector2, e: Vector2,
		dir: Vector2, out: Vector2, floor_h: float) -> int:
	var none := PackedVector3Array()
	var edge := a.distance_to(e)
	var slab0 := floor_h + 0.05
	var slab1 := slab0 + SLAB_T
	var beam0 := slab0 - BEAM_DOWN
	var o3 := Vector3(out.x, 0.0, out.y)
	var d3 := Vector3(dir.x, 0.0, dir.y)
	var col_c := Color(1.0, 0.98, 0.94)
	var slab_c := Color(0.9, 0.87, 0.82)
	var f0 := a + out * (ARCADE_OUT + COLUMN_W * 0.5 + 0.05)
	var f1 := e + out * (ARCADE_OUT + COLUMN_W * 0.5 + 0.05)
	var v := func(p: Vector2, y: float) -> Vector3: return Vector3(p.x, y, p.y)
	# The slab: its underside (the arcade's ceiling, darker), top, front and its two ends.
	if st:
		map._quad_facing(st, none, v.call(a, slab0), v.call(e, slab0), v.call(f1, slab0), v.call(f0, slab0), Vector3.DOWN, slab_c * 0.62)
		map._quad_facing(st, none, v.call(a, slab1), v.call(e, slab1), v.call(f1, slab1), v.call(f0, slab1), Vector3.UP, slab_c)
		for p: Array in [[a, f0, -d3], [e, f1, d3]]:
			map._quad_facing(st, none, v.call(p[0], slab0), v.call(p[1], slab0), v.call(p[1], slab1 + PARAPET), v.call(p[0], slab1 + PARAPET), p[2], slab_c)
	# The beam along the front, down from the slab (the signs on its face), and the parapet up from
	# it: one face out to the street, one in.
	var b0 := f0
	var b1 := f1
	var bi0 := f0 - out * 0.3
	var bi1 := f1 - out * 0.3
	map._quad_facing(st, faces, v.call(b0, beam0), v.call(b1, beam0), v.call(b1, slab1 + PARAPET), v.call(b0, slab1 + PARAPET), o3, col_c)
	if st:
		map._quad_facing(st, none, v.call(bi0, beam0), v.call(bi1, beam0), v.call(bi1, slab0), v.call(bi0, slab0), -o3, slab_c * 0.7)
		map._quad_facing(st, none, v.call(b0, beam0), v.call(b1, beam0), v.call(bi1, beam0), v.call(bi0, beam0), Vector3.DOWN, slab_c * 0.62)
		map._quad_facing(st, none, v.call(bi0, slab1), v.call(bi1, slab1), v.call(bi1, slab1 + PARAPET), v.call(bi0, slab1 + PARAPET), -o3, slab_c)
		map._quad_facing(st, none, v.call(b0, slab1 + PARAPET), v.call(b1, slab1 + PARAPET), v.call(bi1, slab1 + PARAPET), v.call(bi0, slab1 + PARAPET), Vector3.UP, slab_c)
	# The columns: square brick piers, a collision box each.
	var n := maxi(1, roundi((edge - COLUMN_W) / COLUMN_STEP))
	var count := 0
	for k in n + 1:
		var t := COLUMN_W * 0.5 + 0.1 + (edge - COLUMN_W - 0.2) * float(k) / float(n)
		var p := a + dir * t + out * ARCADE_OUT
		# (Not on a crossing street or out in the road where the street bends.)
		if _to_rasheed(map, p) < 7.3:
			continue
		count += 1
		_box(map, st, none, p, dir, COLUMN_W * 0.5, COLUMN_W * 0.5, 0.0, beam0, col_c)
		if st:
			# Its foot: a darker plinth, the dirt of the street on it.
			_box(map, st, none, p, dir, COLUMN_W * 0.5 + 0.03, COLUMN_W * 0.5 + 0.03, 0.0, 0.45, col_c * 0.72)
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(COLUMN_W, beam0, COLUMN_W)
		shape.shape = box
		shape.transform = Transform3D(Basis(Vector3.UP, atan2(dir.x, dir.y)), Vector3(p.x, beam0 * 0.5, p.y))
		body.add_child(shape)
		map._prop_spots.append(p)
		var key := Vector2i(floori(p.x / 4.0), floori(p.y / 4.0))
		for gx in range(-1, 2):
			for gz in range(-1, 2):
				var kk := key + Vector2i(gx, gz)
				if not map._props_grid.has(kk):
					map._props_grid[kk] = []
				(map._props_grid[kk] as Array).append(p)
	return count


## The shops' signs on the arcade's beam, one between each pair of columns, now and then none.
static func _beam_signs(st: SurfaceTool, fr: Array) -> int:
	var a: Vector2 = fr[0]
	var e: Vector2 = fr[1]
	var dir: Vector2 = fr[2]
	var out: Vector2 = fr[3]
	var floor_h: float = fr[4]
	var edge := a.distance_to(e)
	var n := maxi(1, roundi((edge - COLUMN_W) / COLUMN_STEP))
	var gap := (edge - COLUMN_W - 0.2) / n
	var y := floor_h + 0.05 - BEAM_DOWN * 0.5
	var hung := 0
	for k in n:
		var t := COLUMN_W * 0.5 + 0.1 + gap * (k + 0.5)
		var p := a + dir * t + out * (ARCADE_OUT + COLUMN_W + 0.08)
		var r := _hash01(p, 3)
		if r < 0.18:
			continue
		var w := minf(gap - COLUMN_W - 0.15, 2.6)
		if w < 1.2:
			continue
		var pick := int(_hash01(p, 5) * SHOP_SIGNS) % SHOP_SIGNS
		_picture(st, Vector3(p.x, y, p.y), Vector3(out.x, 0.0, out.y), w, minf(w * 0.25, BEAM_DOWN - 0.04), _cell(pick))
		hung += 1
	# A street-name plate on one building in four, at the arcade's end.
	if _hash01(a, 9) < 0.25:
		var p := a + dir * 0.9 + out * (ARCADE_OUT + COLUMN_W + 0.09)
		_picture(st, Vector3(p.x, floor_h + SLAB_T + 0.55, p.y), Vector3(out.x, 0.0, out.y), 0.8, 0.2, _cell(ATLAS_COLS * PLATE_ROW + (0 if _hash01(a, 4) < 0.7 else 1)))
	return hung


## Out in front of the shops under the arcade: cardboard boxes stacked by a door, plastic crates,
## a bench of the tea house, rubbish bags at a column's foot.
static func _shop_stuff(map: CityMap, st: SurfaceTool, fr: Array) -> void:
	var a: Vector2 = fr[0]
	var e: Vector2 = fr[1]
	var dir: Vector2 = fr[2]
	var out: Vector2 = fr[3]
	var edge := a.distance_to(e)
	var t := 1.2
	while t < edge - 1.0:
		var p := a + dir * t
		var r := _hash01(p, 11)
		t += 1.6 + r * 2.5
		if r > 0.55:
			continue
		var at := p + out * (0.45 + r * 0.6)
		var kind := int(_hash01(p, 13) * 5.0)
		match kind:
			0, 1:
				# Cardboard boxes, one to three.
				var y := 0.0
				for i in 1 + int(r * 5.0) % 3:
					var s := 0.32 + _hash01(at, i) * 0.22
					_box(map, st, PackedVector3Array(), at + dir * (_hash01(at, i + 4) - 0.5) * 0.15, dir.rotated(_hash01(at, i + 7) * 0.4 - 0.2), s, s * 0.8, y, y + s * 1.2,
						Color(0.62, 0.47, 0.3) * (0.85 + 0.3 * _hash01(at, i + 2)))
					y += s * 1.2
			2:
				# Plastic crates, red or blue, two stacked.
				var colr := Color(0.7, 0.12, 0.1) if r < 0.3 else Color(0.12, 0.3, 0.62)
				_box(map, st, PackedVector3Array(), at, dir, 0.28, 0.2, 0.0, 0.3, colr)
				_box(map, st, PackedVector3Array(), at, dir.rotated(0.15), 0.28, 0.2, 0.3, 0.6, colr * 0.9)
			3:
				# The tea house's long wooden bench against the shop front.
				var bp := a + dir * t + out * 0.35
				_box(map, st, PackedVector3Array(), bp, dir, 0.9, 0.18, 0.38, 0.45, Color(0.42, 0.28, 0.16))
				for s: float in [-0.75, 0.75]:
					_box(map, st, PackedVector3Array(), bp + dir * s, dir, 0.04, 0.15, 0.0, 0.38, Color(0.3, 0.2, 0.12))
			_:
				# Rubbish bags, black, slumped together.
				for i in 2 + int(r * 10.0) % 2:
					var q := at + dir * (i * 0.42 - 0.3) + out * (_hash01(at, i) * 0.3)
					_bag(st, q, 0.24 + _hash01(q, 2) * 0.08)


## A slumped rubbish bag: a squat eight-sided lump with a knot.
static func _bag(st: SurfaceTool, c: Vector2, r: float) -> void:
	var col := Color(0.07, 0.07, 0.08)
	var top := Vector3(c.x, r * 1.5, c.y)
	var mid_y := r * 0.55
	var ring: Array[Vector3] = []
	for i in 8:
		var ang := TAU * i / 8.0
		ring.append(Vector3(c.x + cos(ang) * r, mid_y, c.y + sin(ang) * r * 0.85))
	for i in 8:
		var p := ring[i]
		var q := ring[(i + 1) % 8]
		var n := ((p + q) * 0.5 - Vector3(c.x, mid_y, c.y)).normalized()
		_paint_tri(st, p, q, top, (n + Vector3.UP).normalized(), col)
		_paint_tri(st, Vector3(p.x, 0.0, p.z), Vector3(q.x, 0.0, q.z), q, n, col)
		_paint_tri(st, Vector3(p.x, 0.0, p.z), q, p, n, col)


## Generator cables slung across the street from one side's buildings to the other's, sagging, two
## or three at each crossing, and now and then a cloth banner on ropes between them. Returns how
## many cables.
static func _cables(map: CityMap, st: SurfaceTool, signs: SurfaceTool, detail: Rect2) -> int:
	var count := 0
	var banners := 0
	for s: Dictionary in map.data["streets"]:
		if String(s["name"]) != "Al Rasheed Street":
			continue
		var pts: Array = s["pts"]
		var carry := 4.0
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var d := a.distance_to(b)
			if d < 1.0:
				continue
			var dir := (b - a) / d
			var side := Vector2(-dir.y, dir.x)
			var t := carry
			while t < d:
				var m := a + dir * t
				t += CABLE_STEP
				if not detail.has_point(m):
					continue
				# From the walls on both sides (or 11 m out where nothing stands near).
				var ends: Array[Vector2] = []
				for sgn: float in [-1.0, 1.0]:
					var reach := 11.0
					for k in range(7, 17):
						if map._in_building(m + side * sgn * float(k)):
							reach = float(k) - 0.3
							break
					ends.append(m + side * sgn * reach)
				var r := _hash01(m, 21)
				for j in 2 + int(r * 3.0) % 2:
					var off := dir * (j * 0.6 - 0.5)
					var y0 := 5.6 + _hash01(m, 22 + j) * 1.6
					var y1 := 5.6 + _hash01(m, 30 + j) * 1.6
					_cable(st, Vector3(ends[0].x + off.x, y0, ends[0].y + off.y), Vector3(ends[1].x + off.x * 2.0, y1, ends[1].y + off.y * 2.0), CABLE_SAG * (0.7 + r))
					count += 1
				# A banner on every fifth crossing or so, under the cables.
				if r > 0.8 and signs:
					var c := (ends[0] + ends[1]) * 0.5
					var y := 5.0
					var w := minf(8.0, ends[0].distance_to(ends[1]) - 6.0)
					if w > 4.0:
						var n3 := Vector3(dir.x, 0.0, dir.y)
						_picture(signs, Vector3(c.x, y, c.y), n3, w, w / 8.0, _cell(ATLAS_COLS * BANNER_ROW + 2 * (banners % 2), 2), true)
						banners += 1
						for sgn: float in [-1.0, 1.0]:
							var corner := c + side * sgn * w * 0.5
							for dy: float in [w / 16.0, -w / 16.0]:
								var wall := ends[0] if sgn < 0.0 else ends[1]
								_cable(st, Vector3(corner.x, y + dy, corner.y), Vector3(wall.x, y + dy + 0.4, wall.y), 0.15)
			carry = t - d
	return count


## One cable from p to q sagging `sag` at its middle: a thin strip in eight pieces, drawn twice
## across (seen from any side).
static func _cable(st: SurfaceTool, p: Vector3, q: Vector3, sag: float) -> void:
	var along := (q - p).normalized()
	var flat := Vector3(along.x, 0.0, along.z).normalized()
	var across := Vector3(-flat.z, 0.0, flat.x)
	var pts: Array[Vector3] = []
	for k in 9:
		var f := k / 8.0
		pts.append(p.lerp(q, f) + Vector3.DOWN * sag * 4.0 * f * (1.0 - f))
	for w: Vector3 in [across * CABLE_R, Vector3.UP * CABLE_R]:
		for k in 8:
			var a := pts[k]
			var b := pts[k + 1]
			var n := w.cross(b - a).normalized()
			_paint_tri(st, a - w, b - w, b + w, n, CABLE)
			_paint_tri(st, a - w, b + w, a + w, n, CABLE)


# --- Mutanabbi Street and the Tigris bank ------------------------------------------------

## Mutanabbi Street (2026-12-13), the street of books from Al-Rasheed down to the river at the
## Qishla: bookshops, printers and binders on the ground floors, their signs flat on the wall over
## the shutters, and the books out on the paving, on trestle tables, on sheets on the ground and in
## piles; banners and generator cables across it. At its end the Tigris bank: a stone quay wall with
## an iron railing (steps down to the water now and then), benches and lamps along it, and the
## wooden boats moored below. All in the street's four draws above (rasheed()): the quay's railing
## and wall collide on the server too.
const MUTANABBI := ["Mutanabbi Street"]
## The river's quay: its wall and railing this far out into the water from the bank's line (the
## shallow edge, where the ground showed through the water, paved over as the walk), this high; a
## gap for the steps every QUAY_GAP_EVERY metres; none this near a bridge.
const QUAY_OUT := 3.2
const QUAY_WALK := 0.2
const QUAY_IN := 0.5
const QUAY_WALL := 0.5
const QUAY_RAIL := 1.05
const QUAY_GAP_EVERY := 30.0
const QUAY_GAP := 3.0
const BRIDGE_CLEAR := 12.0
## The corniche is drawn this far round the fighting area.
const BANK_MARGIN := 80.0
const STONE := Color(0.4, 0.35, 0.27)
const IRON := Color(0.1, 0.22, 0.2)
## The Tigris's own colour (city_water.gdshader): a muddy olive brown, not the sea's blue. Seen
## low from the corniche it was a flat green lawn (Dec 13, graphics 4/10): water at a low angle is
## the sky's mirror, pale blue-grey over the silt, with the sun's glint on its ripples.
const TIGRIS_DEEP := Color(0.08, 0.09, 0.06)
const TIGRIS_SHALLOW := Color(0.22, 0.23, 0.15)
const TIGRIS_BANK := Color(0.31, 0.28, 0.19)
const TIGRIS_SKY := Color(0.3, 0.35, 0.38)
const TIGRIS_MIRROR := 0.45
const TIGRIS_GLOSS := 0.2
const TIGRIS_GLINT := 0.1


## The river's water in the Tigris's colours (CityMap._water: the shader, or on a phone the still
## water: silt brown under a glossy top that takes the sky's light at a low angle, no glow of its own
## to wash it out).
static func tigris(mat: Material) -> void:
	if mat is ShaderMaterial:
		(mat as ShaderMaterial).set_shader_parameter("deep", TIGRIS_DEEP)
		(mat as ShaderMaterial).set_shader_parameter("shallow", TIGRIS_SHALLOW)
		(mat as ShaderMaterial).set_shader_parameter("bank", TIGRIS_BANK)
		(mat as ShaderMaterial).set_shader_parameter("sky_tint", TIGRIS_SKY)
		(mat as ShaderMaterial).set_shader_parameter("sky_mirror", TIGRIS_MIRROR)
		(mat as ShaderMaterial).set_shader_parameter("gloss", TIGRIS_GLOSS)
		(mat as ShaderMaterial).set_shader_parameter("spec_grazing", TIGRIS_GLINT)
	elif mat is StandardMaterial3D:
		var still := mat as StandardMaterial3D
		still.albedo_color = Color(0.14, 0.15, 0.1)
		still.roughness = 0.3
		still.metallic_specular = 0.22
		still.emission = Color(0.04, 0.045, 0.03)


## Baghdad's open ground and paving (CityMap._ground, _streets, _sidewalks): the cobbles' scan at its
## own brightness read as white stone in the sun (the square by Al-Qishla, Dec 13): dimmed to the
## dusty buff-grey of the city's worn paving, with more of the dust's stains and sand in the joints.
const GROUND_TINT := Color(0.66, 0.6, 0.51)
const PAVE_DIM := Color(0.8, 0.77, 0.72)
static func ground(set_name: String) -> Material:
	return MapKit.ground(set_name, 3.0, "1k", GROUND_TINT, 0.55, 0.45, Color(0.3, 0.27, 0.23), 1.0)


static func paving_tint(c: Color) -> Color:
	return Color(c.r * PAVE_DIM.r, c.g * PAVE_DIM.g, c.b * PAVE_DIM.b)


## Segments of the named streets, kept in the map's data under `key`.
static func _segs_of(map: Node, names: Array, key: String) -> Array:
	var data: Dictionary = map.data
	if not data.has(key):
		var segs := []
		for s: Dictionary in data["streets"]:
			if names.has(String(s["name"])):
				var pts: Array = s["pts"]
				for i in pts.size() - 1:
					segs.append([Vector2(pts[i][0], pts[i][1]), Vector2(pts[i + 1][0], pts[i + 1][1])])
		data[key] = segs
	return data[key]


## The distance from `p` to the nearest of `segs` and that segment's way (unit).
static func _nearest_seg(segs: Array, p: Vector2) -> Array:
	var best := INF
	var way := Vector2.RIGHT
	for seg: Array in segs:
		var q := Geometry2D.get_closest_point_to_segment(p, seg[0], seg[1])
		var d := q.distance_squared_to(p)
		if d < best:
			best = d
			way = ((seg[1] as Vector2) - (seg[0] as Vector2)).normalized()
	return [sqrt(best), way]


static func _to_mutanabbi(map: Node, p: Vector2) -> float:
	return float(_nearest_seg(_segs_of(map, MUTANABBI, "mutanabbi_segs"), p)[0])


## Keeps a spot from the props drawn later (palms, lamps, clutter).
static func _claim(map: CityMap, p: Vector2) -> void:
	map._prop_spots.append(p)
	var key := Vector2i(floori(p.x / 4.0), floori(p.y / 4.0))
	for gx in range(-1, 2):
		for gz in range(-1, 2):
			var kk := key + Vector2i(gx, gz)
			if not map._props_grid.has(kk):
				map._props_grid[kk] = []
			(map._props_grid[kk] as Array).append(p)


## A picture from the atlas on any flat quad p0..p3 (p0 at the cell's bottom left, p1 bottom right),
## facing `n`.
static func _flat_picture(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, n: Vector3, uv: Rect2) -> void:
	var uvs := [Vector2(uv.position.x, uv.end.y), Vector2(uv.end.x, uv.end.y), Vector2(uv.end.x, uv.position.y), Vector2(uv.position.x, uv.position.y)]
	var ps := PackedVector3Array([p0 + n * 0.008, p1 + n * 0.008, p2 + n * 0.008, p3 + n * 0.008])
	var order: Array = [0, 1, 2, 0, 2, 3] if (ps[1] - ps[0]).cross(ps[2] - ps[0]).dot(n) < 0.0 else [0, 2, 1, 0, 3, 2]
	for k: int in order:
		st.set_normal(n)
		st.set_uv(uvs[k])
		st.add_vertex(ps[k])


## The ground-floor fronts along Mutanabbi Street: each building's wall that faces the street within
## a few metres of its line, [a, e, dir, out, floor_h].
static func _mutanabbi_fronts(map: CityMap, detail: Rect2) -> Array:
	var segs := _segs_of(map, MUTANABBI, "mutanabbi_segs")
	var fronts := []
	if segs.is_empty():
		return fronts
	for b: Dictionary in map.data["buildings"]:
		if String(b.get("kind", "")) not in ["house", "commercial"]:
			continue
		var poly := map._poly(b["poly"])
		if poly.size() < 3:
			continue
		var c := map._centroid(poly)
		if not detail.has_point(c) or _to_mutanabbi(map, c) > 26.0:
			continue
		var floor_h: float = float(b["height"]) / maxi(1, int(b.get("levels", 1)))
		for i in poly.size():
			var a := poly[i]
			var e := poly[(i + 1) % poly.size()]
			var edge := a.distance_to(e)
			if edge < 3.0:
				continue
			var mid := (a + e) * 0.5
			var near := _nearest_seg(segs, mid)
			if float(near[0]) > 7.5:
				continue
			var dir := (e - a) / edge
			if absf(dir.dot(near[1])) < 0.85:
				continue
			var out := Vector2(-dir.y, dir.x)
			if out.dot(mid - c) < 0.0:
				out = -out
			# (The wall must face the street: its line on the outside.)
			if _to_mutanabbi(map, mid + out * 2.0) > float(near[0]):
				continue
			fronts.append([a, e, dir, out, minf(floor_h, 3.8)])
	return fronts


## Mutanabbi Street on clients: wall signs, the book stalls, the cables and banners. Returns
## [fronts, signs, stalls, cables].
static func mutanabbi(map: CityMap, signs: SurfaceTool, stuff: SurfaceTool, detail: Rect2, fronts: Array, stalls: Array) -> Array:
	var hung := 0
	for fr: Array in fronts:
		var a: Vector2 = fr[0]
		var e: Vector2 = fr[1]
		var dir: Vector2 = fr[2]
		var out: Vector2 = fr[3]
		var floor_h: float = fr[4]
		var edge := a.distance_to(e)
		# The shops' signs, flat on the wall over the shutters, one per 4 m or so of front.
		var n := maxi(1, int(edge / 4.2))
		for k in n:
			var m := a + dir * edge * (k + 0.5) / n
			if _hash01(m, 41) < 0.2:
				continue
			var w := minf(edge / n - 0.6, 2.6)
			if w < 1.2:
				continue
			var pick := MUT_SIGNS_AT + int(_hash01(m, 43) * MUT_SIGNS) % MUT_SIGNS
			var p := m + out * 0.06
			_picture(signs, Vector3(p.x, floor_h - 0.5, p.y), Vector3(out.x, 0.0, out.y), w, w * 0.25, _cell(pick))
			hung += 1
		# A street plate at one front in three.
		if _hash01(a, 47) < 0.33:
			var p := a + dir * 0.7 + out * 0.07
			_picture(signs, Vector3(p.x, floor_h + 0.6, p.y), Vector3(out.x, 0.0, out.y), 0.8, 0.2, _cell(ATLAS_COLS * MUT_PLATE_ROW))
	# The books out in front (_mutanabbi_stalls).
	for sl: Array in stalls:
		_book_stall(map, stuff, signs, sl[0], sl[1], sl[2], sl[3], sl[4], sl[5])
	var cables := _street_cables(map, stuff, signs, detail, "Mutanabbi Street", MUT_BANNER_ROW, 9.0, 0.55)
	return [fronts.size(), hung, stalls.size(), cables]


## One stall of books, `len` long along `dir`: a trestle table with books laid on it (kind 0), a
## sheet on the ground covered with books (1), or piles of books with a sheet under them (2).
static func _book_stall(map: CityMap, stuff: SurfaceTool, signs: SurfaceTool, c: Vector2, dir: Vector2, span: float, kind: int, r: float, out := Vector2.ZERO) -> void:
	var side := Vector2(-dir.y, dir.x)
	var none := PackedVector3Array()
	var books := _cell(ATLAS_COLS * BOOKS_ROW + int(r * 37.0) % ATLAS_COLS)
	var spines := _cell(ATLAS_COLS * SPINES_ROW + int(r * 53.0) % ATLAS_COLS)
	var hl := span * 0.5
	var hw := 0.38
	var top := func(y: float, l: float, w: float) -> void:
		var p0 := c - dir * l - side * w
		var p1 := c + dir * l - side * w
		var p2 := c + dir * l + side * w
		var p3 := c - dir * l + side * w
		_flat_picture(signs, Vector3(p0.x, y, p0.y), Vector3(p1.x, y, p1.y), Vector3(p2.x, y, p2.y), Vector3(p3.x, y, p3.y), Vector3.UP, books)
	match kind:
		0:
			# A table: a board on two trestles, a cloth hanging over its front.
			var wood := Color(0.24, 0.15, 0.08) * (0.85 + 0.3 * r)
			_box(map, stuff, none, c, dir, hl, hw, 0.68, 0.72, wood)
			for s: float in [-1.0, 1.0]:
				_box(map, stuff, none, c + dir * s * (hl - 0.15), dir, 0.03, hw - 0.06, 0.0, 0.68, wood * 0.7)
			var cloth := [Color(0.16, 0.24, 0.42), Color(0.45, 0.12, 0.1), Color(0.2, 0.3, 0.2)][int(r * 7.0) % 3] as Color
			var f0 := c - dir * hl + side * (hw + 0.01)
			var f1 := c + dir * hl + side * (hw + 0.01)
			map._quad_facing(stuff, none, Vector3(f0.x, 0.35, f0.y), Vector3(f1.x, 0.35, f1.y), Vector3(f1.x, 0.72, f1.y), Vector3(f0.x, 0.72, f0.y), Vector3(side.x, 0.0, side.y), cloth)
			var b0 := c - dir * hl - side * (hw + 0.01)
			var b1 := c + dir * hl - side * (hw + 0.01)
			map._quad_facing(stuff, none, Vector3(b0.x, 0.35, b0.y), Vector3(b1.x, 0.35, b1.y), Vector3(b1.x, 0.72, b1.y), Vector3(b0.x, 0.72, b0.y), Vector3(-side.x, 0.0, -side.y), cloth)
			top.call(0.725, hl - 0.03, hw - 0.03)
		3:
			# A bookcase stood out on the paving: two uprights, a back, four shelves, the spines out
			# towards the street, more books lying on top.
			var wood := Color(0.3, 0.19, 0.1) * (0.85 + 0.3 * r)
			var o := out if out != Vector2.ZERO else side
			var right := Vector2(o.y, -o.x)
			var rd := RACK_D * 0.5
			for s: float in [-1.0, 1.0]:
				_box(map, stuff, none, c + dir * s * (hl - 0.03), dir, 0.03, rd, 0.0, RACK_H, wood * 0.75)
			_box(map, stuff, none, c - o * (rd - 0.015), dir, hl, 0.015, 0.0, RACK_H, wood * 0.6)
			var shelves := [0.04, 0.44, 0.84, RACK_H - 0.04]
			for y: float in shelves:
				_box(map, stuff, none, c, dir, hl - 0.03, rd, y - 0.02, y + 0.02, wood)
			for k in 3:
				var y0: float = shelves[k] + 0.02
				var y1: float = shelves[k] + 0.36
				var f := c + o * (rd - 0.06)
				var q0 := f - right * (hl - 0.07)
				var q1 := f + right * (hl - 0.07)
				var cell := _cell(ATLAS_COLS * SPINES_ROW + int(r * 53.0 + k * 7.0) % ATLAS_COLS)
				_flat_picture(signs, Vector3(q0.x, y0, q0.y), Vector3(q1.x, y0, q1.y), Vector3(q1.x, y1, q1.y), Vector3(q0.x, y1, q0.y), Vector3(o.x, 0.0, o.y), cell)
			top.call(RACK_H - 0.015, hl - 0.06, rd - 0.04)
		1:
			# A sheet on the paving, the books in rows on it.
			var sheet := Color(0.2, 0.32, 0.5) if r < 0.5 else Color(0.5, 0.5, 0.46)
			var p0 := c - dir * (hl + 0.1) - side * (hw + 0.12)
			var p1 := c + dir * (hl + 0.1) - side * (hw + 0.12)
			var p2 := c + dir * (hl + 0.1) + side * (hw + 0.12)
			var p3 := c - dir * (hl + 0.1) + side * (hw + 0.12)
			map._quad_facing(stuff, none, Vector3(p0.x, 0.02, p0.y), Vector3(p1.x, 0.02, p1.y), Vector3(p2.x, 0.02, p2.y), Vector3(p3.x, 0.02, p3.y), Vector3.UP, sheet)
			top.call(0.035, hl, hw)
		_:
			# Piles of books, two to four, their spines out, on a sheet.
			var sheet := Color(0.42, 0.4, 0.36)
			var p0 := c - dir * hl - side * hw
			var p1 := c + dir * hl - side * hw
			var p2 := c + dir * hl + side * hw
			var p3 := c - dir * hl + side * hw
			map._quad_facing(stuff, none, Vector3(p0.x, 0.02, p0.y), Vector3(p1.x, 0.02, p1.y), Vector3(p2.x, 0.02, p2.y), Vector3(p3.x, 0.02, p3.y), Vector3.UP, sheet)
			var piles := 2 + int(r * 11.0) % 3
			for i in piles:
				var pc := c + dir * (-hl + span * (i + 0.5) / piles) + side * (_hash01(c, i) - 0.5) * 0.3
				var ph := 0.25 + _hash01(pc, 3) * 0.45
				var pw := minf(0.24, span / piles * 0.4)
				var pd := 0.17
				var pdir := dir.rotated((_hash01(pc, 4) - 0.5) * 0.3)
				var pside := Vector2(-pdir.y, pdir.x)
				for sgn: float in [1.0, -1.0]:
					var q0 := pc - pdir * pw * sgn + pside * pd * sgn
					var q1 := pc + pdir * pw * sgn + pside * pd * sgn
					_flat_picture(signs, Vector3(q0.x, 0.0, q0.y), Vector3(q1.x, 0.0, q1.y), Vector3(q1.x, ph, q1.y), Vector3(q0.x, ph, q0.y), Vector3(pside.x * sgn, 0.0, pside.y * sgn), Rect2(spines.position, Vector2(spines.size.x * 0.25, spines.size.y)))
				_box(map, stuff, none, pc, pdir, pw, pd, ph - 0.01, ph, Color(0.3, 0.12, 0.08))
				for sgn: float in [1.0, -1.0]:
					var e0 := pc + pdir * pw * sgn - pside * pd
					var e1 := pc + pdir * pw * sgn + pside * pd
					map._quad_facing(stuff, none, Vector3(e0.x, 0.0, e0.y), Vector3(e1.x, 0.0, e1.y), Vector3(e1.x, ph, e1.y), Vector3(e0.x, ph, e0.y), Vector3(pdir.x * sgn, 0.0, pdir.y * sgn), Color(0.86, 0.82, 0.72))


## Mutanabbi's stalls, the same on the server (their solid boxes, _stall_solids) and on clients
## (drawn, _book_stall): along each shop front a stall every 2 m or so, now and then a gap to walk in
## by; [centre, way, length, kind, r, out] each. Kinds: a trestle table (0), a sheet on the ground
## (1), piles of books (2), a bookcase out on the paving (3: the street's own, and cover a crouched
## man can hide behind: Dec 14, with the stalls drawn only, bullets went through them).
static func _mutanabbi_stalls(map: CityMap, fronts: Array, detail: Rect2) -> Array:
	var out_list := []
	for fr: Array in fronts:
		var a: Vector2 = fr[0]
		var e: Vector2 = fr[1]
		var dir: Vector2 = fr[2]
		var out: Vector2 = fr[3]
		var edge := a.distance_to(e)
		var t := 0.9
		while t < edge - 0.9:
			var p := a + dir * t
			var r := _hash01(p, 51)
			var span := 1.3 + r * 0.6
			if t + span > edge - 0.3:
				break
			if r < 0.2:
				t += 1.4
				continue
			var at := a + dir * (t + span * 0.5) + out * (0.9 + _hash01(p, 52) * 0.5)
			if map._in_building(at) or not detail.has_point(at):
				t += span + 0.5
				continue
			var k := _hash01(p, 53)
			var kind := 0 if k < 0.34 else (1 if k < 0.5 else (2 if k < 0.72 else 3))
			# (By a doorway only a sheet on the ground: the open houses are walked into from the street.)
			if minf(map._door_distance(at), minf(map._door_distance(at + dir * span * 0.5), map._door_distance(at - dir * span * 0.5))) < 1.6:
				kind = 1
			out_list.append([at, dir, span, kind, _hash01(p, 54), out])
			t += span + 0.25 + _hash01(p, 55) * 0.8
	return out_list


## The bookcase's height and depth (metres): above a crouched man's head (1.05).
const RACK_H := 1.3
const RACK_D := 0.45


## Solid boxes for the stalls that stop a bullet: the tables, the piles and the bookcases (a sheet on
## the ground stops nothing). Returns how many.
static func _stall_solids(body: StaticBody3D, stalls: Array) -> int:
	var made := 0
	for sl: Array in stalls:
		var kind: int = sl[3]
		if kind == 1:
			continue
		var c: Vector2 = sl[0]
		var dir: Vector2 = sl[1]
		var span: float = sl[2]
		var size := Vector3(span, 0.74, 0.76)
		if kind == 2:
			size = Vector3(span * 0.9, 0.55, 0.36)
		elif kind == 3:
			size = Vector3(span, RACK_H, RACK_D)
		_solid(body, c, dir, size)
		made += 1
	return made


## A solid box `size` (x along `dir`, y up) standing on the ground at `c`.
static func _solid(body: StaticBody3D, c: Vector2, dir: Vector2, size: Vector3) -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	col.transform = Transform3D(Basis(Vector3.UP, atan2(-dir.y, dir.x)), Vector3(c.x, size.y * 0.5, c.y))
	body.add_child(col)


## Cover down Al-Rasheed (Dec 14, phase 3). Measured with the physics at crouch height (a crouched
## head is 1.05 m), three quarters of its ground in the fighting area had nothing solid within 4 m,
## and one stretch ran 50 m with nothing to hide behind. Now, about every STREET_COVER_STEP metres,
## one side then the other, one of the street's own things: a checkpoint's concrete barriers (two
## scanned blocks end to end across one lane from the kerb, the next one on the other side: the
## chicane Baghdad's checkpoints make), a vendor's
## goods at the kerb (a greengrocer's crates or a seller's table under a sunshade), or a neighbourhood generator at the kerb (the big boxes
## the streets' cables come from). Each solid on the server too; kept STREET_COVER_CLEAR off the
## street's line (the bots' way and the cars'; on the 5-6 m pedestrian stretches only carts, at the
## side, 1.2 m off it), STREET_COVER_JUNCTION past the side streets' edges, off
## doorways, buildings and other props; claimed so the cars, lamps and clutter keep off. Drawn into
## `st` (the street's boxes, no draw call more); the barriers' places into `jersey`. Returns
## [checkpoints, carts, generators].
const STREET_COVER_STEP := 17.0
const STREET_COVER_CLEAR := 3.0
const STREET_COVER_JUNCTION := 2.0
## The barriers are drawn this many times as far as the squares' cover (CityMap.COVER_FAR).
const STREET_COVER_FAR := 1.4
## The vendors' goods at the kerb: the greengrocer's steps of crates and the seller's table under a
## sunshade (our own Blender models, tools/assets/blender/props_cairene.py, CREDITS.md: the boxes
## drawn first were plain blocks), and each one's solid box (x along the street).
const STREET_GOODS := ["cairene_fruit_stand", "cairene_vendor_table"]
const STREET_GOODS_BOX := {"cairene_fruit_stand": Vector3(1.6, 1.0, 0.84), "cairene_vendor_table": Vector3(1.8, 0.95, 0.9)}
static func street_cover(map: CityMap, body: StaticBody3D, st: SurfaceTool, jersey: Array[Transform3D], goods: Dictionary) -> Array:
	var area := Rect2(map.play_centre() - map.play_half(), map.play_half() * 2.0)
	var near := area.grow(30.0)
	var others := []
	for s: Dictionary in map.data["streets"]:
		if String(s["name"]) in RASHEED:
			continue
		var pts: Array = s["pts"]
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			if near.intersects(Rect2(a, Vector2.ZERO).expand(b).grow(1.0)):
				others.append([a, b, float(s["width"]) * 0.5])
	var made := [0, 0, 0]
	var n := 0
	for s: Dictionary in map.data["streets"]:
		if String(s["name"]) not in RASHEED or float(s["width"]) < 5.0:
			continue
		var half := float(s["width"]) * 0.5
		# (The street's narrow pedestrian stretches, 5 to 6 m: only the carts, at the side.)
		var narrow := half < 5.0
		var pts: Array = s["pts"]
		# (Down the line as one: its points are close, most pieces shorter than the step.)
		var t := 3.0 + _hash01(Vector2(pts[0][0], pts[0][1]), 61) * STREET_COVER_STEP * 0.5
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var d := a.distance_to(b)
			if d < 0.01:
				continue
			var dir := (b - a) / d
			var side := Vector2(-dir.y, dir.x)
			while t < d:
				var c := a + dir * t
				var h := _hash01(c, 62)
				t += STREET_COVER_STEP * (0.75 + h * 0.5)
				if not area.has_point(c):
					continue
				n += 1
				var sgn := 1.0 if n % 2 == 0 else -1.0
				var kind := 0 if h < 0.4 else (1 if h < 0.75 else 2)
				if narrow:
					kind = 1
				# (The barriers stand across the lane, a chicane, the cars by the other side: along it,
				# end on, they hid a man only from straight down the street.)
				var hl: float = [0.3, 1.0, 1.35][kind]
				var hw: float = [1.55, 0.55, 0.6][kind]
				var off := STREET_COVER_CLEAR + hw if kind == 0 else half - (0.25 if narrow else 0.4) - hw
				var at := c + side * sgn * off
				var ok := true
				for q: Vector2 in [at, at + dir * hl, at - dir * hl, at + side * sgn * hw]:
					if map._in_building(q) or map._by_a_prop(q, 2.0) or map.in_no_combat(Vector3(q.x, 0.0, q.y)):
						ok = false
						break
					for o: Array in others:
						var g := Geometry2D.get_closest_point_to_segment(q, o[0], o[1])
						if g.distance_to(q) < float(o[2]) + STREET_COVER_JUNCTION:
							ok = false
							break
					if not ok:
						break
				if not ok or minf(map._door_distance(at), minf(map._door_distance(at + dir * hl), map._door_distance(at - dir * hl))) < 2.4:
					continue
				var turn := (_hash01(c, 63) - 0.5) * 0.1
				var way := dir.rotated(turn)
				match kind:
					0:
						var across := Vector2(-way.y, way.x)
						_solid(body, at, across, Vector3(3.1, 1.1, 0.6))
						var basis := Basis(Vector3.UP, atan2(-across.y, across.x))
						for k: float in [-0.78, 0.78]:
							var p := at + across * k
							jersey.append(Transform3D(basis.rotated(Vector3.UP, (_hash01(p, 64) - 0.5) * 0.06), Vector3(p.x, 0.0, p.y)))
					1:
						# (Faced to the street; the model's long side along its X, its front to +Z.)
						var model: String = STREET_GOODS[int(_hash01(c, 65) * 100.0) % STREET_GOODS.size()]
						_solid(body, at, way, STREET_GOODS_BOX[model])
						var x := way * -sgn
						var xf := Transform3D(Basis(Vector3(x.x, 0.0, x.y), Vector3.UP, Vector3(-x.y, 0.0, x.x)), Vector3(at.x, 0.0, at.y))
						if not goods.has(model):
							goods[model] = []
						(goods[model] as Array).append(xf)
					_:
						_solid(body, at, way, Vector3(2.7, 1.65, 1.2))
						if st:
							_generator(map, st, at, way, h)
				made[kind] += 1
				for k: float in [-1.0, 0.0, 1.0]:
					_claim(map, at + way * k * hl + side * sgn * k * (hw if kind == 0 else 0.0))
			t -= d
	return made


## A neighbourhood generator at the kerb (2.7 m by 1.2, 1.65 high): a weathered steel housing on
## its skid, louvred panels down both sides, a door at the end and its exhaust stack.
static func _generator(map: CityMap, st: SurfaceTool, c: Vector2, dir: Vector2, r: float) -> void:
	var none := PackedVector3Array()
	var side := Vector2(-dir.y, dir.x)
	var paint := [Color(0.34, 0.38, 0.32), Color(0.62, 0.58, 0.48), Color(0.3, 0.33, 0.36)][int(r * 11.0) % 3] as Color
	_box(map, st, none, c, dir, 1.35, 0.6, 0.0, 0.14, Color(0.12, 0.12, 0.12))
	_box(map, st, none, c, dir, 1.3, 0.55, 0.14, 1.6, paint)
	_box(map, st, none, c, dir, 1.32, 0.57, 1.6, 1.65, paint * 0.8)
	# the louvres: slats down both sides' two panels, dark between
	for s: float in [-1.0, 1.0]:
		for k in 2:
			var pc := c + dir * (k - 0.5) * 1.15 + side * s * 0.555
			_box(map, st, none, pc, dir, 0.42, 0.008, 0.45, 1.3, Color(0.06, 0.06, 0.06))
			for j in 6:
				var y := 0.5 + j * 0.135
				_box(map, st, none, pc + side * s * 0.02, dir, 0.4, 0.02, y, y + 0.05, paint * 0.9)
	# dirt and rust low on the housing, the control box with its red light
	_box(map, st, none, c, dir, 1.305, 0.555, 0.14, 0.32, paint * 0.55)
	_box(map, st, none, c - dir * 1.31 + side * 0.2, side, 0.22, 0.02, 0.9, 1.35, Color(0.15, 0.15, 0.15))
	_box(map, st, none, c - dir * 1.335 + side * 0.28, side, 0.03, 0.01, 1.22, 1.27, Color(0.85, 0.08, 0.05))
	_box(map, st, none, c + dir * 1.31, side, 0.4, 0.01, 0.25, 1.45, paint * 0.75)
	_box(map, st, none, c - dir * 0.95 + side * 0.25, dir, 0.06, 0.06, 1.65, 2.15, Color(0.15, 0.13, 0.12))


## Cables (and now and then a banner from `banner_row`) across a named street, a crossing every
## `step` metres, from the walls on both sides. Returns how many cables.
static func _street_cables(map: CityMap, st: SurfaceTool, signs: SurfaceTool, detail: Rect2, street_name: String, banner_row: int, step: float, banner_odds: float) -> int:
	var count := 0
	var banners := 0
	for s: Dictionary in map.data["streets"]:
		if String(s["name"]) != street_name:
			continue
		var pts: Array = s["pts"]
		var carry := 3.0
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var d := a.distance_to(b)
			if d < 1.0:
				continue
			var dir := (b - a) / d
			var side := Vector2(-dir.y, dir.x)
			var t := carry
			while t < d:
				var m := a + dir * t
				t += step
				if not detail.has_point(m):
					continue
				var ends: Array[Vector2] = []
				for sgn: float in [-1.0, 1.0]:
					var reach := 8.0
					for k in range(3, 12):
						if map._in_building(m + side * sgn * float(k)):
							reach = float(k) - 0.3
							break
					ends.append(m + side * sgn * reach)
				var r := _hash01(m, 61)
				for j in 1 + int(r * 3.0) % 2:
					var off := dir * (j * 0.5 - 0.25)
					_cable(st, Vector3(ends[0].x + off.x, 5.2 + _hash01(m, 62 + j) * 1.2, ends[0].y + off.y),
						Vector3(ends[1].x + off.x, 5.2 + _hash01(m, 66 + j) * 1.2, ends[1].y + off.y), CABLE_SAG * (0.5 + r))
					count += 1
				var w := minf(7.0, ends[0].distance_to(ends[1]) - 1.5)
				if r < banner_odds and signs and w > 3.5:
					var c := (ends[0] + ends[1]) * 0.5
					var y := 4.4 + r
					_picture(signs, Vector3(c.x, y, c.y), Vector3(dir.x, 0.0, dir.y), w, w / 8.0, _cell(ATLAS_COLS * banner_row + 2 * (banners % 2), 2), true)
					banners += 1
					for sgn: float in [-1.0, 1.0]:
						var corner := c + side * sgn * w * 0.5
						var wall := ends[0] if sgn < 0.0 else ends[1]
						for dy: float in [w / 16.0, -w / 16.0]:
							_cable(st, Vector3(corner.x, y + dy, corner.y), Vector3(wall.x, y + dy + 0.3, wall.y), 0.1)
			carry = t - d
	return count


## The quay along the river's bank round the fighting area: [a, b, out] pieces of the water's edge
## (out: away from the water), without the bits under a bridge or a building on the bank.
static func _quay_runs(map: CityMap, rect: Rect2) -> Array:
	var bridges := []
	for s: Dictionary in map.data["streets"]:
		if String(s["name"]).contains("Bridge") or String(s.get("name_ar", "")).contains("جسر"):
			var pts: Array = s["pts"]
			for i in pts.size() - 1:
				bridges.append([Vector2(pts[i][0], pts[i][1]), Vector2(pts[i + 1][0], pts[i + 1][1])])
	var runs := []
	for w: Dictionary in map.data.get("water", []):
		if w.get("sea", false):
			continue
		var poly := map._poly(w["poly"])
		for i in poly.size():
			var a := poly[i]
			var b := poly[(i + 1) % poly.size()]
			var d := a.distance_to(b)
			if d < 0.5 or d > 400.0:
				continue
			var dir := (b - a) / d
			var out := Vector2(-dir.y, dir.x)
			if Geometry2D.is_point_in_polygon((a + b) * 0.5 + out * 0.8, poly):
				out = -out
			# Cut into 1 m steps, kept where all is right.
			var t := 0.0
			var start := -1.0
			while t <= d:
				var p := a + dir * t + out * QUAY_IN
				var ok := rect.has_point(p) and not map._in_building(p) and not map._in_building(p + out * 1.0)
				if ok:
					for seg: Array in bridges:
						if Geometry2D.get_closest_point_to_segment(p, seg[0], seg[1]).distance_to(p) < BRIDGE_CLEAR:
							ok = false
							break
				if ok and start < 0.0:
					start = t
				if (not ok or t + 1.0 > d) and start >= 0.0:
					var end := t if ok else t - 1.0
					if end - start >= 2.0:
						runs.append([a + dir * start, a + dir * end, out])
					start = -1.0
				t += 1.0
	return runs


## The quay's wall and railing (collision on the server too) along the runs, gaps for the steps.
## Returns its length in metres.
static func quay(map: CityMap, st: SurfaceTool, body: StaticBody3D, runs: Array, walk: SurfaceTool = null, wall: SurfaceTool = null) -> float:
	var none := PackedVector3Array()
	# (The walk in the pavements' own paving and the wall in the old brick, when given: flat paint
	# read as a grey-lilac strip and a cardboard wall, Dec 13.)
	if walk == null:
		walk = st
	if wall == null:
		wall = st
	var brick := Color(0.9, 0.9, 0.9, 1.0)
	var total := 0.0
	var walked := 0.0
	for run: Array in runs:
		var a: Vector2 = run[0]
		var b: Vector2 = run[1]
		var out: Vector2 = run[2]
		var d := a.distance_to(b)
		var dir := (b - a) / d
		# The walk: paved from just in from the bank's line out to the wall, a step up from the
		# ground (it collides: one box a run).
		if st:
			var k0 := a + out * QUAY_IN
			var k1 := b + out * QUAY_IN
			var j0 := a - out * (QUAY_OUT - 0.1)
			var j1 := b - out * (QUAY_OUT - 0.1)
			map._quad_facing(walk, none, Vector3(k0.x, QUAY_WALK, k0.y), Vector3(k1.x, QUAY_WALK, k1.y), Vector3(j1.x, QUAY_WALK, j1.y), Vector3(j0.x, QUAY_WALK, j0.y), Vector3.UP, Color(0.28, 0.25, 0.2))
			map._quad_facing(wall, none, Vector3(k0.x, 0.0, k0.y), Vector3(k1.x, 0.0, k1.y), Vector3(k1.x, QUAY_WALK, k1.y), Vector3(k0.x, QUAY_WALK, k0.y), Vector3(out.x, 0.0, out.y), brick * 0.75 if wall != st else STONE * 0.7)
		if body:
			var wshape := CollisionShape3D.new()
			var wbox := BoxShape3D.new()
			wbox.size = Vector3(d, QUAY_WALK, QUAY_OUT + QUAY_IN)
			wshape.shape = wbox
			var wmid := (a + b) * 0.5 + out * (QUAY_IN - QUAY_OUT) * 0.5
			wshape.transform = Transform3D(Basis(Vector3.UP, atan2(-dir.y, dir.x)), Vector3(wmid.x, QUAY_WALK * 0.5, wmid.y))
			body.add_child(wshape)
		# Pieces between the gaps.
		var t := 0.0
		while t < d:
			var into := fmod(walked + t, QUAY_GAP_EVERY)
			var room := QUAY_GAP_EVERY - into
			var piece := minf(room - QUAY_GAP, d - t)
			if into > QUAY_GAP_EVERY - QUAY_GAP:
				t += room
				continue
			if piece < 0.6:
				t += maxf(room, 0.6)
				continue
			var p0 := a + dir * t - out * QUAY_OUT
			var p1 := a + dir * (t + piece) - out * QUAY_OUT
			var mid := (p0 + p1) * 0.5
			total += piece
			# The stone wall: its top, both faces, a darker band where the water washed it.
			_box(map, wall, none, mid, dir, piece * 0.5, 0.18, 0.0, QUAY_WALK + QUAY_WALL, (brick if wall != st else STONE) * (0.9 + 0.15 * _hash01(mid, 71)))
			if st:
				var w0 := p0 - out * 0.19
				var w1 := p1 - out * 0.19
				map._quad_facing(st, none, Vector3(w0.x, 0.0, w0.y), Vector3(w1.x, 0.0, w1.y), Vector3(w1.x, 0.42, w1.y), Vector3(w0.x, 0.42, w0.y), Vector3(-out.x, 0.0, -out.y), STONE * 0.5)
				# The railing: posts every 2 m, a top rail and a middle one.
				var posts := maxi(1, roundi(piece / 2.0))
				for k in posts + 1:
					var q := p0.lerp(p1, float(k) / posts)
					_box(map, st, none, q, dir, 0.035, 0.035, QUAY_WALK + QUAY_WALL, QUAY_WALK + QUAY_RAIL, IRON)
				_box(map, st, none, mid, dir, piece * 0.5, 0.03, QUAY_WALK + QUAY_RAIL - 0.05, QUAY_WALK + QUAY_RAIL, IRON)
				_box(map, st, none, mid, dir, piece * 0.5, 0.015, QUAY_WALK + QUAY_WALL + 0.25, QUAY_WALK + QUAY_WALL + 0.28, IRON)
			if body:
				var shape := CollisionShape3D.new()
				var box := BoxShape3D.new()
				box.size = Vector3(piece, QUAY_WALK + QUAY_RAIL, 0.36)
				shape.shape = box
				shape.transform = Transform3D(Basis(Vector3.UP, atan2(-dir.y, dir.x)), Vector3(mid.x, (QUAY_WALK + QUAY_RAIL) * 0.5, mid.y))
				body.add_child(shape)
			t += piece + QUAY_GAP
		walked += d
	return total


## Along the quay on its land side: benches looking out at the river, lamps between them; on the
## water below, wooden boats moored now and then. Returns [benches, lamps, boats].
static func corniche(map: CityMap, st: SurfaceTool, runs: Array) -> Array:
	var none := PackedVector3Array()
	var benches := 0
	var lamps := 0
	var boats := 0
	var n := 0
	var water := []
	for w: Dictionary in map.data.get("water", []):
		water.append(map._poly(w["poly"]))
	var wet := func(p: Vector2) -> bool:
		for poly: PackedVector2Array in water:
			if Geometry2D.is_point_in_polygon(p, poly):
				return true
		return false
	for run: Array in runs:
		var a: Vector2 = run[0]
		var b: Vector2 = run[1]
		var out: Vector2 = run[2]
		var d := a.distance_to(b)
		var dir := (b - a) / d
		var t := 2.0
		while t < d - 1.0:
			var at := a + dir * t
			t += 6.5
			n += 1
			var r := _hash01(at, 81)
			# Bench, bench, lamp, along the walk; a boat on every fourth below.
			if n % 3 != 0:
				# A bench: slats, a back, two iron ends; its back to the town.
				var bc := at + out * 1.6
				if map._in_building(bc) or map._in_building(bc + out * 1.0):
					continue
				var wood := Color(0.48, 0.33, 0.2) * (0.85 + 0.25 * r)
				_box(map, st, none, bc, dir, 0.85, 0.22, 0.42, 0.47, wood)
				var bk := bc + out * 0.24
				map._quad_facing(st, none, Vector3(bk.x - dir.x * 0.85, 0.55, bk.y - dir.y * 0.85), Vector3(bk.x + dir.x * 0.85, 0.55, bk.y + dir.y * 0.85),
					Vector3(bk.x + dir.x * 0.85, 0.85, bk.y + dir.y * 0.85), Vector3(bk.x - dir.x * 0.85, 0.85, bk.y - dir.y * 0.85), Vector3(-out.x, 0.0, -out.y), wood)
				for s: float in [-0.78, 0.78]:
					_box(map, st, none, bc + dir * s + out * 0.03, dir, 0.03, 0.25, 0.0, 0.5, IRON)
					_box(map, st, none, bc + dir * s + out * 0.24, dir, 0.03, 0.02, 0.5, 0.88, IRON)
				_claim(map, bc)
				benches += 1
			else:
				# A lamp: a dark pole, its arm out over the walk, the lantern.
				var lc := at + out * 0.9
				if map._in_building(lc):
					continue
				_box(map, st, none, lc, dir, 0.07, 0.07, 0.0, 4.4, IRON)
				_box(map, st, none, lc, dir, 0.12, 0.12, 0.0, 0.5, IRON * 0.8)
				var arm := lc - out * 0.6
				_box(map, st, none, (lc + arm) * 0.5, out, 0.3, 0.03, 4.3, 4.36, IRON)
				_box(map, st, none, arm, dir, 0.16, 0.16, 3.95, 4.3, Color(0.95, 0.92, 0.8))
				_box(map, st, none, arm, dir, 0.2, 0.2, 4.3, 4.38, IRON)
				_claim(map, lc)
				lamps += 1
			if n % 4 == 1:
				var bc := at - out * (QUAY_OUT + 2.4 + r * 1.5)
				if wet.call(bc) and wet.call(bc + dir * 3.0) and wet.call(bc - dir * 3.0):
					_boat(map, st, bc, dir.rotated((r - 0.3) * 0.4), r)
					boats += 1
	return [benches, lamps, boats]


## A wooden river boat, 5.5 m long: a pointed bow, a square stern, its sides painted, a floor and a
## thwart inside, its keel just under the water.
static func _boat(map: CityMap, st: SurfaceTool, c: Vector2, dir: Vector2, r: float) -> void:
	var none := PackedVector3Array()
	var side := Vector2(-dir.y, dir.x)
	var paint: Color = [Color(0.92, 0.9, 0.84), Color(0.2, 0.42, 0.62), Color(0.24, 0.44, 0.3), Color(0.62, 0.22, 0.16)][int(r * 13.0) % 4]
	var stripe: Color = [Color(0.2, 0.36, 0.62), Color(0.92, 0.9, 0.84), Color(0.85, 0.7, 0.2)][int(r * 29.0) % 3]
	var wood := Color(0.42, 0.3, 0.18)
	var y_top := 0.62
	var y_low := -0.05
	# The gunwale outline and the narrower bottom under it.
	var top: Array[Vector2] = [c + dir * 2.9, c + dir * 1.6 + side * 0.82, c - dir * 2.5 + side * 0.72, c - dir * 2.6 + side * 0.55,
		c - dir * 2.6 - side * 0.55, c - dir * 2.5 - side * 0.72, c + dir * 1.6 - side * 0.82]
	var low: Array[Vector2] = []
	for p: Vector2 in top:
		low.append(c + (p - c) * 0.72)
	for i in top.size():
		var j := (i + 1) % top.size()
		var o := (((top[i] + top[j]) * 0.5) - c).normalized()
		var p0 := Vector3(low[i].x, y_low, low[i].y)
		var p1 := Vector3(low[j].x, y_low, low[j].y)
		var p2 := Vector3(top[j].x, y_top, top[j].y)
		var p3 := Vector3(top[i].x, y_top, top[i].y)
		map._quad_facing(st, none, p0, p1, p2, p3, Vector3(o.x, 0.2, o.y).normalized(), paint)
		# The stripe under the gunwale.
		var s0 := p3.lerp(p0, 0.18)
		var s1 := p2.lerp(p1, 0.18)
		var on := Vector3(o.x, 0.0, o.y) * 0.01
		map._quad_facing(st, none, s0 + on, s1 + on, p2 + on, p3 + on, Vector3(o.x, 0.2, o.y).normalized(), stripe)
	# The floor inside, low, and a thwart across the middle.
	for i in range(1, top.size() - 1):
		var f0 := c + (low[0] - c) * 0.95
		var f1 := c + (low[i] - c) * 0.95
		var f2 := c + (low[i + 1] - c) * 0.95
		_paint_tri(st, Vector3(f0.x, 0.12, f0.y), Vector3(f1.x, 0.12, f1.y), Vector3(f2.x, 0.12, f2.y), Vector3.UP, wood * 0.8)
	_box(map, st, none, c, side, 0.7, 0.12, 0.38, 0.43, wood)
	_box(map, st, none, c - dir * 1.6, side, 0.6, 0.12, 0.38, 0.43, wood)


# --- Shops half open ----------------------------------------------------------------------------

## Al-Rasheed's and Mutanabbi Street's shops with their roller shutter half up (part 7, Dec 14):
## the glass under it shows the shelves of goods the openings' shader draws behind every shop pane
## in Baghdad (CityMap._openings_material, shop_goods), the shutter's slats over the top of the bay,
## its bottom bar, its side guides and its box. Only bays whose shutter comes down in a hostile
## quarter alone (their number RAISED_FROM or more of CityMap.SHUT_BY_MOOD's hundred), so a shutter
## never stands down in front of one; and everything within RAISED_DEPTH of the glass, behind the
## shut shutters' slats (CityMap.shutter_bays: 0.06 out). Nothing to walk into: no collision.
## One mesh for the lot (about 2 thousand triangles): cut into 128 m squares drawn to 150 m as the
## shutters are, Mutanabbi Street's views drew 8 to 10 more calls for them (Dec 14); whole, one.
const RAISED_FROM := 86
const RAISED_DEPTH := 0.054
const RAISED_PAINT := [Color(0.5, 0.51, 0.5), Color(0.24, 0.36, 0.29), Color(0.22, 0.31, 0.41), Color(0.4, 0.29, 0.21), Color(0.46, 0.44, 0.4)]


static func raised_shutters(map: CityMap) -> int:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# (Each bay's building for the shelling: its shutter comes down with it, CityMap.collapse.)
	st.set_custom_format(0, SurfaceTool.CUSTOM_R_FLOAT)
	var raised := 0
	for bay: Array in map.shutter_bays:
		if int(bay[3]) < RAISED_FROM:
			continue
		var xf: Transform3D = bay[1]
		var size: Vector2 = CityMap.SHUTTERS[int(bay[0])][1]
		var right := xf.basis.x.normalized()
		var out := xf.basis.z.normalized()
		var w := xf.basis.x.length() * size.x
		var gh := xf.basis.y.length() * size.y
		var wall := xf.origin - out * 0.06
		st.set_custom(0, Color(float(int(bay[4]) + 1) if bay.size() > 4 else 0.0, 0.0, 0.0, 0.0))
		var r := _hash01(Vector2(wall.x, wall.z), 31)
		_raised(st, wall, right, out, w, gh, 0.35 + r * 0.27, RAISED_PAINT[int(_hash01(Vector2(wall.x, wall.z), 37) * RAISED_PAINT.size()) % RAISED_PAINT.size()])
		raised += 1
	# (_quad winds its faces the other way round from Godot's front: drawn both sides, as the
	# street's other paint. The souq bays' shader: the StandardMaterial3D it was, brought down with
	# its building.)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://scenes/maps/souq_shops.gdshader")
	mat.set_shader_parameter("roughness", 0.6)
	mat.set_shader_parameter("metallic", 0.25)
	if raised > 0:
		var mi := MeshInstance3D.new()
		mi.name = "BaghdadRaisedShutters"
		mi.mesh = st.commit()
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		map.add_child(mi)
	map.set_meta("baghdad_raised_shutters", {"bays": raised})
	return raised


## One bay's shutter rolled up to `up` of its height: its foot at `wall` (on the glass, y 0.12 the
## glass's bottom), `right` along it, `out` from the wall, `w` wide, glass `gh` tall.
static func _raised(st: SurfaceTool, wall: Vector3, right: Vector3, out: Vector3, w: float, gh: float, up: float, paint: Color) -> void:
	var top := wall.y + gh
	var foot := top - gh * up
	var half := w * 0.5 + 0.03
	# (The glass is 0.03 out of the wall: the slats clear of it.)
	var o := out * (RAISED_DEPTH * 0.84)
	# The slats: bands 0.075 m, every other one a shade darker, each with a light lip on its top.
	var y := foot
	var k := 0
	while y < top - 0.001:
		var y1 := minf(top, y + 0.075)
		var c := paint * (0.86 if k % 2 == 0 else 1.0)
		_quad(st, wall + o - right * half + Vector3.UP * (y - wall.y), wall + o + right * half + Vector3.UP * (y - wall.y),
			wall + o + right * half + Vector3.UP * (y1 - wall.y), wall + o - right * half + Vector3.UP * (y1 - wall.y), out, c)
		y = y1
		k += 1
	# The bottom bar, a little proud of the slats, its underside darker; and a handle's shadow.
	var ob := out * RAISED_DEPTH
	var bar := paint * 0.62
	_quad(st, wall + ob - right * half + Vector3.UP * (foot - wall.y - 0.05), wall + ob + right * half + Vector3.UP * (foot - wall.y - 0.05),
		wall + ob + right * half + Vector3.UP * (foot - wall.y + 0.03), wall + ob - right * half + Vector3.UP * (foot - wall.y + 0.03), out, bar)
	_quad(st, wall + o - right * half + Vector3.UP * (foot - wall.y - 0.05), wall + o + right * half + Vector3.UP * (foot - wall.y - 0.05),
		wall + ob + right * half + Vector3.UP * (foot - wall.y - 0.05), wall + ob - right * half + Vector3.UP * (foot - wall.y - 0.05), Vector3.DOWN, bar * 0.6)
	# The side guides, the full height of the bay, dark steel.
	var guide := Color(0.2, 0.21, 0.21)
	for s: float in [-1.0, 1.0]:
		var e0 := right * s * half
		var e1 := right * s * (half + 0.05)
		_quad(st, wall + ob + e0, wall + ob + e1, wall + ob + e1 + Vector3.UP * gh, wall + ob + e0 + Vector3.UP * gh, out, guide)
	# The box the shutter rolls into, over the bay.
	var boxc := paint * 0.75
	_quad(st, wall + ob - right * (half + 0.05) + Vector3.UP * gh, wall + ob + right * (half + 0.05) + Vector3.UP * gh,
		wall + ob + right * (half + 0.05) + Vector3.UP * (gh + 0.16), wall + ob - right * (half + 0.05) + Vector3.UP * (gh + 0.16), out, boxc)
	_quad(st, wall - right * (half + 0.05) + Vector3.UP * gh, wall + right * (half + 0.05) + Vector3.UP * gh,
		wall + ob + right * (half + 0.05) + Vector3.UP * gh, wall + ob - right * (half + 0.05) + Vector3.UP * gh, Vector3.DOWN, boxc * 0.55)


# --- The far city, leaner ------------------------------------------------------------------------

## Baghdad's proxies (CityMap._proxies: each building as a plain prism past the detail distance) with
## less in them (part 8, Dec 14): 36% of a street view's triangles down Mutanabbi Street on the low
## tier were the proxies (288 of 792 thousand). Two cuts, neither seen from the street or the plane:
## - each outline's corners that stand less than LEAN_CORNER off the line between their neighbours
##   dropped (OSM's footprints of the old city have many, a few centimetres off a straight wall);
## - a proxy's wall against a neighbour's wall (back to back, LEAN_GAP apart: both are inset
##   PROXY_INSET) at least as tall and from as low left out: the old city is built wall to wall.
## Into `chunks` (CityMap's SKY_SLICES SurfaceTools by slice); returns how many proxies.
const LEAN_CORNER := 0.3
const LEAN_GAP := 0.8
static func lean_proxies(map: CityMap, chunks: Dictionary, _windows: Vector4, bay: float, rims := {}) -> int:
	var items := []
	var corners_in := 0
	var corners_out := 0
	for key: String in map._proxy_jobs:
		var centre: Vector3 = map._proxy_centres.get(key, Vector3.INF)
		if not centre.is_finite():
			continue
		for job: Array in map._proxy_jobs[key]:
			var poly: PackedVector2Array = job[0]
			if Geometry2D.is_polygon_clockwise(poly):
				poly = poly.duplicate()
				poly.reverse()
			var best := PackedVector2Array()
			for p: PackedVector2Array in Geometry2D.offset_polygon(poly, -CityMap.PROXY_INSET):
				if absf(map._area(p)) > absf(map._area(best)):
					best = p
			if best.size() < 3:
				continue
			if Geometry2D.is_polygon_clockwise(best):
				best.reverse()
			corners_in += best.size()
			best = _lean_ring(best)
			corners_out += best.size()
			var y1 := maxf(float(job[2]) - CityMap.PROXY_INSET, float(job[1]) + 0.5)
			items.append([best, float(job[1]), y1, job[3], job[4], Vector2(centre.x, centre.z), centre.y, int(job[5]) if job.size() > 5 else -1])
	# Every wall's middle in 1 m cells: [item, edge, middle, direction, length].
	var cells := {}
	for i in items.size():
		var ring: PackedVector2Array = items[i][0]
		for k in ring.size():
			var a := ring[k]
			var b := ring[(k + 1) % ring.size()]
			var l := a.distance_to(b)
			if l < 0.5:
				continue
			var m := (a + b) * 0.5
			(cells.get_or_add(Vector2i(floori(m.x), floori(m.y)), []) as Array).append([i, k, m, (b - a) / l, l])
	var hidden := {}
	var walls := 0
	var hid := 0
	for cell: Vector2i in cells:
		for e: Array in cells[cell]:
			walls += 1
			var me: Array = items[e[0]]
			var found := false
			for dx in range(-1, 2):
				for dz in range(-1, 2):
					for f: Array in cells.get(cell + Vector2i(dx, dz), []):
						if f[0] == e[0] or (f[2] as Vector2).distance_to(e[2]) > LEAN_GAP or (f[3] as Vector2).dot(e[3]) > -0.97 \
								or absf(float(f[4]) - float(e[4])) > 0.25 * maxf(float(f[4]), float(e[4])):
							continue
						var other: Array = items[f[0]]
						if float(other[2]) >= float(me[2]) - 0.2 and float(other[1]) <= float(me[1]) + 0.2:
							found = true
							break
					if found:
						break
				if found:
					break
			if found:
				(hidden.get_or_add(e[0], {}) as Dictionary)[e[1]] = true
				hid += 1
	var made := 0
	for i in items.size():
		var it: Array = items[i]
		var best: PackedVector2Array = it[0]
		var key_s := posmod(floori((map._centroid(best).angle() + PI) / TAU * CityMap.SKY_SLICES), CityMap.SKY_SLICES)
		if not chunks.has(key_s):
			for into: Dictionary in [chunks, rims]:
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				st.set_custom_format(0, SurfaceTool.CUSTOM_R_FLOAT)
				into[key_s] = st
		CityMap._fall_tag(chunks[key_s], rims[key_s], int(it[7]))
		map._sky_prism(chunks[key_s], best, it[1], it[2], it[3], bay if it[4] else 0.0, CityMap.SKY_FLOOR, it[5], it[6], true, hidden.get(i, {}), rims[key_s])
		made += 1
	map.set_meta("baghdad_lean_proxies", {"proxies": made, "corners": [corners_in, corners_out], "walls": walls, "hidden_walls": hid})
	return made


## `ring` (counter-clockwise) without the corners that stand less than LEAN_CORNER off the line
## between their neighbours (again until none does), never under three.
static func _lean_ring(ring: PackedVector2Array) -> PackedVector2Array:
	var r := ring
	var changed := true
	while changed and r.size() > 3:
		changed = false
		for i in r.size():
			var a := r[(i - 1 + r.size()) % r.size()]
			var b := r[i]
			var c := r[(i + 1) % r.size()]
			var q := Geometry2D.get_closest_point_to_segment(b, a, c)
			if q.distance_to(b) < LEAN_CORNER:
				r = r.duplicate()
				r.remove_at(i)
				changed = true
				break
	return r
