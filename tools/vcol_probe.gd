extends SceneTree
## Which way each renderer reads a vertex colour: draws an unshaded quad coloured (0.1, 0.2, 0.6) by
## its vertices and prints the pixel it comes out as (a linear read shows it paler).
func _init() -> void:
	var root3 := Node3D.new()
	get_root().add_child(root3)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 0, 2)
	root3.add_child(cam)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c := Color(0.1, 0.2, 0.6)
	for v in [Vector3(-3, -3, 0), Vector3(3, -3, 0), Vector3(3, 3, 0), Vector3(-3, -3, 0), Vector3(3, 3, 0), Vector3(-3, 3, 0)]:
		st.set_color(c)
		st.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = OS.get_cmdline_user_args().has("srgb")
	mi.material_override = m
	root3.add_child(mi)
	var env := Environment.new()
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	root3.add_child(we)
	for i in 8:
		await process_frame
	var img := get_root().get_texture().get_image()
	print("VCOL ", RenderingServer.get_current_rendering_method(), " ", img.get_pixel(img.get_width() / 2, img.get_height() / 2))
	quit()
