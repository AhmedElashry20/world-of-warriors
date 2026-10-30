extends SceneTree
## The aim's path through three held bursts of a weapon (recoil side and up, degrees, after each
## shot), for seeing its recoil pattern (WeaponSim.pattern_side):
##   godot --headless --path . --script res://tools/recoil_trace.gd -- [weapon .tres] > trace.txt
##   python3 tools/plot_recoil.py before.txt after.txt out.png
## One line per burst: "TRACE <n> side,up side,up ...", the first 30 shots.


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var data: WeaponData = load(args[0] if args.size() > 0 else "res://data/weapons/rifle.tres")
	for run in 3:
		var w := WeaponSim.new(data)
		var input := NetInput.new()
		input.buttons = NetInput.FIRE
		var pts := []
		for i in 240:
			input.seq = run * 1000 + i
			var out: Dictionary = w.step(input, 1.0 / 60.0, 0.0, true, false, 4.0, run * 7919 + i)
			if int(out["fired"]) > 0:
				pts.append("%.3f,%.3f" % [w.recoil.y, w.recoil.x])
			if pts.size() >= 30:
				break
		print("TRACE %d %s" % [run, " ".join(pts)])
	quit()
