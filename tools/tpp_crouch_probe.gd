extends SceneTree
## Headless: where the soldier's head and his pack are, standing and crouched, and whether the third
## person camera (NetPlayer.TPP_OFFSET over the eyes, plus NetPlayer.tpp_lift for the crouch) sees
## the head over the pack. For each pose: the head's height, the pack's top, whether the lines from
## the camera to the head's middle and to its chin cross the pack's triangles, and the least lift of
## the camera that shows both.
##   godot --headless --path . --script res://tools/tpp_crouch_probe.gd -- [pack level 1..3]
## (The scripts are loaded here, not named: named, they compile before the autoloads exist.)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var pack := int(args[0]) if args.size() > 0 else 2
	var player: GDScript = load("res://scenes/range/net_player.gd")
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	for pose: Array in [["stand", 0.0, 0.0, 0.0], ["stand_aim", 0.0, 0.0, 1.0], ["crouch", 1.0, 0.0, 0.0],
			["crouch_walk", 1.0, 1.4, 0.0], ["crouch_aim", 1.0, 0.0, 1.0]]:
		var model: Node3D = load("res://scenes/range/soldier_model.gd").new()
		world.add_child(model)
		await process_frame
		model.set_kit(2, 2, pack)
		var t := 0.0
		while t < 1.5:
			await process_frame
			t += 1.0 / 60.0
			model.animate(pose[2], pose[1], 0.0, 0.0, pose[3])
		await process_frame
		var crouch: float = pose[1]
		var eye := Vector3(0.0, lerpf(player.EYE_STAND, player.EYE_CROUCH, crouch), 0.0)
		var cam: Vector3 = eye + player.TPP_OFFSET + Vector3.UP * player.tpp_lift(crouch)
		_report(model, pose[0], cam)
		model.queue_free()
		await process_frame
	quit()


func _report(model: Node3D, name: String, cam: Vector3) -> void:
	var to: Skeleton3D = model.nimr.find_children("*", "Skeleton3D", true, false)[0]
	var head := _bone(to, "CC_Base_Head")
	var neck := _bone(to, "CC_Base_NeckTwist01")
	var pelvis := _bone(to, "CC_Base_Pelvis")
	# The head's middle along the neck's line from the head's root (the skull's base); the chin
	# nearer the root. (The head bone's own axes do not point up the head in this rig.)
	var up := (head - neck).normalized()
	var mid := head + up * 0.1
	var chin := head + up * 0.03
	var back := neck - pelvis
	var tilt := rad_to_deg(Vector2(-back.z, back.y).angle())
	# Each piece of the back from the hips up, its lean forward from upright (degrees): a back that
	# curls has them growing, an arched one shrinking.
	var pieces := ""
	var below := pelvis
	for b: String in ["CC_Base_Spine01", "CC_Base_Spine02", "CC_Base_NeckTwist01"]:
		var at := _bone(to, b)
		var d := at - below
		pieces += " %.0f" % (90.0 - rad_to_deg(Vector2(-d.z, d.y).angle()))
		below = at
	print("TPP %s: the back's pieces lean%s degrees" % [name, pieces])
	var tris := PackedVector3Array()
	var top := -9.0
	var peak := Vector3.ZERO
	for piece: Node3D in model.nimr.find_children("backpack", "Node3D", true, false):
		for mi: MeshInstance3D in piece.find_children("*", "MeshInstance3D", true, false):
			for v: Vector3 in mi.mesh.get_faces():
				var w := mi.global_transform * v
				tris.append(w)
				if w.y > top:
					top = w.y
					peak = w
	var lift := 0.0
	while lift < 1.5 and (_crosses(cam + Vector3.UP * lift, mid, tris) or _crosses(cam + Vector3.UP * lift, chin, tris)):
		lift += 0.02
	print("TPP %s: back %.0f degrees over the hips; head's root (%.2f, %.2f, %.2f), crown at %.2f m; pack's peak (%.2f, %.2f, %.2f)"
			% [name, 90.0 - tilt, head.x, head.y, head.z, (head + up * 0.22).y, peak.x, peak.y, peak.z])
	print("TPP %s: head %.2f m up, pack top %.2f m; camera %.2f m; head %s, chin %s; seen with %.2f m more"
			% [name, mid.y, top, cam.y, "hidden" if _crosses(cam, mid, tris) else "seen",
			"hidden" if _crosses(cam, chin, tris) else "seen", lift])


static func _bone(skeleton: Skeleton3D, bone: String) -> Vector3:
	return skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone)).origin


static func _crosses(from: Vector3, to: Vector3, tris: PackedVector3Array) -> bool:
	for k in range(0, tris.size(), 3):
		if Geometry3D.segment_intersects_triangle(from, to, tris[k], tris[k + 1], tris[k + 2]) != null:
			return true
	return false
