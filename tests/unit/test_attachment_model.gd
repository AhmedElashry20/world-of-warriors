extends TestCase
## Attachments shown on the gun (AttachmentModel): the can or the brake on the muzzle, the grip
## clamped under the handguard, the longer magazine under the magazine (so a reload carries it),
## a refit replacing what was there, and few draw calls.


## A stand-in gun: a barrel along -Z (muzzle at z -0.5), a handguard, a magazine node with a box.
func _gun() -> Dictionary:
	var root := Node3D.new()
	var barrel := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(0.04, 0.06, 0.8)
	barrel.mesh = b
	barrel.position = Vector3(0, 0, -0.1)
	root.add_child(barrel)
	var mag := Node3D.new()
	mag.position = Vector3(0, -0.03, 0.05)
	root.add_child(mag)
	var box := MeshInstance3D.new()
	var mb := BoxMesh.new()
	mb.size = Vector3(0.025, 0.18, 0.05)
	box.mesh = mb
	box.position = Vector3(0, -0.09, 0)
	mag.add_child(box)
	return {"root": root, "mag": mag, "muzzle": Vector3(0, 0, -0.5), "fore": Vector3(0, -0.05, -0.25)}


func _calls(n: Node) -> int:
	var c := 0
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		c += mi.mesh.get_surface_count()
	return c


func test_parts_where_they_belong() -> void:
	var g := _gun()
	var root: Node3D = g["root"]
	var bare := _calls(root)
	var all := Attachments.SUPPRESSOR | Attachments.GRIP | Attachments.EXTENDED
	var holder := AttachmentModel.fit(root, all, g)
	var box := AttachmentModel.local_bounds(holder)
	check(box.position.z < -0.5 - AttachmentModel.CAN_LENGTH * 0.9, "the can reaches %.2f m past the muzzle" % (-0.5 - box.position.z))
	check(box.position.y < -0.03 - AttachmentModel.GRIP_LENGTH * 0.8, "the grip hangs under the handguard (to %.3f)" % box.position.y)
	var ext := (g["mag"] as Node3D).get_node_or_null(AttachmentModel.NODE)
	check(ext != null, "the longer magazine is under the magazine node (a reload carries it)")
	var mag_box := AttachmentModel.local_bounds(ext) if ext else AABB()
	check(ext != null and mag_box.position.y < -0.18 - 0.18 * AttachmentModel.MAG_LONGER * 0.8, "and goes on below its bottom (to %.3f)" % mag_box.position.y)
	check(_calls(root) - bare <= 4, "at most four draw calls more (%d)" % (_calls(root) - bare))
	check_near(AttachmentModel.muzzle_reach(all), AttachmentModel.CAN_LENGTH, "the shot leaves at the can's end", 0.0001)
	root.free()


func test_refit_replaces() -> void:
	var g := _gun()
	var root: Node3D = g["root"]
	var bare := _calls(root)
	AttachmentModel.fit(root, Attachments.SUPPRESSOR | Attachments.EXTENDED, g)
	AttachmentModel.fit(root, Attachments.COMPENSATOR, g)
	var box := AttachmentModel.local_bounds(root.get_node(AttachmentModel.NODE))
	check(box.position.z > -0.5 - AttachmentModel.CAN_LENGTH * 0.6, "a brake, not the can: short (to %.2f)" % box.position.z)
	check((g["mag"] as Node3D).get_node_or_null(AttachmentModel.NODE) == null, "the longer magazine is gone")
	AttachmentModel.fit(root, 0, g)
	check_eq(_calls(root), bare, "nothing fitted: the bare gun")
	check_near(AttachmentModel.muzzle_reach(Attachments.COMPENSATOR), AttachmentModel.COMP_LENGTH, "a brake's length", 0.0001)
	check_near(AttachmentModel.muzzle_reach(Attachments.GRIP), 0.0, "a grip leaves the muzzle where it was", 0.0001)
	root.free()


func test_the_hands_kick_less_with_a_brake_or_grip() -> void:
	var bare := Viewmodel.kick_shares(0)
	check_eq(bare, Vector3.ONE, "bare: the whole kick")
	var brake := Viewmodel.kick_shares(Attachments.COMPENSATOR)
	check(brake.y < 1.0 and brake.x < 1.0, "a brake: less up and less aside")
	check_near(brake.y, Attachments.kick_up(Attachments.COMPENSATOR), "as much less as the aim kicks", 0.0001)
	var grip := Viewmodel.kick_shares(Attachments.COMPENSATOR | Attachments.GRIP)
	check(grip.y < brake.y, "a grip on top: less up again")
	var can := Viewmodel.kick_shares(Attachments.SUPPRESSOR)
	check(can.y < 1.0 and can.z < 1.0 and can.x == 1.0, "a can's weight: a little less jump and push, the same aside")
