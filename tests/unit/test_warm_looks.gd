extends TestCase
## Every look of the map's things is warmed under the loading screen (the owner, Dec 13: most
## cities stutter): one per material and kind of mesh, none twice, skinned ones left out.

const RANGE := preload("res://scenes/range/range.gd")


func _mesh_inst(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	return mi


func test_one_look_per_material_and_kind() -> void:
	var root := Node3D.new()
	var box := BoxMesh.new()
	var a := StandardMaterial3D.new()
	var b := StandardMaterial3D.new()
	root.add_child(_mesh_inst(box, a))
	root.add_child(_mesh_inst(box, a))
	root.add_child(_mesh_inst(box, b))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = box
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = a
	root.add_child(mmi)
	var looks: Array = RANGE.warm_looks(root)
	check_eq(looks.size(), 3, "two materials plain, one drawn many at once: three looks")
	root.free()


func test_shadow_setting_is_its_own_look() -> void:
	var root := Node3D.new()
	var box := BoxMesh.new()
	var a := StandardMaterial3D.new()
	root.add_child(_mesh_inst(box, a))
	var off := _mesh_inst(box, a)
	off.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(off)
	check_eq(RANGE.warm_looks(root).size(), 2, "with and without shadows")
	root.free()


func test_skinned_left_out() -> void:
	var root := Node3D.new()
	var sk := Skeleton3D.new()
	root.add_child(sk)
	var mi := _mesh_inst(BoxMesh.new(), StandardMaterial3D.new())
	sk.add_child(mi)
	check_eq(RANGE.warm_looks(root).size(), 0, "a mesh on a skeleton is not warmed as a plain one")
	root.free()
