extends TestCase
## The Gulf districts grown round Dubai Creek (scenes/maps/styles/gulf.gd, data/maps_grow/dubai.json
## and deira.json from tools/maps/gulf_grow.py): bigger than the real district, the fighting area
## where it was, the creek drawn in, nothing standing in it, its mosques closed like every other.


func test_grown_round_the_creek() -> void:
	for city: String in ["dubai", "deira"]:
		var real := CityMap.load_data(city)
		var c := CityMap.new()
		c.build(city, true)
		var size: Array = c.data["size"]
		check(c.data.get("gulf_grown", false), "%s: grown" % city)
		check(float(size[0]) >= 1600.0 and float(size[1]) >= 1300.0, "%s: at least 1.6 x 1.3 km (%s)" % [city, size])
		check(not real.is_empty() and c.data["buildings"].size() > 1000, "%s: over 1000 buildings (%d)" % [city, c.data["buildings"].size()])
		var focus: Array = c.data["focus"]
		check(c.play_centre().distance_to(Vector2(focus[0], focus[1])) < 60.0, "%s: the fighting area stays at its focus (%s)" % [city, c.play_centre()])
		check(not c._deep_water.is_empty(), "%s: the creek is water (%d rings kept)" % [city, c._deep_water.size()])
		check(not c._in_water(c.play_centre()), "%s: the fighting area's middle is dry" % city)
		var wet := 0
		var gen := 0
		var mosques := 0
		var closed := 0
		for b: Dictionary in c.data["buildings"]:
			if String(b.get("src", "")) != "gen":
				continue
			gen += 1
			var p: Array = b["poly"]
			var mid := Vector2.ZERO
			for q: Array in p:
				mid += Vector2(q[0], q[1])
			mid /= p.size()
			if c._in_water(mid):
				wet += 1
			if b["kind"] == "mosque":
				mosques += 1
				for nc: PackedVector2Array in c.no_combat:
					if Geometry2D.is_point_in_polygon(mid, nc):
						closed += 1
						break
		check(gen > 500, "%s: generated buildings (%d)" % [city, gen])
		check(wet == 0, "%s: none stands in the creek (%d)" % [city, wet])
		check(mosques > 0 and closed == mosques, "%s: every new mosque closed to fighting (%d of %d)" % [city, closed, mosques])
		c.free()


## The ground round the districts from Microsoft's building footprints (tools/maps/gulf_real.py):
## their shapes past the district, the other district's buildings across the creek, and the water
## worked out from where nothing stands, the creek running through where it narrows by Al Ras.
func test_real_footprints_and_creek() -> void:
	var land := {"dubai": [], "deira": [Vector2(-920.0, 150.0)]}
	var wet := {"dubai": [Vector2(-399.0, -228.0), Vector2(300.0, -330.0)], "deira": [Vector2(-600.0, 705.0), Vector2(-700.0, -300.0)]}
	for city: String in ["dubai", "deira"]:
		var c := CityMap.new()
		c.build(city, true)
		var fp := 0
		var across := 0
		for b: Dictionary in c.data["buildings"]:
			fp += 1 if int(b.get("fp", 0)) in [1, 3] else 0
			across += 1 if int(b.get("fp", 0)) == 2 else 0
		check(fp > 300, "%s: footprints round the district (%d)" % [city, fp])
		check(across > 30, "%s: the other district's buildings across the creek (%d)" % [city, across])
		for at: Vector2 in wet[city]:
			check(c._in_water(at), "%s: water at %s" % [city, at])
		for at: Vector2 in land[city]:
			check(not c._in_water(at), "%s: Al Shindagha is land at %s" % [city, at])
		c.free()


