extends SceneTree
## How big a district's facades are (the windows, doors, bays, shutters and their lit and glass
## meshes, CityMap._facades_for): vertices, indices, the bytes their vertex and index buffers take,
## and how long the worker threads took to make them.
##   godot --headless --path . --script res://tools/facade_size_probe.gd -- <district> [<district> ...]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var districts: Array = OS.get_cmdline_user_args()
	if districts.is_empty():
		districts = ["jeddah", "cairo"]
	for d: String in districts:
		var c := CityMap.new()
		c.build(d, false)
		var t0 := Time.get_ticks_msec()
		while c.facades_pending and Time.get_ticks_msec() - t0 < 120000:
			c._process_timed(0.0)
			OS.delay_msec(5)
		var made_ms := Time.get_ticks_msec() - t0
		var mats := [c._openings_material(), c._lit_material()]
		var meshes := 0
		var verts := 0
		var indices := 0
		var tris := 0
		var vbytes := 0
		for n in c.get_children():
			var mi := n as MeshInstance3D
			if mi == null or mi.mesh == null or mi.mesh.get_surface_count() == 0 or not (mi.mesh.surface_get_material(0) in mats):
				continue
			var a := (mi.mesh as ArrayMesh).surface_get_arrays(0)
			meshes += 1
			var v := (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			verts += v
			var idx: Variant = a[Mesh.ARRAY_INDEX]
			var ni := (idx as PackedInt32Array).size() if idx != null else 0
			indices += ni
			tris += (ni if ni > 0 else v) / 3
			# Per vertex as the renderer keeps them (uncompressed): position 12, normal 4 (packed),
			# colour 4 (RGBA8), UV 8 where there are UVs; indices 4 bytes each past 65535 vertices,
			# else 2.
			var per := 12 + 4 + 4 + (8 if a[Mesh.ARRAY_TEX_UV] != null else 0)
			vbytes += v * per + ni * (4 if v > 65535 else 2)
		var st: Dictionary = c.facade_lod_stats
		vbytes += int(st.get("lod_bytes", 0))
		print("FACADES %s: %d meshes, %d triangles, %d vertices, %d indices, %.1f MB of buffers (%.1f of them levels of detail); made in %d ms" % [
			d, meshes, tris, verts, indices, vbytes / 1048576.0, float(st.get("lod_bytes", 0)) / 1048576.0, made_ms])
		print("FACADES %s levels of detail: %d meshes with them, %d levels; triangles at each mesh's coarsest %d (%.0f %% of the full)" % [
			d, int(st.get("meshes", 0)), int(st.get("levels", 0)), int(st.get("coarsest", 0)), 100.0 * float(st.get("coarsest", 0)) / maxf(tris, 1.0)])
		c.free()
	quit()
