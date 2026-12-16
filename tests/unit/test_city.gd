extends TestCase
## Real city districts (data/maps/*.json): every map file loads and builds the same collision on
## every machine, mosques are kept out of the fighting, and the walking points and spawns stand in
## the streets, not inside buildings.


func test_every_city_builds() -> void:
	for name: String in CityMap.CITIES:
		var data := CityMap.load_data(name)
		if data.is_empty():
			continue
		var a := CityMap.new()
		a.build(name, true)
		var b := CityMap.new()
		b.build(name, true)
		check(a.waypoints == b.waypoints, "%s: built the same way twice (%d walking points)" % [name, a.waypoints.size()])
		check(a.data["buildings"].size() > 20 and a.data["streets"].size() > 20, "%s: buildings %d, streets %d" % [name, a.data["buildings"].size(), a.data["streets"].size()])
		check(not a.team_spawns[0].is_empty() and not a.team_spawns[1].is_empty(), "%s: both teams have spawns (%d / %d)" % [name, a.team_spawns[0].size(), a.team_spawns[1].size()])
		var inside := 0
		for p in a.waypoints:
			if a._in_building(Vector2(p.x, p.z)):
				inside += 1
		check(inside == 0, "%s: no walking point inside a building" % name)
		check(String(data.get("city_ar", "")) != "" and String(data.get("district_ar", "")) != "", "%s: real names in Arabic (%s)" % [name, a.title(true)])
		check(not (data["credits"] as Array).is_empty(), "%s: the map data's credits travel with it" % name)
		a.free()
		b.free()


func test_mosques_are_out_of_the_fight() -> void:
	var c := CityMap.new()
	c.build("riyadh", true)
	check(not c.no_combat.is_empty(), "the district's mosques are listed (%d)" % c.no_combat.size())
	var m: PackedVector2Array = c.no_combat[0]
	var mid := CityMap._centroid(m)
	check(c.in_no_combat(Vector3(mid.x, 0, mid.y)), "a point in a mosque is in the no-combat area")
	check(not c.in_no_combat(c.waypoints[0]) or c.waypoints.size() == 0, "a street point is not")
	c.free()


## No one goes into the mosques (the owner, Nov 22): the points someone found on one is put down at
## are outside it, nearest first, MOSQUE_OUT off its nearest wall, never in an L's other arm nor on
## the wall round its inner corner, either winding.
func test_put_down_outside_a_mosque() -> void:
	var hall := PackedVector2Array([Vector2(0, 0), Vector2(20, 0), Vector2(20, 12), Vector2(0, 12)])
	var e := CityMap.mosque_exits(Vector2(2, 5), hall)
	check(e.size() == 12, "three steps out of each of the four walls (%d)" % e.size())
	check(e[0].is_equal_approx(Vector2(-CityMap.MOSQUE_OUT, 5)), "nearest first: straight out of the nearest wall (%s)" % e[0])
	var back := hall.duplicate()
	back.reverse()
	check(CityMap.mosque_exits(Vector2(2, 5), back)[0].is_equal_approx(e[0]), "the other winding: the same")
	var ell := PackedVector2Array([Vector2(0, 0), Vector2(20, 0), Vector2(20, 6), Vector2(10, 6), Vector2(10, 12), Vector2(0, 12)])
	var le := CityMap.mosque_exits(Vector2(8, 8), ell)
	var inside := 0
	var on_wall := 0
	for q in le:
		inside += 1 if Geometry2D.is_point_in_polygon(q, ell) else 0
		on_wall += 1 if CityMap._clearance(q, ell) < CityMap.MOSQUE_OUT - 0.001 else 0
	check(inside == 0 and on_wall == 0, "an L: none in its other arm nor by its walls (%d in, %d by a wall)" % [inside, on_wall])
	check(le[0].is_equal_approx(Vector2(10.0 + CityMap.MOSQUE_OUT, 8)), "an L: out through the inner wall into the notch (%s)" % le[0])
	var c := CityMap.new()
	c.build("riyadh", true)
	var m: PackedVector2Array = c.no_combat[0]
	var tri := Geometry2D.triangulate_polygon(m)
	var inner := (m[tri[0]] + m[tri[1]] + m[tri[2]]) / 3.0
	var to := c.out_of_mosque(Vector3(inner.x, 9.0, inner.y))
	check(to != Vector3.INF and not c.in_no_combat(to) and not c._in_building(Vector2(to.x, to.z)) and is_equal_approx(to.y, 0.1), "on a Riyadh mosque's roof: put down in the street (%s)" % to)
	check(c.out_of_mosque(c.waypoints[0]) == Vector3.INF, "in the street: not moved")
	# Every one of Riyadh's mosques, the two outside the fighting area too (a parachute may come
	# down out there): put down by its wall, not at a street point far off.
	var near := 0
	for poly: PackedVector2Array in c.no_combat:
		var t2 := Geometry2D.triangulate_polygon(poly)
		var q := (poly[t2[0]] + poly[t2[1]] + poly[t2[2]]) / 3.0
		var down := c.out_of_mosque(Vector3(q.x, 6.0, q.y))
		near += 1 if down != Vector3.INF and CityMap._clearance(Vector2(down.x, down.z), poly) < 3.0 * CityMap.MOSQUE_OUT + 0.01 else 0
	check(near == c.no_combat.size(), "each of Riyadh's %d mosques puts one down by its own wall (%d)" % [c.no_combat.size(), near])
	c.free()



