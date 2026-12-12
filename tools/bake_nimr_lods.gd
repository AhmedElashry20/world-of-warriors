extends SceneTree
## Bakes NIMR's merged body (NimrModel._merged_mesh: the file's 23 parts as one, a surface per
## material) with levels of detail, so a soldier far off draws a fraction of its ~61k triangles:
##   godot --headless --path . -s res://tools/bake_nimr_lods.gd
## Writes NimrModel.BAKED, which NimrModel loads in place of merging at run time (a merged
## ArrayMesh built in code has no levels of detail, and the phone can't make them).


func _init() -> void:
	var scene: Node3D = (load(NimrModel.SCENE) as PackedScene).instantiate()
	var parts: Array[MeshInstance3D] = []
	parts.assign(scene.find_children("*", "MeshInstance3D", true, false))
	var merged := NimrModel._merged_mesh(parts)
	var im := ImporterMesh.new()
	var tris := 0
	for s in merged.get_surface_count():
		var arrays := merged.surface_get_arrays(s)
		tris += (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, merged.surface_get_material(s),
			"", merged.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
	im.generate_lods(25.0, 60.0, [])
	var lods := 0
	for s in im.get_surface_count():
		lods += im.get_surface_lod_count(s)
	var out := im.get_mesh()
	var err := ResourceSaver.save(out, NimrModel.BAKED, ResourceSaver.FLAG_COMPRESS)
	print("NIMR baked: %d surfaces, %d triangles, %d levels of detail in all -> %s (%s)" % [
		out.get_surface_count(), tris, lods, NimrModel.BAKED, error_string(err)])
	for s in im.get_surface_count():
		var row := []
		for l in im.get_surface_lod_count(s):
			row.append("%d" % (im.get_surface_lod_indices(s, l).size() / 3))
		print("  surface %d: %d tris, lods %s" % [s, (im.get_surface_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3, ", ".join(row)])
	scene.free()
	quit()