## OpenStreetMap's own Bur Dubai and Deira round the districts (tools/maps/gulf_osm.py): the real
## streets with their names, the real buildings, their mosques closed, their shops below; no
## business's name anywhere (no brand in the game).
func test_openstreetmap_ground() -> void:
	for city: String in ["dubai", "deira"]:
		var c := CityMap.new()
		c.build(city, true)
		var osm := 0
		var mosques := 0
		var closed := 0
		var shops := 0
		var brands := 0
		for b: Dictionary in c.data["buildings"]:
			var names := (String(b.get("name", "")) + " " + String(b.get("name_ar", ""))).to_lower()
			for w: String in ["bank", "hotel", "clinic", "mall", "بنك", "فندق", "مطعم"]:
				if w in names:
					brands += 1
			if int(b.get("fp", 0)) != 3:
				continue
			osm += 1
			shops += 1 if b.has("shops") and CityMap.GulfStyle.shop_building(c, b) else 0
			if String(b["kind"]) == "mosque":
				mosques += 1
				var mid := CityMap.GulfStyle._mid(b["poly"])
				for nc: PackedVector2Array in c.no_combat:
					if Geometry2D.is_point_in_polygon(mid, nc):
						closed += 1
						break
		var named := 0
		for s: Dictionary in c.data["streets"]:
			if s.has("osm") and String(s.get("name_ar", "")) != "":
				named += 1
		check(osm > 400, "%s: the map's own buildings (%d)" % [city, osm])
		check(named > 100, "%s: the map's streets, named in Arabic (%d)" % [city, named])
		check(mosques > 5 and closed == mosques, "%s: the map's mosques closed (%d of %d)" % [city, closed, mosques])
		check(shops > 50, "%s: shops where the map has them (%d)" % [city, shops])
		check(brands == 0, "%s: no business named (%d)" % [city, brands])
		c.free()


