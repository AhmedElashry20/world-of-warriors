extends SceneTree
## Loads a district's glTF tiles (unreal/Tools/district_to_gltf.py) the way any glTF importer would,
## and saves pictures of it from above at an angle: a check that the files open, and of what they hold.
##   Godot --path . --rendering-driver opengl3 --script res://tools/maps/preview_district.gd -- <tiles dir> <out.png> [zoom: 1 = all, 0.3 = closer] [centre x z]

var _dir := ""
var _out := ""
var _frames := 0
var _report := {}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		push_error("usage: -- <tiles dir> <out.png>")
		quit(2)
		return
	_dir = args[0]
	_out = args[1]
	var root := Node3D.new()
	get_root().add_child(root)
	var d := DirAccess.open(_dir)
	if d == null:
		push_error("no folder " + _dir)
		quit(2)
		return
	var files := 0
	var meshes := 0
	var tris := 0
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for f in d.get_files():
		if not f.ends_with(".glb"):
			continue
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		if doc.append_from_file(_dir.path_join(f), state) != OK:
			push_error("cannot read " + f)
			quit(1)
			return
		var scene := doc.generate_scene(state)
		root.add_child(scene)
		# Materials coloured by their vertices (export_city_gltf.gd names them *vertex_colour*), as
		# the Unreal side will draw them.
		for q in scene.find_children("*", "MeshInstance3D", true, false):
			var qm: Mesh = (q as MeshInstance3D).mesh
			for k in qm.get_surface_count():
				var mat := qm.surface_get_material(k)
				if mat is StandardMaterial3D and "vertex_colour" in mat.resource_name:
					(mat as StandardMaterial3D).vertex_color_use_as_albedo = true
					(mat as StandardMaterial3D).vertex_color_is_srgb = true
		files += 1
		for mi in scene.find_children("*", "MeshInstance3D", true, false):
			var m: Mesh = (mi as MeshInstance3D).mesh
			meshes += 1
			for s in m.get_surface_count():
				tris += m.surface_get_arrays(s)[Mesh.ARRAY_INDEX].size() / 3
			var box: AABB = (mi as MeshInstance3D).get_aabb()
			lo = lo.min(box.position)
			hi = hi.max(box.end)
	_report = {"files": files, "meshes": meshes, "triangles": tris, "min": lo, "max": hi}
	print("preview: ", _report)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.light_energy = 0.75
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 2500.0
	root.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.72, 0.85)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.55, 0.6, 0.7)
	env.environment.ambient_light_energy = 0.35
	root.add_child(env)
	var cam := Camera3D.new()
	cam.near = 2.0
	cam.far = 6000.0
	root.add_child(cam)
	var mid := (lo + hi) * 0.5
	if args.size() > 4:
		mid = Vector3(float(args[3]), 0.0, float(args[4]))
	var span := maxf(hi.x - lo.x, hi.z - lo.z) * (float(args[2]) if args.size() > 2 else 1.0)
	cam.look_at_from_position(mid + Vector3(0.0, span * 0.5, span * 0.55), Vector3(mid.x, 0.0, mid.z + span * 0.05))
	cam.make_current()


func _process(_dt: float) -> bool:
	_frames += 1
	if _frames == 8:
		var img := get_root().get_texture().get_image()
		img.save_png(_out)
		print("preview: saved ", _out)
		return true
	return false
