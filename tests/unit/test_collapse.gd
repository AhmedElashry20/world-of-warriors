extends TestCase
## The shelling's collapses (CityMap.collapse): a building that falls stops nothing at once, its
## neighbours still stand, its heap is solid when it lies there, and a new round raises it.


func _square(at: Vector2, side: float) -> PackedVector2Array:
	return PackedVector2Array([at, at + Vector2(side, 0), at + Vector2(side, side), at + Vector2(0, side)])


## Three houses side by side in one chunk, a mosque beside them: built as the map builds them.
func _street() -> CityMap:
	var map := CityMap.new()
	map.server_only = true
	var faces := PackedVector3Array()
	var kinds := ["house", "house", "mosque", "house"]
	for k in kinds.size():
		var poly := _square(Vector2(k * 12.0, 0.0), 10.0)
		map._close_fall(faces)
		map._close_part(faces)
		var id := map._open_fall({"kind": kinds[k]}, poly, 9.0, faces, map._centroid(poly), null)
		map._open_part(poly, faces, id)
		map._extrude(null, faces, poly, 0.0, 9.0, false)
		if k == 2:
			check_eq(id, -1, "a mosque never falls")
	map._close_fall(faces)
	map._close_part(faces)
	map._solid_buildings(faces)
	return map


func test_a_fallen_building_stops_nothing_and_its_neighbours_stand() -> void:
	var map := _street()
	check_eq(map.falls.size(), 3, "three houses can fall")
	var key := int(map.falls[1][8])
	var before := map._block_faces(key).size()
	map.collapse(1, 0.4)
	var after := map._block_faces(key).size()
	var own := int(map.falls[1][3]) - int(map.falls[1][2])
	check(own > 0 and after == before - own, "its own triangles go at once (%d of %d, %d left)" % [own, before, after])
	check_eq(map.fall_at(Vector2(17.0, 5.0)), 1, "the second house holds its middle")
	check(map.inside_fall(1, Vector3(17.0, 0.5, 5.0)) and not map.inside_fall(1, Vector3(5.0, 0.5, 5.0)), "who is inside it, who is not")
	map.collapse(1, 0.4)
	check_eq(map._block_faces(key).size(), after, "brought down twice: once")
	map.free()


func test_its_heap_is_solid_when_it_lies_there_and_a_new_round_raises_it() -> void:
	var map := _street()
	var key := int(map.falls[0][8])
	var standing := map._block_faces(key).size()
	var solid := [-1]
	map.heap_solid.connect(func(id: int) -> void: solid[0] = id)
	map.collapse(0, 1.0)
	map._falls_step(CityMap.FALL_SECS * 0.5)
	check(map._falling.has(0) and not map.fallen.has(0) and solid[0] == -1, "half way down: still falling, no heap yet")
	map._falls_step(CityMap.FALL_SECS)
	check(map.fallen.has(0) and solid[0] == 0, "down: its heap solid")
	check(map.get_node_or_null("RubbleBody_0") != null, "the heap's body is there")
	check(map.heap_under(0, Vector3(-1.0, 0.0, 5.0)), "a body standing by its wall, where the heap spills, is lifted over it")
	check(not map.heap_under(0, Vector3(-4.0, 0.0, 5.0)) and not map.heap_under(0, Vector3(5.0, 9.0, 5.0)), "one a few metres off, or over it, is not")
	map.raise_all()
	check(map.fallen.is_empty() and map._block_faces(key).size() == standing, "a new round: it stands again, all its walls solid")
	map.free()


func test_buildings_that_touch_share_one_body() -> void:
	var map := _street()
	# (The houses 12 m apart, 10 wide: 2 m between them, each its own block; the mosque too.)
	check_eq(map._block_parts.size(), 4, "four apart: four blocks")
	map.free()
	var joined := CityMap.new()
	joined.server_only = true
	var faces := PackedVector3Array()
	for k in 3:
		var poly := _square(Vector2(k * 10.0, 0.0), 10.0)
		var id := joined._open_fall({"kind": "house"}, poly, 9.0, faces, joined._centroid(poly), null)
		joined._open_part(poly, faces, id)
		joined._extrude(null, faces, poly, 0.0, 9.0, false)
		joined._close_fall(faces)
		joined._close_part(faces)
	joined._solid_buildings(faces)
	check_eq(joined._block_parts.size(), 1, "wall to wall: one block, one body (no seam where they meet)")
	var all := joined._block_faces(0).size()
	joined.collapse(1, 0.0)
	check(joined._block_faces(0).size() < all and joined._block_faces(0).size() > 0, "the middle one falls: its block without it")
	joined.free()


