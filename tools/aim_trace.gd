extends SceneTree
## The soldier's aim pivot (SoldierModel.animate) over a fixed run of 240 calls, written out in full
## precision with the tactical clips' chest, head and neck terms, to show a change to animate()
## leaves the weapon's hold and the upper body exactly as they were:
##   godot --headless --fixed-fps 60 --path . --script res://tools/aim_trace.gd -- <out.txt>
## Two runs of the same code give the same file (random seeded; no reload: its clock is the wall's).
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	seed(12345)
	var world := Node3D.new()
	root.add_child(world)
	var s: Node3D = load("res://scenes/range/soldier_model.gd").new()
	world.add_child(s)
	for i in 5:
		await process_frame
	var out := PackedStringArray()
	for f in 240:
		s.set("wall_raise", 0.6 if f % 60 > 40 else 0.0)
		s.set("draw", 0.5 if f % 50 < 10 else 0.0)
		s.set("side_bend", 0.3 * sin(f * 0.07) if f % 80 > 30 else 0.0)
		s.set("puff", 0.7 if f > 120 else 0.0)
		s.set("kick_back", 0.02 if f % 7 == 0 else 0.0)
		s.set("kick_rot", 0.05 if f % 7 == 0 else 0.0)
		s.set("twist", 0.4 * sin(f * 0.03))
		s.set("move_off", 0.8 * sin(f * 0.02))
		if f == 100:
			s.call("set_weapon", 1)
		if f == 160:
			s.call("set_weapon", 0)
		var speed := 3.0 + 3.0 * sin(f * 0.05)
		var lying := 1.48 if f >= 200 and f < 220 else 0.0
		s.call("animate", speed, 0.5 + 0.5 * sin(f * 0.04), 0.3 * sin(f * 0.06), lying, 1.0 if f % 40 < 20 else 0.0)
		var p: Node3D = s.get("_aim_pivot")
		out.append("%d %s %s %s %s %s %s" % [f, var_to_str(p.position), var_to_str(p.rotation), var_to_str(p.transform),
			var_to_str(s.get("_clip_chest")), var_to_str(s.get("_clip_head")), var_to_str(s.get("_clip_drop"))])
	var fa := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	fa.store_string("\n".join(out))
	fa.close()
	print("TRACE written ", out.size())
	quit()
