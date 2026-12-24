extends SceneTree
## Builds a district exactly as the test bed draws it (CityMap: facades, mashrabiya, domes, minarets,
## crenellations, palms, lamps, street furniture) and writes it as one glTF file, so the Unreal
## project starts from the same streets with the style already on them.
##   Godot --path . --rendering-driver opengl3 --script res://tools/maps/export_city_gltf.gd -- <city> <out.glb>
## Needs a real renderer (xvfb-run on Linux): the headless one keeps no mesh data.
##
## Before writing:
## - collision shapes are dropped (Unreal makes its own), and so are the grass tufts (Unreal's
##   foliage tools plant grass);
## - each shader material becomes a plain material named for what it is (M_<style>_<texture set>,
##   e.g. M_najdi_clay_plaster), carrying its colour, normal and roughness textures. glTF cannot
##   carry Godot's shaders, and the name is the key the Unreal side maps to a real material
##   (unreal/Tools/district_materials.json);
## - meshes drawn as loose triangles get their shared corners merged, and no mesh carries tangents
##   (Unreal makes its own from the normals and UVs);
## - surfaces without UVs (the walls, roofs and ground: Godot's shaders project their textures
##   from the world position) get box-projected UVs at the shader's own scale (`metres` per
##   repeat), so a textured material shows the same tiling anywhere;
## - textures go in as JPEG.

var _city: CityMap
var _out := ""
var _t0 := 0
var _style := ""
var _made := {}      # material instance id -> its plain material
var _dropped := {"collision": 0, "grass": 0}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		push_error("usage: -- <city> <out.glb>")
		quit(2)
		return
	_out = args[1]
	_t0 = Time.get_ticks_msec()
	_city = CityMap.new()
	get_root().add_child(_city)
	_city.build(args[0], false)
	_style = String(_city.data.get("style", "generic"))
	_city.facades_everywhere = true
	_city.facades_done.connect(_export)


func _export() -> void:
	print("export: built in %d ms" % (Time.get_ticks_msec() - _t0))
	_prepare()
	var meshes := _city.find_children("*", "MeshInstance3D", true, false).size()
	var multis := _city.find_children("*", "MultiMeshInstance3D", true, false).size()
	print("export: %d meshes, %d instanced sets, %d plain materials; dropped %s" % [meshes, multis, _made.size(), _dropped])
	var doc := GLTFDocument.new()
	# The textures as JPEG (they came as JPEG; PNG would hold them several times larger).
	doc.image_format = "JPEG"
	doc.lossy_quality = 0.85
	var state := GLTFState.new()
	var err := doc.append_from_scene(_city, state)
	if err == OK:
		err = doc.write_to_filesystem(state, _out)
	print("export: ", error_string(err), " ", _out, " in %d ms" % (Time.get_ticks_msec() - _t0))
	quit(0 if err == OK else 1)


func _prepare() -> void:
	# What the player never sees: hidden nodes and shadow-only casters (the map's boundary walls).
	for n: Node in _city.find_children("*", "GeometryInstance3D", true, false):
		if not is_instance_valid(n):
			continue
		var g := n as GeometryInstance3D
		if not g.is_visible_in_tree() or g.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			g.get_parent().remove_child(g)
			g.free()
			_dropped["hidden"] = int(_dropped.get("hidden", 0)) + 1
	for n: Node in _city.find_children("*", "CollisionShape3D", true, false):
		n.get_parent().remove_child(n)
		n.free()
		_dropped["collision"] += 1
	for mm: MultiMeshInstance3D in _city.find_children("*", "MultiMeshInstance3D", true, false):
		var mesh: Mesh = mm.multimesh.mesh if mm.multimesh else null
		if mesh == null or _is_grass(mesh):
			mm.get_parent().remove_child(mm)
			mm.free()
			_dropped["grass"] += 1
			continue
		mm.multimesh.mesh = _indexed(mesh, mm.material_override)
		_plain_materials(mm.multimesh.mesh, mm.material_override)
		mm.material_override = null
	for mi: MeshInstance3D in _city.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		mi.mesh = _indexed(mi.mesh, mi.material_override)
		_plain_materials(mi.mesh, mi.material_override)
		mi.material_override = null


func _is_grass(mesh: Mesh) -> bool:
	for s in mesh.get_surface_count():
		var m := mesh.surface_get_material(s)
		if m is ShaderMaterial and (m as ShaderMaterial).shader and "tuft" in (m as ShaderMaterial).shader.resource_path.to_lower():
			return true
		if m is ShaderMaterial and (m as ShaderMaterial).shader and "grass" in (m as ShaderMaterial).shader.resource_path.to_lower():
			return true
	return false


func _plain_materials(mesh: Mesh, override: Material) -> void:
	for s in mesh.get_surface_count():
		var m: Material = override if override else mesh.surface_get_material(s)
		if m != null:
			mesh.surface_set_material(s, _plain(m))


