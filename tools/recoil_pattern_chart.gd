extends SceneTree
## Draws the held-burst recoil of a few catalog weapons, one panel each: where each shot of a
## 30-round hold lands relative to the first (the pattern plus its randomness, three holds
## overlaid). Run: godot --headless --path . --script res://tools/recoil_pattern_chart.gd -- <out.png> [id ...]

const W := 220
const H := 340
const SCALE := 26.0  # pixels per degree


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "/tmp/recoil.png"
	var ids: Array = args.slice(1) if args.size() > 1 else ["ar_01", "ar_02", "ar_04", "smg_01", "smg_02", "lmg_01"]
	var by := {}
	for d: WeaponData in WeaponCatalog.weapons():
		by[d.id] = d
	var img := Image.create(W * ids.size(), H, false, Image.FORMAT_RGB8)
	img.fill(Color(0.12, 0.12, 0.13))
	var colors := [Color(1.0, 0.8, 0.3), Color(0.4, 0.8, 1.0), Color(1.0, 0.45, 0.4)]
	for i in ids.size():
		var d: WeaponData = by.get(ids[i])
		if d == null:
			continue
		var x0 := i * W
		img.fill_rect(Rect2i(x0, 0, 1, H), Color(0.3, 0.3, 0.32))
		var origin := Vector2(x0 + W / 2.0, H - 30.0)
		img.fill_rect(Rect2i(int(origin.x) - 4, int(origin.y), 9, 1), Color(0.6, 0.6, 0.6))
		for hold in 3:
			var w := WeaponSim.new(d)
			var f := NetInput.new()
			f.buttons = NetInput.FIRE
			var shots := 0
			for t in 600:
				var res := w.step(f, 1.0 / 60.0, 0.0, true, false, 6.0, t + hold * 1000)
				if int(res["fired"]) > 0:
					shots += 1
					var p := origin + Vector2(w.recoil.y, -w.recoil.x) * SCALE
					var c: Color = colors[hold].lerp(Color.WHITE, 0.0)
					img.fill_rect(Rect2i(int(p.x) - 2, int(p.y) - 2, 5, 5), c)
				if shots >= 30 or w.ammo <= 0:
					break
		print("%s %s: straight %d width %.2f pace %.2f climb %.2f" % [d.id, d.category, WeaponSim.straight_of(d), d.pattern_width, d.pattern_pace, d.pattern_climb])
	img.save_png(out)
	print("WROTE ", out)
	quit()
