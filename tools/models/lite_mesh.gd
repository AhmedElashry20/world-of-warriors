extends SceneTree
## A light copy of a scanned Poly Haven model for the phones (the owner, Nov 24, on his phone:
## "the game's level is still 5%": the street's concrete barriers were 16-triangle boxes, because
## the scan is 24 to 61 thousand triangles): the model simplified by Godot's own mesh simplifier
## (the one that makes its LODs on import) to at most `max_tris`, the vertices it no longer uses
## dropped, its own LODs made again under that, and its material the imported model's (its scanned
## textures, by their res:// paths). Written beside the model as <model>_lite.res.
##   godot --headless --path . --script res://tools/models/lite_mesh.gd -- <model> <max triangles>

const MODELS := "res://assets/models/%s/%s.gltf"


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		print("LITE usage: <model> <max triangles>")
		quit(1)
		return
	var model := args[0]
	var most := int(args[1])
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(ProjectSettings.globalize_path(MODELS % [model, model]), state) != OK or state.get_meshes().size() != 1:
		print("LITE %s: not one mesh in its glTF" % model)
		quit(1)
		return
	var im: ImporterMesh = (state.get_meshes()[0] as GLTFMesh).mesh
	if im.get_surface_count() != 1:
		print("LITE %s: %d surfaces (one wanted)" % [model, im.get_surface_count()])
		quit(1)
		return
	var arrays := im.get_surface_arrays(0)
	var base_tris := (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	im.generate_lods(25.0, 60.0, [])
	var pick := PackedInt32Array(arrays[Mesh.ARRAY_INDEX])
	# (A model already within `most` is kept whole: the shutters are 552 triangles.)
	for l in (im.get_surface_lod_count(0) if base_tris > most else 0):
		var idx := im.get_surface_lod_indices(0, l)
		if idx.size() / 3 <= most:
			pick = idx
			break
	var lite := compact(arrays, pick)
	var out := ImporterMesh.new()
	# The imported model's material: its textures by their own paths, not copies.
	var imported: PackedScene = load(MODELS % [model, model])
	var root := imported.instantiate()
	var mat: Material = null
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		mat = mi.get_active_material(0)
		break
	root.free()
	out.add_surface(Mesh.PRIMITIVE_TRIANGLES, lite, [], {}, mat, "lite")
	out.generate_lods(25.0, 60.0, [])
	var mesh := out.get_mesh()
	var path := "res://assets/models/%s/%s_lite.res" % [model, model]
	var err := ResourceSaver.save(mesh, path)
	print("LITE %s: %d -> %d triangles, %d vertices, %d LODs under it, saved %s (%s)" % [model, base_tris,
		(lite[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3, (lite[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(),
		out.get_surface_lod_count(0), path, error_string(err)])
	quit(0 if err == OK else 1)


## The surface's arrays with only the vertices `indices` uses, renumbered.
static func compact(arrays: Array, indices: PackedInt32Array) -> Array:
	var count := (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var remap := PackedInt32Array()
	remap.resize(count)
	remap.fill(-1)
	var keep := PackedInt32Array()
	var out_idx := PackedInt32Array()
	out_idx.resize(indices.size())
	for i in indices.size():
		var v := indices[i]
		if remap[v] < 0:
			remap[v] = keep.size()
			keep.append(v)
		out_idx[i] = remap[v]
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	for k in Mesh.ARRAY_MAX:
		var a: Variant = arrays[k]
		if a == null or k == Mesh.ARRAY_INDEX:
			continue
		out[k] = _pick(a, keep, count)
	out[Mesh.ARRAY_INDEX] = out_idx
	return out


static func _pick(a: Variant, keep: PackedInt32Array, count: int) -> Variant:
	if a is PackedVector3Array:
		var r := PackedVector3Array()
		for v in keep:
			r.append(a[v])
		return r
	if a is PackedVector2Array:
		var r2 := PackedVector2Array()
		for v in keep:
			r2.append(a[v])
		return r2
	if a is PackedColorArray:
		var rc := PackedColorArray()
		for v in keep:
			rc.append(a[v])
		return rc
	if a is PackedFloat32Array:
		var stride := (a as PackedFloat32Array).size() / count
		var rf := PackedFloat32Array()
		for v in keep:
			for s in stride:
				rf.append(a[v * stride + s])
		return rf
	if a is PackedInt32Array:
		var stride_i := (a as PackedInt32Array).size() / count
		var ri := PackedInt32Array()
		for v in keep:
			for s in stride_i:
				ri.append(a[v * stride_i + s])
		return ri
	return a