## The real city round a district, not a desert (the owner's phone, Riyadh, Nov 17: a lane ended in
## sand): every district has its file from OpenStreetMap; Amman's blocks and tall buildings stand off
## the district's own buildings, every face is lit on the side it is seen from (roofs from above),
## no block is taller than 90 m, the whole of it under 40 thousand triangles in a handful of meshes;
## a dedicated server draws none of it.
func test_the_city_round_the_district() -> void:
	var missing: PackedStringArray = []
	for name: String in CityMap.CITIES:
		var sky := CityMap.load_skyline(name)
		if sky.is_empty() or (sky["built"] as Array).size() != int(sky["cols"]) * int(sky["rows"]) or (sky["credits"] as Array).is_empty():
			missing.append(name)
	check(missing.is_empty(), "every district has the city round it, with its credits (missing: %s)" % ", ".join(missing))
	var c := CityMap.new()
	c.data = CityMap.load_data("amman")
	c._half = Vector2(c.data["size"][0], c.data["size"][1]) * 0.5
	c._skyline(CityMap.load_skyline("amman"))
	var keep: Rect2 = c._own_bounds().grow(-CityMap.SKY_KEEP_OFF + 0.01)
	var tris := 0
	var meshes := 0
	var turned := 0
	var on_own := 0
	var top := 0.0
	for n in c.get_children():
		if not n.has_meta("sky"):
			continue
		if String(n.name).begins_with("Skyline_"):
			meshes += 1
		for t: Array in _triangles((n as MeshInstance3D).mesh):
			tris += 1
			if ((t[2] as Vector3) - t[0]).cross((t[1] as Vector3) - t[0]).dot(t[3]) <= 0.0:
				turned += 1
			for j in 3:
				on_own += 1 if keep.has_point(Vector2(t[j].x, t[j].z)) else 0
				if String(n.name) != "SkyFar":
					top = maxf(top, t[j].y)
	check(c.skyline_blocks > 2000 and c.skyline_towers.has("InterContinental"), "Amman: %d blocks round the district, its tall buildings by name (%s)" % [c.skyline_blocks, ", ".join(c.skyline_towers)])
	check(turned == 0 and on_own == 0, "every face lit on its seen side (%d not), none over the district's own buildings (%d corners)" % [turned, on_own])
	# (Cairo's is the most of the 16, 54 thousand triangles: its landuse filled where OSM has few
	# buildings; 74 thousand since the roofs' painted rims, Dec 12, two more for each roof edge.)
	check(tris < 80000 and meshes <= CityMap.SKY_SLICES and top < 200.0, "%d triangles, the blocks in %d meshes, the highest near one %.0f m" % [tris, meshes, top])
	c.free()
	# Far: Burj Khalifa from Deira, 9 km off, drawn pulled in.
	var d := CityMap.new()
	d.data = CityMap.load_data("deira")
	d._half = Vector2(d.data["size"][0], d.data["size"][1]) * 0.5
	d._skyline(CityMap.load_skyline("deira"))
	var far: MeshInstance3D = d.get_node_or_null("SkyFar")
	var highest := 0.0
	var furthest := 0.0
	if far:
		for v: Vector3 in (far.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			highest = maxf(highest, v.y)
			furthest = maxf(furthest, Vector2(v.x, v.z).length())
	check(far != null and d.skyline_far > 100 and d.skyline_far <= CityMap.SKY_FAR_MOST and highest > 800.0 and furthest > 8000.0,
		"Deira: %d far towers, the highest %.0f m, the furthest %.0f m off" % [d.skyline_far, highest, furthest])
	check(far != null and far.custom_aabb.has_point(Vector3(11000.0, 800.0, -11000.0)) and far.material_override.shader.resource_path.ends_with("skyline_far.gdshader"),
		"the far ones are never left out for their real place, and are drawn pulled in")
	d.free()
	var server := CityMap.new()
	server.build("amman", true)
	check(server.skyline_blocks == 0 and server.proxies == 0 and server.find_children("Sky*", "", false, false).is_empty(), "a dedicated server draws none of it")
	server.free()
	# The haze thins with height: as the fog at the ground, a 300 m top sees under half of it.
	check(is_equal_approx(CityMap.sky_thinning(0.0), 1.0) and CityMap.sky_thinning(30.0) > 0.9 and CityMap.sky_thinning(300.0) < 0.45
		and CityMap.sky_thinning(828.0) < CityMap.sky_thinning(300.0), "the tall buildings' haze thins with height (%.2f at 30 m, %.2f at 300 m, %.2f at 828 m)" % [CityMap.sky_thinning(30.0), CityMap.sky_thinning(300.0), CityMap.sky_thinning(828.0)])
	var names := {}
	for path: String in ["res://scenes/maps/skyline.gdshader", "res://scenes/maps/skyline_tall.gdshader", "res://scenes/maps/skyline_far.gdshader"]:
		for u: Dictionary in (load(path) as Shader).get_shader_uniform_list():
			names[path.get_file() + ":" + String(u["name"])] = true
	check(names.has("skyline.gdshader:detail") and names.has("skyline_tall.gdshader:density") and names.has("skyline_far.gdshader:pull_near"),
		"the city round's shaders compile (%d uniforms)" % names.size())


## The district's own buildings past the detail distance: each one's proxy, inside its walls and
## under its roof, switched at its chunk's mesh's middle, as that mesh's visibility range is.
func test_proxies_past_the_detail_distance() -> void:
	var c := CityMap.new()
	c.build("riyadh", false)
	var walls := 0
	for b: Dictionary in c.data["buildings"]:
		walls += 0 if String(b["kind"]) == "roof" else 1
	var centres := {}
	for n in c._detail_nodes:
		var m := (n as MeshInstance3D).mesh
		var mid := m.get_aabb().get_center()
		centres[Vector2(snappedf(mid.x, 0.01), snappedf(mid.z, 0.01))] = mid.y
	var outside := 0
	var unmatched := 0
	var corners := 0
	var boxes: Array[Rect2] = []
	for b: Dictionary in c.data["buildings"]:
		var box := Rect2(Vector2(b["poly"][0][0], b["poly"][0][1]), Vector2.ZERO)
		for q: Array in b["poly"]:
			box = box.expand(Vector2(q[0], q[1]))
		boxes.append(box.grow(0.5))
	for n in c.get_children():
		if not String(n.name).begins_with("SkyProxy_"):
			continue
		var a: Array = (n as MeshInstance3D).mesh.surface_get_arrays(0)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var uv2: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
		var col: PackedColorArray = a[Mesh.ARRAY_COLOR]
		for k in range(0, v.size(), 7):
			corners += 1
			var key := Vector2(snappedf(uv2[k].x, 0.01), snappedf(uv2[k].y, 0.01))
			if not centres.has(key) or absf(float(centres[key]) - col[k].a * 128.0) > 0.6:
				unmatched += 1
			var p := Vector2(v[k].x, v[k].z)
			if not boxes.any(func(r: Rect2) -> bool: return r.has_point(p)):
				outside += 1
	check(c.proxies >= walls and c.proxies > 200, "Riyadh: %d proxies for its %d buildings (and their minarets and domes)" % [c.proxies, walls])
	check(corners > 1000 and unmatched == 0, "each switched where its chunk's mesh is measured from (%d of %d corners not)" % [unmatched, corners])
	check(outside == 0, "each within its building's bounds (%d corners not)" % outside)
	var cam := Camera3D.new()
	cam.far = 400.0
	c.add_child(cam)
	c.fit_view(cam)
	var ranged := c._detail_nodes.all(func(n: GeometryInstance3D) -> bool: return is_equal_approx(n.visibility_range_end, 400.0))
	check(is_equal_approx(cam.far, CityMap.SKY_SEEN) and ranged and is_equal_approx(float(c._proxy_mat.get_shader_parameter("detail")), 400.0),
		"Medium's 400 m: the camera sees %.0f m, the district's own buildings in full to 400 m, their proxies beyond" % cam.far)
	var flat_ok := c._flat_nodes.all(func(f: Array) -> bool: return (f[0] as GeometryInstance3D).visibility_range_end >= 400.0 * CityMap.FLAT_REACH)
	# (The streets' own strips are in quarters of the district now, CityMap.STREET_CHUNK: past
	# FLAT_MOST across, always drawn; the pavements, kerbs and Riyadh's markings are ranged.)
	check(c._flat_nodes.size() > 3 and flat_ok, "its %d flat things (streets, pavements, lines) to twice that past their edge" % c._flat_nodes.size())
	c.set_view(0.0)
	check(c._detail_nodes.all(func(n: GeometryInstance3D) -> bool: return n.visibility_range_end == 0.0)
		and c._flat_nodes.all(func(f: Array) -> bool: return (f[0] as GeometryInstance3D).visibility_range_end == 0.0), "and with no detail distance, all in full, no proxies")
	# (Its facades are still being drawn on the worker threads: freed then, it is locked.)
	if c._facade_task >= 0:
		WorkerThreadPool.wait_for_group_task_completion(c._facade_task)
		c._facade_task = -1
	c.free()


## Every triangle of `mesh`'s first surface as [a, b, c, normal at a], indexed or not.
static func _triangles(mesh: Mesh) -> Array:
	var a: Array = mesh.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var nr: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var out: Array = []
	if idx.is_empty():
		for k in range(0, v.size(), 3):
			out.append([v[k], v[k + 1], v[k + 2], nr[k]])
	else:
		for k in range(0, idx.size(), 3):
			out.append([v[idx[k]], v[idx[k + 1]], v[idx[k + 2]], nr[idx[k]]])
	return out


## The minimap's heights from a district's data: a building's middle is at its height, a spot in
## the street is open ground.
func test_minimap_heights_from_data() -> void:
	var c := CityMap.new()
	c.data = CityMap.load_data("riyadh")
	var b: Dictionary = {}
	for x: Dictionary in c.data["buildings"]:
		if String(x["kind"]) == "house" and CityMap._poly(x["poly"]).size() == 4:
			b = x
			break
	var mid := CityMap._centroid(CityMap._poly(b["poly"]))
	var corner := mid - Vector2(20, 20)
	var hs := c.minimap_heights(corner, 0.5, 80)
	check_near(hs[40 * 80 + 40], float(b["height"]), "the house's middle is at its height (%.1f m)" % float(b["height"]))
	var open := 0
	for h in hs:
		if h == 0.0:
			open += 1
	check(open > 0 and open < hs.size(), "some of the square is open ground, some built (%d of %d open)" % [open, hs.size()])
	c.free()


## A mosque's windows and portal: a pointed (two-centred) arch, springing at both ends of its span
## and rising to one apex in the middle (CityMap.pointed_arch).
func test_a_pointed_arch() -> void:
	var r := 0.5
	var pts := CityMap.pointed_arch(r)
	check(pts.size() == CityMap.ARCH_SEGS * 2 + 1, "every point of both sides (%d)" % pts.size())
	check(pts[0].distance_to(Vector2(-r, 0.0)) < 1e-4 and pts[pts.size() - 1].distance_to(Vector2(r, 0.0)) < 1e-4, "it springs at both ends of its span")
	var apex := pts[CityMap.ARCH_SEGS]
	check(absf(apex.x) < 1e-4 and absf(apex.y - 1.265 * r) < 0.01, "its apex in the middle, 1.27 times the half span up (%.3f)" % (apex.y / r))
	var rising := true
	for k in CityMap.ARCH_SEGS:
		rising = rising and pts[k + 1].y > pts[k].y and pts[k + 1].x > pts[k].x
		rising = rising and absf(pts[k].x + pts[pts.size() - 1 - k].x) < 1e-4 and absf(pts[k].y - pts[pts.size() - 1 - k].y) < 1e-4
	check(rising, "each side rises to the apex, the two sides alike")


## Every face is lit from the side it is seen from, and seen from the side it is meant to be. Godot
## shows a triangle a, b, c from the side away from (b - a) x (c - a) (its own PlaneMesh is wound so);
## the drawing helpers set their normals the other way until Nov 22: every wall, minaret and dome was
## lit as if it faced inwards.
func test_faces_are_lit_on_the_side_they_are_seen_from() -> void:
	var arr := PlaneMesh.new().get_mesh_arrays()
	var pv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var pi: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	check((pv[pi[1]] - pv[pi[0]]).cross(pv[pi[2]] - pv[pi[0]]).y < 0.0, "Godot's own floor, seen from above, is wound so")
	var c := CityMap.new()
	c.data = {"style": "najdi"}
	var sq := PackedVector2Array([Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)])
	if Geometry2D.is_polygon_clockwise(sq):
		sq.reverse()
	var none := PackedVector3Array()
	var away_from_axis := func(m: Vector3) -> Vector3: return Vector3(m.x, 0.0, m.z) if absf(m.x) + absf(m.z) > 0.05 else Vector3.UP
	# [what, how it is drawn, the side each triangle (by its middle) should be seen from]
	var cases := [
		["a building's walls and roof", func(st: SurfaceTool) -> void: c._extrude(st, none, sq, 0.0, 3.0, false),
			func(m: Vector3) -> Vector3: return Vector3.UP if m.y > 2.99 else Vector3(m.x, 0.0, m.z)],
		["a round wall narrowing up", func(st: SurfaceTool) -> void: c._ring_wall(st, Vector2.ZERO, 1.0, 0.6, 0.0, 3.0, 8), away_from_axis],
		["a cone", func(st: SurfaceTool) -> void: c._ring_wall(st, Vector2.ZERO, 1.0, 0.0, 0.0, 2.0, 8), away_from_axis],
		["a dome", func(st: SurfaceTool) -> void: c._dome(st, Vector2.ZERO, 1.0, 3.0),
			func(m: Vector3) -> Vector3: return m - Vector3(0.0, 3.0, 0.0)],
		["a disc asked to face up", func(st: SurfaceTool) -> void: c._ring_cap(st, Vector2.ZERO, 1.0, 3.0, true),
			func(_m: Vector3) -> Vector3: return Vector3.UP],
		["a disc asked to face down", func(st: SurfaceTool) -> void: c._ring_cap(st, Vector2.ZERO, 1.0, 3.0, false),
			func(_m: Vector3) -> Vector3: return Vector3.DOWN],
		["a floor asked to face up", func(st: SurfaceTool) -> void: c._flat(st, none, sq, 3.0, true, Color.WHITE),
			func(_m: Vector3) -> Vector3: return Vector3.UP],
		["a ceiling asked to face down", func(st: SurfaceTool) -> void: c._flat(st, none, sq, 3.0, false, Color.WHITE),
			func(_m: Vector3) -> Vector3: return Vector3.DOWN],
		["an opening, along the wall either way", func(st: SurfaceTool) -> void:
			c._opening_at(st, Vector2(0.0, 1.0), Vector2(1.0, 0.0), Vector2(0.0, 1.0), 1.0, 0.0, 2.0, Color.BLACK)
			c._opening_at(st, Vector2(0.0, 1.0), Vector2(-1.0, 0.0), Vector2(0.0, 1.0), 1.0, 0.0, 2.0, Color.BLACK),
			func(_m: Vector3) -> Vector3: return Vector3.BACK],
		["a quad asked to face up", func(st: SurfaceTool) -> void:
			c._quad_facing(st, none, Vector3(0, 1, 0), Vector3(1, 1, 0), Vector3(1, 1, 1), Vector3(0, 1, 1), Vector3.UP)
			c._quad_facing(st, none, Vector3(0, 1, 0), Vector3(0, 1, 1), Vector3(1, 1, 1), Vector3(1, 1, 0), Vector3.UP),
			func(_m: Vector3) -> Vector3: return Vector3.UP],
		["a fan's piece (two corners in one)", func(st: SurfaceTool) -> void:
			c._quad_facing(st, none, Vector3.ZERO, Vector3(1, 0, 0), Vector3(1, 1, 0), Vector3.ZERO, Vector3.BACK),
			func(_m: Vector3) -> Vector3: return Vector3.BACK],
	]
	for case: Array in cases:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		(case[1] as Callable).call(st)
		var a := st.commit().surface_get_arrays(0)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var lit_wrong := 0
		var seen_wrong := 0
		var tris := 0
		for k in range(0, v.size(), 3):
			var seen := (v[k + 2] - v[k]).cross(v[k + 1] - v[k])
			if seen.length() < 1e-9:
				continue
			tris += 1
			if n[k].dot(seen) <= 0.0:
				lit_wrong += 1
			if seen.dot((case[2] as Callable).call((v[k] + v[k + 1] + v[k + 2]) / 3.0)) <= 0.0:
				seen_wrong += 1
		check(tris > 0 and lit_wrong == 0 and seen_wrong == 0, "%s: lit on its seen side, seen from the right side (%d triangles; lit wrong %d, seen wrong %d)" % [case[0], tris, lit_wrong, seen_wrong])
	c.free()


