extends SceneTree
## The soldier body's chain of levels of detail with a lighter top level (the owner's targets,
## 2026-12-16: about 20k / 8k / 3k triangles). Godot's generate_lods keeps level 0 at the file's
## full count (84k, the helmet alone 27k), so this takes, surface by surface, the generated level
## nearest to the share of the 20k target, keeps only the vertices it uses (UVs, normals, bones and
## weights as they were: only the triangle list changes), and generates the levels again below it.
##   godot --headless --path . -s res://tools/nimr_lod_chain.gd [-- --save] [--target=20000]
## Without --save it only prints the counts.

## The face, the eyes and the lenses keep at least half their triangles (the face is what the eye
## goes to up close, and they are few); the helmet (27k) and the pouches (18k) give the most.
const KEEP_HALF := ["Mark_HeadMasked", "Mark_Eye", "Mark_SunGlusses_Glus"]


func _init() -> void:
	var save := "--save" in OS.get_cmdline_user_args()
	var target := 20000
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--target="):
			target = int(a.get_slice("=", 1))
	var top := chain(target, true)
	if save:
		var err := ResourceSaver.save(top.get_mesh(), NimrModel.BAKED, ResourceSaver.FLAG_COMPRESS)
		print("saved ", NimrModel.BAKED, " ", error_string(err))
	quit()


## The chain itself (also tools/nimr_atlas_bake.gd's start): a surface per material, the top level
## about `target` triangles, its levels generated below it.
static func chain(target: int, verbose := false) -> ImporterMesh:
	var scene: Node3D = (load(NimrModel.SCENE) as PackedScene).instantiate()
	var parts: Array[MeshInstance3D] = []
	parts.assign(scene.find_children("*", "MeshInstance3D", true, false))
	var merged := NimrModel._merged_mesh(parts)
	var full := ImporterMesh.new()
	var total := 0
	for s in merged.get_surface_count():
		var arrays := merged.surface_get_arrays(s)
		total += (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		full.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, merged.surface_get_material(s),
			"", merged.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
	full.generate_lods(25.0, 60.0, [])
	var kept := 0
	for s in full.get_surface_count():
		if String(full.get_surface_material(s).resource_name) in KEEP_HALF:
			kept += (full.get_surface_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 6
	var share := float(target - kept) / (total - kept * 2)
	var top := ImporterMesh.new()
	var top_total := 0
	for s in full.get_surface_count():
		var arrays := full.get_surface_arrays(s)
		var base: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var half := String(full.get_surface_material(s).resource_name) in KEEP_HALF
		var want := (0.5 if half else share) * base.size()
		var best := base
		for l in full.get_surface_lod_count(s):
			var idx := full.get_surface_lod_indices(s, l)
			if absf(idx.size() - want) < absf(best.size() - want):
				best = idx
		var packed := keep_used(arrays, best)
		top_total += best.size() / 3
		if verbose:
			print("  %-22s %6d -> %6d tris, %6d -> %6d verts" % [full.get_surface_material(s).resource_name,
				base.size() / 3, best.size() / 3, (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(),
				(packed[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()])
		top.add_surface(Mesh.PRIMITIVE_TRIANGLES, packed, [], {}, full.get_surface_material(s), "",
			full.get_surface_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
	top.generate_lods(25.0, 60.0, [])
	# The body's triangle count at each level (a surface with fewer levels stays at its last).
	var levels := 0
	for s in top.get_surface_count():
		levels = maxi(levels, top.get_surface_lod_count(s))
	var row := ["LOD0 %d" % top_total]
	for l in levels:
		var n := 0
		for s in top.get_surface_count():
			var c := top.get_surface_lod_count(s)
			n += (top.get_surface_lod_indices(s, mini(l, c - 1)).size() if c > 0 else
				(top.get_surface_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size()) / 3
		row.append("LOD%d %d" % [l + 1, n])
	if verbose:
		print("NIMR body: full %d tris; chain %s" % [total, ", ".join(row)])
	scene.free()
	return top


## `arrays` with only the vertices that `indices` uses, and `indices` renumbered to them.
static func keep_used(arrays: Array, indices: PackedInt32Array) -> Array:
	var count := (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var remap := PackedInt32Array()
	remap.resize(count)
	remap.fill(-1)
	var order := PackedInt32Array()
	var out_idx := PackedInt32Array()
	out_idx.resize(indices.size())
	for i in indices.size():
		var v := indices[i]
		if remap[v] < 0:
			remap[v] = order.size()
			order.append(v)
		out_idx[i] = remap[v]
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	for a in Mesh.ARRAY_MAX:
		var src = arrays[a]
		if src == null or a == Mesh.ARRAY_INDEX:
			continue
		var per := 1
		if a == Mesh.ARRAY_TANGENT or a == Mesh.ARRAY_BONES or a == Mesh.ARRAY_WEIGHTS:
			per = src.size() / count
		var dst = src.duplicate()
		dst.resize(order.size() * per)
		for j in order.size():
			for k in per:
				dst[j * per + k] = src[order[j] * per + k]
		out[a] = dst
	out[Mesh.ARRAY_INDEX] = out_idx
	return out
