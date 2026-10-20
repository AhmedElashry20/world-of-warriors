extends Node
## Scripted range run for measuring frame rate on real windows.
##   host:   godot --path . -- --wow-host --wow-probe=<dir>
##   client: godot --path . -- --wow-join --wow-probe=<dir>
## The client walks in circles. The host waits for it, then measures each graphics tier for
## PROBE_SECONDS, saves a screenshot per tier, prints the results and quits. The player's saved
## settings are not changed.

const PROBE_SECONDS := 6.0
const TIERS := ["low", "medium", "high"]

var _dir := ""


func _ready() -> void:
	_dir = String(GameState.cli.get("probe", ""))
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
		var t0 := Time.get_ticks_msec()
		r.input_source = func() -> NetInput:
			var f := NetInput.new()
			var t := (Time.get_ticks_msec() - t0) / 1000.0
			f.move = Vector2(0, -1)
			f.yaw = wrapf(t * 0.6, -PI, PI)
			f.buttons = NetInput.SPRINT if int(t) % 6 < 3 else 0
			return f
		r.status_changed.connect(func(key: String) -> void:
			if key == "range.disconnected":
				get_tree().quit())
		return
	# Wait up to 8 s for a client; measure alone if none comes.
	var waited := 0.0
	while r.players.size() < 2 and waited < 8.0:
		await get_tree().process_frame
		waited += get_process_delta_time()
	await get_tree().create_timer(2.0).timeout
	# Look straight at the computed sun: the HDRI sun disc should sit under the crosshair.
	var sun: Vector3 = r.sun_direction()
	r._look_yaw = atan2(-sun.x, -sun.z)
	r._look_pitch = asin(sun.y)
	await get_tree().create_timer(1.0).timeout
	_shot("range_sun_check")
	r._look_yaw = 0.0
	r._look_pitch = -0.08
	var saved: int = Settings.graphics
	for q in TIERS.size():
		Settings.graphics = q
		Settings.changed.emit()
		# Let shaders for the new tier compile before measuring; report the longest stall.
		var settle := 0.0
		var stall := 0.0
		while settle < 2.0:
			await get_tree().process_frame
			settle += get_process_delta_time()
			stall = maxf(stall, get_process_delta_time())
		print("  switch to %-6s longest frame while switching: %.0f ms" % [TIERS[q], stall * 1000.0])
		var frames := 0
		var worst := 0.0
		var slow := 0
		var t := 0.0
		while t < PROBE_SECONDS:
			await get_tree().process_frame
			var dt := get_process_delta_time()
			t += dt
			frames += 1
			worst = maxf(worst, dt)
			slow += 1 if dt > 1.0 / 55.0 else 0
		print("  %-6s  %6.1f fps avg   worst frame %5.1f ms   frames over 18 ms: %d of %d   draw calls %d" % [TIERS[q], frames / t,
			worst * 1000.0, slow, frames, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
		_shot("range_%s" % TIERS[q])
	Settings.graphics = saved
	Settings.changed.emit()
	await _combat(r)
	print("PROBE DONE  (%s, %s)" % [RenderingServer.get_video_adapter_name(), DisplayServer.window_get_size()])
	r.leave()
	await get_tree().create_timer(0.5).timeout
	get_tree().quit()


func _shot(shot_name: String) -> void:
	if _dir == "" or _dir == "1":
		return
	var img := get_viewport().get_texture().get_image()
	img.save_png(_dir.path_join(shot_name + ".png"))


## Fires at the first practice target from the hip and aimed. The frame rate under sustained
## fire (tracers, impacts, flashes, sound) is measured first with no screenshots, because reading
## the screen back from the GPU stalls a frame for about 140 ms on this Mac.
func _combat(r: Node) -> void:
	var bot := {"buttons": 0}
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		var d: Vector3 = (r.TARGETS[0] + Vector3(0, 1.0, 0) - r.local_player.eye_position()).normalized()
		f.yaw = atan2(-d.x, -d.z)
		f.pitch = asin(d.y)
		f.buttons = bot["buttons"]
		return f
	await get_tree().create_timer(0.6).timeout
	var phases := [["hip", NetInput.FIRE], ["aimed", NetInput.FIRE | NetInput.AIM]]
	for ph in phases:
		bot["buttons"] = ph[1]
		var frames := 0
		var worst := 0.0
		var slow := 0
		var t := 0.0
		while t < 2.0:
			await get_tree().process_frame
			var dt := get_process_delta_time()
			t += dt
			frames += 1
			worst = maxf(worst, dt)
			slow += 1 if dt > 1.0 / 55.0 else 0
		bot["buttons"] = NetInput.RELOAD
		await get_tree().create_timer(3.0).timeout
		print("  firing %-6s %6.1f fps avg   worst frame %5.1f ms   frames over 18 ms: %d of %d   (graphics tier %d)" % [ph[0], frames / t, worst * 1000.0, slow, frames, Settings.graphics])
	# Screenshots.
	bot["buttons"] = NetInput.FIRE
	await get_tree().create_timer(0.17).timeout
	_shot("fire_hip")
	bot["buttons"] = NetInput.AIM
	await get_tree().create_timer(0.8).timeout
	_shot("ads")
	bot["buttons"] = NetInput.AIM | NetInput.FIRE
	await get_tree().create_timer(0.45).timeout
	_shot("fire_ads")
	bot["buttons"] = 0
	await get_tree().create_timer(0.3).timeout
	_shot("after_burst")
