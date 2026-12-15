extends TestCase
## The far palms as pictures (PalmImpostor): one draw call a square for both models.


func test_atlas_and_card_mesh() -> void:
	check(PalmImpostor.ready(), "the baked atlas is in the project")
	var m := PalmImpostor.mesh()
	check_eq(m.get_surface_count(), 1, "one surface: one draw call a square")
	check_eq((m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), 12, "two cards, four triangles a palm")
	var t: Texture2D = PalmImpostor.material().get_shader_parameter("atlas")
	check(t != null and t.get_width() == 9 * 256 and t.get_height() == 2 * 256, "8 sides and the top, two models")


func test_one_square_holds_both_models() -> void:
	var root := Node3D.new()
	var palms: Array = []
	for i in 10:
		palms.append([Transform3D(Basis(), Vector3(i * 7.0, 0.0, 3.0)), i % 2])
	palms.append([Transform3D(Basis(), Vector3(450.0, 0.0, 3.0)), 0])
	var n := PalmImpostor.draw(root, palms, 200.0, 320.0, 35.0)
	check_eq(n, 2, "two squares")
	var mmi := root.get_child(0) as MultiMeshInstance3D
	check_eq(mmi.multimesh.instance_count, 10, "the near square's ten palms in one")
	# (A headless run keeps no instance data: checked where something draws.)
	if DisplayServer.get_name() != "headless":
		check_eq(int(mmi.multimesh.get_instance_custom_data(1).r), 1, "each card knows its model")
	check_eq(mmi.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "the cards cast no shadow")
	check_eq(mmi.visibility_range_begin, 35.0, "shown only past the palms themselves")
	root.free()
