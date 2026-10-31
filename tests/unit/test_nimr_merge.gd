extends TestCase
## NIMR's 23 skinned parts are drawn as one mesh, a surface per material, on one Skin
## (NimrModel._merge): nothing of the model lost.


func test_parts_merged() -> void:
	NimrModel.as_file = true
	var file: Node3D = NimrModel.instantiate()
	NimrModel.as_file = false
	var one: Node3D = NimrModel.instantiate()
	var parts := file.find_children("*", "MeshInstance3D", true, false)
	var merged := one.find_children("*", "MeshInstance3D", true, false)
	var verts := 0
	var tris := 0
	var names := {}
	for mi: MeshInstance3D in parts:
		for s in mi.mesh.get_surface_count():
			verts += (mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			tris += (mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size()
			names[String(mi.mesh.surface_get_material(s).resource_name)] = true
	check(parts.size() == 23, "the file: 23 parts (%d)" % parts.size())
	check(merged.size() == 1, "merged: one mesh (%d)" % merged.size())
	var m: Mesh = (merged[0] as MeshInstance3D).mesh
	check(m.get_surface_count() == names.size(), "a surface per material: %d of %d" % [m.get_surface_count(), names.size()])
	var m_verts := 0
	var m_tris := 0
	for s in m.get_surface_count():
		m_verts += (m.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		m_tris += (m.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size()
		names.erase(String(m.surface_get_material(s).resource_name))
	check(m_verts == verts and m_tris == tris, "every vertex and triangle kept: %d/%d, %d/%d" % [m_verts, verts, m_tris, tris])
	check(names.is_empty(), "every material kept (missing: %s)" % [names.keys()])
	var mi := merged[0] as MeshInstance3D
	check(mi.skin != null and mi.get_node_or_null(mi.skeleton) is Skeleton3D, "on the skeleton, with a Skin")
	var again: Node3D = NimrModel.instantiate()
	check((again.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh == m, "the merged mesh is built once, shared")
	file.free()
	one.free()
	again.free()
