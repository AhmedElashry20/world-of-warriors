extends TestCase
## Our own cars, goods and street pieces (tools/assets/blender/own): there, light enough, standing in
## the room of what they take the place of, and their batches sound.


func test_own_cars() -> void:
	for style: String in ["sedan", "classic", "pickup", "minibus"]:
		var near := CarModel.own_mesh(style)
		var far := CarModel.own_mesh(style, true)
		check(near != null and far != null, "%s is there, near and far" % style)
		if near == null or far == null:
			continue
		var box := near.get_aabb()
		check(absf(box.position.y) < 0.03 and box.size.y > 1.3 and box.size.y < 2.3, "%s stands on the ground (%s)" % [style, box])
		check(box.size.z > box.size.x * 1.9, "%s lies along z" % style)
		check(_tris(near) < 11500, "%s near is under 11.5 thousand triangles (%d)" % [style, _tris(near)])
		check(_tris(far) < 2000 and far.get_surface_count() == 1, "%s far is one light surface (%d)" % [style, _tris(far)])


func test_street_pieces_fit_where_the_old_ones_stood() -> void:
	check(OwnWares.ready(), "the wares are imported")
	for model: String in OwnWares.STREET_PIECES:
		var old := MapKit.merged_mesh(model).get_aabb()
		for k in int(OwnWares.STREET_PIECES[model][1]):
			var mesh := OwnWares.street_mesh(model, k)
			check(mesh != null, "%s has its own piece %d" % [model, k])
			if mesh == null:
				continue
			var box := mesh.get_aabb()
			# (Or wholly within it: one air conditioner's outdoor unit where the old model had two.)
			check((box.position.distance_to(old.position) < 0.45 and box.end.distance_to(old.end) < 0.5) or old.grow(0.1).encloses(box), "%s %d stands in the old one's room (%s, was %s)" % [model, k, box, old])
			check(_tris(mesh) < 4000, "%s %d is under 4 thousand triangles (%d)" % [model, k, _tris(mesh)])


func test_own_trees() -> void:
	for kind: String in ["ficus_0", "ficus_1", "neem"]:
		var mesh := OwnWares.tree(kind)
		check(mesh != null, "%s is there" % kind)
		if mesh == null:
			continue
		var box := mesh.get_aabb()
		check(box.position.y > -0.15 and box.position.y < 0.05, "%s stands on the ground (%s)" % [kind, box])
		check(box.size.y > 5.0 and box.size.y < 12.5, "%s is a street tree's height (%s)" % [kind, box])
		check(_tris(mesh) < 1000, "%s is under a thousand triangles (%d)" % [kind, _tris(mesh)])


func test_own_fronts() -> void:
	check(OwnFronts.ready(), "the fronts' sheet is imported")
	var shrub := OwnWares.tree("shrub")
	check(shrub != null and shrub.get_aabb().size.x < 2.8 and _tris(shrub) < 300, "a shrub fits its planter")
	for k in 2:
		var kiosk := OwnWares.named_mesh("promenade_kiosk_%d" % k)
		check(kiosk != null and _tris(kiosk) < 2000 and absf(kiosk.get_aabb().size.y - 2.84) < 0.05, "kiosk %d stands as high as its solid" % k)
	var tiles: Array[Rect2] = []
	for t in OwnFronts.Tile.size():
		var r := OwnFronts.rect(t)
		check(Rect2(0, 0, 1, 1).encloses(r), "tile %d is on the sheet" % t)
		check(not tiles.any(func(o: Rect2) -> bool: return o.intersects(r)), "tile %d has its own place" % t)
		tiles.append(r)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for turn in 4:
		var o3 := Vector3.BACK.rotated(Vector3.UP, turn * PI * 0.5)
		OwnFronts.railing(st, OwnFronts.Tile.RAIL_SCROLL, Vector3(9, 0, 9) * turn, o3, 2.0, 0.8, 3.0, Color.WHITE, 0.09, 17 * turn)
	var a := st.commit_to_arrays()
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var wrong := 0
	for i in v.size() / 3:
		# (Godot's front faces wind clockwise.)
		if (v[i * 3 + 1] - v[i * 3]).cross(v[i * 3 + 2] - v[i * 3]).dot(n[i * 3]) > 0.0:
			wrong += 1
	check(wrong == 0, "every piece of a railing faces the way it is lit (%d wrong)" % wrong)


func test_a_shops_board_says_what_it_sells() -> void:
	check(OwnWares.signs_ready(), "the boards are imported")
	for room in 16:
		for hh in 6:
			var pick := OwnWares.sign_of(room, hh)
			check(pick >= 0 and pick < OwnWares.SIGN_COUNT, "room %d has a board (%d)" % [room, pick])
			var says := pick if pick < 16 else int(OwnWares.SIGN_SECOND.find_key(pick) if OwnWares.SIGN_SECOND is Dictionary else -1)
			check(says == room, "room %d's board %d is its own" % [room, pick])


