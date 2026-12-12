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
				_arch(st, a, dir, out, s, ARCH_W, 0.0, 2.3, dark)
				_arch(st, a, dir, out, s, ARCH_W, 4.4, 2.2, dark)
			else:
				# One tall niche to a bay, a small window high in it.
				_arch(st, a, dir, out, s, ARCH_W, 0.6, 4.6, dark)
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
static func _arch(st: SurfaceTool, a: Vector2, dir: Vector2, out: Vector2, s: float, w: float, y0: float, rise: float, col: Color) -> void:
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
	for j in pts.size():
		var p := pts[j]
		var q := pts[(j + 1) % pts.size()]
		var tri: Array[Vector3] = [to3.call(mid), to3.call(p), to3.call(q)]
		if (tri[1] - tri[0]).cross(tri[2] - tri[0]).dot(n3) > 0.0:
			tri = [tri[0], tri[2], tri[1]]
		for v in tri:
			st.set_color(col)
			st.set_normal(n3)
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
			var mi := MeshInstance3D.new()
			mi.name = e[2]
			mi.mesh = (e[0] as SurfaceTool).commit()
			mi.material_override = e[1]
			map.add_child(mi)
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
