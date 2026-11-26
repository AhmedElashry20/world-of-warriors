extends TestCase
## The carbine's own holographic sight in the hands (2026-11-27): its two panes of glass are cut out
## of its housing by where they are painted in its texture and drawn clear, its own reticle plate is
## left out, and the ring shows only as the eye comes to the window.

const RIFLE := "res://assets/weapons/rifle_carbine/scene.gltf"


func _tri(a: Vector2, b: Vector2, c: Vector2, uvs: PackedVector2Array, idx: PackedInt32Array) -> void:
	for uv: Vector2 in [a, b, c]:
		idx.append(uvs.size())
		uvs.append(uv)


func test_split_lens_by_place_in_the_texture() -> void:
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var a: Rect2 = Viewmodel.LENS_UV[0]
	var b: Rect2 = Viewmodel.LENS_UV[1]
	# One triangle in each pane, one on the housing, one on the model's reticle plate, and one that
	# only pokes a corner into a pane (its middle is outside).
	_tri(a.position + a.size * 0.2, a.position + a.size * Vector2(0.8, 0.3), a.position + a.size * 0.7, uvs, idx)
	_tri(b.position + b.size * 0.3, b.position + b.size * Vector2(0.6, 0.2), b.position + b.size * 0.6, uvs, idx)
	_tri(Vector2(0.1, 0.1), Vector2(0.2, 0.1), Vector2(0.1, 0.2), uvs, idx)
	var r := Viewmodel.RETICLE_UV
	_tri(r.position + r.size * 0.2, r.position + r.size * Vector2(0.8, 0.3), r.position + r.size * 0.7, uvs, idx)
	_tri(a.position + a.size * 0.1, a.position - Vector2(0.3, 0.0), a.position - Vector2(0.0, 0.3), uvs, idx)
	var parts := Viewmodel.split_lens(uvs, idx)
	check_eq((parts[0] as PackedInt32Array).size(), 6, "the housing keeps its own two triangles")
	check_eq((parts[1] as PackedInt32Array).size(), 6, "the two panes' triangles are the glass")
	check_eq((parts[2] as PackedInt32Array).size(), 3, "the model's reticle plate is left out")
	check_eq(Array(parts[1] as PackedInt32Array), [0, 1, 2, 3, 4, 5], "the panes' triangles, in their order")
	check_eq(Array(parts[2] as PackedInt32Array), [9, 10, 11], "the plate's triangle")
	check_eq((Viewmodel.split_lens(uvs, PackedInt32Array())[0] as PackedInt32Array).size(), 0, "nothing in, nothing out")


func test_compact_surface_keeps_only_the_used_vertices() -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(0, 0, 0), Vector3(9, 9, 9), Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(-9, -9, -9)])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(0.9, 0.9), Vector2(1, 0), Vector2(0, 1), Vector2(0.5, 0.5)])
	arrays[Mesh.ARRAY_TANGENT] = PackedFloat32Array([0, 0, 0, 1, 9, 9, 9, 1, 2, 2, 2, 1, 3, 3, 3, 1, 4, 4, 4, 1])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 3, 1, 4, 0])
	var out := Viewmodel.compact_surface(arrays, PackedInt32Array([3, 0, 2]))
	check_eq(Array(out[Mesh.ARRAY_VERTEX] as PackedVector3Array), [Vector3(0, 1, 0), Vector3(0, 0, 0), Vector3(1, 0, 0)], "the triangle's three vertices, as it names them")
	check_eq(Array(out[Mesh.ARRAY_INDEX] as PackedInt32Array), [0, 1, 2], "renumbered from zero")
	check_eq(Array(out[Mesh.ARRAY_TEX_UV] as PackedVector2Array), [Vector2(0, 1), Vector2(0, 0), Vector2(1, 0)], "their texture places with them")
	check_eq(Array(out[Mesh.ARRAY_TANGENT] as PackedFloat32Array), [3.0, 3.0, 3.0, 1.0, 0.0, 0.0, 0.0, 1.0, 2.0, 2.0, 2.0, 1.0], "and a tangent's four numbers each")
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	var size := mesh.get_aabb().size
	check(absf(size.x - 1.0) < 0.001 and absf(size.y - 1.0) < 0.001 and size.z < 0.001, "a mesh of them is as big as the triangle, not the whole surface (%s)" % size)


