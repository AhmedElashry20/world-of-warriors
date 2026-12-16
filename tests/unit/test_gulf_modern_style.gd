extends TestCase
## The modern Gulf districts (Abu Dhabi's Qasr Al Hosn, Riyadh's Al-Olaya, Jeddah's Al-Hamra) grown
## from OpenStreetMap and Microsoft's footprints (tools/maps/gulf_modern_grow.py, data/maps_grow/):
## big, the fighting area where it was, real streets with their names, the sea where the coast is,
## nothing standing in it, and every mosque closed to fighting.

const GulfStyle := preload("res://scenes/maps/styles/gulf.gd")
const CITIES := {
	"abudhabi": {"centre": Vector2(-106.55, -86.9), "sea": Vector2(-1100.0, -412.0)},
	"riyadh_olaya": {"centre": Vector2(-256.2, -117.45), "sea": null},
	"jeddah_hamra": {"centre": Vector2(-297.75, -232.7), "sea": Vector2(-1000.0, -100.0)},
}


func test_grown_from_the_real_city() -> void:
	for city: String in CITIES:
		var c := CityMap.new()
		c.build(city, true)
		var size: Array = c.data["size"]
		check(c.data.get("gulf_grown", false), "%s: grown" % city)
		check(float(size[0]) >= 2000.0 and float(size[1]) >= 2000.0, "%s: at least 2 x 2 km (%s)" % [city, size])
		check(c.data["buildings"].size() > 1000, "%s: over 1000 buildings (%d)" % [city, c.data["buildings"].size()])
		check(c.play_centre().distance_to(CITIES[city]["centre"]) < 1.0, "%s: the fighting area stays where it was (%s)" % [city, c.play_centre()])
		check(not c._in_water(c.play_centre()), "%s: the fighting area's middle is dry" % city)
		if CITIES[city]["sea"] != null:
			check(c._in_water(CITIES[city]["sea"]), "%s: the sea off the coast" % city)
		var named := 0
		for s: Dictionary in c.data["streets"]:
			named += 1 if String(s.get("name_ar", s.get("name", ""))) != "" else 0
		check(named > 40, "%s: streets with their names (%d)" % [city, named])
		var wet := 0
		var mosques := 0
		var closed := 0
		var real := 0
		for b: Dictionary in c.data["buildings"]:
			if String(b.get("src", "")) != "gen":
				continue
			real += 1 if int(b.get("fp", 0)) in [1, 3] else 0
			var mid := Vector2.ZERO
			for q: Array in b["poly"]:
				mid += Vector2(q[0], q[1])
			mid /= (b["poly"] as Array).size()
			if c._in_water(mid):
				wet += 1
			if b["kind"] == "mosque":
				mosques += 1
				for nc: PackedVector2Array in c.no_combat:
					if Geometry2D.is_point_in_polygon(mid, nc):
						closed += 1
						break
		check(real > 500, "%s: real buildings round the district (%d)" % [city, real])
		check(wet == 0, "%s: none stands in the water (%d)" % [city, wet])
		check(mosques > 5 and closed == mosques, "%s: every mosque closed to fighting (%d of %d)" % [city, closed, mosques])
		c.free()


## Shops only under the buildings the map or the main roads give them (GulfStyle.modern_shops).
func test_shops_where_the_city_has_them() -> void:
	var c := CityMap.new()
	c.build("riyadh_olaya", true)
	var with := 0
	var without := 0
	for b: Dictionary in c.data["buildings"]:
		if String(b.get("src", "")) != "gen":
			continue
		if GulfStyle.modern_shops(b):
			with += 1
		else:
			without += 1
	check(with > 100 and without > 100, "riyadh_olaya: shops under some buildings (%d), not all (%d)" % [with, without])
	c.free()


## Jeddah's sea fountain off the corniche stands in the sea, past the grown city (seen from the plane).
func test_sea_fountain() -> void:
	var c := CityMap.new()
	c.build("jeddah_hamra", true)
	var marks: Array = c.data.get("modern_landmarks", [])
	check(marks.size() == 1 and String(marks[0]["kind"]) == "jet", "jeddah_hamra: one sea fountain (%d)" % marks.size())
	if not marks.is_empty():
		var at := Vector2(marks[0]["at"][0], marks[0]["at"][1])
		check(c._in_water(at), "jeddah_hamra: the fountain stands in the sea (%s)" % at)
	c.free()