func test_a_batch_is_one_sound_surface() -> void:
	var b := OwnWares.Batch.new()
	check(b.empty(), "a new batch is empty")
	b.front(OwnWares.Shop.SPICES, Vector3(1, 0, 2), Vector3.RIGHT, Vector3.BACK, 2.6, 2.3, 5.0)
	var n := OwnWares.set_out(b, OwnWares.Shop.GREENS, Vector3.ZERO, Vector3.RIGHT, Vector3.BACK, 2.6, 0.6, 2.2, 1234, 5.0)
	check(n >= 4, "a greengrocer sets out crates (%d)" % n)
	var made := b.made()
	var size := (made[0][Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	for k in [Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_CUSTOM0]:
		check(made[0][k].size() == size, "every corner has its %d" % k)
	var last := (made[0][Mesh.ARRAY_INDEX] as PackedInt32Array).size() + 1
	for idx: PackedInt32Array in [made[0][Mesh.ARRAY_INDEX]] + (made[1] as Dictionary).values():
		check(idx.size() <= last and idx.size() % 3 == 0, "each level is lighter than the last (%d)" % idx.size())
		last = idx.size()
		for i in idx:
			if i < 0 or i >= size:
				check(false, "an index out of the mesh")
				break
	check((made[0][Mesh.ARRAY_CUSTOM0] as PackedFloat32Array)[0] == 5.0, "it falls with its building")


## Every picture on the fronts' sheet has its own place on it, clear of the others; the wall pieces keep to the
## lower half (make_walls.py).
func test_the_fronts_sheet_has_a_place_for_each() -> void:
	var tiles := OwnFronts.Tile.size()
	for t in tiles:
		var r := OwnFronts.rect(t)
		check(r.position.x >= 0.0 and r.position.y >= 0.0 and r.end.x <= 1.0 and r.end.y <= 1.0, "tile %d is on the sheet" % t)
		check((r.position.y >= 0.5) == (t >= OwnFronts.Tile.MURAL_0), "tile %d is in its half" % t)
		for u in range(t + 1, tiles):
			check(not r.intersects(OwnFronts.rect(u)), "tiles %d and %d lie apart" % [t, u])
	var tex := load(OwnFronts.SHEET) as Texture2D
	check(tex != null and tex.get_width() == 2048 and tex.get_height() == 4096, "the sheet is 2048 by 4096")


static func _tris(mesh: Mesh) -> int:
	var n := 0
	for s in mesh.get_surface_count():
		n += (mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return n


## The lowest graphics level's pieces: the second level's triangles in the first one's place, on the
## vertices that one uses, and the shape's size kept.
func test_light_pieces() -> void:
	if not OwnWares.ready():
		return
	OwnWares.warm()
	var whole := OwnWares.piece("cartons")
	var light := OwnWares.light_piece(whole)
	check((light[0] as PackedVector3Array).size() <= (whole[0] as PackedVector3Array).size(), "no more vertices")
	check_eq((light[4] as PackedInt32Array).size(), (whole[5] as PackedInt32Array).size(), "its first level is the second")
	var top := 0
	for i: int in light[4]:
		top = maxi(top, i)
	check(top < (light[0] as PackedVector3Array).size() and (light[1] as PackedVector3Array).size() == (light[0] as PackedVector3Array).size(), "every index has its vertex")
	var size := func(v: PackedVector3Array) -> Vector3:
		var b := AABB(v[0], Vector3.ZERO)
		for p in v:
			b = b.expand(p)
		return b.size
	check((size.call(light[0]) as Vector3).distance_to(size.call(whole[0])) < 0.05, "the same size")


## A long wall is cut into the same houses whichever end it is told from, none thinner than a front door's bay;
## a short one is one house.
func test_long_walls_are_cut_into_houses() -> void:
	check(HousePaint.cuts(Vector2.ZERO, Vector2(20.0, 0.0)).size() == 0, "a short wall is one house")
	for l: float in [30.0, 61.0, 118.0]:
		var a := Vector2(3.0, -7.0)
		var b := a + Vector2(0.6, 0.8) * l
		var one := HousePaint.cuts(a, b)
		var two := HousePaint.cuts(b, a)
		check(one.size() == two.size(), "as many houses from either end")
		var last := 0.0
		for k in one.size():
			check(absf(one[k] - (l - two[two.size() - 1 - k])) < 0.01, "cut at the same places")
			check(one[k] - last > 5.0, "no house a sliver")
			last = one[k]
		check(l - last > 5.0, "nor the last")


## The dressed landmarks are on their maps by the names OwnLandmarks looks for, and a dome, a cone and an
## arch come out sound: every index in range, every normal of length one, each lighter level lighter.
func test_own_landmarks() -> void:
	var found := {}
	var spread := 0.0
	for city: String in ["beirut", "cairo_downtown", "cairo", "riyadh", "damascus", "algiers"]:
		for b: Dictionary in CityMap.load_data(city)["buildings"]:
			if OwnLandmarks.which(b) != "":
				found[OwnLandmarks.which(b)] = String(b["kind"])
				var poly := PackedVector2Array()
				for q: Array in b["poly"]:
					poly.append(Vector2(q[0], q[1]))
				if Geometry2D.is_polygon_clockwise(poly):
					poly.reverse()
				# What is drawn on a wall stands on it: not behind the solid one, nor a step before it.
				for w: Array in OwnCityLandmarks.joined(poly):
					for t: float in [0.1, 0.5, 0.9]:
						var at: Vector2 = (w[0] as Vector2) + (w[1] as Vector2) * float(w[3]) * t
						check(not Geometry2D.is_point_in_polygon(at + (w[2] as Vector2) * 0.01, poly), "its wall not sunk in the solid one")
						spread = maxf(spread, at.distance_to(_nearest(poly, at)))
	check(spread < 1.3, "nor away from it")
	for kind: String in OwnCityLandmarks.NAMES.values():
		check(found.has(kind), kind + " is on its map")
	for kind: String in ["azhar", "hussein", "turki"]:
		check(found.get(kind, "") == "mosque", "closed as a mosque")
	check(found.get("amin", "") == "mosque", "Al-Amin mosque is there, and closed as a mosque")
	check(found.has("museum"), "the Egyptian Museum is there")
	var b := OwnWares.Batch.new()
	b.dome(Vector3.ZERO, 5.0, 1.0, OwnWares.patch("blue"), OwnWares.patch("teal"), 0.0)
	b.cone(Vector3.ZERO, 1.0, 0.2, 4.0, OwnWares.patch("cream"), 0.0)
	b.finial(Vector3.ZERO, 2.0, OwnWares.patch("ochre"), 0.0)
	OwnLandmarks._arch(b, Vector3.ZERO, Vector3.RIGHT, Vector3.BACK, 2.0, 3.0, 1.2, "black", "cream", 0.2, 0.1, 0.0, 1)
	OwnLandmarks._arch(b, Vector3.ZERO, Vector3.RIGHT, Vector3.BACK, 2.0, 3.0, -1.0, "black", "cream", 0.2, 0.1, 0.0, 1)
	OwnCityLandmarks._merlons(b, [[Vector2.ZERO, Vector2.RIGHT, Vector2(0, -1), 12.0]], 3.0, 1.0, 1.2, 0.4, 3, "cream", 0.0)
	OwnCityLandmarks._triangles(b, Vector2.ZERO, 3.0, [Vector2.ZERO, Vector2.RIGHT, Vector2(0, -1), 12.0], 3, 0.6, 0.0)
	for n in b.normals:
		check(absf(n.length() - (1.0)) < 0.01, "a normal of length one")
	for k in 3:
		for i in b.levels[k]:
			check(i >= 0 and i < b.verts.size(), "an index in range")
	check(b.levels[0].size() > b.levels[1].size(), "each level is lighter")
	check(b.levels[1].size() > b.levels[2].size(), "each level is lighter")
	# Cut in four, not a triangle lost at any level.
	for k in 3:
		var sum := 0
		for q: OwnWares.Batch in OwnLandmarks.quarters(b, Vector2(1.0, 0.0)):
			sum += q.levels[k].size()
			for i in q.levels[k]:
				check(i >= 0 and i < q.verts.size() and q.verts.size() == q.falls.size(), "an index in range")
		check(sum == b.levels[k].size(), "every triangle in one of the four")
	var mid := 0
	for t in range(0, b.levels[0].size(), 3):
		var p := b.verts[b.levels[0][t]]
		var q := b.verts[b.levels[0][t + 1]]
		var r := b.verts[b.levels[0][t + 2]]
		if (q - p).cross(r - p).dot(b.normals[b.levels[0][t]]) > 0.0001:
			mid += 1
	check(mid == 0, "every face faces the way its normal does")


func _nearest(poly: PackedVector2Array, at: Vector2) -> Vector2:
	var best := poly[0]
	for i in poly.size():
		var q := Geometry2D.get_closest_point_to_segment(at, poly[i], poly[(i + 1) % poly.size()])
		if q.distance_squared_to(at) < best.distance_squared_to(at):
			best = q
	return best
