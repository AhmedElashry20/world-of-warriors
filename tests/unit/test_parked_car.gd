extends TestCase
## The far parked cars (2026-12-04, performance): seven surfaces, one per plain colour, drawn as one
## surface by parked_car.gdshader, every part keeping its own material by the index it carries.


func _seven(pickup: bool) -> ArrayMesh:
	var holder := Node3D.new()
	var root := CarModel.build_pickup(holder, Color.WHITE) if pickup else CarModel.build(holder, Color.WHITE)
	CarModel._paint_by_instance(root)
	var mesh := MapKit.merge_nodes(holder)
	holder.free()
	return mesh


func _triangles(mesh: Mesh, s: int) -> int:
	var a := mesh.surface_get_arrays(s)
	return ((a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() if a[Mesh.ARRAY_INDEX] != null else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3


func test_a_far_car_is_one_surface_with_each_part_its_material() -> void:
	for pickup: bool in [false, true]:
		var seven := _seven(pickup)
		var one := CarModel.one_surface(seven)
		var what := "pickup" if pickup else "sedan"
		check_eq(one.get_surface_count(), 1, "%s: one surface (was %d)" % [what, seven.get_surface_count()])
		var mat := one.surface_get_material(0) as ShaderMaterial
		check(mat != null and mat.shader.resource_path == CarModel.PARKED_SHADER, "%s: drawn by the parked car shader" % what)
		if mat == null:
			continue
		var all := 0
		for s in seven.get_surface_count():
			all += _triangles(seven, s)
		check_eq(_triangles(one, 0), all, "%s: every part's triangles" % what)
		var a := one.surface_get_arrays(0)
		var uvs: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var albedos: PackedVector3Array = mat.get_shader_parameter("albedos")
		var params: PackedVector3Array = mat.get_shader_parameter("params")
		var energies: PackedFloat32Array = mat.get_shader_parameter("energies")
		# Each surface's triangles carry its part's index, and that part's uniforms are its material's.
		var count := seven.get_surface_count()
		var at := 0
		var right := true
		for part in count:
			var s := count - 1 - part
			var m := seven.surface_get_material(s) as StandardMaterial3D
			var n := _triangles(seven, s)
			for t in n:
				right = right and is_equal_approx(uvs[idx[(at + t) * 3]].x, float(part))
			at += n
			right = right and albedos[part].is_equal_approx(Vector3(m.albedo_color.r, m.albedo_color.g, m.albedo_color.b))
			right = right and params[part].is_equal_approx(Vector3(m.metallic, m.roughness, 1.0 if m.vertex_color_use_as_albedo else 0.0))
			right = right and is_equal_approx(energies[part], m.emission_energy_multiplier if m.emission_enabled else 0.0)
		check(right, "%s: every triangle's part and every part's colour, metal, roughness, paint and glow" % what)
	check(CarModel.parked_mesh().get_surface_count() == 1 and CarModel.parked_pickup_mesh().get_surface_count() == 1, "the rows' far cars are the one-surface meshes")


func test_a_material_the_shader_cannot_draw_alike_is_left_as_it_is() -> void:
	var seven := _seven(false)
	var textured := (seven.surface_get_material(1) as StandardMaterial3D).duplicate() as StandardMaterial3D
	textured.albedo_texture = PlaceholderTexture2D.new()
	check(not CarModel.plain(textured), "a texture is not a plain colour")
	var clear := (seven.surface_get_material(1) as StandardMaterial3D).duplicate() as StandardMaterial3D
	clear.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	check(not CarModel.plain(clear), "nor is a see-through one")
	seven.surface_set_material(1, textured)
	check(CarModel.one_surface(seven) == seven, "a mesh with one is left as it is")
