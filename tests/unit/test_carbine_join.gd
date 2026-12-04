extends TestCase
## The carbine's pieces joined into one mesh a material (2026-12-04, performance): the same
## triangles in the same places, and at every distance the same level of detail of each piece as
## when it was drawn on its own.

const RIFLE := "res://assets/weapons/rifle_carbine/scene.gltf"


func test_joined_levels_pick_what_each_piece_picked() -> void:
	# Piece A: two triangles, one coarser level at 0.5. Piece B: two triangles, levels at 0.2 and 0.9.
	var full: Array[PackedInt32Array] = [PackedInt32Array([0, 1, 2, 3, 4, 5]), PackedInt32Array([6, 7, 8, 9, 10, 11])]
	var lods := [[[0.5, PackedInt32Array([0, 1, 2])]], [[0.2, PackedInt32Array([6, 7, 8])], [0.9, PackedInt32Array([9, 10, 11])]]]
	var out := Viewmodel.joined_lods(full, lods)
	var keys := out.keys()
	keys.sort()
	check_eq(keys, [0.2, 0.5, 0.9], "a level at every edge length either piece has one at")
	check_eq(Array(out[0.2] as PackedInt32Array), [0, 1, 2, 3, 4, 5, 6, 7, 8], "at 0.2 A is whole, B at its first level")
	check_eq(Array(out[0.5] as PackedInt32Array), [0, 1, 2, 6, 7, 8], "at 0.5 both at their first level")
	check_eq(Array(out[0.9] as PackedInt32Array), [0, 1, 2, 9, 10, 11], "at 0.9 B at its second")
	check(Viewmodel.joined_lods(full, [[], []]).is_empty(), "pieces with no levels: none")


## The renderer's choice (MeshStorage::mesh_surface_get_lod): the last level whose edge length is
## within the error allowed; the whole surface when none is. Returns its index list.
func _pick(whole: PackedInt32Array, lods: Array, allowed: float) -> PackedInt32Array:
	var chosen := whole
	for l: Array in lods:
		if float(l[0]) > allowed:
			break
		chosen = l[1]
	return chosen


func test_the_joined_carbine_draws_what_its_pieces_drew() -> void:
	var scene: Node3D = (load(RIFLE) as PackedScene).instantiate()
	var groups := {}
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var xf := Transform3D.IDENTITY
		var n: Node = mi
		while n != scene:
			xf = (n as Node3D).transform * xf
			n = n.get_parent()
		var mat := mi.get_active_material(0)
		if not groups.has(mat):
			groups[mat] = []
		(groups[mat] as Array).append([mi.mesh, 0, xf])
	check_eq(groups.size(), 5, "the model's five materials")
	var levels_seen := 0
	for mat: Material in groups:
		var list: Array = groups[mat]
		var joined := Viewmodel.joined_mesh(list)
		check(joined != null and joined.get_surface_count() == 1, "%s: one surface" % mat.resource_name)
		if joined == null:
			continue
		var j := joined.surface_get_arrays(0)
		var jv: PackedVector3Array = j[Mesh.ARRAY_VERTEX]
		var ji: PackedInt32Array = j[Mesh.ARRAY_INDEX]
		var verts := 0
		var tris := 0
		var all_edges: Array[float] = []
		var pieces: Array = []
		var base := 0
		var placed := true
		for it: Array in list:
			var a := (it[0] as ArrayMesh).surface_get_arrays(0)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			for k in range(0, v.size(), maxi(v.size() / 7, 1)):
				placed = placed and jv[base + k].is_equal_approx((it[2] as Transform3D) * v[k])
			var lods := Viewmodel.surface_lods(it[0], 0)
			for l: Array in lods:
				all_edges.append(float(l[0]))
			pieces.append([idx, lods, base])
			verts += v.size()
			tris += idx.size() / 3
			base += v.size()
		check(placed, "%s: every piece's vertices where the piece had them" % mat.resource_name)
		check_eq(jv.size(), verts, "%s: all the pieces' vertices" % mat.resource_name)
		check_eq(ji.size() / 3, tris, "%s: all the pieces' triangles (%d)" % [mat.resource_name, tris])
		var jl := Viewmodel.surface_lods(joined, 0)
		levels_seen += jl.size()
		# At each piece's own edge lengths, just short of them, and beyond them all.
		var tries: Array[float] = [0.0, 1e9]
		for e in all_edges:
			tries.append_array([e, e * 0.999, e * 1.001])
		var same := true
		var first_bad := ""
		for allowed in tries:
			var want := PackedInt32Array()
			for p: Array in pieces:
				for i: int in _pick(p[0], p[1], allowed):
					want.append(i + int(p[2]))
			var got := _pick(ji, jl, allowed)
			if got != want and first_bad == "":
				first_bad = "at %.4f: %d indices, the pieces' %d" % [allowed, got.size(), want.size()]
			same = same and got == want
		check(same, "%s: at every distance the triangles the pieces drew there%s" % [mat.resource_name, (" (" + first_bad + ")") if first_bad != "" else ""])
	check(levels_seen > 0, "the joined meshes keep levels of detail (%d)" % levels_seen)
	scene.free()
