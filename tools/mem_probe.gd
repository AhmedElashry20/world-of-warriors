extends Node
## What a match holds in memory once the map is up: --wow-mem-probe=1 (with --wow-host ...). After 20 s,
## prints the engine's memory counters (static memory, textures, buffers, video) and how many
## nodes, meshes and instances the map made, then quits.


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	await get_tree().create_timer(20.0).timeout
	var mb := func(v: float) -> String: return "%.0f MB" % (v / 1048576.0)
	var meshes := 0
	var multi := 0
	var instances := 0
	var tris := 0
	for n: Node in get_tree().root.find_children("*", "MeshInstance3D", true, false):
		meshes += 1
		var m: Mesh = (n as MeshInstance3D).mesh
		if m is ArrayMesh:
			for k in m.get_surface_count():
				tris += (m as ArrayMesh).surface_get_array_len(k) / 3
	for n: Node in get_tree().root.find_children("*", "MultiMeshInstance3D", true, false):
		multi += 1
		var mm: MultiMesh = (n as MultiMeshInstance3D).multimesh
		instances += mm.instance_count if mm else 0
	print("MEM %s: static %s, textures %s, buffers %s, video %s; %d nodes, %d objects; %d mesh nodes (%dk vertices/3), %d multimeshes with %d instances" % [
		r.map_name + " " + r.match_mode, mb.call(Performance.get_monitor(Performance.MEMORY_STATIC)), mb.call(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)),
		mb.call(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED)), mb.call(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)),
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_COUNT), meshes, tris / 1000, multi, instances])
	# Mesh and multimesh nodes by kind (the mesh's own name, else its class), most first.
	var kinds := {}
	for n: Node in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		var key := ""
		if n is MultiMeshInstance3D:
			var mm: MultiMesh = (n as MultiMeshInstance3D).multimesh
			key = "multi " + (mm.mesh.resource_name if mm and mm.mesh and mm.mesh.resource_name != "" else (mm.mesh.get_class() if mm and mm.mesh else "?")) + " under " + String(n.get_parent().name).left(18)
		elif n is MeshInstance3D:
			var me: Mesh = (n as MeshInstance3D).mesh
			key = "mesh " + (me.resource_name if me and me.resource_name != "" else (me.get_class() if me else "?")) + " under " + String(n.get_parent().name).left(18)
		else:
			continue
		kinds[key] = int(kinds.get(key, 0)) + 1
	var krows: Array = kinds.keys()
	krows.sort_custom(func(x: String, y: String) -> bool: return kinds[x] > kinds[y])
	print("MEM nodes by kind: %s" % ", ".join(krows.slice(0, 20).map(func(k: String) -> String: return "%s x%d" % [k, kinds[k]])))
	print("MEM buffers: %s" % _buffers())
	# The textures the scene's materials and pictures hold, biggest first (width x height x 4, the mipmaps
	# a third more; compressed ones are smaller: this ranks them).
	var seen := {}
	var add_tex := func(t: Variant) -> void:
		if t is Texture2D and not seen.has(t):
			seen[t] = true
	for n: Node in get_tree().root.find_children("*", "", true, false):
		var mats: Array = []
		if n is GeometryInstance3D and (n as GeometryInstance3D).material_override:
			mats.append((n as GeometryInstance3D).material_override)
		if n is MeshInstance3D and (n as MeshInstance3D).mesh:
			var m: Mesh = (n as MeshInstance3D).mesh
			for k in m.get_surface_count():
				if m.surface_get_material(k):
					mats.append(m.surface_get_material(k))
		if n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh and (n as MultiMeshInstance3D).multimesh.mesh:
			var mm: Mesh = (n as MultiMeshInstance3D).multimesh.mesh
			for k in mm.get_surface_count():
				if mm.surface_get_material(k):
					mats.append(mm.surface_get_material(k))
		if n is TextureRect:
			add_tex.call((n as TextureRect).texture)
		for mat: Material in mats:
			if mat is StandardMaterial3D:
				for p in ["albedo_texture", "normal_texture", "roughness_texture", "metallic_texture", "ao_texture", "emission_texture", "detail_albedo"]:
					add_tex.call(mat.get(p))
			elif mat is ShaderMaterial:
				for u: Dictionary in (mat as ShaderMaterial).shader.get_shader_uniform_list() if (mat as ShaderMaterial).shader else []:
					add_tex.call((mat as ShaderMaterial).get_shader_parameter(u["name"]))
	var rows: Array = []
	var total := 0.0
	for t: Texture2D in seen:
		var bytes := t.get_width() * t.get_height() * 4 * 1.33
		total += bytes
		rows.append([bytes, "%s %dx%d" % [t.resource_path.get_file() if t.resource_path != "" else t.get_class(), t.get_width(), t.get_height()]])
	rows.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	print("MEM %d textures in use, about %.0f MB uncompressed; biggest: %s" % [seen.size(), total / 1048576.0, ", ".join(rows.slice(0, 25).map(func(rw: Array) -> String: return "%s (%.0f MB)" % [rw[1], rw[0] / 1048576.0]))])
	get_tree().quit()


