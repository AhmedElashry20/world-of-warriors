extends SceneTree
## Rays straight down over a district's fighting area, every STEP metres: the first face each meets
## should be seen from above. One seen only from below is a hole from the air and from the roofs (a
## roof, a cap, a wall's top drawn the wrong way round: tools/normals_probe.gd checks the light's side,
## this the side it is seen from). A slab's top and its underside at one height count as its top.
##
##   Godot --headless --path . --script res://tools/from_above_probe.gd -- [city [reach]]
##
## Prints the holes by material, colour and height (with one example each: where, and the building
## standing there) and "<city>: N rays from above, M met first a face seen only from below".
const STEP := 1.5
const CELL := 4.0
func _init() -> void:
	var city: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "riyadh"
	var reach := float(OS.get_cmdline_user_args()[1]) if OS.get_cmdline_user_args().size() > 1 else 150.0
	var m: Node3D = load("res://scenes/maps/city_map.gd").new()
	root.add_child(m)
	m.build(city, false)
	await m.facades_done
	var centre: Vector2 = m._play_centre
	var bins := {}
	var tris: Array = []
	var stack: Array[Node] = [m]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		stack.append_array(node.get_children())
		if not (node is MeshInstance3D) or (node as MeshInstance3D).mesh == null:
			continue
		var mi := node as MeshInstance3D
		var xf := mi.global_transform
		for s in mi.mesh.get_surface_count():
			var mat := mi.material_override if mi.material_override else mi.mesh.surface_get_material(s)
			if mat is BaseMaterial3D and (mat as BaseMaterial3D).cull_mode == BaseMaterial3D.CULL_DISABLED:
				continue
			if mat is BaseMaterial3D and (mat as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				continue
			var arr := mi.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var cols = arr[Mesh.ARRAY_COLOR]
			var label := (mat as ShaderMaterial).shader.resource_path.get_file() if mat is ShaderMaterial else "standard"
			var count := idx.size() if idx.size() > 0 else v.size()
			for k in range(0, count - 2, 3):
				var a := xf * (v[idx[k]] if idx.size() else v[k])
				var b := xf * (v[idx[k + 1]] if idx.size() else v[k + 1])
				var c := xf * (v[idx[k + 2]] if idx.size() else v[k + 2])
				var seen := (c - a).cross(b - a)
				if seen.length() < 1e-9 or absf(seen.normalized().y) < 0.2:
					continue
				var lo := Vector2(minf(a.x, minf(b.x, c.x)), minf(a.z, minf(b.z, c.z)))
				var hi := Vector2(maxf(a.x, maxf(b.x, c.x)), maxf(a.z, maxf(b.z, c.z)))
				if hi.x < centre.x - reach or lo.x > centre.x + reach or hi.y < centre.y - reach or lo.y > centre.y + reach:
					continue
				var t := tris.size()
				var col: Color = cols[idx[k] if idx.size() else k] if cols != null and cols.size() > 0 else Color.WHITE
				tris.append([a, b, c, seen.y > 0.0, label, col])
				for gx in range(floori(lo.x / CELL), floori(hi.x / CELL) + 1):
					for gz in range(floori(lo.y / CELL), floori(hi.y / CELL) + 1):
						var key := Vector2i(gx, gz)
						if not bins.has(key):
							bins[key] = []
						(bins[key] as Array).append(t)
	var rays := 0
	var holes := 0
	var by := {}
	var x := centre.x - reach
	while x <= centre.x + reach:
		var z := centre.y - reach
		while z <= centre.y + reach:
			var p := Vector2(x + 0.37, z + 0.21)
			var key := Vector2i(floori(p.x / CELL), floori(p.y / CELL))
			var best := -INF
			var best_t := -1
			for t: int in bins.get(key, []):
				var tr: Array = tris[t]
				var a: Vector3 = tr[0]; var b: Vector3 = tr[1]; var c: Vector3 = tr[2]
				var bc = Geometry2D.point_is_inside_triangle(p, Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z))
				if not bc:
					continue
				var hit = Geometry3D.ray_intersects_triangle(Vector3(p.x, 500.0, p.y), Vector3.DOWN, a, b, c)
				if hit == null:
					hit = Geometry3D.ray_intersects_triangle(Vector3(p.x, 500.0, p.y), Vector3.DOWN, a, c, b)
				# (A slab's top and its underside at one height: the top is what shows.)
				if hit != null and ((hit as Vector3).y > best + 0.002 or absf((hit as Vector3).y - best) <= 0.002 and tr[3]):
					best = maxf(best, (hit as Vector3).y)
					best_t = t
			if best_t >= 0:
				rays += 1
				var tr: Array = tris[best_t]
				if not tr[3]:
					holes += 1
					var k2 := "%s %s y%.1f" % [tr[4], (tr[5] as Color).to_html(false), snappedf(best, 0.5)]
					by[k2] = int(by.get(k2, 0)) + 1
					if int(by[k2]) == 1:
						var hb := ""
						for e: Array in m._near(p):
							if Geometry2D.is_point_in_polygon(p, e[1]):
								hb = "%s h%.1f lv%s" % [(e[2] as Dictionary)["kind"], float((e[2] as Dictionary)["height"]), str((e[2] as Dictionary).get("levels", "?"))]
						print("  e.g. %s at (%.1f, %.1f) tri %s %s %s in building: %s" % [k2, p.x, p.y, tr[0], tr[1], tr[2], hb])
			z += STEP
		x += STEP
	var keys := by.keys()
	keys.sort_custom(func(a, b): return by[a] > by[b])
	for k in keys.slice(0, 15):
		print("  seen only from below, first under the sky: %s  x%d" % [k, by[k]])
	print("%s: %d rays from above, %d met first a face seen only from below" % [city, rays, holes])
	quit()
