extends Node
## A client's own costs (Range's timers, "client: ..."), summed over 20 s once it is on the ground:
##   godot --headless --path . -- --wow-join=127.0.0.1 --wow-port=<p> --wow-client-cost=1


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	await get_tree().create_timer(30.0).timeout
	r.cost.clear()
	var t0 := Time.get_ticks_msec()
	await get_tree().create_timer(20.0).timeout
	var secs := (Time.get_ticks_msec() - t0) / 1000.0
	var parts := PackedStringArray()
	for k: String in r.cost:
		if k.begins_with("client:") and not k.ends_with("ticks") and not k.ends_with("frames"):
			parts.append("%s %.1f ms/s" % [k, float(r.cost[k]) / 1000.0 / secs])
	parts.append("frames a second %.1f, draw calls %d" % [Engine.get_frames_per_second(), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	print("CLIENT %d players over %.0f s: %d frames, %d physics ticks; %s" % [r.players.size(), secs, int(r.cost.get("client: frames", 0)), int(r.cost.get("client: physics ticks", 0)), ", ".join(parts)])
	# (--wow-client-shot=<file.png>: the view at the end.)
	if GameState.cli.has("client-shot"):
		for i in 3:
			await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		var err := img.save_png(String(GameState.cli["client-shot"])) if img else ERR_INVALID_DATA
		print("CLIENT shot %s: %s" % [GameState.cli["client-shot"], error_string(err)])
	get_tree().quit()
