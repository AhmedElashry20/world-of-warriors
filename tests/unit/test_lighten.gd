extends TestCase
## MapKit.lighten: scanned props simplified to within a few millimetres, the coarser levels kept
## as LODs; light meshes left as they are.


func _sphere(rings: int) -> ArrayMesh:
	var s := SphereMesh.new()
	s.rings = rings
	s.radial_segments = rings * 2
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, s.get_mesh_arrays())
	return m


func _tris(m: ArrayMesh) -> int:
	return (m.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3


func test_light_mesh_kept() -> void:
	var m := _sphere(8)
	check(_tris(m) <= MapKit.LIGHT_FROM, "a small sphere is light")
	check(MapKit.lighten(m) == m, "a light mesh is returned as it is")


func test_heavy_mesh_lightened() -> void:
	var m := _sphere(90)
	var before := _tris(m)
	var out := MapKit.lighten(m)
	check(before > MapKit.LIGHT_FROM, "a fine sphere is heavy (%d)" % before)
	check(_tris(out) < before, "fewer triangles: %d from %d" % [_tris(out), before])
	check(out.get_aabb().size.distance_to(m.get_aabb().size) < 0.02, "the same size")