## Shops below on Deira's streets and Bur Dubai's, none in Bastakiya's lanes; the Gold Souk's lanes
## roofed over (a solid roof: a parachute lands on it).
func test_shops_and_gold_souk() -> void:
	for city: String in ["dubai", "deira"]:
		var c := CityMap.new()
		c.build(city, true)
		var shops := 0
		var heritage := 0
		var r: Rect2 = CityMap.GulfStyle.HERITAGE.get(city, Rect2())
		for b: Dictionary in c.data["buildings"]:
			if CityMap.GulfStyle.shop_building(c, b):
				shops += 1
				if String(b.get("src", "")) != "gen" and r.has_area() and r.has_point(CityMap.GulfStyle._mid(b["poly"])):
					heritage += 1
		check(shops > 300, "%s: buildings with shops below (%d)" % [city, shops])
		check(heritage == 0, "%s: no shops in Bastakiya's lanes (%d)" % [city, heritage])
		var roofed := float(c.props.get("gold_souk_m", 0.0))
		if city == "deira":
			check(roofed > 250.0, "deira: the Gold Souk roofed (%.0f m)" % roofed)
			var roof := c.get_node_or_null("GoldSoukRoof")
			check(roof != null and roof.get_child_count() > 8, "deira: its roof is solid")
			# The Spice Souk: its lane shaded, sacks in front of the shops, solid and in no building.
			check(float(c.props.get("spice_souk_m", 0.0)) > 60.0, "deira: the Spice Souk shaded (%.0f m)" % c.props.get("spice_souk_m", 0.0))
			check(int(c.props.get("spice_sacks", 0)) >= 20, "deira: sacks of spices (%d)" % c.props.get("spice_sacks", 0))
			var spice := c.get_node_or_null("SpiceSouk")
			check(spice != null and spice.get_child_count() > 8, "deira: the souk's shade and sacks are solid")
			var walled := 0
			if spice:
				for shape: CollisionShape3D in spice.get_children():
					if shape.position.y < 1.0 and c._in_building(Vector2(shape.position.x, shape.position.z)):
						walled += 1
			check(walled == 0, "deira: no sacks in a building (%d)" % walled)
			# The Municipality Museum: whitewashed, no shopfronts, its teak verandah on posts and solid.
			check(int(c.props.get("museum_posts", 0)) >= 8, "deira: the museum's verandah posts (%d)" % c.props.get("museum_posts", 0))
			var verandah := c.get_node_or_null("MuseumVerandah")
			check(verandah != null and verandah.get_child_count() >= 8, "deira: the museum's verandah is solid")
			var museum_shops := 0
			for b: Dictionary in c.data["buildings"]:
				if String(b.get("name", "")) == CityMap.GulfStyle.MUSEUM:
					check(String(b.get("gulf", "")) == "museum", "deira: the museum dressed as itself")
					if CityMap.GulfStyle.shop_building(c, b):
						museum_shops += 1
			check(museum_shops == 0, "deira: no shops in the museum")
			# Old houses' courtyards past the fighting area: open wells in their roofs, none where
			# anyone fights.
			var courts := 0
			var in_play := 0
			var play := Rect2(c._play_centre - c.play_half(), c.play_half() * 2.0)
			for b: Dictionary in c.data["buildings"]:
				if b.has("court"):
					courts += 1
					var cc := Vector2(b["court_c"][0], b["court_c"][1])
					in_play += 1 if play.has_point(cc) or b.has("look") else 0
			check(courts >= 100, "deira: courtyards open in old roofs (%d)" % courts)
			check(in_play == 0, "deira: no courtyard where anyone fights (%d)" % in_play)
		else:
			check(roofed == 0.0, "dubai: no Gold Souk")
		check(float(c.props.get("quay_m", 0.0)) > 800.0 and int(c.props.get("cargo", 0)) > 50,
			"%s: quays along the creek (%.0f m, %d bollards, %d cargo)" % [city, c.props.get("quay_m", 0.0), c.props.get("bollards", 0), c.props.get("cargo", 0)])
		var cargo := c.get_node_or_null("CreekCargo")
		# The apron's lip low enough to walk up out of the creek: no step-up in the movement, so the
		# capsule's round foot (radius 0.35) must meet its edge within the 50-degree floor angle.
		var foot := 0.35
		var lip: float = CityMap.GulfStyle.QUAY_LIP
		var edge_angle := rad_to_deg(atan2(sqrt(foot * foot - (foot - lip) * (foot - lip)), foot - lip))
		check(edge_angle < 50.0, "%s: out of the water onto the quay (its edge at %.0f degrees)" % [city, edge_angle])
		# (The cargo, and the quay's apron out over the shallows one slab a step, the roadside's too.)
		check(int(c.props.get("aprons", 0)) >= int(c.props.get("bollards", 0)), "%s: an apron at each bollard" % city)
		check(cargo != null and cargo.get_child_count() == int(c.props.get("cargo", 0)) + int(c.props.get("aprons", 0)), "%s: the cargo and the quay's apron are solid" % city)
		# The street at ground level (street_dress): the municipality's bins on the pavements, solid
		# (on the server too), none in a building, the water, a street or a doorway.
		var dress: Dictionary = c.props.get("street_dress", {})
		var bins := c.get_node_or_null("GulfStreetBins")
		check(int(dress.get("bins", 0)) >= 15, "%s: bins along the streets (%d)" % [city, dress.get("bins", 0)])
		check(bins != null and bins.get_child_count() == int(dress.get("bins", 0)), "%s: the bins are solid" % city)
		var astray := 0
		if bins:
			for shape: CollisionShape3D in bins.get_children():
				var at := Vector2(shape.position.x, shape.position.z)
				if c._in_building(at) or c._in_water(at) or c._on_street(at) or c._by_a_door(at):
					astray += 1
		check(astray == 0, "%s: no bin in a building, the water, a street or a doorway (%d)" % [city, astray])
		# The abra stations on the creek: a deck out over the water and a ramp up to it, solid.
		var stations := int(c.props.get("abra_stations", 0))
		var decks := c.get_node_or_null("AbraStations")
		check(stations >= 1, "%s: abra stations on the creek (%d)" % [city, stations])
		check(decks != null and decks.get_child_count() == stations * 2, "%s: each station's deck and ramp are solid" % city)
		if decks:
			var dry := 0
			for k in decks.get_child_count() / 2:
				var deck: CollisionShape3D = decks.get_child(k * 2)
				if not c._in_water(Vector2(deck.position.x, deck.position.z)):
					dry += 1
			check(dry == 0, "%s: every station's deck stands out over the water (%d not)" % [city, dry])
		# Al Fahidi Fort (Bur Dubai): its danjal, the museum's courtyard and the paved square.
		if city == "dubai":
			check(int(c.props.get("danjal", 0)) >= 40, "dubai: the fort's danjal (%d)" % c.props.get("danjal", 0))
			var court := c.get_node_or_null("FahidiCourtyard")
			check(court != null and court.get_child_count() == 6, "dubai: the courtyard's boats, hut, well and the gate's cannons are solid")
			check(float(c.props.get("paved_m2", 0.0)) > 800.0, "dubai: the square round the fort is paved (%.0f m2)" % c.props.get("paved_m2", 0.0))
		c.free()