## Where a player lands in the three modern districts (styles/gulf_street.gd): the real streets'
## name plates, traffic lights, bins, hydrants, cabinets, shelters and litter, in two meshes; none
## of it in a building, and the plates' streets among the district's own.
func test_street_things() -> void:
	for city: String in ["riyadh_olaya", "abudhabi", "jeddah_hamra"]:
		var c := CityMap.new()
		c.build(city, false)
		var p := c.props
		print("  %s street things: %s" % [city, {"plates": p.get("plates"), "lights": p.get("lights"), "bins": p.get("bins"), "hydrants": p.get("hydrants"), "cabinets": p.get("cabinets"), "shelters": p.get("shelters"), "litter": p.get("litter")}])
		check(int(p.get("plates", 0)) >= 4 and int(p.get("bins", 0)) >= 10 and int(p.get("litter", 0)) >= 100,
			"%s: street plates (%d), bins (%d) and litter (%d) where a player lands" % [city, p.get("plates", 0), p.get("bins", 0), p.get("litter", 0)])
		var meshes := c.find_children("Street*", "MeshInstance3D", false, false)
		check(not meshes.is_empty() and meshes.size() <= 40, "%s: in %d meshes" % [city, meshes.size()])
		# (In squares: a range is measured from the middle of a mesh, so none may span the area.)
		var widest := 0.0
		for m: MeshInstance3D in meshes:
			var box := m.mesh.get_aabb()
			widest = maxf(widest, maxf(box.size.x, box.size.z))
		check(widest <= 135.0, "%s: no square wider than %.0f m" % [city, widest])
		if c._facade_task >= 0:
			WorkerThreadPool.wait_for_group_task_completion(c._facade_task)
			c._facade_task = -1
		c.free()
	var s := CityMap.new()
	s.build("abudhabi", true)
	check(s.find_children("Street*", "MeshInstance3D", false, false).is_empty(), "abudhabi: none on the server")
	s.free()


## Abu Dhabi's and Jeddah's corniches: a lawn, a promenade with its palms and lamps, the beach's
## shades, between the road and the sea; none on the server, none in Al-Olaya (no corniche).
func test_corniche() -> void:
	for city: String in ["abudhabi", "jeddah_hamra"]:
		var c := CityMap.new()
		c.build(city, false)
		var p := c.props
		print("  %s corniche: %s" % [city, {"m": p.get("corniche_m"), "palms": p.get("corniche_palms"), "lamps": p.get("corniche_lamps"), "benches": p.get("corniche_benches"), "shades": p.get("corniche_shades"), "kiosks": p.get("corniche_kiosks")}])
		check(int(p.get("corniche_m", 0)) >= 400 and int(p.get("corniche_palms", 0)) >= 20 and int(p.get("corniche_lamps", 0)) >= 10,
			"%s: a corniche (%d m, %d palms, %d lamps)" % [city, p.get("corniche_m", 0), p.get("corniche_palms", 0), p.get("corniche_lamps", 0)])
		check(not c.find_children("Corniche*", "MeshInstance3D", false, false).is_empty(), "%s: drawn" % city)
		if c._facade_task >= 0:
			WorkerThreadPool.wait_for_group_task_completion(c._facade_task)
			c._facade_task = -1
		c.free()
	var s := CityMap.new()
	s.build("abudhabi", true)
	check(s.find_children("Corniche*", "MeshInstance3D", false, false).is_empty(), "abudhabi: no corniche on the server")
	s.free()