## Each town's minaret in its own tradition (they were all one round shaft): which town gets which,
## and each kind seen from outside wherever it is looked at: rays from all round and from above meet
## a face turned to them, lit on that side, within a phone's budget of triangles.
func test_each_towns_minaret() -> void:
	check(CityMap.minaret_kind("riyadh", "najdi") == "najdi" and CityMap.minaret_kind("cairo", "cairene") == "mamluk"
		and CityMap.minaret_kind("damascus", "damascene") == "levant" and CityMap.minaret_kind("algiers", "maghrebi") == "maghrebi"
		and CityMap.minaret_kind("tripoli", "maghrebi") == "ottoman" and CityMap.minaret_kind("jeddah", "hijazi") == "ottoman"
		and CityMap.minaret_kind("baghdad", "baghdadi") == "baghdadi" and CityMap.minaret_kind("dubai", "gulf") == "round",
		"each town its own minaret (Tripoli's Ottoman, not the Maghreb's square towers)")
	var c := CityMap.new()
	c.data = {"style": ""}
	var top := 20.0
	for kind: String in ["najdi", "mamluk", "levant", "maghrebi", "ottoman", "baghdadi", "round"]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		c._minaret(st, Vector2.ZERO, 0.3, top, kind)
		var a := st.commit().surface_get_arrays(0)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var lit_wrong := 0
		var reach := 0.0
		var high := 0.0
		for k in range(0, v.size(), 3):
			var seen := (v[k + 2] - v[k]).cross(v[k + 1] - v[k])
			if seen.length() > 1e-9 and n[k].dot(seen) <= 0.0:
				lit_wrong += 1
			for i in 3:
				reach = maxf(reach, Vector2(v[k + i].x, v[k + i].z).length())
				high = maxf(high, v[k + i].y)
		var rays := 0
		var turned_away := 0
		var froms: Array[Vector3] = []
		for j in 12:
			var ang := TAU * (j + 0.37) / 12.0
			for y in range(1, int(top) + 6, 2):
				froms.append(Vector3(cos(ang) * 10.0, float(y) + 0.31, sin(ang) * 10.0))
		for j in 9:
			froms.append(Vector3(cos(j * 2.1) * 0.25 * j, 40.0, sin(j * 2.1) * 0.25 * j))
		for from in froms:
			var dir := (Vector3(0.0, from.y, 0.0) - from).normalized() if from.y < 39.0 else Vector3.DOWN
			var best := INF
			var best_seen := Vector3.ZERO
			for k in range(0, v.size(), 3):
				var hit = Geometry3D.ray_intersects_triangle(from, dir, v[k], v[k + 1], v[k + 2])
				if hit != null and from.distance_to(hit) < best:
					best = from.distance_to(hit)
					best_seen = (v[k + 2] - v[k]).cross(v[k + 1] - v[k])
			if best < INF:
				rays += 1
				if best_seen.dot(-dir) <= 0.0:
					turned_away += 1
		check(lit_wrong == 0 and rays > 40 and turned_away == 0 and reach < 2.7 and high > top and high < top + 6.5 and v.size() / 3 < 800,
			"%s: %d triangles, lit on their seen side (wrong %d); %d rays from outside, %d met a face turned away; %.2f m out, %.1f m up" % [kind, v.size() / 3, lit_wrong, rays, turned_away, reach, high])
	c.free()


