extends TestCase
## NIMR's 23 skinned parts are drawn as one mesh on one Skin (NimrModel._merge), split in two (the
## body, and the eyes and lenses drawn only near): the body's eight materials as one surface on one
## atlas (NimrModel.ATLAS_BAKED, the owner's soldier command, Dec 16), nothing of the model lost.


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
	check(merged.size() == 2, "merged: the body and its near detail (%d)" % merged.size())
	var m: Mesh = (merged[0] as MeshInstance3D).mesh
	var surfaces := 0
	var m_verts := 0
	var m_tris := 0
	for one_mi: MeshInstance3D in merged:
		var mm := one_mi.mesh
		surfaces += mm.get_surface_count()
		for s in mm.get_surface_count():
			m_verts += (mm.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			m_tris += (mm.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size()
			var got := String(mm.surface_get_material(s).resource_name)
			names.erase(got)
			if got == NimrModel.ATLAS_NAME:
				for part: String in NimrModel.ATLAS_PARTS:
					names.erase(part)
	var body_mesh: Mesh = (merged[0] as MeshInstance3D).mesh
	check(body_mesh.get_surface_count() == 1 and String(body_mesh.surface_get_material(0).resource_name) == NimrModel.ATLAS_NAME,
		"the body one surface, on the atlas (%d)" % body_mesh.get_surface_count())
	check(surfaces == parts_names(parts) - NimrModel.ATLAS_PARTS.size() + 1, "the body's eight parts in one, the rest a surface each: %d" % surfaces)
	# The top level is the lighter one (tools/nimr_lod_chain.gd, the owner's ~20k target, 2026-12-16):
	# about a quarter of the file's triangles, only the vertices they use.
	check(m_tris / 3 >= 18000 and m_tris / 3 <= 26000 and m_verts < verts,
		"top level about 20k triangles: %d of %d, vertices %d of %d" % [m_tris / 3, tris / 3, m_verts, verts])
	check(names.is_empty(), "every material kept (missing: %s)" % [names.keys()])
	var mi := merged[0] as MeshInstance3D
	check(mi.skin != null and mi.get_node_or_null(mi.skeleton) is Skeleton3D, "on the skeleton, with a Skin")
	var again: Node3D = NimrModel.instantiate()
	check((again.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh == m, "the merged mesh is built once, shared")
	file.free()
	one.free()
	again.free()


static func parts_names(parts: Array) -> int:
	var names := {}
	for mi: MeshInstance3D in parts:
		for s in mi.mesh.get_surface_count():
			names[String(mi.mesh.surface_get_material(s).resource_name)] = true
	return names.size()