func test_roof_coats() -> void:
	# Bur Dubai's and Deira's roofs from the plane: light, mostly whitewash, not one brown (and not
	# one cream either: some concrete and sheet among them, Dec 21).
	var white := 0
	for hh in 400:
		var col: Color = GulfStyle_.roof_coat(hh * 97, hh % 4 == 0)
		check(col.get_luminance() > 0.45, "a light roof (%s)" % col)
		white += 1 if col == GulfStyle_.ROOF_WHITE else 0
	check(white > 150 and white < 360, "mostly whitewashed, some not (%d of 400)" % white)
	var grey := 0
	for hh in 400:
		grey += 1 if GulfStyle_.roof_coat(hh * 97, true) in [GulfStyle_.ROOF_CONCRETE, GulfStyle_.ROOF_SHEET] else 0
	check(grey > 60, "bare concrete and sheet among the old houses' roofs too (%d of 400)" % grey)


func test_wind_towers() -> void:
	var coral := {"gulf": "coral"}
	var block := {"gulf": "block"}
	var real := {}
	var on := 0
	for i in 40:
		var at := Vector2(i * 3.7, i * 1.3)
		check(not GulfStyle_.wind_tower(block, at, 120.0), "no wind tower on a block")
		on += 1 if GulfStyle_.wind_tower(coral, at, 120.0) else 0
		if GulfStyle_.wind_tower(real, at, 30.0):
			check(false, "no wind tower on a hut of 30 m²")
	check(on > 8 and on < 32, "about half the coral houses have one (%d of 40)" % on)
	check(GulfStyle_.coral(coral) and not GulfStyle_.coral(block), "coral walls on coral houses only")
	check(GulfStyle_.coral({"levels": 2}) and not GulfStyle_.coral({"levels": 5}), "and on the real map's low houses")


const GulfStyle_ := preload("res://scenes/maps/styles/gulf.gd")