## Qasr Al Hosn's plaza: paved round the fort, lawn beds with palms, the palms solid on the
## server as well, none on a street or in a building.
func test_plaza() -> void:
	for server: bool in [false, true]:
		var c := CityMap.new()
		c.build("abudhabi", server)
		var p := c.props
		print("  abudhabi plaza (server %s): %s" % [server, {"m2": p.get("plaza_m2"), "palms": p.get("plaza_palms")}])
		check(int(p.get("plaza_m2", 0)) >= 8000 and int(p.get("plaza_palms", 0)) >= 15,
			"plaza round the fort (%d m2, %d palms)" % [p.get("plaza_m2", 0), p.get("plaza_palms", 0)])
		var body := c.get_node_or_null("PlazaPalms")
		check(body != null and body.get_child_count() == int(p.get("plaza_palms", -1)), "each palm solid")
		var bad := 0
		if body:
			for col: CollisionShape3D in body.get_children():
				var q := Vector2(col.position.x, col.position.z)
				if c._in_building(q) or c._on_street(q):
					bad += 1
		check(bad == 0, "no palm on a street or in a building (%d)" % bad)
		check((c.find_children("Plaza*", "MeshInstance3D", false, false).is_empty()) == server, "drawn on clients only")
		if c._facade_task >= 0:
			WorkerThreadPool.wait_for_group_task_completion(c._facade_task)
			c._facade_task = -1
		c.free()


## Abu Dhabi's Cultural Foundation (and its wing) drawn low and as itself, not as flats eight
## storeys high; the House of Artisans two storeys. Its walls solid on the server too.
func test_cultural_foundation() -> void:
	for server: bool in [false, true]:
		var c := CityMap.new()
		c.build("abudhabi", server)
		var marked: Array = []
		var artisans := 0.0
		for b: Dictionary in c.data["buildings"]:
			if String(b.get("gulf_landmark", "")) == "cultural":
				marked.append(b)
			if String(b.get("name", "")) == "House of Artisans":
				artisans = float(b["height"])
		check(marked.size() >= 2, "foundation and its wing marked (%d)" % marked.size())
		var low := marked.all(func(b: Dictionary) -> bool: return String(b["kind"]) == "landmark" and float(b["height"]) < 15.0)
		check(low, "drawn as itself, under 15 m")
		check(artisans > 0.0 and artisans < 10.0, "House of Artisans two storeys (%.1f m)" % artisans)
		var mid := CityMap._centroid(CityMap._poly((marked[0] as Dictionary)["poly"])) if not marked.is_empty() else Vector2.ZERO
		check(c._in_building(mid), "its outline counts as a building")
		var meshes := c.find_children("GulfLandmark_*", "MeshInstance3D", false, false)
		check(meshes.is_empty() == server, "drawn on clients only (%d)" % meshes.size())
		check(c.find_children("ArchTower*", "", false, false).is_empty(), "no second top of the old kind")
		var spots: Dictionary = c.get_meta("walk_spots", {})
		check(spots.has("cultural") and not c._in_building((spots["cultural"][0] as Array)[0]), "a view from open ground")
		if c._facade_task >= 0:
			WorkerThreadPool.wait_for_group_task_completion(c._facade_task)
			c._facade_task = -1
		c.free()


## Riyadh's Kingdom Centre at its 302 m, drawn as itself (the opening and the bridge), not as the
## 205 m box the map gave; solid up to its crown on the server too.
func test_kingdom_centre() -> void:
	for server: bool in [false, true]:
		var c := CityMap.new()
		c.build("riyadh_olaya", server)
		var tower: Dictionary = {}
		for b: Dictionary in c.data["buildings"]:
			if String(b.get("gulf_landmark", "")) == "kingdom":
				tower = b
		check(not tower.is_empty() and String(tower["kind"]) == "landmark" and float(tower["height"]) == 302.0, "Kingdom Centre found, 302 m")
		check(not tower.has("name") and not tower.has("name_ar"), "nameless (a business's name)")
		var meshes := c.find_children("GulfLandmark_*", "MeshInstance3D", false, false)
		check(meshes.is_empty() == server, "drawn on clients only (%d)" % meshes.size())
		if not server and not meshes.is_empty():
			var box := (meshes[0] as MeshInstance3D).get_aabb()
			check(box.size.y > 300.0 and box.size.x < 120.0 and box.size.z < 120.0, "the tower alone, not its podium (%s)" % box)
		if not tower.is_empty():
			var mid := CityMap._centroid(CityMap._poly(tower["poly"]))
			check(c._in_building(mid), "its outline counts as a building")
		var spots: Dictionary = c.get_meta("walk_spots", {})
		check(spots.has("kingdom"), "a view of it from afar")
		if c._facade_task >= 0:
			WorkerThreadPool.wait_for_group_task_completion(c._facade_task)
			c._facade_task = -1
		c.free()


