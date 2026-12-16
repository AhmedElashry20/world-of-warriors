extends SceneTree
## NIMR's body as one surface on one atlas (the owner's soldier command, 2026-12-16, steps 1 and 4):
## the eight body materials, each a draw of its own and drawn again into every shadow split, become
## one surface whose UVs point into tools/nimr_atlas_pack.py's maps. The levels of detail are the
## chain's (tools/nimr_lod_chain.gd), each part switching about where it did. The eyes and the
## lenses stay surfaces of their own (NimrDetail, drawn only near).
##   godot --headless --path . -s res://tools/nimr_atlas_bake.gd [-- --save]

## Each level of the merged body at these sizes: every part at the deepest of its own levels
## whose switch comes by SLACK times it. With 1 no part went coarser sooner than it did, but each
## stayed finer for up to a whole step: 15% more triangles than the eight parts (30 soldiers
## 268k -> 314k). sqrt(2), half a step either way, evens it out.
const SCHEDULE := [0.8, 1.6, 3.2, 6.4, 12.8, 25.6, 51.2, 102.4]
const SLACK := 1.41421


func _init() -> void:
	var top: ImporterMesh = (load("res://tools/nimr_lod_chain.gd") as GDScript).chain(20000)
	var out := bake(top)
	var levels := []
	for l in out.get_surface_lod_count(0):
		levels.append(out.get_surface_lod_indices(0, l).size() / 3)
	print("NIMR atlas body: %d surfaces; body %d tris, levels %s" % [out.get_surface_count(),
		(out.get_surface_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3, levels])
	if "--save" in OS.get_cmdline_user_args():
		var err := ResourceSaver.save(out.get_mesh(), NimrModel.ATLAS_BAKED, ResourceSaver.FLAG_COMPRESS)
		print("saved ", NimrModel.ATLAS_BAKED, " ", error_string(err))
	quit()


## The part `i`'s own UV moved into its cell of the atlas (tools/nimr_atlas_pack.py's layout).
static func atlas_uv(uv: Vector2, i: int) -> Vector2:
	return Vector2((i % 4 + (16.0 + uv.x * 992.0) / 1024.0) / 4.0, (i / 4 + (16.0 + uv.y * 992.0) / 1024.0) / 2.0)


static func bake(top: ImporterMesh) -> ImporterMesh:
	var by_name := {}
	for s in top.get_surface_count():
		by_name[String(top.get_surface_material(s).resource_name)] = s
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var index := PackedInt32Array()
	var lods := {}
	for t: float in SCHEDULE:
		lods[t] = PackedInt32Array()
	for i in NimrModel.ATLAS_PARTS.size():
		var s: int = by_name[NimrModel.ATLAS_PARTS[i]]
		var a := top.get_surface_arrays(s)
		var base := verts.size()
		var n := (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		verts.append_array(a[Mesh.ARRAY_VERTEX])
		normals.append_array(a[Mesh.ARRAY_NORMAL])
		tangents.append_array(a[Mesh.ARRAY_TANGENT])
		for uv: Vector2 in a[Mesh.ARRAY_TEX_UV]:
			uvs.append(atlas_uv(uv, i))
		var b: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		if b.size() == n * 4:
			for v in n:
				for k in 4:
					bones.append(b[v * 4 + k])
					weights.append(w[v * 4 + k])
				for k in 4:
					bones.append(0)
					weights.append(0.0)
		else:
			bones.append_array(b)
			weights.append_array(w)
		var own: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for k in own:
			index.append(base + k)
		for t: float in SCHEDULE:
			var pick := own
			for l in top.get_surface_lod_count(s):
				if top.get_surface_lod_size(s, l) <= t * SLACK:
					pick = top.get_surface_lod_indices(s, l)
			var dst: PackedInt32Array = lods[t]
			for k in pick:
				dst.append(base + k)
			lods[t] = dst
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_INDEX] = index
	var mat := StandardMaterial3D.new()
	mat.resource_name = NimrModel.ATLAS_NAME
	var out := ImporterMesh.new()
	out.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods, mat, "", Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
	for keep: String in NimrModel.DETAIL:
		var s: int = by_name[keep]
		var d := {}
		for l in top.get_surface_lod_count(s):
			d[top.get_surface_lod_size(s, l)] = top.get_surface_lod_indices(s, l)
		out.add_surface(Mesh.PRIMITIVE_TRIANGLES, top.get_surface_arrays(s), [], d, top.get_surface_material(s), "",
			top.get_surface_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
	return out
