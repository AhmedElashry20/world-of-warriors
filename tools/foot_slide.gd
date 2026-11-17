extends SceneTree
## How fast the planted foot travels back under a soldier animated at a speed (it should equal the
## speed: slower, the body slides forward over its feet; faster, it skates):
##   godot --headless --path . --script res://tools/foot_slide.gd [-- civilian [woman]]
func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var s: Node3D = load("res://scenes/range/soldier_model.gd").new()
	# "civilian" (and "woman"): a townsperson, walking and fleeing, instead of the soldier.
	var civilian := OS.get_cmdline_user_args().has("civilian")
	var crouched := OS.get_cmdline_user_args().has("crouch")
	# "backward": the legs' clip played backwards, as a soldier stepping back (the planted foot
	# then travels forward under the body).
	var backward := OS.get_cmdline_user_args().has("backward")
	if civilian:
		var woman := OS.get_cmdline_user_args().has("woman")
		s.avatar_name = "female_adult_01" if woman else "male_adult_02"
		s.female = woman
		s.armed = false
		s.manual_animation = true
	world.add_child(s)
	await process_frame
	await process_frame
	print("FOOT gait speeds ", s._gait)
	var skel: Skeleton3D = s.find_children("*", "Skeleton3D", true, false)[0]
	var feet := []
	for side in ["L", "R"]:
		feet.append(skel.find_bone("Bip01 %s Foot" % side))
	print("FOOT bones ", feet, " of ", skel.get_bone_count())
	if civilian:
		print("FOOT civilian clips: walk %.2f, run %.2f" % [s._walk_speed, s._run_speed])
	for speed: float in ([1.0, 1.2, 1.4, 3.4, 3.6] if civilian else ([1.0, 1.5, 1.9, 2.2] if crouched else ([1.0, 1.38, 2.0, 3.0] if backward else [1.38, 1.6, 3.27, 3.8, 4.82, 5.6]))):
		var dt := 1.0 / 60.0
		var last := [Vector3.ZERO, Vector3.ZERO]
		var stance_v := 0.0
		var stance_n := 0
		var lowest := INF
		var ys := []
		var samples := []
		for i in 240:
			if civilian:
				s.act(speed, "move")
			else:
				s.backward = backward
				s.animate(speed, 1.0 if crouched else 0.0, 0.0, 0.0, 0.0)
			s.step_animation(dt)
			await process_frame
			var pos := []
			for b: int in feet:
				pos.append(skel.global_transform * skel.get_bone_global_pose(b).origin)
			if i > 60:
				samples.append([pos[0], pos[1], last[0], last[1]])
				lowest = minf(lowest, minf(pos[0].y, pos[1].y))
			last = pos
		# The planted foot: within 2 cm of the lowest height; its speed along the ground.
		# (Backwards only, along the body's own facing, -Z: a foot coming down at the end of its
		# swing is as low and still going forward. The middle one of them, not the mean.)
		var back: Array = []
		for smp: Array in samples:
			for k in 2:
				var p: Vector3 = smp[k]
				var q: Vector3 = smp[k + 2]
				var v := (p.z - q.z) / dt * (-1.0 if backward else 1.0)
				if p.y < lowest + 0.015 and v > 0.0:
					back.append(v)
		back.sort()
		stance_n = back.size()
		stance_v = back[back.size() / 2] if not back.is_empty() else 0.0
		print("FOOT body %.2f m/s: planted foot travels back at %.2f m/s (the middle of %d samples)" % [speed, stance_v, stance_n])
	quit()