## Abu Dhabi's tallest, on the corniche: 324 m and its real 72 storeys (the map gave 95), dark
## glass, its crown cut on a slant; nameless (a developer's), solid on the server.
func test_corniche_tower() -> void:
	for server: bool in [false, true]:
		var c := CityMap.new()
		c.build("abudhabi", server)
		var tower: Dictionary = {}
		for b: Dictionary in c.data["buildings"]:
			if String(b.get("gulf_landmark", "")) == "slant":
				tower = b
		check(not tower.is_empty() and String(tower["kind"]) == "landmark" and float(tower["height"]) == 324.0 and int(tower["levels"]) == 72, "the corniche tower found, 324 m, 72 storeys")
		check(not tower.is_empty() and not tower.has("name"), "nameless")
		if not tower.is_empty():
			var mid := CityMap._centroid(CityMap._poly(tower["poly"]))
			check(c._in_building(mid), "its outline counts as a building")
		var spots: Dictionary = c.get_meta("walk_spots", {})
		check(spots.has("tower"), "a view of it from the beach")
		if not server:
			var tall := 0.0
			for m: MeshInstance3D in c.find_children("GulfLandmark_*", "MeshInstance3D", false, false):
				tall = maxf(tall, m.get_aabb().end.y)
			check(tall > 320.0, "drawn up to its crown (%.0f m)" % tall)
		if c._facade_task >= 0:
			WorkerThreadPool.wait_for_group_task_completion(c._facade_task)
			c._facade_task = -1
		c.free()


## The glass towers (the owner's low-end phone, Dec 13: the openings were most of a street view's
## triangles): their curtain wall the shader's alone, no window geometry, its mean colour far off.
func test_glass_curtain_towers() -> void:
	var c := CityMap.new()
	c.build("abudhabi", false)
	var curtains := 0
	for b: Dictionary in c.data["buildings"]:
		curtains += 1 if GulfStyle.curtain(b) else 0
	check(curtains > 100, "Abu Dhabi's glass towers drawn as curtain walls (%d)" % curtains)
	check(not GulfStyle.curtain({"look": "glass", "levels": 3}), "a low glass building keeps its windows")
	check(not GulfStyle.curtain({"look": "white", "levels": 20}), "a white tower keeps its windows")
	var mat := GulfStyle.glass_wall()
	check(mat.shader.resource_path.ends_with("gulf_glass.gdshader"), "the glass look is the curtain shader")
	var mean := CityMap._wall_mean(mat)
	check(mean.b > mean.r and mean.v < 0.5, "far off its own dark blue-green, not a plaster's (%s)" % mean)
	var tall := 0.0
	var stack: Array[Node] = [c]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_material(i) == mat:
				tall = maxf(tall, mi.get_aabb().end.y)
	check(tall > 200.0, "the tallest glass tower's walls drawn with it (%.0f m)" % tall)
	if c._facade_task >= 0:
		WorkerThreadPool.wait_for_group_task_completion(c._facade_task)
		c._facade_task = -1
	c.free()