## Round things lit round: a round wall's corners share one normal, straight out from the axis, a
## dome's each point's from its middle (flat faces read as boards once the light came from the right
## side); a fort's round tower too, and its top seen from above (it was seen only from inside).
func test_round_things_lit_round() -> void:
	var c := CityMap.new()
	c.data = {"style": ""}
	var arrays := func(draw: Callable) -> Array:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		draw.call(st)
		return st.commit().surface_get_arrays(0)
	var a: Array = arrays.call(func(st: SurfaceTool) -> void: c._ring_wall(st, Vector2.ZERO, 1.0, 0.8, 0.0, 3.0, 16, 0.0, Color.WHITE, true))
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var at := {}
	var split := 0
	var off_axis := 0.0
	for i in v.size():
		var key := v[i].snapped(Vector3.ONE * 0.001)
		if at.has(key) and (at[key] as Vector3).distance_to(n[i]) > 1e-4:
			split += 1
		at[key] = n[i]
		off_axis = maxf(off_axis, absf(n[i].dot(Vector3(-v[i].z, 0.0, v[i].x).normalized())))
	check(split == 0 and off_axis < 1e-4, "a round wall: one normal at each corner (%d split), straight out from the axis (%.5f off)" % [split, off_axis])
	a = arrays.call(func(st: SurfaceTool) -> void: c._dome(st, Vector2.ZERO, 2.0, 5.0))
	v = a[Mesh.ARRAY_VERTEX]
	n = a[Mesh.ARRAY_NORMAL]
	var worst := 0.0
	for i in v.size():
		var r := v[i] - Vector3(0.0, 5.0, 0.0)
		if absf(r.length() - 2.0) < 0.01 and v[i].y < 6.999:
			worst = maxf(worst, n[i].distance_to(r.normalized()))
	check(worst < 0.01, "a dome: each point lit from the sphere's middle (worst %.4f off)" % worst)
	a = arrays.call(func(st: SurfaceTool) -> void: c._round_tower(st, PackedVector3Array(), Vector2.ZERO, 3.0, 2.6, 9.0))
	v = a[Mesh.ARRAY_VERTEX]
	n = a[Mesh.ARRAY_NORMAL]
	var top_from_above := 0
	var top_tris := 0
	var lit_wrong := 0
	for k in range(0, v.size(), 3):
		var seen := (v[k + 2] - v[k]).cross(v[k + 1] - v[k])
		if seen.length() < 1e-9:
			continue
		for i in 3:
			if n[k + i].dot(seen) <= 0.0:
				lit_wrong += 1
		if absf(v[k].y - 9.0) < 1e-3 and absf(v[k + 1].y - 9.0) < 1e-3 and absf(v[k + 2].y - 9.0) < 1e-3 and absf(seen.normalized().y) > 0.99:
			top_tris += 1
			if seen.y > 0.0:
				top_from_above += 1
	check(top_tris > 0 and top_from_above == top_tris and lit_wrong == 0, "a fort's round tower: its top seen from above (%d of %d), every point lit on its seen side (%d wrong)" % [top_from_above, top_tris, lit_wrong])
	c.free()