func test_the_heap_is_highest_in_its_middle() -> void:
	var top := 4.0
	var last := INF
	for share: float in [0.0, 0.2, 0.4, 0.6, 0.8, 1.0, 1.2]:
		var y := CityMap._rubble_height(top, share)
		check(y <= last + 0.001, "lower further out (%.2f at %.1f)" % [y, share])
		last = y
	check_near(CityMap._rubble_height(top, 1.0), 0.0, "on the ground at its walls' line", 0.001)
	check(CityMap._rubble_height(top, 0.3) > top * 0.9, "near its top in its middle")


func test_a_canopy_on_a_building_comes_down_with_it_and_is_never_hit_itself() -> void:
	var map := CityMap.new()
	map.server_only = true
	var faces := PackedVector3Array()
	var house := _square(Vector2.ZERO, 10.0)
	var canopy := _square(Vector2(2.0, 2.0), 6.0)
	var h := map._open_fall({"kind": "house"}, house, 9.0, faces, map._centroid(house), null)
	map._open_part(house, faces, h)
	map._extrude(null, faces, house, 0.0, 9.0, false)
	map._close_fall(faces)
	map._close_part(faces)
	var c := map._open_fall({"kind": "roof"}, canopy, 9.5, faces, map._centroid(canopy), null)
	map._open_part(canopy, faces, c)
	map._extrude(null, faces, canopy, 9.2, 9.5, false)
	map._close_fall(faces)
	map._close_part(faces)
	map._solid_buildings(faces)
	check_eq(map.fall_at(Vector2(5.0, 5.0)), h, "a shell there finds the house, not its canopy")
	map.collapse(h, 0.0)
	check(map._falling.has(c), "the canopy on it comes down with it")
	map._falls_step(CityMap.FALL_SECS)
	check(map.get_node_or_null("RubbleBody_%d" % c) == null and map.get_node_or_null("RubbleBody_%d" % h) != null, "one heap: the house's")
	map.free()


func test_what_a_building_carries_goes_with_it_and_comes_back() -> void:
	# (Jeddah's roof rooms and screens are one body of their own, HijaziStyle.roofs: each house's
	# share of it goes when the house falls, and is back for a new round.)
	var map := _street()
	var faces := PackedVector3Array()
	var shares: Array = []
	for id: int in [0, 1, -1]:
		var from := faces.size()
		for t in 2 + id + 1:
			faces.append_array([Vector3(t, 10, 0), Vector3(t, 10, 1), Vector3(t + 1, 10, 0)])
		shares.append([id, from, faces.size()])
	var shape := CollisionShape3D.new()
	var trimesh := ConcavePolygonShape3D.new()
	trimesh.set_faces(faces)
	shape.shape = trimesh
	map.add_child(shape)
	map.add_carried(shape, faces, shares)
	var all := faces.size()
	map.collapse(1, 0.4)
	var left := trimesh.get_faces().size()
	check_eq(left, all - (int(shares[1][2]) - int(shares[1][1])), "the second house's share goes with it")
	map.collapse(0, 0.4)
	check_eq(trimesh.get_faces().size(), int(shares[2][2]) - int(shares[2][1]), "then the first's: what stands on no house is left")
	map.raise_all()
	check_eq(trimesh.get_faces().size(), all, "a new round: all of it back")
	map.free()


func test_its_doors_go_with_it_and_come_back() -> void:
	# (A door left standing at the heap's foot stopped the players climbing it, QA Dec 20.)
	var map := _street()
	map._doors_to_hang.append([Vector2(17.0, 0.0), Vector2(1.0, 0.0), Vector2(0.0, -1.0)])
	map._doors_to_hang.append([Vector2(41.0, 0.0), Vector2(1.0, 0.0), Vector2(0.0, -1.0)])
	map._hang_doors()
	check_eq(map.doors_list.size(), 2, "two doors hung")
	map.collapse(1, 0.4)
	check(bool(map.doors_list[0].get("down", false)) and not bool(map.doors_list[1].get("down", false)), "the fallen house's door is gone, the next house's stays")
	check_eq(map.door_near(Vector3(17.0, 0.0, 0.0), 2.0), -1, "nobody opens a door that is not there")
	map.raise_all()
	check(not bool(map.doors_list[0].get("down", false)), "a new round: the door is back")
	check_eq(map.door_near(Vector3(17.0, 0.0, 0.0), 2.0), 0, "and opens again")
	map.free()