## A material glTF can carry, named for what it is; one per source material.
func _plain(m: Material) -> Material:
	var key := m.get_instance_id()
	if _made.has(key):
		return _made[key]
	var out: StandardMaterial3D
	var label := ""
	if m is StandardMaterial3D:
		out = m
		label = _set_of(out.albedo_texture)
		if label == "" and out.resource_name == "":
			label = ("vertex_colour" if out.vertex_color_use_as_albedo else "colour_" + out.albedo_color.to_html(false))
	elif m is ShaderMaterial:
		var sm := m as ShaderMaterial
		out = StandardMaterial3D.new()
		var albedo: Texture2D = _param(sm, "albedo_tex")
		out.albedo_texture = albedo
		var tint: Variant = sm.get_shader_parameter("tint")
		if tint is Color:
			out.albedo_color = tint
		var nrm: Texture2D = _param(sm, "normal_tex")
		if nrm:
			out.normal_enabled = true
			out.normal_texture = nrm
		var rough: Texture2D = _param(sm, "rough_tex")
		if rough:
			out.roughness_texture = rough
		label = _set_of(albedo)
		if label == "" and sm.shader and sm.shader.resource_path.get_file() != "":
			label = sm.shader.resource_path.get_file().get_basename().replace(".gdshader", "")
		if label == "":
			label = "shader_%d" % _made.size()
	else:
		out = StandardMaterial3D.new()
	if out.resource_name == "" or m is ShaderMaterial:
		out.resource_name = "M_%s_%s" % [_style, label if label != "" else "plain_%d" % _made.size()]
	_made[key] = out
	return out


static func _param(sm: ShaderMaterial, name: String) -> Texture2D:
	var v: Variant = sm.get_shader_parameter(name)
	return v if v is Texture2D else null


## "res://assets/textures/clay_plaster/clay_plaster_diff_2k.jpg" -> "clay_plaster".
static func _set_of(t: Texture2D) -> String:
	if t == null or t.resource_path == "":
		return ""
	return t.resource_path.get_base_dir().get_file()


## The same mesh with its corners shared (when it was drawn as loose triangles), UVs where it had
## none, and no tangents.
static func _indexed(mesh: Mesh, override: Material) -> Mesh:
	if not mesh is ArrayMesh:
		return mesh
	var am := mesh as ArrayMesh
	var out := ArrayMesh.new()
	out.resource_name = am.resource_name
	for s in am.get_surface_count():
		if am.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
			return mesh
		var arrays := am.surface_get_arrays(s)
		var mat: Material = override if override else am.surface_get_material(s)
		if arrays[Mesh.ARRAY_TEX_UV] == null:
			arrays[Mesh.ARRAY_TEX_UV] = _box_uv(arrays[Mesh.ARRAY_VERTEX], arrays[Mesh.ARRAY_NORMAL], _metres(mat))
		if arrays[Mesh.ARRAY_INDEX] == null:
			var tmp := ArrayMesh.new()
			arrays[Mesh.ARRAY_TANGENT] = null
			tmp.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			var st := SurfaceTool.new()
			st.create_from(tmp, 0)
			st.index()
			arrays = st.commit_to_arrays()
		arrays[Mesh.ARRAY_TANGENT] = null
		_face_out(arrays)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.surface_set_material(out.get_surface_count() - 1, am.surface_get_material(s))
	return out


## A surface whose triangles mostly turn their backs on their own normals (some of the test bed's
## walls: its shaders draw them anyway) gets its triangles turned round, so any viewer that culls
## back faces shows the outside.
static func _face_out(arrays: Array) -> void:
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var n: Variant = arrays[Mesh.ARRAY_NORMAL]
	if idx.is_empty() or not n is PackedVector3Array:
		return
	var ns: PackedVector3Array = n
	var agree := 0
	var against := 0
	for k in range(0, idx.size() - 2, 3):
		var a := v[idx[k]]
		# (Godot's own front faces are clockwise: the exporter turns them for glTF.)
		var face := (v[idx[k + 2]] - a).cross(v[idx[k + 1]] - a)
		if face.dot(ns[idx[k]]) >= 0.0:
			agree += 1
		else:
			against += 1
	if against <= agree:
		return
	for k in range(0, idx.size() - 2, 3):
		var t := idx[k + 1]
		idx[k + 1] = idx[k + 2]
		idx[k + 2] = t
	arrays[Mesh.ARRAY_INDEX] = idx


## How many metres one repeat of the material's texture covers (Godot's shaders: `metres`).
static func _metres(m: Material) -> float:
	if m is ShaderMaterial:
		var v: Variant = (m as ShaderMaterial).get_shader_parameter("metres")
		if (v is float or v is int) and float(v) > 0.0:
			return float(v)
	return 2.0


## UVs from the world position, projected along the normal's main axis, `metres` per repeat.
static func _box_uv(verts: PackedVector3Array, normals: Variant, metres: float) -> PackedVector2Array:
	var uv := PackedVector2Array()
	uv.resize(verts.size())
	var ns: PackedVector3Array = normals if normals is PackedVector3Array else PackedVector3Array()
	for i in verts.size():
		var p := verts[i] / metres
		var n := ns[i].abs() if i < ns.size() else Vector3.UP
		if n.y >= n.x and n.y >= n.z:
			uv[i] = Vector2(p.x, p.z)
		elif n.x >= n.z:
			uv[i] = Vector2(p.z, -p.y)
		else:
			uv[i] = Vector2(p.x, -p.y)
	return uv