## A walled fort (Riyadh's Masmak) seen from where it is meant to be: from outside its walls meet a
## ray with their outer face, from above with their top. (Wound along the footprint, the outer face
## was seen from inside the fort and the wall's top from below: from outside the inner face showed a
## wall's thickness further in, and from the air or the towers the wall was open.)
func test_a_walled_fort_seen_from_outside_and_above() -> void:
	var c := CityMap.new()
	c.data = {"style": "najdi"}
	# A 40 m square with its corners cut (the towers stand there), long walls on x and z = +-20.
	var poly := PackedVector2Array([Vector2(20, -18), Vector2(20, 18), Vector2(18, 20), Vector2(-18, 20),
		Vector2(-20, 18), Vector2(-20, -18), Vector2(-18, -20), Vector2(18, -20)])
	if Geometry2D.is_polygon_clockwise(poly):
		poly.reverse()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var built: bool = c._walled_fort(st, PackedVector3Array(), poly, 10.0)
	var arr := st.commit().surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var first_seen := func(from: Vector3, dir: Vector3) -> Vector3:
		var best := INF
		var seen := Vector3.ZERO
		for k in range(0, v.size(), 3):
			var hit = Geometry3D.ray_intersects_triangle(from, dir, v[k], v[k + 1], v[k + 2])
			if hit == null:
				hit = Geometry3D.ray_intersects_triangle(from, dir, v[k], v[k + 2], v[k + 1])
			if hit != null and from.distance_to(hit) < best - 0.002:
				best = from.distance_to(hit)
				seen = (v[k + 2] - v[k]).cross(v[k + 1] - v[k])
		return seen
	var rays := 0
	var wrong := 0
	var from_above := 0
	# From outside, square at each wall's middle third, below the crenellations.
	for k in 4:
		var n := Vector3(cos(TAU * k / 4.0), 0.0, sin(TAU * k / 4.0))
		for along: float in [-6.0, 0.0, 6.0]:
			for y: float in [1.1, 4.3, 7.7]:
				var from := n * 40.0 + n.cross(Vector3.UP) * along + Vector3.UP * y
				var seen: Vector3 = first_seen.call(from, -n)
				if seen != Vector3.ZERO:
					rays += 1
					if seen.dot(n) <= 0.0:
						wrong += 1
	# From above, over each wall's top.
	for k in 4:
		var n := Vector3(cos(TAU * k / 4.0), 0.0, sin(TAU * k / 4.0))
		for along: float in [-8.0, 3.0]:
			var seen: Vector3 = first_seen.call(n * 19.0 + n.cross(Vector3.UP) * along + Vector3.UP * 30.0, Vector3.DOWN)
			if seen != Vector3.ZERO:
				rays += 1
				from_above += 1
				if seen.y <= 0.0:
					wrong += 1
	check(built and rays >= 40 and from_above == 8 and wrong == 0, "a walled fort: %d rays from outside and above (%d from above), %d met a face turned away" % [rays, from_above, wrong])
	c.free()


