extends TestCase
## The street's plain things by night (NightProps): the same material in a shader that takes the lamps' light,
## and as it was afterwards.


func test_plain_things_take_the_lamps_light_and_give_it_back() -> void:
	var root := Node3D.new()
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.2, 0.3, 0.5)
	steel.roughness = 0.6
	steel.metallic = 0.3
	steel.vertex_color_use_as_albedo = true
	var lamp := StandardMaterial3D.new()
	lamp.emission_enabled = true
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var mesh := ArrayMesh.new()
	for m: Material in [steel, lamp, glass]:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, BoxMesh.new().get_mesh_arrays())
		mesh.surface_set_material(mesh.get_surface_count() - 1, m)
	var one := MeshInstance3D.new()
	one.mesh = mesh
	root.add_child(one)
	var many := MultiMeshInstance3D.new()
	many.multimesh = MultiMesh.new()
	many.multimesh.mesh = mesh
	root.add_child(many)
	var painted := MeshInstance3D.new()
	painted.mesh = mesh
	painted.material_override = steel
	root.add_child(painted)
	var props := NightProps.new()
	check_eq(props.light(root), 1, "one material changed, once")
	var night := mesh.surface_get_material(0) as ShaderMaterial
	check(night != null and painted.material_override == night, "the same night material wherever it was")
	check(night.get_shader_parameter("tint") == steel.albedo_color and is_equal_approx(night.get_shader_parameter("rough"), 0.6)
		and is_equal_approx(night.get_shader_parameter("tint_by_vertex"), 1.0), "with the look it had")
	check(mesh.surface_get_material(1) == lamp and mesh.surface_get_material(2) == glass, "a lamp and a pane left alone")
	props.put_back()
	check(mesh.surface_get_material(0) == steel and painted.material_override == steel, "and all as it was after")
	root.free()
