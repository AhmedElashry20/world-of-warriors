extends SceneTree
## How fast the planted foot travels back under a soldier animated at a speed (it should equal the
## speed: slower, the body slides forward over its feet; faster, it skates):
##   godot --headless --path . --script res://tools/foot_slide.gd [-- civilian [woman]] [-- way=<degrees>]
## natural: each clip at its own pace. aimed: the rifle up.
## speeds=<a,b,...>: only these speeds (m/s).
## way=<degrees>: the soldier going that way off its facing (+ to its left; 180 backwards), its legs
## as the body turns them (SoldierModel.legs_for), the foot's travel measured along that way.
func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	# "nophase": the tactical clips as cut (SoldierModel.phase_fix off).
	if OS.get_cmdline_user_args().has("nophase"):
		(load("res://scenes/range/soldier_model.gd") as GDScript).set("phase_fix", false)
	var s: Node3D = load("res://scenes/range/soldier_model.gd").new()
	# "civilian" (and "woman"): a townsperson, walking and fleeing, instead of the soldier.
	var civilian := OS.get_cmdline_user_args().has("civilian")
	var crouched := OS.get_cmdline_user_args().has("crouch")
	# "backward": the legs' clip played backwards, as a soldier stepping back (the planted foot
	# then travels forward under the body).
	var backward := OS.get_cmdline_user_args().has("backward")
	# "aimed": the rifle up (the tactical jog kept to where a run would take over).
	var aimed := OS.get_cmdline_user_args().has("aimed")
	var way := NAN
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("way="):
			way = deg_to_rad(float(a.substr(4)))
	if civilian:
		var woman := OS.get_cmdline_user_args().has("woman")
		s.avatar_name = "female_adult_01" if woman else "male_adult_02"
		s.female = woman
		s.armed = false
		s.manual_animation = true
	# The clips advanced only by step_animation below (the tree also advanced itself each frame by
	# the frame's own time, so the feet measured went faster than the clips were played).
	s.manual_animation = true
	# "old": without the tactical clips (the walks before Nov 24).
	s.tactical_on = not OS.get_cmdline_user_args().has("old")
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
	var speeds := [1.0, 1.2, 1.4, 3.4, 3.6] if civilian else ([1.0, 1.5, 1.9, 2.2] if crouched else ([1.0, 1.38, 2.0, 3.0] if backward else [1.38, 1.6, 3.27, 3.8, 4.82, 5.6]))
	if not is_nan(way):
		speeds = [0.8, 1.12, 1.6, 2.2, 2.66, 3.8]
	# "speeds=a,b": these speeds (m/s) instead.
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("speeds="):
			speeds = Array(a.substr(7).split(",")).map(func(v: String) -> float: return float(v))
	# "natural": each clip at its own pace (the gait speeds the soldier has): what its feet really do.
	if OS.get_cmdline_user_args().has("natural"):
		speeds = s._gait.duplicate() if not crouched else [s._crouch_walk_speed]
	for speed: float in speeds:
		var dt := 1.0 / 60.0
		var last := [Vector3.ZERO, Vector3.ZERO]
		var stance_v := 0.0
		var stance_n := 0
		var lowest := INF
		var ys := []
		var samples := []
		for i in 240:
			var legs_turn := 0.0
			if civilian:
				s.act(speed, "move")
			elif not is_nan(way):
				# The legs turned as the body would turn them, the clip that of the way left over.
				var st: Dictionary = s.legs_for(way, speed)
				legs_turn = float(st["turn"])
				s.backward = bool(st["backward"])
				s.move_off = way - legs_turn
				s.rotation.y = legs_turn
				s.animate(speed, 0.0, 0.0, 0.0, 1.0 if aimed else 0.0)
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
		var aside: Array = []
		# The way the body goes (world: the model faces -Z unturned; + way to its left).
		var travel := Vector3(-sin(way), 0.0, -cos(way)) if not is_nan(way) else Vector3.ZERO
		for smp: Array in samples:
			for k in 2:
				var p: Vector3 = smp[k]
				var q: Vector3 = smp[k + 2]
				var v := (p.z - q.z) / dt * (-1.0 if backward else 1.0)
				if not is_nan(way):
					v = -(p - q).dot(travel) / dt
				if p.y < lowest + 0.015 and v > 0.0:
					back.append(v)
					if not is_nan(way):
						aside.append(absf((p - q).cross(travel).y) / dt)
		back.sort()
		stance_n = back.size()
		stance_v = back[back.size() / 2] if not back.is_empty() else 0.0
		var side_v := 0.0
		if not aside.is_empty():
			aside.sort()
			side_v = aside[aside.size() / 2]
		print("FOOT body %.2f m/s: planted foot travels back at %.2f m/s (the middle of %d samples)%s" % [speed, stance_v, stance_n,
			", across the way at %.2f m/s; gait %.2f, legs turned %.0f deg" % [side_v, s._gait_x, rad_to_deg(s.rotation.y)] if not is_nan(way) else ""])
	quit()
