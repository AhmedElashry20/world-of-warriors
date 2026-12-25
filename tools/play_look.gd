extends SceneTree
## A match as somebody playing it sees it: the local player played by a bot's brain, a picture now and then.
##   xvfb-run ... godot --fixed-fps 20 --resolution 1280x576 --path . -s res://tools/play_look.gd -- <mode> <map> <time> <dir> <seconds> [...]
## Pictures <dir>/<map>_<time>_<mode>_<second>.png; a line of what the renderer drew for each. The quality is the lowest
## unless SHOT_GFX says another.

const RANGE := "res://scenes/range/range.tscn"
var _r: Node


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var a := OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(a[3])
	var cli: Dictionary = root.get_node("GameState").cli
	cli["match"] = a[0]
	cli["touch"] = "1"
	cli["no-music"] = "1"
	cli["no-haboob"] = "1"
	cli["time"] = a[2]
	if a[0] == "op":
		cli["op-lobby"] = "2"
	if OS.has_environment("MODE_PROBE_CHAPTER"):
		cli["war-chapter"] = OS.get_environment("MODE_PROBE_CHAPTER")
	root.get_node("Settings").graphics = int(OS.get_environment("SHOT_GFX")) if OS.has_environment("SHOT_GFX") else 0
	_r = load(RANGE).instantiate()
	_r.mode = "host"
	_r.port = 20000 + OS.get_process_id() % 20000
	_r.map_name = a[1]
	_r.match_mode = a[0]
	root.add_child(_r)
	current_scene = _r
	while _r.local_player == null or _r.get("_loading") != null:
		await process_frame
	if _r.tdm and _r.tdm.phase == 0:
		_r.tdm.clock = 0.3
	var me = _r.local_player
	# (Loaded now, not named above: this script is read before the game's own singletons are there.)
	var hand = load("res://tools/play_look_hand.gd").new(_r)
	_r.input_source = hand.think
	var t := 0.0
	for k in range(4, a.size()):
		RenderingServer.render_loop_enabled = false
		var till := float(a[k])
		while t < till:
			await process_frame
			t += 1.0 / 20.0
			_r.set("_yaw", me.yaw)
			_r.set("_look_yaw", me.yaw)
			_r.set("_pitch", me.pitch)
			_r.set("_look_pitch", me.pitch)
		RenderingServer.render_loop_enabled = true
		for i in 5:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s_%s_%s_%02d.png" % [a[3], a[1], a[2], a[0], int(till)])
		print("LOOK %s %s %s %02d s: %d draws, %d k tris, alive %s at %s" % [a[1], a[2], a[0], int(till), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000), me.alive, me.global_position.snapped(Vector3.ONE)])
	quit()