## The vertex, index and instance buffers the scene's meshes hold, by what they belong to, biggest first:
## MB, bytes a vertex, and whether the vertices are packed.
func _buffers() -> String:
	var seen := {}
	var by := {}
	var all := 0
	for n: Node in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		var mesh: Mesh = null
		var key := String(n.name).rstrip("0123456789-_")
		if n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh:
			var mm := (n as MultiMeshInstance3D).multimesh
			mesh = mm.mesh
			if not seen.has(mm):
				seen[mm] = true
				var b := mm.buffer.size() * 4
				by["instances"] = (by.get("instances", Vector3.ZERO) as Vector3) + Vector3(b, 0, 0)
				all += b
		elif n is MeshInstance3D:
			mesh = (n as MeshInstance3D).mesh
		if mesh == null or seen.has(mesh):
			continue
		seen[mesh] = true
		for i in mesh.get_surface_count():
			var s := RenderingServer.mesh_get_surface(mesh.get_rid(), i)
			var v := (s["vertex_data"] as PackedByteArray).size() + (s.get("attribute_data", PackedByteArray()) as PackedByteArray).size() + (s.get("skin_data", PackedByteArray()) as PackedByteArray).size()
			var x := (s.get("index_data", PackedByteArray()) as PackedByteArray).size()
			for l: Dictionary in s.get("lods", []):
				x += (l["index_data"] as PackedByteArray).size()
			var mat := mesh.surface_get_material(i)
			if (n as GeometryInstance3D).material_override:
				mat = (n as GeometryInstance3D).material_override
			var what := key if not key.begins_with("@") else String(n.get_parent().name).rstrip("0123456789-_")
			if mat is ShaderMaterial and (mat as ShaderMaterial).shader:
				what += ":" + (mat as ShaderMaterial).shader.resource_path.get_file()
			elif mat is StandardMaterial3D:
				var t := (mat as StandardMaterial3D).albedo_texture
				what += ":" + (t.resource_path.get_file() if t else (mat as StandardMaterial3D).albedo_color.to_html(false))
			if int(s["format"]) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES:
				what += " packed"
			by[what] = (by.get(what, Vector3.ZERO) as Vector3) + Vector3(v, int(s["vertex_count"]), x)
			all += v + x
	var keys: Array = by.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return by[a].x + by[a].z > by[b].x + by[b].z)
	return "%.0f MB; " % (all / 1048576.0) + ", ".join(keys.slice(0, 45).map(func(k: String) -> String:
		var r: Vector3 = by[k]
		return "%s %.1f+%.1f MB (%d B)" % [k, r.x / 1048576.0, r.z / 1048576.0, int(r.x / maxf(r.y, 1.0))]))
