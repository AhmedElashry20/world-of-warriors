extends TestCase
## The shotgun built by code (2026-11-27): its solid parts are lofted through rounded sections, and
## what the hands and the camera take from it (the muzzle, the sight, the grip, the pump) stays where
## it was.


func test_section_goes_from_rounded_box_to_ellipse() -> void:
	check(ShotgunModel.section(0.0, 0.02, 0.03, 0.5).is_equal_approx(Vector2(0.02, 0.0)), "to the right, its half width")
	check(ShotgunModel.section(PI * 0.5, 0.02, 0.03, 0.5).distance_to(Vector2(0.0, 0.03)) < 0.0001, "up, its half height")
	var round := ShotgunModel.section(PI * 0.25, 0.02, 0.03, 1.0)
	check_near(pow(round.x / 0.02, 2.0) + pow(round.y / 0.03, 2.0), 1.0, "fully round, an ellipse", 0.0001)
	var flat := ShotgunModel.section(PI * 0.25, 0.02, 0.03, 0.0)
	check(flat.x > round.x and flat.y > round.y, "flat-sided, its corner stands further out")
	check(flat.x < 0.02 and flat.y < 0.03, "but is still rounded (inside the box)")
	var low := ShotgunModel.section(-PI * 0.25, 0.02, 0.03, 0.3)
	check(low.x > 0.0 and low.y < 0.0, "the lower right quarter is down and to the right")


func test_loft_is_closed_and_faces_out() -> void:
	var rings := [[-0.1, 0.0, 0.02, 0.03, 0.5], [0.0, 0.01, 0.03, 0.03, 0.8], [0.2, -0.01, 0.01, 0.02, 1.0]]
	var segs := 12
	var mesh := ShotgunModel.loft_mesh(rings, segs)
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	check_eq(verts.size(), rings.size() * (segs + 1) + 2 * (segs + 1), "each ring's points (one twice at the seam) and the two ends'")
	check_eq(idx.size() / 3, (rings.size() - 1) * segs * 2 + 2 * segs, "two triangles a face round the sides, a fan at each end")
	var box := mesh.get_aabb()
	check_near(box.position.z, -0.1, "from its first ring", 0.0001)
	check_near(box.end.z, 0.2, "to its last", 0.0001)
	check_near(box.size.x, 0.06, "as wide as its widest ring", 0.0005)
	# Every side normal points away from the part's middle line; every triangle's own face agrees
	# with its normals (drawn from outside, not inside out).
	var sides := rings.size() * (segs + 1)
	var inward := 0
	for i in sides:
		var ring: Array = rings[i / (segs + 1)]
		var from_axis := Vector3(verts[i].x, verts[i].y - float(ring[1]), 0.0)
		inward += 1 if normals[i].dot(from_axis) <= 0.0 else 0
	check_eq(inward, 0, "the sides' normals point outwards")
	var flipped := 0
	for t in range(0, idx.size(), 3):
		var a := verts[idx[t]]
		var b := verts[idx[t + 1]]
		var c := verts[idx[t + 2]]
		# Godot's front faces wind clockwise: their geometric normal is (c - a) x (b - a).
		var face := (c - a).cross(b - a)
		var n := normals[idx[t]] + normals[idx[t + 1]] + normals[idx[t + 2]]
		flipped += 1 if face.dot(n) <= 0.0 else 0
	check_eq(flipped, 0, "no triangle is wound inside out")
	# (A mesh keeps its normals packed: they come back a hair off.)
	check(normals[sides].dot(Vector3(0, 0, -1)) > 0.999 and normals[sides + segs + 1].dot(Vector3(0, 0, 1)) > 0.999, "the ends face out along it")
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	check_near(uvs[segs].x - uvs[0].x, 1.0, "the texture goes once round", 0.0001)
	check_near(uvs[2 * (segs + 1)].y - uvs[0].y, 0.3 * ShotgunModel.GRAIN_PER_M, "and along with its length", 0.0001)


