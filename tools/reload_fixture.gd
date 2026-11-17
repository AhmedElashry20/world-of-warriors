extends SceneTree
## Writes the Godot game's ReloadAnim poses and sounds, and NetPlayer's jump tuck, at 41 moments of
## each reload to unreal/RulesTests/data/reload_poses.tsv, which the Unreal rules' Wow::Reload and
## Wow::Jump check themselves against:
##   godot --headless --path . --script res://tools/reload_fixture.gd

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# (Loaded here, not named: NetPlayer's script needs the autoloads, which are not there yet when
	# this one is compiled.)
	var net_player: GDScript = load("res://scenes/range/net_player.gd")
	var lines := PackedStringArray(["# Made by tools/reload_fixture.gd: empty t tilt fore mag pouch handle mag_drop shown with_hand pull sounds(1 out,2 in,4 bolt, in the 0.025 before t) jump_tuck(at t*14-7 m/s)"])
	for empty: bool in [false, true]:
		for i in 41:
			var t := i / 40.0
			var p := ReloadAnim.pose(t, empty)
			var h: Dictionary = p["hand"]
			var bits := 0
			for s: String in ReloadAnim.sounds_between(t - 0.025, t, empty):
				bits |= {"mag_out": 1, "mag_in": 2, "bolt": 4}[s] as int
			lines.append("%d %.4f %.6f %.6f %.6f %.6f %.6f %.6f %d %d %.6f %d %.6f" % [1 if empty else 0, t, p["tilt"], h["fore"], h["mag"], h["pouch"], h["handle"],
				p["mag"], 1 if p["mag_shown"] else 0, 1 if p["mag_with_hand"] else 0, p["handle"], bits, net_player.jump_tuck(t * 14.0 - 7.0)])
	var f := FileAccess.open("res://unreal/RulesTests/data/reload_poses.tsv", FileAccess.WRITE)
	f.store_string("\n".join(lines) + "\n")
	f.close()
	print("RELOAD fixture: %d rows" % (lines.size() - 1))
	quit()
