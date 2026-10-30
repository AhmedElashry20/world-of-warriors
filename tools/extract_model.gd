extends SceneTree
## One model taken out of a pack (a glTF with several models side by side, as Sketchfab's
## "Generic passenger car pack"): the node named `body` and every node whose name begins with
## `parts` lying within it (a car's four wheels), kept as separate nodes. Put with its middle over
## the origin, its lowest point on the ground, facing as it was; written as one .glb with its
## textures (shrunk to `max_tex`), its triangles printed.
##   godot --headless --path . --script res://tools/extract_model.gd -- <pack.gltf> <out.glb> <body node> <parts prefix> [max_tex=1024]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var max_tex := int(args[4]) if args.size() > 4 else 1024
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(args[0], state) != OK:
		print("EXTRACT cannot read %s" % args[0])
		quit(1)
		return
	for tex in state.get_images():
		var img: Image = tex.get_image() if tex else null
		if img and maxi(img.get_width(), img.get_height()) > max_tex:
			if img.is_compressed():
				img.decompress()
			var k := float(max_tex) / maxi(img.get_width(), img.get_height())
			img.resize(int(img.get_width() * k), int(img.get_height() * k), Image.INTERPOLATE_LANCZOS)
			(tex as ImageTexture).set_image(img)
	var pack := doc.generate_scene(state) as Node3D
	root.add_child(pack)
	var body: Node3D = pack.find_child(args[2], true, false)
	if body == null:
		print("EXTRACT no node %s" % args[2])
		quit(1)
		return
	var box := _bounds(body)
	var out := Node3D.new()
	out.name = args[2].to_snake_case().replace(" ", "_")
	var picked: Array[Node3D] = [body]
	for n: Node in pack.find_children(args[3] + "*", "Node3D", true, false):
		var part := n as Node3D
		if part.get_parent() and String(part.get_parent().name).begins_with(args[3]):
			continue
		var pb := _bounds(part)
		if pb.size != Vector3.ZERO and box.grow(0.1).has_point(pb.get_center()):
			picked.append(part)
	for n in picked:
		var xf := n.global_transform
		n.get_parent().remove_child(n)
		out.add_child(n)
		n.transform = xf
	root.add_child(out)
	var all := _bounds(out)
	var shift := Vector3(-all.get_center().x, -all.position.y, -all.get_center().z)
	for n in out.get_children():
		(n as Node3D).position += shift
	var tris := 0
	for mi: MeshInstance3D in out.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(s)
			var idx: Variant = a[Mesh.ARRAY_INDEX]
			tris += ((idx as PackedInt32Array).size() if idx != null else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	var size := _bounds(out).size
	var out_doc := GLTFDocument.new()
	var out_state := GLTFState.new()
	out_doc.append_from_scene(out, out_state)
	var err := out_doc.write_to_filesystem(out_state, args[1])
	print("EXTRACT %s + %d parts: %d triangles, %.2f x %.2f x %.2f m (w h l), ok %s" % [args[2], picked.size() - 1, tris, size.x, size.y, size.z, err == OK])
	quit()


func _bounds(n: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		var b := mi.global_transform * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	if n is MeshInstance3D:
		var b := n.global_transform * (n as MeshInstance3D).get_aabb()
		box = b if first else box.merge(b)
	return box
