extends SceneTree
## Shots and a blast at set distances from the listener, and three far fights at once
## (RangeFx.gunshot / explosion, part 13):
##   xvfb-run godot --path . --rendering-driver opengl3 --script res://tools/distant_gunfire_probe.gd
## Prints, per distance, which voices took the sound and its level at the ear from the 1/r fall
## (unit 12 m, Godot's inverse distance), then how three fights 500-900 m off shared the distant voices.

const DISTANCES := [100.0, 350.0, 390.0, 410.0, 600.0, 900.0, 1100.0, 1300.0]


func _initialize() -> void:
	_run.call_deferred()


func _wait(s: float) -> void:
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < int(s * 1000.0):
		await process_frame


static func ear_db(volume_db: float, d: float, cut: float) -> String:
	if d > cut:
		return "silent"
	return "%.1f dB" % (volume_db - 20.0 * log(maxf(d, 12.0) / 12.0) / log(10.0))


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.current = true
	var fx: RangeFx = load("res://scenes/range/range_fx.gd").new()
	world.add_child(fx)
	await _wait(0.3)
	print("kind      dist    before(400 m cut)  after   route")
	for kind: String in ["rifle", "sniper", "pistol"]:
		for d: float in DISTANCES:
			var before := ear_db(4.0 if d > RangeFx.FAR_SHOT else 2.0, d, 400.0)
			var route := RangeFx.shot_route(kind, d)
			var after := "silent" if route == "none" else ear_db(4.0 if d > RangeFx.FAR_SHOT else 2.0, d, INF)
			print("%-8s %6.0f m  %-17s  %-8s %s" % [kind, d, before, after, route])
	# Three fights at once, 500, 700 and 900 m off, bursts of 6 every 0.1 s, then a blast 800 m off.
	fx.played.clear()
	var fights := [Vector3(500, 1, 0), Vector3(0, 1, -700), Vector3(-900, 1, 100)]
	for k in 6:
		for at: Vector3 in fights:
			fx.gunshot("rifle", at + Vector3(randf_range(-5, 5), 0, randf_range(-5, 5)), false)
		await _wait(0.1)
	fx.explosion(Vector3(0, 0, 800))
	await _wait(3.5)
	var busy := 0
	for c in fx.get_children():
		if c is AudioStreamPlayer3D and (c as AudioStreamPlayer3D).max_distance == RangeFx.DISTANT_MAX and c.playing:
			busy += 1
	print("three far fights, 18 shots + a blast: played ", fx.played)
	quit()
