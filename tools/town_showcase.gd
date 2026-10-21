extends Node
## Fixed views of the town for screenshots, plus the Medium frame rate in two places.
##   godot --path . -- --wow-host --wow-map=town --wow-town-shots=<dir>
## The host's own player is moved directly (the host is the server), then looks at each view.
## With --wow-town-movie it instead holds two views (market, benches) for a Movie Maker capture:
##   godot --path . --write-movie <dir>/f.png --fixed-fps 30 -- --wow-host --wow-map=town --wow-town-shots=<dir> --wow-town-movie

var _dir := ""


func _ready() -> void:
	_dir = String(GameState.cli.get("town-shots", ""))
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	Settings.graphics = 1
	Settings.changed.emit()
	var hud: Node = r.get("_hud")
	var keep_closed := func() -> void:
		if hud and hud._pause.visible:
			hud._set_paused(false)
	get_tree().process_frame.connect(keep_closed)
	var bot := {"yaw": 0.0, "pitch": 0.0}
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = bot["yaw"]
		f.pitch = bot["pitch"]
		return f
	# macOS stops drawing a covered window: the shots would be stale and the frame rate meaningless.
	get_window().always_on_top = true
	DisplayServer.window_move_to_foreground()
	await _wait(4.0)
	if GameState.cli.has("town-movie"):
		await _movie(r, bot)
		get_tree().process_frame.disconnect(keep_closed)
		get_tree().quit()
		return
	var views := [
		["square", Vector3(13, 0, 13), Vector3(-6, 3, -6)],
		["street", Vector3(0, 0, 44), Vector3(0, 3, 80)],
		["houses", Vector3(36, 0, -3), Vector3(36, 3, -14)],
		["alley", Vector3(28, 0, 20.5), Vector3(60, 3, 20.5)],
		["tower", Vector3(-11, 0, -9), Vector3(-23, 7, -23)],
		["gate_outside", Vector3(0, 0, 98), Vector3(0, 4, 70)],
	]
	for v: Array in views:
		await _view(r, bot, v[1], v[2])
		await _shot(v[0])
	# The nearest townsperson, from three metres.
	var folk: Node = r.get("townsfolk")
	if folk:
		var best: Node3D = null
		for m: Node3D in folk.get_children():
			if m.visible and (best == null or m.global_position.length() < best.global_position.length()):
				best = m
		if best:
			var from := best.global_position + best.global_basis * Vector3(0.8, 0, -3.0)
			await _view(r, bot, from, best.global_position + Vector3(0, 1.2, 0))
			await _shot("townsperson")
	for place: Array in [["square", Vector3(13, 0, 13), Vector3(-6, 2, -6)], ["street", Vector3(0, 0, 44), Vector3(0, 2, 80)]]:
		await _view(r, bot, place[1], place[2])
		await _wait(2.0)
		var frames := 0
		var worst := 0.0
		var slow := 0
		var t := 0.0
		# The GPU and CPU time the frame itself took to render, which stays meaningful when the
		# window is throttled by the system.
		var vp := get_viewport().get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(vp, true)
		var gpu := 0.0
		var cpu := 0.0
		while t < 6.0:
			await get_tree().process_frame
			var dt := get_process_delta_time()
			t += dt
			frames += 1
			worst = maxf(worst, dt)
			slow += 1 if dt > 1.0 / 55.0 else 0
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
			cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp)
		print("  town %-7s render: gpu %.2f ms  cpu %.2f ms per frame" % [place[0], gpu / frames, cpu / frames])
		print("  town %-7s medium %6.1f fps avg   worst %5.1f ms   frames over 18 ms: %d of %d   draw calls %d   primitives %.0fk" % [place[0],
			frames / t, worst * 1000.0, slow, frames, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0])
	get_tree().process_frame.disconnect(keep_closed)
	print("TOWN SHOTS DONE")
	r.leave()
	await _wait(0.5)
	get_tree().quit()


## Lets the town run for a while so people are spread over their activities, then holds a
## view over the market and one over the benches, without the HUD or the rifle in frame.
func _movie(r: Node, bot: Dictionary) -> void:
	var hud: CanvasLayer = r.get("_hud")
	if hud:
		hud.visible = false
	r.local_player.viewmodel.get_child(0).visible = false
	await _view(r, bot, Vector3(-8.5, 0, 6.5), Vector3(4, 1.0, -9))
	await _wait(12.0)
	print("MOVIE market")
	await _wait(7.0)
	await _view(r, bot, Vector3(4.5, 0, 4.0), Vector3(-6, 0.8, -8))
	await _wait(1.0)
	print("MOVIE benches")
	await _wait(7.0)


func _view(r: Node, bot: Dictionary, from: Vector3, at: Vector3) -> void:
	var p: Node3D = r.local_player
	p.global_position = from + Vector3(0, 0.05, 0)
	p.velocity = Vector3.ZERO
	var d := (at - (from + Vector3(0, 1.62, 0))).normalized()
	bot["yaw"] = atan2(-d.x, -d.z)
	bot["pitch"] = asin(d.y)
	await _wait(1.0)


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _shot(shot_name: String) -> void:
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(_dir.path_join(shot_name + ".png"))
