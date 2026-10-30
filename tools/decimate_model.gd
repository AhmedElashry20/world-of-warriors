extends SceneTree
## A downloaded glTF model brought under a triangle budget for the game (docs/ASSET_PLAN.md: a
## palm 6 k, a parked car 15 k), with no Blender on this Mac: each mesh is simplified with the
## simplifier in Godot's importer (ImporterMesh.generate_lods, meshoptimizer), the most detailed
## level that keeps the whole model within the budget is kept, the textures are shrunk to at
## most `max_tex` pixels a side, and the result is written as one .glb with its textures inside.
##   godot --headless --path . --script res://tools/decimate_model.gd -- <in.gltf|glb> <out.glb> <triangles> [max_tex=1024] [thin=<part>:<k> ...]
## Each part's level is chosen on its own: while over the budget, the part with the most
## triangles goes one level down (so parts that cost little keep their detail). `thin=<part>:<k>`
## keeps one in k of a part's pieces (its separate islands of triangles, e.g. a palm's leaflet
## cards, which the simplifier cannot merge) before simplifying; `keep=<part>` never simplifies a
## part (only thins it).


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3:
		print("DECIMATE usage: <in> <out.glb> <triangles> [max_tex]")
		quit(1)
		return
	var budget := int(args[2])
	var max_tex := int(args[3]) if args.size() > 3 and args[3].is_valid_int() else 1024
	var thin := {}
	var keep: PackedStringArray = []
	for a: String in args.slice(3):
		if a.begins_with("thin="):
			var kv := a.trim_prefix("thin=").split(":")
			thin[kv[0]] = int(kv[1])
		elif a.begins_with("keep="):
			keep.append(a.trim_prefix("keep="))
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(args[0], state) != OK:
		print("DECIMATE cannot read %s" % args[0])
		quit(1)
		return
	# Every mesh's simplified levels, and the triangles at each.
	var meshes: Array[ImporterMesh] = []
	var before := 0
	for gm: GLTFMesh in state.get_meshes():
		var im := gm.mesh
		before += _tris(im, -1)
		var thinned := ImporterMesh.new()
		for s in im.get_surface_count():
			var arrays := im.get_surface_arrays(s)
			for part: String in thin:
				if im.get_surface_name(s).contains(part):
					arrays[Mesh.ARRAY_INDEX] = _thin(arrays[Mesh.ARRAY_INDEX], int(thin[part]))
			thinned.add_surface(im.get_surface_primitive_type(s), arrays, [], {}, im.get_surface_material(s), im.get_surface_name(s))
		thinned.generate_lods(25.0, 60.0, [])
		gm.mesh = thinned
		meshes.append(thinned)
	# Every surface: [mesh, surface, its level (-1: full)]; the most costly one steps down until
	# the whole fits.
	var parts: Array = []
	for im in meshes:
		for s in im.get_surface_count():
			# (`keep=<part>`: never simplified, only thinned: a palm's leaflet cards come apart.)
			var held := false
			for k: String in keep:
				held = held or im.get_surface_name(s).contains(k)
			parts.append([im, s, -1, held])
	var total := _total(parts)
	while total > budget:
		var worst: Array = []
		var worst_t := -1
		for p: Array in parts:
			var im: ImporterMesh = p[0]
			if p[3] or int(p[2]) + 1 >= im.get_surface_lod_count(p[1]):
				continue
			var t := _part_tris(p)
			if t > worst_t:
				worst_t = t
				worst = p
		if worst.is_empty():
			break
		worst[2] = int(worst[2]) + 1
		total = _total(parts)
	print("DECIMATE %s: %d triangles; thinned %s; chosen levels give %d (budget %d)" % [args[0].get_file(), before, thin, total, budget])
	if total > budget:
		print("DECIMATE no levels fit the budget")
		quit(1)
		return
	# Each mesh rebuilt from its parts' chosen levels.
	for gm: GLTFMesh in state.get_meshes():
		var im := gm.mesh
		var out := ImporterMesh.new()
		for s in im.get_surface_count():
			var arrays := im.get_surface_arrays(s)
			for p: Array in parts:
				if p[0] == im and p[1] == s and int(p[2]) >= 0:
					arrays[Mesh.ARRAY_INDEX] = im.get_surface_lod_indices(s, p[2])
			out.add_surface(im.get_surface_primitive_type(s), arrays, [], {}, im.get_surface_material(s), im.get_surface_name(s))
			print("DECIMATE   %s: %d" % [im.get_surface_name(s), (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3])
		gm.mesh = out
	# Textures shrunk.
	var shrunk := 0
	for tex in state.get_images():
		var img: Image = tex.get_image() if tex else null
		if img and maxi(img.get_width(), img.get_height()) > max_tex:
			if img.is_compressed():
				img.decompress()
			var k := float(max_tex) / maxi(img.get_width(), img.get_height())
			img.resize(int(img.get_width() * k), int(img.get_height() * k), Image.INTERPOLATE_LANCZOS)
			(tex as ImageTexture).set_image(img)
			shrunk += 1
	var scene := doc.generate_scene(state)
	var out_doc := GLTFDocument.new()
	var out_state := GLTFState.new()
	out_doc.append_from_scene(scene, out_state)
	var err := out_doc.write_to_filesystem(out_state, args[1])
	var after := 0
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		after += _tris_mesh(mi.mesh)
	print("DECIMATE wrote %s: %d triangles, %d textures shrunk to %d px, ok %s" % [args[1], after, shrunk, max_tex, err == OK])
	scene.free()
	quit()


func _part_tris(p: Array) -> int:
	var im: ImporterMesh = p[0]
	if int(p[2]) < 0:
		return (im.get_surface_arrays(p[1])[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return im.get_surface_lod_indices(p[1], p[2]).size() / 3


func _total(parts: Array) -> int:
	var t := 0
	for p: Array in parts:
		t += _part_tris(p)
	return t


## One in `k` of the separate pieces (islands of triangles joined by shared vertices) of a surface.
func _thin(indices: PackedInt32Array, k: int) -> PackedInt32Array:
	var parent := {}
	var find := func(x: int) -> int:
		return x
	# Union-find over the vertices, by the triangles that join them.
	var root := func(x: int) -> int:
		while parent.get(x, x) != x:
			parent[x] = parent.get(parent[x], parent[x])
			x = parent[x]
		return x
	for t in range(0, indices.size(), 3):
		var a: int = root.call(indices[t])
		for j in [1, 2]:
			var b: int = root.call(indices[t + j])
			if a != b:
				parent[b] = a
	var ids := {}
	var out := PackedInt32Array()
	for t in range(0, indices.size(), 3):
		var r: int = root.call(indices[t])
		if not ids.has(r):
			ids[r] = ids.size()
		if int(ids[r]) % k == 0:
			out.append_array([indices[t], indices[t + 1], indices[t + 2]])
	return out


## Triangles of an ImporterMesh at LOD `lod` (-1: the full mesh).
func _tris(im: ImporterMesh, lod: int) -> int:
	var t := 0
	for s in im.get_surface_count():
		var n := im.get_surface_lod_count(s)
		if lod >= 0 and n > 0:
			t += im.get_surface_lod_indices(s, mini(lod, n - 1)).size() / 3
		else:
			var a := im.get_surface_arrays(s)
			var idx: Variant = a[Mesh.ARRAY_INDEX]
			t += ((idx as PackedInt32Array).size() if idx != null else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return t


func _tris_mesh(m: Mesh) -> int:
	var t := 0
	if m == null:
		return 0
	for s in m.get_surface_count():
		var a := m.surface_get_arrays(s)
		var idx: Variant = a[Mesh.ARRAY_INDEX]
		t += ((idx as PackedInt32Array).size() if idx != null else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return t