func _part(scene: Node, begins: String) -> ArrayMesh:
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		if String(mi.name).begins_with(begins):
			return mi.mesh as ArrayMesh
	return null


func _triangles(mesh: Mesh) -> int:
	var n := 0
	for s in mesh.get_surface_count():
		n += (mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return n


func test_the_carbines_glass_is_cut_out_of_its_sight() -> void:
	var scene: Node = (load(RIFLE) as PackedScene).instantiate()
	var panes := _part(scene, Viewmodel.LENS_PARTS[0])
	check(panes != null, "the sight's part that holds the panes is in the model")
	if panes:
		var all := _triangles(panes)
		var cut := Viewmodel._cut_lens(panes)
		var glass := cut[1] as ArrayMesh
		check(glass != null, "its glass comes out as a mesh of its own")
		if glass:
			check_eq(_triangles(cut[0]) + _triangles(glass), all, "every triangle is housing or glass")
			check(_triangles(glass) >= 40, "both panes (%d triangles)" % _triangles(glass))
			# The model is in centimetres: two panes 3.8 cm wide and 2.9 tall, 2.8 cm apart.
			var size := glass.get_aabb().size
			check_near(size.x, 3.83, "the window's width (cm)", 0.1)
			check_near(size.y, 2.95, "its height", 0.1)
			check_near(size.z, 2.85, "from the front pane to the rear one", 0.1)
			check(glass.surface_get_material(0) == Viewmodel.lens_glass(), "the glass is drawn in clear glass, not the housing's paint")
		check(Viewmodel._cut_lens(panes) == cut, "cut once for every rifle built")
	var plate := _part(scene, Viewmodel.LENS_PARTS[1])
	check(plate != null, "the part that holds the model's reticle plate is in the model")
	if plate:
		var cut := Viewmodel._cut_lens(plate)
		check(cut[1] == null, "no glass in it")
		check_eq(_triangles(plate) - _triangles(cut[0]), 2, "its reticle plate (two triangles) is left out")
	var glass_mat := Viewmodel.lens_glass()
	check(glass_mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and glass_mat.albedo_color.a < 0.15, "the glass is clear (alpha %.2f)" % glass_mat.albedo_color.a)
	scene.free()


func test_the_ring_shows_as_the_eye_comes_to_the_window() -> void:
	check_eq(Viewmodel.reticle_seen(0.0), 0.0, "none of it at the hip")
	check_eq(Viewmodel.reticle_seen(Viewmodel.RETICLE_FROM), 0.0, "nor part of the way up")
	check_eq(Viewmodel.reticle_seen(1.0), 1.0, "all of it aimed")
	var last := 0.0
	for i in 21:
		var seen := Viewmodel.reticle_seen(i / 20.0)
		check(seen >= last, "never fading on the way to the eye (%.2f after %.2f)" % [seen, last])
		last = seen
	check(Viewmodel.HOLO_EYE < Viewmodel.SIGHT_DISTANCE, "the eye comes nearer the holographic sight than an open sight")
	# The sight's back plate is 4 cm behind its middle, and a burst kicks the rifle back 2.5 cm aimed:
	# it must stay beyond the camera's near plane (3 cm) with a centimetre to spare.
	check(Viewmodel.HOLO_EYE - 0.04 - 0.025 >= 0.04, "its back plate stays clear of the camera in a burst (%.3f m from the eye)" % (Viewmodel.HOLO_EYE - 0.04 - 0.025))
