extends SceneTree
## Builds the three Levant districts (damascus, amman, beirut) headless and prints what the
## damascene style added and how long each build step took:
##   godot --headless --path . --script res://tools/damascene_probe.gd


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for c: String in ["damascus", "beirut", "amman"]:
		var m := CityMap.new()
		root.add_child(m)
		var t := Time.get_ticks_msec()
		m.build(c, false)
		print("%s: built in %d ms, roof slabs %d, tiled roofs %d, souq vault bays %d, dress %.0f ms, buildings %d, roof tanks %d" % [c,
			Time.get_ticks_msec() - t, int(m.get_meta("roof_slabs", -1)), int(m.get_meta("tiled_roofs", -1)), int(m.get_meta("souq_vault_bays", -1)),
			float(m.build_times.get("_damascene_dress", -1.0)), (m.data["buildings"] as Array).size(), m.roof_tanks.size()])
		print("  landmarks drawn as themselves: %s" % [m.get_meta("landmarks", [])])
		for mi: Node in m.find_children("Landmark_*", "MeshInstance3D", false, false):
			var mesh := (mi as MeshInstance3D).mesh
			print("  %s: %d vertices, box %s" % [mi.name, mesh.surface_get_array_len(0) if mesh and mesh.get_surface_count() > 0 else 0, mesh.get_aabb() if mesh else AABB()])
		print("  fighting area: centre %s, half %s, district half %s" % [m.play_centre(), m.play_half(), m._half])
		await physics_frame
		await physics_frame
		var space := m.get_world_3d().direct_space_state
		var opened := 0
		for b: Dictionary in m.data["buildings"]:
			if DamasceneStyle.closed(b) and b.get("entered", false):
				opened += 1
		var ok := 0
		var bad: PackedStringArray = []
		for poly: PackedVector2Array in m.no_combat:
			var tri := Geometry2D.triangulate_polygon(poly)
			var inner := (poly[tri[0]] + poly[tri[1]] + poly[tri[2]]) / 3.0 if tri.size() >= 3 else CityMap._centroid(poly)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(inner.x, 300.0, inner.y), Vector3(inner.x, -1.0, inner.y), 1))
			var on: Vector3 = (hit["position"] as Vector3) if not hit.is_empty() else Vector3(inner.x, 0.0, inner.y)
			var to := m.out_of_mosque(on + Vector3(0, 0.05, 0))
			if to != Vector3.INF and to.y < 0.3 and not m.in_no_combat(to) and m.inside_depth(Vector2(to.x, to.z)) <= 0.0:
				ok += 1
			else:
				bad.append("(%.0f,%.0f) roof %.1f -> %s" % [inner.x, inner.y, on.y, to])
		print("  closed: %d churches and the like + mosques = %d in no_combat; landing on each puts you in the street: %d/%d; closed ones opened: %d %s" % [
			int(m.get_meta("closed_worship", -1)), m.no_combat.size(), ok, m.no_combat.size(), opened, ", ".join(bad)])
		m.queue_free()
		await process_frame
	quit()
