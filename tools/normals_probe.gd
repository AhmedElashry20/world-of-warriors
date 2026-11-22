extends SceneTree
## Which side each triangle of a built district is seen from, against the side its normal (the
## light's) is on. Godot shows a triangle a, b, c from the side away from (b - a) x (c - a): its own
## PlaneMesh, BoxMesh and CylinderMesh are wound so (checked first, below). A triangle whose normal
## is on the other side is lit as if it faced away: a wall towards the sun gets only the sky's light.
##
##   Godot --headless --path . --script res://tools/normals_probe.gd -- [city ...]
##
## Prints, per city and per material, the triangles with the normal on their seen side and those
## without (materials drawn from both sides are listed apart: Godot turns their back faces' normals).
## Ends with "NORMALS OK" when no one-sided triangle has it the other way.
##
## Then which way the walls' faces look: an outside face (not an open house's inside, vertex alpha 0)
## upright and under its building's roof, by a wall, is seen from the street, not from inside the
## building: counted where a step out along its seen side is inside a building and a step back is not.


func _init() -> void:
	var cities := OS.get_cmdline_user_args()
	if cities.is_empty():
		cities = PackedStringArray(["riyadh", "tripoli"])
	var reference_ok := _reference()
	var bad_total := 0
	for city in cities:
		bad_total += await _city(city)
	if reference_ok and bad_total == 0:
		print("NORMALS OK")
	else:
		print("NORMALS: %d one-sided triangles lit from the side they are not seen from" % bad_total)
	quit()


func _reference() -> bool:
	var ok := true
	for m: PrimitiveMesh in [PlaneMesh.new(), BoxMesh.new(), CylinderMesh.new()]:
		var arr := m.get_mesh_arrays()
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var against := 0
		var along := 0
		for k in range(0, idx.size(), 3):
			var g := (v[idx[k + 1]] - v[idx[k]]).cross(v[idx[k + 2]] - v[idx[k]])
			if g.length() < 1e-9:
				continue
			if g.dot(n[idx[k]] + n[idx[k + 1]] + n[idx[k + 2]]) < 0.0:
				against += 1
			else:
				along += 1
		print("reference %s: normal away from (b-a)x(c-a) %d, along it %d" % [m.get_class(), against, along])
		ok = ok and along == 0
	return ok


func _label(mat: Material) -> String:
	if mat == null:
		return "(none)"
	if mat is ShaderMaterial and (mat as ShaderMaterial).shader:
		return (mat as ShaderMaterial).shader.resource_path.get_file()
	if mat is StandardMaterial3D:
		var sm := mat as StandardMaterial3D
		return "standard %s%s" % [sm.albedo_color.to_html(false), " both sides" if sm.cull_mode == BaseMaterial3D.CULL_DISABLED else ""]
	return mat.get_class()


func _two_sided(mat: Material) -> bool:
	if mat is StandardMaterial3D:
		return (mat as StandardMaterial3D).cull_mode == BaseMaterial3D.CULL_DISABLED
	if mat is ShaderMaterial and (mat as ShaderMaterial).shader:
		return (mat as ShaderMaterial).shader.code.contains("cull_disabled")
	return false


func _city(city: String) -> int:
	var m: Node3D = load("res://scenes/maps/city_map.gd").new()
	root.add_child(m)
	m.build(city, false)
	await m.facades_done
	var rows := {}
	var inward := 0
	var outward := 0
	var stack: Array[Node] = [m]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		stack.append_array(node.get_children())
		if not (node is MeshInstance3D) or (node as MeshInstance3D).mesh == null:
			continue
		var mi := node as MeshInstance3D
		var mesh := mi.mesh
		for s in mesh.get_surface_count():
			var mat := mi.material_override if mi.material_override else mesh.surface_get_material(s)
			var key := _label(mat) + (" [both sides]" if _two_sided(mat) else "")
			var arr := mesh.surface_get_arrays(s)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var nr: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			if nr.is_empty():
				continue
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var cols: PackedColorArray = arr[Mesh.ARRAY_COLOR] if arr[Mesh.ARRAY_COLOR] != null else PackedColorArray()
			var count := idx.size() if idx.size() > 0 else v.size()
			if not rows.has(key):
				rows[key] = [0, 0, 0]
			var row: Array = rows[key]
			for k in range(0, count - 2, 3):
				var i0 := idx[k] if idx.size() > 0 else k
				var i1 := idx[k + 1] if idx.size() > 0 else k + 1
				var i2 := idx[k + 2] if idx.size() > 0 else k + 2
				var seen := (v[i2] - v[i0]).cross(v[i1] - v[i0])
				if seen.length() < 1e-9:
					continue
				var nn := nr[i0]
				if nn.length() < 0.5:
					row[2] += 1
				elif seen.dot(nn) > 0.0:
					row[0] += 1
				else:
					row[1] += 1
				var sd := seen.normalized()
				if absf(sd.y) > 0.3 or cols.size() == 0 or cols[i0].a < 0.5:
					continue
				var c := (v[i0] + v[i1] + v[i2]) / 3.0
				var ahead := Vector2(c.x + sd.x * 0.4, c.z + sd.z * 0.4)
				var behind := Vector2(c.x - sd.x * 0.4, c.z - sd.z * 0.4)
				var h_ahead := float(m._height_at(ahead))
				var h_behind := float(m._height_at(behind))
				if h_ahead > c.y + 0.1 and h_behind == 0.0:
					inward += 1
					if inward <= 5:
						print("  seen from inside: %s at %s seen %s" % [key, c.snapped(Vector3.ONE * 0.01), sd.snapped(Vector3.ONE * 0.01)])
				elif h_behind > c.y + 0.1 and h_ahead == 0.0:
					outward += 1
	var bad := 0
	for key: String in rows:
		var row: Array = rows[key]
		print("%s  %-44s seen side %8d   other side %7d   no normal %d" % [city, key, row[0], row[1], row[2]])
		if not key.ends_with("[both sides]"):
			bad += int(row[1]) + int(row[2])
	print("%s  outside faces by a wall: seen from the street %d, from inside the building %d" % [city, outward, inward])
	m.queue_free()
	await process_frame
	return bad
