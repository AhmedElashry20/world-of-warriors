extends SceneTree
## Measures the coplanar overlap between consecutive visual street pieces in a real city map.
## Run: godot --headless --path . --script res://tools/road_join_probe.gd


func _initialize() -> void:
	var data := CityMap.load_data("jeddah_hamra")
	var low_cost := _street_cost(data, Quality.LOW)
	var high_cost := _street_cost(data, Quality.HIGH)
	var old_area := 0.0
	var joined_area := 0.0
	var old_overlaps := 0
	var joined_overlaps := 0
	var shared_edges := 0
	var joins := 0
	for street: Dictionary in data.get("streets", []):
		var pts: Array = street.get("pts", [])
		var half := float(street.get("width", 6.0)) * 0.5
		for at in range(1, pts.size() - 1):
			var p0 := Vector2(pts[at - 1][0], pts[at - 1][1])
			var p1 := Vector2(pts[at][0], pts[at][1])
			var p2 := Vector2(pts[at + 1][0], pts[at + 1][1])
			if p0.distance_to(p1) < 0.05 or p1.distance_to(p2) < 0.05:
				continue
			joins += 1
			var old_a := CityMap.street_quad(pts, at - 1, half, false)
			var old_b := CityMap.street_quad(pts, at, half, false)
			var new_a := CityMap.street_quad(pts, at - 1, half, true)
			var new_b := CityMap.street_quad(pts, at, half, true)
			var oa := _overlap_area(old_a, old_b)
			var na := _overlap_area(new_a, new_b)
			old_area += oa
			joined_area += na
			old_overlaps += 1 if oa > 0.0001 else 0
			joined_overlaps += 1 if na > 0.0001 else 0
			shared_edges += 1 if new_a[1].is_equal_approx(new_b[0]) and new_a[2].is_equal_approx(new_b[3]) else 0
	print("ROAD JOIN PROBE city=jeddah_hamra joins=%d" % joins)
	print("ROAD JOIN PROBE old overlaps=%d area_m2=%.3f" % [old_overlaps, old_area])
	print("ROAD JOIN PROBE high overlaps=%d area_m2=%.3f shared_edges=%d" % [joined_overlaps, joined_area, shared_edges])
	print("ROAD JOIN PROBE low draws=%d primitives=%d high draws=%d primitives=%d" % [low_cost[0], low_cost[1], high_cost[0], high_cost[1]])
	# Four almost-reversing OSM bends still cross by a sliver after the 2x-width miter cap. The
	# former geometry overlaps at every join; keep the real-map gate below one thousandth of that.
	quit(0 if joins > 0 and shared_edges == joins and joined_area < old_area * 0.001 else 1)


func _street_cost(data: Dictionary, level: int) -> Array:
	var settings := root.get_node_or_null("Settings")
	if settings == null:
		settings = load("res://autoload/settings.gd").new()
		settings.name = "Settings"
		root.add_child(settings)
	settings.auto_graphics = false
	settings.graphics = level
	var city := CityMap.new()
	city.city = "jeddah_hamra"
	city.data = data
	root.add_child(city)
	city._streets()
	var draws := 0
	var primitives := 0
	for child in city.get_children():
		if child is not MeshInstance3D or (child as MeshInstance3D).mesh == null:
			continue
		var mesh := (child as MeshInstance3D).mesh
		for surface in mesh.get_surface_count():
			draws += 1
			var arrays := mesh.surface_get_arrays(surface)
			var indices = arrays[Mesh.ARRAY_INDEX]
			primitives += indices.size() / 3 if indices != null and not indices.is_empty() else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	city.free()
	return [draws, primitives]


func _overlap_area(a: Array, b: Array) -> float:
	var total := 0.0
	for poly: PackedVector2Array in Geometry2D.intersect_polygons(PackedVector2Array(a), PackedVector2Array(b)):
		total += absf(_signed_area(poly))
	return total


func _signed_area(poly: PackedVector2Array) -> float:
	var twice := 0.0
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		twice += a.x * b.y - b.x * a.y
	return twice * 0.5
