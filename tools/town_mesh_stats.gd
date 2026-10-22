extends SceneTree
## Triangles and vertices of the town's batched buildings, per material, for checking geometry
## budgets after changes to the house builders.
##   godot --headless --path . --script res://tools/town_mesh_stats.gd


func _initialize() -> void:
	var town := TownMap.new()
	root.add_child(town)
	town.build(false)
	var by_material := {}
	var chunks := 0
	var surfaces := 0
	var verts := 0
	for c in town.get_children():
		if c is MeshInstance3D and String(c.name).begins_with("Chunk_"):
			chunks += 1
			for s in c.mesh.get_surface_count():
				surfaces += 1
				var m: Material = c.mesh.surface_get_material(s)
				var key := str(m.get_instance_id())
				if m is StandardMaterial3D and m.albedo_texture:
					key = m.albedo_texture.resource_path.get_file()
				var n: int = c.mesh.surface_get_array_index_len(s)
				by_material[key] = by_material.get(key, 0) + n / 3
				verts += c.mesh.surface_get_array_len(s)
	var total := 0
	for k in by_material:
		total += by_material[k]
		print("  %-40s %7d triangles" % [k, by_material[k]])
	print("  %d chunks, %d surfaces, %d triangles, %d vertices" % [chunks, surfaces, total, verts])
	quit()
