extends Node
## Bakes the carbine others hold seen from afar (SoldierModel.FAR_GUN, Quality.far_gun_from): the
## seven meshes a soldier's carbine is drawn in (the body's four materials, the sight's housing and
## glass, the magazine) as one surface, each vertex coloured from its own texture where its UV
## falls, one plain material. A soldier's carbine was 7 of his ~23 draws on the low tier (Dec 16,
## tools/soldier_stress.tscn --census); past a few metres it is a few pixels and its colours carry.
##   godot --path . res://tools/bake_far_carbine.tscn
## Writes SoldierModel.FAR_GUN. Run as a scene (the gun's scripts need the Settings autoload).

func _ready() -> void:
	var parent := Node3D.new()
	add_child(parent)
	Viewmodel.build_rifle(parent, 0.84)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var images := {}
	for mi: MeshInstance3D in parent.find_children("*", "MeshInstance3D", true, false):
		if not mi.is_visible_in_tree() or mi.mesh == null or String(mi.name).contains("Glass"):
			continue
		var xf := parent.global_transform.affine_inverse() * mi.global_transform
		for s in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(s)
			var mat := mi.get_active_material(s)
			var tint := Color(0.16, 0.16, 0.16)
			var img: Image = null
			var tex: Texture2D = null
			if mat is BaseMaterial3D:
				tint = (mat as BaseMaterial3D).albedo_color
				tex = (mat as BaseMaterial3D).albedo_texture
			elif mat is ShaderMaterial:
				for p in ["albedo_tex", "albedo_texture", "texture_albedo"]:
					if (mat as ShaderMaterial).get_shader_parameter(p) is Texture2D:
						tex = (mat as ShaderMaterial).get_shader_parameter(p)
						break
			if tex:
				if not images.has(tex):
					var im := tex.get_image()
					if im and im.is_compressed():
						im.decompress()
					images[tex] = im
				img = images[tex]
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV] if arr[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
			var ind: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			var base := verts.size()
			for i in v.size():
				verts.append(xf * v[i])
				norms.append((xf.basis * n[i]).normalized() if n.size() > i else Vector3.UP)
				var c := tint
				if img and uv.size() > i:
					var u := Vector2(fposmod(uv[i].x, 1.0), fposmod(uv[i].y, 1.0))
					c = tint * img.get_pixel(mini(int(u.x * img.get_width()), img.get_width() - 1),
						mini(int(u.y * img.get_height()), img.get_height() - 1))
				c.a = 1.0
				cols.append(c)
			for i in ind:
				idx.append(base + i)
			print("  %s surface %d: %d tris, %s" % [mi.name, s, ind.size() / 3, "texture" if img else "colour %s" % tint])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	# (Picked from the maps as they are, sRGB; linear they drew pale. Partly metal, as the gun is.)
	mat.vertex_color_is_srgb = true
	mat.metallic = 0.4
	mat.roughness = 0.55
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, mat)
	im.generate_lods(25.0, 60.0, [])
	# From 8 m on, a few thousand triangles: the generated level nearest 6k as its top, then levels
	# again below it (the carbine's own 58k are for the hands).
	var best := idx
	for l in im.get_surface_lod_count(0):
		var li := im.get_surface_lod_indices(0, l)
		if absi(li.size() / 3 - 6000) < absi(best.size() / 3 - 6000):
			best = li
	var top := ImporterMesh.new()
	top.add_surface(Mesh.PRIMITIVE_TRIANGLES, preload("res://tools/nimr_lod_chain.gd").keep_used(arrays, best), [], {}, mat)
	top.generate_lods(25.0, 60.0, [])
	im = top
	idx = best
	var out := im.get_mesh()
	var lods := []
	for l in im.get_surface_lod_count(0):
		lods.append(im.get_surface_lod_indices(0, l).size() / 3)
	var err := ResourceSaver.save(out, SoldierModel.FAR_GUN, ResourceSaver.FLAG_COMPRESS)
	print("FAR CARBINE %d tris, lods %s -> %s %s" % [idx.size() / 3, lods, SoldierModel.FAR_GUN, error_string(err)])
	get_tree().quit()
