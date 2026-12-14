extends TestCase
## Each attachment is its own Resource file (AttachmentData) and goes on the gun's socket that its
## file names (a Marker3D: AttachmentModel.sockets): the can on the muzzle, the grip under the
## handguard, the laser on its left side, the longer magazine on the magazine. The laser narrows
## the hip-fire spread and nothing else.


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


func test_every_attachment_is_its_own_file() -> void:
	for bit: int in Attachments.BITS:
		var id: String = Attachments.IDS[bit]
		var path := Attachments.DIR + id + ".tres"
		check(ResourceLoader.exists(path), "%s has its file" % id)
		var d := load(path) as AttachmentData
		check(d != null and d.bit == bit and d.id == id, "%s's file names it and its bit" % id)
		check(d != null and d.socket in ["muzzle", "fore", "side", "mag"], "%s goes on a socket the gun has (%s)" % [id, d.socket if d else "-"])
		check(d != null and ResourceLoader.exists("res://assets/ui/items/" + d.picture + ".png"), "%s has its picture (%s)" % [id, d.picture if d else "-"])
		check(tr("item." + id) != "item." + id or TranslationServer.get_loaded_locales().is_empty(), "%s has its name" % id)
	check_near(Attachments.suppressed_reach(), 0.4, "a suppressor's shot heard at 0.4 of the distance (its file)", 0.0001)
	check_near(Attachments.kick_up(Attachments.COMPENSATOR | Attachments.GRIP), 0.75 * 0.85, "a brake and a grip, from their files", 0.0001)


func test_one_attachment_a_slot() -> void:
	check_eq(Attachments.slot_bits(Attachments.SUPPRESSOR), Attachments.MUZZLE, "the suppressor shares the muzzle with the brake")
	check_eq(Attachments.slot_bits(Attachments.LASER), Attachments.LASER, "the laser has its own slot")
	var m := Attachments.fit(Attachments.SUPPRESSOR | Attachments.GRIP, Attachments.LASER)
	check_eq(m, Attachments.SUPPRESSOR | Attachments.GRIP | Attachments.LASER, "a laser goes on beside the rest")
	var w := WeaponSim.new(load("res://data/weapons/rifle.tres"))
	w.mods = m
	var copy := WeaponSim.new(load("res://data/weapons/rifle.tres"))
	copy.from_array(w.to_array())
	check_eq(copy.mods, m, "the laser's bit rides the weapon's network array")


func test_laser_narrows_the_hip_spread_only() -> void:
	var data: WeaponData = load("res://data/weapons/rifle.tres")
	var plain := WeaponSim.new(data)
	var lit := WeaponSim.new(data)
	lit.mods = Attachments.LASER
	check_near(lit.spread(0.0, true, false, 6.0) / plain.spread(0.0, true, false, 6.0), Attachments.LASER_HIP, "at the hip: the laser's share of the spread", 0.02)
	plain.ads = 1.0
	lit.ads = 1.0
	check_near(lit.spread(0.0, true, false, 6.0), plain.spread(0.0, true, false, 6.0), "through the sights: no change", 0.0001)
	check_near(Attachments.kick_up(Attachments.LASER), 1.0, "and the kick is the same", 0.0001)
	check_near(Attachments.aim_time(Attachments.LASER), 1.0, "and the time to aim", 0.0001)


func test_sockets_and_parts_on_them() -> void:
	var g := _gun()
	var root: Node3D = g["root"]
	var all := Attachments.SUPPRESSOR | Attachments.GRIP | Attachments.EXTENDED | Attachments.LASER
	var at := AttachmentModel.fit(root, all, g)
	for name: String in ["muzzle", "fore", "side", "mag"]:
		check(at.has(name) and at[name] is Marker3D, "the gun has its %s socket (a Marker3D)" % name)
	check((at["muzzle"] as Node3D).position.distance_to(Vector3(0, 0, -0.5)) < 0.001, "the muzzle socket at the muzzle")
	check(absf((at["fore"] as Node3D).position.y - (-0.03)) < 0.005, "the fore socket on the handguard's underside (%.3f)" % (at["fore"] as Node3D).position.y)
	check((at["side"] as Node3D).position.x <= -0.02 + 0.001, "the side socket on its left side (%.3f)" % (at["side"] as Node3D).position.x)
	check((at["side"] as Node3D).position.z < -0.25 - 0.05, "ahead of the left hand (%.3f)" % (at["side"] as Node3D).position.z)
	check((at["mag"] as Node3D).get_parent() == g["mag"], "the magazine socket under the magazine (a reload carries it)")
	var by := {"muzzle": "Suppressor", "fore": "Grip", "side": "Laser", "mag": "ExtendedMag"}
	for name: String in by:
		var holder := (at[name] as Node3D).get_node_or_null(AttachmentModel.NODE)
		check(holder != null and holder.get_child_count() > 0, "%s fitted on the %s socket" % [by[name], name])
	var laser_box := AttachmentModel.local_bounds((at["side"] as Node3D).get_node(AttachmentModel.NODE))
	check(laser_box.end.x < 0.01, "the laser sits out beside the handguard, not inside it (to %.3f)" % laser_box.end.x)
	# Refit: the sockets stay (the same nodes), the parts are replaced.
	var again := AttachmentModel.fit(root, Attachments.COMPENSATOR, g)
	check(again["muzzle"] == at["muzzle"], "a refit keeps the same sockets")
	check((again["side"] as Node3D).get_node_or_null(AttachmentModel.NODE) == null, "and takes the laser off")
	check((again["mag"] as Node3D).get_node_or_null(AttachmentModel.NODE) == null, "and the longer magazine")
	root.free()


func test_laser_on_the_ground() -> void:
	var n := AttachmentModel.on_floor(Attachments.LASER)
	check(n != null and n.find_children("*", "MeshInstance3D", true, false).size() >= 2, "a laser lies on the ground as loot")
	n.free()
