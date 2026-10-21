extends Node
## Fixed camera views of the range for before/after comparisons, plus a Medium frame-rate check.
##   host:   godot --path . -- --wow-host --wow-showcase=<dir>
##   client: godot --path . -- --wow-join --wow-showcase=1   (stands in view, then walks)
## Saves overview, cover, player_still, player_walk, weapon_hip, weapon_ads PNGs into <dir>.
## The player's saved settings are not changed.

var _dir := ""


func _ready() -> void:
	_dir = String(GameState.cli.get("showcase", ""))
	if _dir != "" and _dir != "1":
		DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or not r.is_node_ready():
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	if r.mode == "client":
		# Stand still for 9 s (posed shots), then walk across the host's view.
		var t0 := Time.get_ticks_msec()
		r.input_source = func() -> NetInput:
			var f := NetInput.new()
			var t := (Time.get_ticks_msec() - t0) / 1000.0
			f.yaw = PI * 0.5
			if t > 9.0:
				f.move = Vector2(0, -1) if int(t * 0.5) % 2 == 0 else Vector2(0, 1)
			return f
		r.status_changed.connect(func(key: String) -> void:
			if key == "range.disconnected":
				get_tree().quit())
		return
	var waited := 0.0
	while r.players.size() < 2 and waited < 10.0:
		await get_tree().process_frame
		waited += get_process_delta_time()
	Settings.graphics = 1
	Settings.changed.emit()
	# A window that loses focus can open the pause panel; keep it closed for the pictures.
	var hud: Node = r.get("_hud")
	var keep_open := func() -> void:
		if hud and hud._pause.visible:
			hud._set_paused(false)
	get_tree().process_frame.connect(keep_open)
	var bot := {"buttons": 0, "yaw": 0.0, "pitch": -0.06}
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = bot["yaw"]
		f.pitch = bot["pitch"]
		f.buttons = bot["buttons"]
		return f
	await _wait(3.0)
	await _shot("overview")
	bot["yaw"] = 0.75
	await _wait(1.0)
	await _shot("cover")
	var other: Node3D = null
	for id in r.players:
		if r.players[id] != r.local_player:
			other = r.players[id]
	if other:
		_aim(r, bot, other.global_position + Vector3(0, 1.1, 0))
		bot["buttons"] = NetInput.AIM
		await _wait(1.0)
		await _shot("player_still")
		bot["buttons"] = 0
	_aim(r, bot, r.TARGETS[0] + Vector3(0, 1.0, 0))
	await _wait(1.2)
	bot["buttons"] = NetInput.FIRE
	await _wait(0.17)
	await _shot("weapon_hip")
	bot["buttons"] = NetInput.AIM
	await _wait(1.0)
	await _shot("weapon_ads")
	bot["buttons"] = 0
	if other:
		await _wait(3.0)
		_aim(r, bot, other.global_position + Vector3(0, 1.0, 0))
		await _wait(0.6)
		await _shot("player_walk")
	# Medium frame rate looking across the range.
	bot["yaw"] = 0.0
	bot["pitch"] = -0.06
	await _wait(2.0)
	var frames := 0
	var worst := 0.0
	var slow := 0
	var t := 0.0
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	while t < 6.0:
		await get_tree().process_frame
		var dt := get_process_delta_time()
		t += dt
		frames += 1
		worst = maxf(worst, dt)
		slow += 1 if dt > 1.0 / 55.0 else 0
		if dt > 0.03:
			print("    slow frame %.0f ms at %.2f s: process %.1f ms, physics %.1f ms, render cpu %.1f ms, gpu %.1f ms" % [dt * 1000.0, t,
				Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
				RenderingServer.viewport_get_measured_render_time_cpu(vp), RenderingServer.viewport_get_measured_render_time_gpu(vp)])
	print("  showcase medium  %6.1f fps avg   worst frame %5.1f ms   frames over 18 ms: %d of %d   draw calls %d   primitives %.0fk   objects %d" % [frames / t,
		worst * 1000.0, slow, frames, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)])
	print("SHOWCASE DONE")
	get_tree().process_frame.disconnect(keep_open)
	r.leave()
	await _wait(0.5)
	get_tree().quit()


func _aim(r: Node, bot: Dictionary, at: Vector3) -> void:
	var d: Vector3 = (at - r.local_player.eye_position()).normalized()
	bot["yaw"] = atan2(-d.x, -d.z)
	bot["pitch"] = asin(d.y)


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _shot(shot_name: String) -> void:
	await get_tree().process_frame
	if _dir == "" or _dir == "1":
		return
	get_viewport().get_texture().get_image().save_png(_dir.path_join(shot_name + ".png"))
