extends SceneTree
## Prints NIMR's merged body as split (NimrBody, NimrDetail): surfaces, materials, levels of detail.
func _init() -> void:
	var n := NimrModel.instantiate()
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		var m := mi.mesh as ArrayMesh
		var line := "%s lod_bias %.2f surfaces %d:" % [mi.name, mi.lod_bias, m.get_surface_count()]
		for s in m.get_surface_count():
			var mat := m.surface_get_material(s)
			var d := RenderingServer.mesh_get_surface(m.get_rid(), s)
			line += " %s(lods %d)" % [String(mat.resource_name) if mat else "?", (d.get("lods", []) as Array).size()]
		print(line)
	n.free()
	quit()