## The abras crossing the creek: each waits at a station, crosses, waits at the other and comes
## back; boats on one route never at the same point, and a bent way followed leg by leg.
func test_abra_crossing() -> void:
	var cross: Script = load("res://scenes/maps/styles/gulf_abra_crossing.gd")
	var length := 300.0
	var crossing_s: float = length / cross.SPEED
	var cycle: float = 2.0 * (crossing_s + cross.WAIT)
	var start: Vector2 = cross.along(0.0, length, 0, 3)
	check(start == Vector2(0.0, 0.0), "an abra starts waiting at its station")
	var mid: Vector2 = cross.along(cross.WAIT + crossing_s * 0.5, length, 0, 3)
	check(mid.x > 0.4 and mid.x < 0.6 and mid.y == 0.0, "half way over half way through its crossing (%.2f)" % mid.x)
	var there: Vector2 = cross.along(cross.WAIT + crossing_s + 1.0, length, 0, 3)
	check(there == Vector2(1.0, 1.0), "then waiting at the other station")
	var again: Vector2 = cross.along(cycle + 1.0, length, 0, 3)
	check(again == Vector2(0.0, 0.0), "and back where it started a cycle on")
	var apart := 0
	for t in range(0, int(cycle), 7):
		var a: Vector2 = cross.along(float(t), length, 0, 3)
		var b: Vector2 = cross.along(float(t), length, 1, 3)
		apart += 1 if absf(a.x - b.x) > 0.05 or a.y != b.y else 0
	check(apart >= int(cycle / 7.0) - 1, "two abras on a route never together (%d)" % apart)
	var way := PackedVector2Array([Vector2.ZERO, Vector2(100, 0), Vector2(100, 100)])
	var p: Array = cross.at_share(way, 200.0, 0.75)
	check((p[0] as Vector2).distance_to(Vector2(100, 50)) < 0.01 and (p[1] as Vector2).is_equal_approx(Vector2(0, 1)), "a bent way followed leg by leg")
	# The white water behind: none while it waits at a station, a full wake mid-creek; the arms of
	# the V whiter than the water between them, all fading out at the far end.
	check(cross.pace(1.0, length, 0, 3) < 0.01, "no wake while an abra waits")
	var go: float = cross.pace(cross.WAIT + crossing_s * 0.5, length, 0, 3)
	check(go > 0.8, "a full wake mid-creek (%.2f)" % go)
	var mesh: ArrayMesh = cross.wake_mesh()
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var cols: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var arm := 0.0
	var gap := 0.0
	var tail := 0.0
	for i in verts.size():
		var v := verts[i]
		check(v.x <= 0.001 and v.x >= -cross.WAKE_LONG - 0.001, "the wake behind the stern")
		var half: float = lerpf(cross.WAKE_STERN, cross.WAKE_END, -v.x / cross.WAKE_LONG)
		var across := absf(v.z) / half
		if v.x < -cross.WAKE_LONG * 0.2 and v.x > -cross.WAKE_LONG * 0.5:
			if absf(across - 0.93) < 0.02:
				arm = maxf(arm, cols[i].x)
			elif absf(across - 0.7) < 0.02:
				gap = maxf(gap, cols[i].x)
		if v.x < -cross.WAKE_LONG + 0.01:
			tail = maxf(tail, cols[i].x)
	check(arm > 0.3 and arm > gap * 2.0 and tail < 0.01, "the arms of the V whiter, fading out (%.2f/%.2f/%.2f)" % [arm, gap, tail])


## The towers round the creek in Dubai's white concrete and glass, not the old town's sand: of
## eight storeys and up, most white or glass.
func test_towers_white_and_glass() -> void:
	for city: String in ["dubai", "deira"]:
		var c := CityMap.new()
		c.build(city, true)
		var towers := 0
		var light := 0
		for b: Dictionary in c.data["buildings"]:
			if int(b.get("levels", 1)) >= CityMap.GulfStyle.TOWER_LEVELS and String(b["kind"]) in ["house", "commercial"]:
				towers += 1
				light += 1 if String(b.get("look", "")) in ["white", "glass"] else 0
		check(towers > 20 and light >= towers * 0.75, "%s: towers white or glass (%d of %d)" % [city, light, towers])
		c.free()


