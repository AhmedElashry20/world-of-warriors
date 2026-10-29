extends Node
## What the 3D scene is made of, by kind: meshes and multimeshes (instances), surfaces (about a
## draw call each, more with shadows), triangles, and how many cast shadows.
## For the owner's "what is the heaviest thing?":
##   godot --path . --resolution 1280x720 -- --wow-host --wow-bots=0 --wow-map=riyadh --wow-scene-cost

var _rows := {}


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	await get_tree().create_timer(6.0).timeout
	for gi in r.find_children("*", "GeometryInstance3D", true, false):
		var g := gi as GeometryInstance3D
		if not g.is_visible_in_tree():
			continue
		var tris := 0
		var surfaces := 0
		var count := 1
		if g is MeshInstance3D and (g as MeshInstance3D).mesh:
			var m := (g as MeshInstance3D).mesh
			surfaces = m.get_surface_count()
			tris = _tris(m)
		elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh and (g as MultiMeshInstance3D).multimesh.mesh:
			var mm := (g as MultiMeshInstance3D).multimesh
			surfaces = mm.mesh.get_surface_count()
			count = mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
			tris = _tris(mm.mesh) * count
		else:
			continue
		var kind := _kind(g)
		var row: Array = _rows.get(kind, [0, 0, 0, 0]) as Array
		row[0] += 1
		row[1] += surfaces
		row[2] += tris
		row[3] += int(g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		_rows[kind] = row
	var keys := _rows.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return _rows[a][2] > _rows[b][2])
	print("COST kind | nodes | surfaces | k triangles | casting shadows")
	for k: String in keys:
		print("COST %s | %d | %d | %d | %d" % [k, _rows[k][0], _rows[k][1], _rows[k][2] / 1000, _rows[k][3]])
	get_tree().quit()


func _tris(m: Mesh) -> int:
	var t := 0
	for s in m.get_surface_count():
		var a := m.surface_get_arrays(s)
		var idx: PackedInt32Array = (a[Mesh.ARRAY_INDEX] as PackedInt32Array) if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		t += (idx.size() if idx.size() > 0 else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return t


## A kind for the node: its script's class, or its name without the numbers, under its parent's.
func _kind(n: Node) -> String:
	if n is MultiMeshInstance3D:
		var mm := (n as MultiMeshInstance3D).multimesh
		var m := mm.mesh
		var what := m.resource_name if m.resource_name != "" else m.resource_path.get_file()
		if what == "":
			var mat := m.surface_get_material(0)
			what = (mat.resource_path.get_file() if mat and mat.resource_path != "" else "%d tris" % _tris(m))
		var far := (n as MultiMeshInstance3D).visibility_range_end
		return "multi %s (to %d m)" % [what, int(far)]
	var p := n.get_parent()
	var parent: String = String(p.name) if p else ""
	var name: String = String(n.name).rstrip("0123456789_@").split("_")[0]
	var scr: Script = p.get_script() if p else null
	var cls: String = String(scr.get_global_name()) if scr else ""
	return "%s/%s%s" % [cls if cls != "" else parent.rstrip("0123456789@"), name, " (multi)" if n is MultiMeshInstance3D else ""]
