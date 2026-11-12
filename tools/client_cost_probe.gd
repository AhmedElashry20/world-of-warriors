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
	# (--wow-client-walk: walking and turning all through, sprinting and jumping now and then; a
	# moving player's prediction and its corrections.)
	if GameState.cli.has("client-walk"):
		r.input_source = func() -> NetInput:
			var f := NetInput.new()
			var t := Time.get_ticks_msec() / 1000.0
			f.move = Vector2(0.0, -1.0)
			f.yaw = t * 0.6
			if int(t) % 5 < 2:
				f.buttons |= NetInput.SPRINT
			if int(t * 2.0) % 7 == 0:
				f.buttons |= NetInput.JUMP
			return f
	r.cost.clear()
	var host: ENetConnection = (r.multiplayer.multiplayer_peer as ENetMultiplayerPeer).host
	host.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_DATA)
	host.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA)
	host.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_PACKETS)
	var t0 := Time.get_ticks_msec()
	await get_tree().create_timer(20.0).timeout
	var secs := (Time.get_ticks_msec() - t0) / 1000.0
	var got := host.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_DATA)
	var sent := host.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA)
	var packets := host.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_PACKETS)
	print("CLIENT network: received %.1f KB/s (%.0f packets/s, %.0f bytes each), sent %.1f KB/s; a 20-minute match about %.0f MB" % [got / 1024.0 / secs, packets / secs, got / maxf(packets, 1.0), sent / 1024.0 / secs, (got + sent) / secs * 1200.0 / 1048576.0])
	var parts := PackedStringArray()
	for k: String in r.cost:
		if k.ends_with("bytes"):
			parts.append("%s %d" % [k, int(r.cost[k])])
		elif k.ends_with("inputs"):
			parts.append("%s %.0f a second" % [k, float(r.cost[k]) / secs])
		elif k.begins_with("client:") and not k.ends_with("ticks") and not k.ends_with("frames"):
			parts.append("%s %.1f ms/s" % [k, float(r.cost[k]) / 1000.0 / secs])
	parts.append("frames a second %.1f, draw calls %d" % [Engine.get_frames_per_second(), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	print("CLIENT %d players over %.0f s: %d frames, %d physics ticks; %s" % [r.players.size(), secs, int(r.cost.get("client: frames", 0)), int(r.cost.get("client: physics ticks", 0)), ", ".join(parts)])
	# (--wow-client-shot=<file.png>: the view at the end.)
	if GameState.cli.has("client-shot"):
		# Turned to the nearest player beyond DETAIL_FAR in clear view (a far figure), if any.
		var me: NetPlayer = r.local_player
		var eye := me.eye_position()
		var target: Node3D = null
		for id in r.players:
			var p: NetPlayer = r.players[id]
			var d := p.global_position.distance_to(eye)
			if p == me or not p.alive or d < r.DETAIL_FAR + 5.0 or d > 160.0:
				continue
			var q := PhysicsRayQueryParameters3D.create(eye, p.global_position + Vector3.UP * 1.2, 1)
			if r.get_world_3d().direct_space_state.intersect_ray(q).is_empty() and (target == null or d < target.global_position.distance_to(eye)):
				target = p
		var crowd: Node = r.get("_crowd")
		print("CLIENT far figures shown %d; turned to %s at %.0f m" % [crowd.multimesh.visible_instance_count if crowd else -1, target.name if target else "nobody", target.global_position.distance_to(eye) if target else 0.0])
		if target:
			var look: Vector3 = target.global_position + Vector3.UP * 1.0 - eye
			r.input_source = func() -> NetInput:
				var f := NetInput.new()
				f.yaw = atan2(-look.x, -look.z)
				f.pitch = atan2(look.y, Vector2(look.x, look.z).length())
				return f
			await get_tree().create_timer(1.5).timeout
		for i in 3:
			await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		var err := img.save_png(String(GameState.cli["client-shot"])) if img else ERR_INVALID_DATA
		print("CLIENT shot %s: %s" % [GameState.cli["client-shot"], error_string(err)])
	get_tree().quit()
