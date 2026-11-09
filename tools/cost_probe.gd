extends Node
## What a team match costs a frame, for comparing team sizes on this machine:
##   godot --path . -- --wow-host --wow-map=riyadh --wow-match=tdm --wow-team-size=10 --wow-cost-probe=1
## After 20 s of play, 10 s of the engine's own counters averaged: frames a second, the time in
## _process and in _physics_process (ms a frame), draw calls, objects and primitives drawn.

func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	# (A dedicated server has no local player.)
	while r == null or (r.get("local_player") == null and r.get("mode") != "server"):
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	await get_tree().create_timer(float(GameState.cli.get("cost-after", 20.0))).timeout
	# (A client: the city drawn and the player on the ground and alive, so runs measure the same thing.)
	if r.get("mode") == "client":
		while (r.map and r.map.get("facades_pending")) or r.local_player == null or not r.local_player.alive \
				or r.local_player.in_plane or r.local_player.chute or r.local_player.freefall:
			await get_tree().process_frame
		await get_tree().create_timer(5.0).timeout
	r.cost.clear()
	RigCopy.spent_usec = 0
	RigCopy.copies = 0
	var sums := {"process": 0.0, "physics": 0.0, "draws": 0.0, "objects": 0.0, "prims": 0.0}
	var frames := 0
	var t := 0.0
	while t < 10.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		frames += 1
		sums["process"] += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		sums["physics"] += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		sums["draws"] += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		sums["objects"] += Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
		sums["prims"] += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	_say("COST players %d: %.1f fps, process %.2f ms, physics %.2f ms, draw calls %.0f, objects %.0f, primitives %.0fk" % [r.players.size(), frames / t,
		sums["process"] / frames, sums["physics"] / frames, sums["draws"] / frames, sums["objects"] / frames, sums["prims"] / frames / 1000.0])
	var ticks := maxi(int(r.cost.get("ticks", 1)), 1)
	var parts := []
	for k: String in r.cost:
		if k != "ticks":
			parts.append("%s %.2f" % [k, float(r.cost[k]) / ticks / 1000.0])
	_say("COST server tick (ms each, %d ticks): %s" % [ticks, ", ".join(parts)])
	_say("COST NIMR bone copies: %.2f ms a frame (%d copies, %.3f ms each)" % [RigCopy.spent_usec / 1000.0 / maxf(frames, 1.0), RigCopy.copies, RigCopy.spent_usec / 1000.0 / maxf(RigCopy.copies, 1.0)])
	get_tree().quit()


## Printed, and kept in user://cost_probe.txt (a phone's log may not show prints).
func _say(line: String) -> void:
	print(line)
	var f := FileAccess.open("user://cost_probe.txt", FileAccess.READ_WRITE if FileAccess.file_exists("user://cost_probe.txt") else FileAccess.WRITE)
	if f:
		f.seek_end()
		f.store_line("%s %s" % [Time.get_datetime_string_from_system(), line])