func test_join_makes_one_mesh_a_material() -> void:
	var node := Node3D.new()
	var steel := StandardMaterial3D.new()
	var wood := StandardMaterial3D.new()
	ShotgunModel._box(node, Vector3(0, 0, -1), Vector3(0.2, 0.2, 0.2), steel)
	# The second: stretched three times along its own height, then laid on its side.
	var laid := ShotgunModel._box(node, Vector3(0, 0, 1), Vector3(0.2, 0.2, 0.2), steel)
	laid.scale = Vector3(1, 3, 1)
	laid.rotation.z = PI * 0.5
	ShotgunModel._box(node, Vector3(0, 1, 0), Vector3(0.1, 0.1, 0.1), wood)
	var moving := Node3D.new()
	node.add_child(moving)
	ShotgunModel._box(moving, Vector3.ZERO, Vector3(0.1, 0.1, 0.1), steel)
	ShotgunModel.join(node)
	var own: Array[MeshInstance3D] = []
	for child: Node in node.get_children():
		if child is MeshInstance3D:
			own.append(child)
	check_eq(own.size(), 2, "the two steel boxes are one mesh, the wooden one its own")
	check_eq(moving.get_child_count(), 1, "a part that moves on its own keeps its mesh")
	var joined: MeshInstance3D = null
	for mi in own:
		if mi.material_override == steel:
			joined = mi
	check(joined != null and joined.transform == Transform3D.IDENTITY, "the joined mesh is drawn in their material, where the node is")
	var arrays := joined.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	check_eq((arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3, 24, "all their triangles")
	var box := joined.mesh.get_aabb()
	check(box.position.is_equal_approx(Vector3(-0.3, -0.1, -1.1)) and box.end.is_equal_approx(Vector3(0.3, 0.1, 1.1)), "each where it stood: the laid one 0.6 wide, 0.2 tall (%s)" % box)
	var wrong := 0
	for i in verts.size():
		var centre := Vector3(0, 0, -1.0 if verts[i].z < 0.0 else 1.0)
		# A box's face looks away from its middle, and its direction is of length one.
		if (verts[i] - centre).dot(normals[i]) <= 0.0 or absf(normals[i].length() - 1.0) > 0.001:
			wrong += 1
		# The laid box's long faces (0.1 above and under its middle) look up and down.
		if verts[i].z > 0.0 and absf(absf(normals[i].y) - 1.0) < 0.001 and absf(absf(verts[i].y) - 0.1) > 0.0001:
			wrong += 1
	check_eq(wrong, 0, "the faces still look outwards after the turn and the stretch")
	node.free()


func test_build_keeps_what_the_hands_take() -> void:
	var parent := Node3D.new()
	var g := ShotgunModel.build(parent)
	for key: String in ["muzzle", "sight", "bead", "grip", "fore", "pump", "shell", "stock"]:
		check(g.has(key), "it gives its " + key)
	var bead := g["bead"] as Vector3
	check(absf(bead.y - (g["sight"] as Vector3).y) < 0.0005 and is_zero_approx(bead.x), "the bead's top on the line from the receiver's back")
	check(bead.z < (g["muzzle"] as Vector3).z + 0.03, "the bead at the muzzle")
	check((g["muzzle"] as Vector3).is_equal_approx(Vector3(0, 0.012, -0.555)), "the muzzle where it was")
	check((g["sight"] as Vector3).is_equal_approx(Vector3(0, 0.037, 0.14)), "the eye's place behind the receiver where it was")
	check((g["grip"] as Vector3).is_equal_approx(Vector3(0, -0.075, 0.17)), "the grip where the right hand goes")
	# The pump stands a stroke ahead of the receiver and comes back to it, not into it (the one
	# before stood against the receiver and slid 8.5 cm inside).
	var fore := g["fore"] as Vector3
	check_near(fore.z + ShotgunModel.PUMP_HALF + ShotgunModel.PUMP_TRAVEL, ShotgunModel.RECEIVER_FRONT, "pulled back, the pump's back comes to the receiver's front", 0.0001)
	check(is_equal_approx(fore.x, 0.0) and is_equal_approx(fore.y, -0.012), "the pump on the shell tube, where the left hand goes")
	check((g["pump"] as Node3D).position.is_equal_approx(fore), "and the pump's node is there (it is moved from this place)")
	check(ShotgunModel.RECEIVER_FRONT - fore.z < 0.2, "within the left arm's reach of the receiver (%.3f m ahead)" % (ShotgunModel.RECEIVER_FRONT - fore.z))
	check(not (g["shell"] as Node3D).visible, "the shell at the port is not shown until a reload")
	check((g["pump"] as Node3D).get_child_count() > 0 and (g["stock"] as Node3D).get_child_count() > 0, "the pump and the stock are parts of their own (one slides, one is hidden aiming)")
	var triangles := 0
	var shadows := 0
	var bare := 0
	var draws := 0
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in parent.find_children("*", "MeshInstance3D", true, false):
		draws += 1
		shadows += 1 if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF else 0
		bare += 1 if mi.material_override == null else 0
		for s in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(s)
			var idx: Variant = arrays[Mesh.ARRAY_INDEX]
			triangles += (idx.size() if idx != null else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	check_eq(shadows, 0, "none of its parts casts a shadow (as the other weapons in the hands)")
	check_eq(bare, 0, "every part has its material")
	# (The boxes-and-cylinders one before it: 45 meshes, 6624 triangles, 4224 of them in its bead.)
	check(triangles > 1500 and triangles < 4000, "more than boxes, light enough for a phone (%d triangles)" % triangles)
	check(draws <= 14, "a mesh a material in each moving part, not one a pin (%d meshes)" % draws)
	# From the butt to the muzzle: about a metre.
	var stock := g["stock"] as Node3D
	for mi: MeshInstance3D in stock.find_children("*", "MeshInstance3D", true, false):
		var b := mi.transform * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	check_near(box.end.z - (g["muzzle"] as Vector3).z, 1.02, "about a metre from the butt to the muzzle", 0.03)
	check(box.size.y > 0.1, "the butt is taller than the wrist (%.3f m)" % box.size.y)
	parent.free()


## The shotgun in the hands (Viewmodel.shotgun_poses, 2026-11-27): aimed, the bead on the line of
## sight and the eye just behind and above the receiver; at the hip, the gun near (its butt behind
## the eye, not a beam of wood ahead of it) and no nearer than aimed. (What of it is in the picture
## at the hip: tests/unit/test_long_gun_hold.gd.)
func test_holds_in_the_hands() -> void:
	var parent := Node3D.new()
	var g := ShotgunModel.build(parent)
	var sight := g["sight"] as Vector3
	var bead := g["bead"] as Vector3
	var poses := Viewmodel.shotgun_poses(sight, bead)
	var tilt: float = poses["tilt"]
	var eye: float = poses["eye"]
	var ads := poses["ads"] as Vector3
	var hip := poses["hip"] as Vector3
	# As Viewmodel.update_pose aimed: turned by -tilt about the point `eye` ahead on the line of sight.
	var pivot := Vector3(0.0, 0.0, -eye) - ads
	check(pivot.is_equal_approx(bead), "the turn aimed is about the bead")
	var turn := Basis(Vector3.RIGHT, -tilt)
	var aimed := Transform3D(turn, ads + (pivot - turn * pivot))
	check((aimed * bead).is_equal_approx(Vector3(0.0, 0.0, -eye)), "aimed, the bead is on the line of sight")
	var back := aimed * sight
	check_near(-back.z, Viewmodel.SHOTGUN_SIGHT_DISTANCE, "the eye that far behind the receiver's back", 0.002)
	check_near(-back.y, Viewmodel.SHOTGUN_EYE_RISE, "and that far above the bead's line there (it sees the receiver's top)", 0.001)
	check(tilt < 0.0 and tilt > -0.06, "the nose comes up a little for it (%.3f rad)" % tilt)
	check((aimed * (g["muzzle"] as Vector3)).y < 0.0, "the muzzle under the line of sight")
	# A kick aimed (0.45 of 5.3 cm, tools/recoil_strip.gd) leaves the receiver's back beyond the near plane (3 cm).
	check(-back.z - 0.053 * 0.45 > 0.03 + 0.05, "the receiver's back stays clear of the camera's near plane under a kick")
	# At the hip the eye is over the stock, the butt behind it; the receiver's back well ahead.
	var butt_z := 0.464
	check(hip.z + butt_z > 0.05, "at the hip the butt is behind the eye (it was 6 cm ahead of it: the whole stock in view)")
	check(-(hip.z + 0.166) - 0.053 > 0.03 + 0.05, "the receiver's back clear of the near plane under a kick at the hip")
	check(hip.x > 0.05 and hip.y < -0.08, "to the right of the eye and under it")
	check(ads.z >= hip.z, "aiming brings the gun nearer, not further (aimed %.3f, hip %.3f)" % [ads.z, hip.z])
	# The pump within the left arm's reach from the hip hold (it was beyond it: the hand held the
	# receiver): no further ahead of the shoulders, leant in after the gun at the hip
	# (SHOTGUN_HIP_LEAN), than the carbine's handguard was of its own in its plain hold.
	var ahead := -(hip.z + (g["fore"] as Vector3).z) + Viewmodel.SHOTGUN_HIP_LEAN.z
	check(ahead < 0.56, "the pump within reach at the hip (%.3f m ahead, less the shoulders' lean)" % ahead)
	parent.free()