## The lanes between the houses where a player lands paved (GulfStyle.sikkas), not bare sand with
## grass in it: thousands of square metres of them in each district, in one mesh, none of it in a
## building or the water, no tufts on them; nothing on the server.
func test_sikkas() -> void:
	for city: String in ["dubai", "deira"]:
		var c := CityMap.new()
		c.build(city, false)
		var m2 := int(c.props.get("sikka_m2", 0))
		var mi: MeshInstance3D = c.get_node_or_null("Sikkas")
		print("  %s sikkas: %d m2, %d triangles" % [city, m2, (mi.mesh.surface_get_array_index_len(0) / 3) if mi else 0])
		check(m2 >= 15000 and mi != null, "%s: the lanes paved (%d m2)" % [city, m2])
		var wrong := 0
		if mi:
			var v: PackedVector3Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			for k in range(0, v.size(), 4):
				# (A run's first square: some of it open ground, a wall's foot at most under a house.)
				var at := Vector2(v[k].x, v[k].z)
				var out := false
				for f: Vector2 in [Vector2(0.05, 0.05), Vector2(0.5, 0.5), Vector2(0.95, 0.05), Vector2(0.05, 0.95), Vector2(0.95, 0.95)]:
					var p := at + f * CityMap.GulfStyle.PAVE_STEP
					out = out or not (c._in_building(p) or c._in_water(p))
				wrong += 0 if out else 1
		check(wrong == 0, "%s: none of it inside a house or the water (%d)" % [city, wrong])
		var play := Rect2(c._play_centre - c.play_half(), c.play_half() * 2.0)
		var tufts := 0
		for x: Transform3D in c._unpaved(c._grass_job):
			tufts += 1 if play.has_point(Vector2(x.origin.x, x.origin.z)) else 0
		check(tufts == 0, "%s: no grass on the paving where anyone fights (%d)" % [city, tufts])
		if c._facade_task >= 0:
			WorkerThreadPool.wait_for_group_task_completion(c._facade_task)
			c._facade_task = -1
		# From a player's eyes the houses in full to GULF_STREET_DETAIL and their proxies on from there,
		# both switched at the same distance; from the plane, to the tier's view distance again.
		for low: bool in [true, false]:
			c._far_flat_low = low
			c.set_view(400.0)
			var want := CityMap.GULF_STREET_DETAIL if low else 400.0
			var ranged := c._detail_nodes.all(func(n: GeometryInstance3D) -> bool: return is_equal_approx(n.visibility_range_end, want))
			check(ranged and c._proxy_mat != null and is_equal_approx(float(c._proxy_mat.get_shader_parameter("detail")), want),
				"%s: its houses in full to %d m %s, their proxies from there" % [city, want, "from the street" if low else "from the plane"])
		c.free()
	var s := CityMap.new()
	s.build("deira", true)
	check(s.get_node_or_null("Sikkas") == null, "deira: no paving on the server")
	s.free()


## Bur Dubai's and Deira's concrete blocks each in a paint of its own (GulfStyle.paint): mostly an
## off-white or a cream, light ones all, the same place the same paint on every machine, and a
## street's worth of them not all one colour.
func test_block_paints() -> void:
	var seen := {}
	var dark := 0
	for i in 400:
		var at := Vector2(float(i % 20) * 37.3 - 300.0, float(i / 20) * 41.9 - 200.0)
		var p := CityMap.GulfStyle.paint(at)
		check(p == CityMap.GulfStyle.paint(at), "the same paint at %s every time" % at)
		dark += 1 if p.get_luminance() < 0.6 else 0
		seen[Color(snappedf(p.r, 0.1), snappedf(p.g, 0.1), snappedf(p.b, 0.1))] = true
	check(dark == 0, "every paint a light one (%d dark of 400)" % dark)
	check(seen.size() >= 5, "a street's worth of blocks in several paints (%d)" % seen.size())
	var total := 0
	for p: Array in CityMap.GulfStyle.PAINTS:
		total += int(p[0])
	check(total == 100, "the paints' shares add up to a hundred (%d)" % total)


func test_gulf_signs() -> void:
	# Bur Dubai's and Deira's own shop signs: one picture, 24 boxes inside it, none overlapping.
	check(ResourceLoader.exists(GulfStyle_.SIGN_ATLAS), "the gulf sign picture is in the game")
	check(GulfStyle_.SIGN_UV.size() == 24, "24 signs (%d)" % GulfStyle_.SIGN_UV.size())
	var unit := Rect2(0.0, 0.0, 1.0, 1.0)
	for i in GulfStyle_.SIGN_UV.size():
		var r: Rect2 = GulfStyle_.SIGN_UV[i]
		check(unit.encloses(r) and r.size.x > 0.0, "sign %d inside the picture" % i)
		for j in range(i + 1, GulfStyle_.SIGN_UV.size()):
			check(not r.intersects(GulfStyle_.SIGN_UV[j]), "signs %d and %d apart" % [i, j])
	var tex: Texture2D = load(GulfStyle_.SIGN_ATLAS)
	var r0: Rect2 = GulfStyle_.SIGN_UV[0]
	var aspect := r0.size.x * tex.get_width() / (r0.size.y * tex.get_height())
	check(absf(aspect - GulfStyle_.SIGN_ASPECT) < 0.05, "the boxes drawn at their shape (%.2f)" % aspect)
