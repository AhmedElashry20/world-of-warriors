extends Node
## What the district's meshes in the street view are, by kind of material and whether they are flat
## (under a metre high): the nodes in the camera's frustum, their surfaces, and visibility ranges.
##   godot --path . --resolution 1280x720 -- --wow-host --wow-bots=0 --wow-map=riyadh --wow-flat-probe
const STREET := [Vector3(-178.9, 0.0, -166.6), -133.0]


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	await get_tree().create_timer(8.0).timeout
	var me: NetPlayer = r.local_player
	var yaw := deg_to_rad(float(STREET[1]))
	me.global_position = STREET[0]
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = yaw
		return f
	for i in 40:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var cam := get_viewport().get_camera_3d()
	var rows := {}
	var total := 0
	for n in r.map.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if not mi.is_visible_in_tree() or mi.mesh == null:
			continue
		var ab := mi.global_transform * mi.get_aabb()
		if not _in_view(cam, ab):
			continue
		var d := cam.global_position.distance_to(ab.get_center())
		if mi.visibility_range_end > 0.0 and d - ab.size.length() * 0.5 > mi.visibility_range_end:
			continue
		var flat := mi.get_aabb().size.y < 1.0
		for s in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(s)
			var key := "%s %s %s" % ["FLAT" if flat else "tall", (mat.shader.resource_path.get_file() if mat is ShaderMaterial and mat.shader else mat.get_class()), (mat.resource_path.get_file() if mat and mat.resource_path != "" else "")]
			if not rows.has(key):
				rows[key] = [0, 0.0]
			rows[key][0] += 1
			if rows[key][0] <= 3:
				print("FLAT   e.g. %s parent %s size %s verts %d" % [mi.name, mi.get_parent().name, mi.get_aabb().size.snapped(Vector3.ONE * 0.1), (mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()])
			rows[key][1] += mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX].size() / 3.0 if false else 0.0
			total += 1
	var keys := rows.keys()
	keys.sort_custom(func(a, b) -> bool: return rows[a][0] > rows[b][0])
	print("FLAT total surfaces in view: %d" % total)
	for k in keys:
		print("FLAT %d x %s" % [rows[k][0], k])
	print("FLAT done")
	get_tree().quit()


func _in_view(cam: Camera3D, ab: AABB) -> bool:
	for planes in [cam.get_frustum()]:
		for p: Plane in planes:
			var inside := false
			for i in 8:
				if p.distance_to(ab.get_endpoint(i)) <= 0.0:
					inside = true
					break
			if not inside:
				return false
	return true