## The low tier's windows high up (CityMap._plain_high): a flat surround and sill, ten triangles
## where the full frame and bars are thirty; every style on the low tier (since Dec 16), the old
## towns' shutters kept as plain leaves.
func test_plain_high_windows() -> void:
	var c := CityMap.new()
	var full := SurfaceTool.new()
	full.begin(Mesh.PRIMITIVE_TRIANGLES)
	c._window_frame(full, Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, 2.6, 20.0, 2.0, "gulf_modern")
	c._window_dress(full, Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, 2.6, 20.0, 2.0, "gulf_modern", 1, false)
	var flat := SurfaceTool.new()
	flat.begin(Mesh.PRIMITIVE_TRIANGLES)
	c._window_frame_flat(flat, Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, 2.6, 20.0, 2.0)
	var n_full := (full.commit_to_arrays()[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	var n_flat := (flat.commit_to_arrays()[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	check(n_flat == 10 and n_full >= 28, "a plain window high up: %d triangles where the full one has %d" % [n_flat, n_full])
	check(not c._plain_high, "off unless built on the low tier")
	var shut := SurfaceTool.new()
	shut.begin(Mesh.PRIMITIVE_TRIANGLES)
	c._window_dress(shut, Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, 2.6, 20.0, 2.0, "cairene", 1, false)
	var shut_plain := SurfaceTool.new()
	shut_plain.begin(Mesh.PRIMITIVE_TRIANGLES)
	c._window_dress(shut_plain, Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, 2.6, 20.0, 2.0, "cairene", 1, false, -1, true)
	var n_shut := (shut.commit_to_arrays()[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	var n_shut_plain := (shut_plain.commit_to_arrays()[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	check(n_shut_plain == 4 and n_shut == 20, "shutters high up on low: %d triangles where the full pair has %d" % [n_shut_plain, n_shut])
	check(CityMap.PLAIN_FROM >= 6.0, "the lower floors keep their full windows (from %.0f m)" % CityMap.PLAIN_FROM)
	c.free()


## The low tier's modern districts: full buildings to MODERN_LOW_DETAIL, their proxies past it.
func test_modern_low_detail() -> void:
	check(CityMap.MODERN_LOW_DETAIL >= 120.0 and CityMap.MODERN_LOW_DETAIL < 260.0, "nearer than the low tier's own 260 m, not so near the street changes (%.0f m)" % CityMap.MODERN_LOW_DETAIL)
	var c := CityMap.new()
	c.build("abudhabi", false)
	check(c.has_skyline(), "Abu Dhabi has its proxies and the city round to show past it")
	var cam := Camera3D.new()
	cam.far = 260.0
	c.add_child(cam)
	c.fit_view(cam)
	check(is_equal_approx(c.detail_distance, 260.0), "out of the tree (no Settings: Medium) the tier's own distance (%.0f)" % c.detail_distance)
	if c._facade_task >= 0:
		WorkerThreadPool.wait_for_group_task_completion(c._facade_task)
		c._facade_task = -1
	c.free()


## The modern towers and blocks not all one beige: some sandstone towers silver cladding or grey
## concrete, some cream blocks concrete; their materials near colourless.
func test_concrete_and_cladding() -> void:
	var n := {"cladding": 0, "concrete": 0, "stone": 0, "cream": 0}
	for x in 200:
		var pt := [float(x) * 7.3, float(x) * -3.1]
		n[GulfStyle.modern_look("stone", 12, pt)] += 1
		n[GulfStyle.modern_look("cream", 4, pt)] += 1
	check(n["cladding"] > 40 and n["concrete"] > 60 and n["stone"] > 20 and n["cream"] > 100, "a mix, chosen by place: %s" % [n])
	check(GulfStyle.modern_look("stone", 4, [1.0, 2.0]) == "stone", "a low sandstone building stays stone")
	check(GulfStyle.modern_look("white", 20, [1.0, 2.0]) == "white", "other looks as they were")
	if not MapKit.bare:
		for name: String in ["concrete", "cladding"]:
			var m := GulfStyle.look(name, null) as ShaderMaterial
			check(m != null and float(m.get_shader_parameter("chroma")) < 0.5, "%s: a near-grey material (chroma %s)" % [name, m.get_shader_parameter("chroma") if m else "-"])
	var f := FileAccess.open("res://data/maps/abudhabi.json", FileAccess.READ)
	var data: Dictionary = JSON.parse_string(f.get_as_text())
	GulfStyle.grow("abudhabi", data)
	var seen := {}
	for b: Dictionary in data["buildings"]:
		seen[String(b.get("look", ""))] = int(seen.get(String(b.get("look", "")), 0)) + 1
		if not String(b.get("name", "")).is_empty():
			check(String(b.get("look", "")) not in ["concrete", "cladding"], "a named building keeps its finish (%s)" % b["name"])
	check(int(seen.get("concrete", 0)) > 30 and int(seen.get("cladding", 0)) > 15, "Abu Dhabi has both: %s" % [seen])


## The modern districts' open ground covered as the old towns' is: barriers on the wide streets'
## pavements, off every street's line (the bots' routes), and the share of open ground more than
## 12 m from any cover under a fifth (it was a third in Abu Dhabi; tools/cover_exposure.gd).
func test_cover_on_open_ground() -> void:
	var c := CityMap.new()
	c.build("abudhabi", false)
	check(c.cover_spots.size() > 150, "cover groups in the fighting area (%d; 94 before the pavements')" % c.cover_spots.size())
	for s: Vector2 in c.cover_spots:
		check(not c._near_street_line(s, CityMap.COVER_OFF_STREET) and not c._in_building(s), "a cover group off the streets' lines and out of the buildings at %s" % s)
	var m: Dictionary = load("res://tools/cover_exposure.gd").measure(c)
	check(float(m["over_12_m"]) < 20.0 and float(m["over_20_m"]) < 3.0, "Abu Dhabi's open ground near cover: %s" % [m])
	if c._facade_task >= 0:
		WorkerThreadPool.wait_for_group_task_completion(c._facade_task)
		c._facade_task = -1
	c.free()


## The modern towers' open lobbies (Dec 14): Al-Olaya's fighting area has rooms to go into and
## loot in them; each lobby is open from the street and roofed.
func test_modern_lobbies() -> void:
	var c := CityMap.new()
	c.build("riyadh_olaya", false)
	check(c.lobbies.size() >= 10, "lobbies in Al-Olaya's fighting area (%d; none before)" % c.lobbies.size())
	var area := Rect2(c.play_centre() - c.play_half(), c.play_half() * 2.0)
	var rooms := 0
	var loot := 0
	for hs: Dictionary in c.house_spots:
		var t: Vector3 = hs["to"]
		if hs.has("loot") and area.has_point(Vector2(t.x, t.z)):
			rooms += 1
			loot += (hs["loot"] as PackedVector3Array).size()
	check(rooms >= 12 and loot >= 40, "rooms with things in them in Al-Olaya's fighting area: %d rooms, %d places (2 and 8 before)" % [rooms, loot])
	# The first three: from the street in front to the middle nothing in the way; over the middle a ceiling.
	var faces := PackedVector3Array()
	for n: Node in c.get_children():
		if n is StaticBody3D and n.get_child_count() > 0 and n.get_child(0) is CollisionShape3D and (n.get_child(0) as CollisionShape3D).shape is ConcavePolygonShape3D:
			faces.append_array(((n.get_child(0) as CollisionShape3D).shape as ConcavePolygonShape3D).get_faces())
	for k in mini(3, c.lobbies.size()):
		var r: PackedVector2Array = c.lobbies[k]
		var dir := (r[1] - r[0]).normalized()
		var out := Vector2(dir.y, -dir.x)
		var mid := (r[0] + r[1]) * 0.5
		var middle := CityMap._centroid(r)
		check(c._in_building(middle) and not c._in_building(mid + out * 2.5), "lobby %d inside its tower, its front on open ground" % k)
		var box := Rect2(r[0], Vector2.ZERO).expand(r[1]).expand(r[2]).expand(r[3]).grow(4.0)
		var walk_in := false
		var roofed := false
		var from := Vector3(mid.x + out.x * 2.5, 1.0, mid.y + out.y * 2.5)
		var to := Vector3(middle.x, 1.0, middle.y)
		for i in range(0, faces.size(), 3):
			var a := faces[i]
			var tb := Rect2(Vector2(a.x, a.z), Vector2.ZERO).expand(Vector2(faces[i + 1].x, faces[i + 1].z)).expand(Vector2(faces[i + 2].x, faces[i + 2].z))
			if not box.intersects(tb, true):
				continue
			if Geometry3D.segment_intersects_triangle(from, to, a, faces[i + 1], faces[i + 2]) != null:
				walk_in = true
			if Geometry3D.segment_intersects_triangle(Vector3(middle.x, 1.0, middle.y), Vector3(middle.x, 6.0, middle.y), a, faces[i + 1], faces[i + 2]) != null:
				roofed = true
		check(not walk_in, "lobby %d: nothing between the street and its middle" % k)
		check(roofed, "lobby %d: a ceiling over its middle" % k)
	if c._facade_task >= 0:
		WorkerThreadPool.wait_for_group_task_completion(c._facade_task)
		c._facade_task = -1
	c.free()