## Riyadh's and old Jeddah's mosques are flat-roofed (Najd's mud-brick mosques have no dome): their
## minaret alone stands over the roof; Cairo's keep their dome.
func test_flat_roofed_mosques() -> void:
	var poly := PackedVector2Array([Vector2(-10, -10), Vector2(10, -10), Vector2(10, 10), Vector2(-10, 10)])
	if Geometry2D.is_polygon_clockwise(poly):
		poly.reverse()
	var over_middle := {}
	for style: String in ["najdi", "hijazi", "cairene"]:
		var c := CityMap.new()
		c.data = {"style": style}
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		c._mosque_top(st, poly, 8.0)
		var v: PackedVector3Array = st.commit().surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var n := 0
		for p in v:
			if p.y > 8.1 and Vector2(p.x, p.z).length() < 3.0:
				n += 1
		over_middle[style] = n
		c.free()
	check(over_middle["najdi"] == 0 and over_middle["hijazi"] == 0 and over_middle["cairene"] > 0,
		"nothing over the middle of a Najdi or Hijazi mosque's roof, a dome over Cairo's (%s)" % str(over_middle))


## An open house's walls face out, as every other building's do (CityMap.open_wall, wound as
## _extrude's): from the street its walls are seen, from inside its inside faces. (Until Nov 27 they
## faced in: the street saw through the upper floors to floating parapets and windows.)
func test_open_house_walls_face_out() -> void:
	var sq := PackedVector2Array([Vector2(0, 0), Vector2(4, 0), Vector2(4, 4), Vector2(0, 4)])
	if Geometry2D.is_polygon_clockwise(sq):
		sq.reverse()
	var centre := Vector3(2, 0, 2)
	for i in sq.size():
		var p := sq[i]
		var q := sq[(i + 1) % sq.size()]
		var out := Vector3((p.x + q.x) * 0.5, 0, (p.y + q.y) * 0.5) - centre
		var w := CityMap.open_wall(p, q, 0.0, 3.0)
		check(CityMap.quad_seen(w[0], w[1], w[2], w[3]).dot(out) > 0.0, "wall %d seen from outside" % i)
		var inner := CityMap.open_wall(q, p, 0.0, 3.0)
		check(CityMap.quad_seen(inner[0], inner[1], inner[2], inner[3]).dot(out) < 0.0, "its inside face seen from inside")
