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
	# Medium unless --wow-gfx=N asks for another tier (0 low .. 3 ultra); the saved settings
	# are not changed.
	Settings.graphics = clampi(int(GameState.cli.get("gfx", 1)), 0, 3)
	# (Never lowered by itself in the middle of the views: a slow machine dropped the tier and saved it.)
	Settings.auto_graphics = false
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
	if GameState.cli.has("town-profile"):
		await _profile(r, bot)
		get_tree().process_frame.disconnect(keep_closed)
		get_tree().quit()
		return
	if GameState.cli.has("town-movie"):
		await _movie(r, bot)
		get_tree().process_frame.disconnect(keep_closed)
		get_tree().quit()
		return
	# The open house nearest the square: from the street at its door, inside towards the back,
	# and from inside out through the doorway; and the covered souq. --wow-town-houses takes only
	# these.
	var house_views := _house_views(r)
	if GameState.cli.has("town-houses"):
		for v: Array in house_views:
			await _view(r, bot, v[1], v[2])
			await _shot(v[0])
			var amb: Ambience = r.find_children("*", "Ambience", false, false)[0] if not r.find_children("*", "Ambience", false, false).is_empty() else null
			if amb:
				print("  sound of %-16s %-8s enclosure %.2f  sfx reverb wet %.2f  ambience low-pass %.0f Hz" % [v[0], amb.place, amb.enclosure,
					(AudioServer.get_bus_effect(AudioServer.get_bus_index(AudioSetup.SFX), AudioSetup.SFX_REVERB) as AudioEffectReverb).wet,
					(AudioServer.get_bus_effect(AudioServer.get_bus_index(AudioSetup.AMBIENCE), AudioSetup.AMBIENCE_LOWPASS) as AudioEffectLowPassFilter).cutoff_hz])
		get_tree().process_frame.disconnect(keep_closed)
		print("TOWN SHOTS DONE")
		r.leave()
		await _wait(0.5)
		get_tree().quit()
		return
	var views := house_views + [
		["square", Vector3(13, 0, 13), Vector3(-6, 3, -6)],
		["street", Vector3(0, 0, 44), Vector3(0, 3, 80)],
		# A market stall from four metres, its counter and awning.
		["stall", Vector3(5.5, 0, -10.5), Vector3(7.5, 1.3, -15)],
		# A bench on the square's ring from three and a half metres in front of its seat.
		["bench", Vector3(7.3, 0, 8.3), Vector3(4.1, 0.6, 9.7)],
		# The well at the middle of the square from four metres.
		["well", Vector3(3.2, 0, 3.2), Vector3(0, 1.3, 0)],
		# The rug shop in the covered souq: rolled rugs and one hung on the wall behind.
		["rug_shop", Vector3(35.6, 0, 1.6), Vector3(37.5, 0.9, 5.6)],
		# A coffee seller's table in the covered souq.
		["coffee", Vector3(40.6, 0, -2.6), Vector3(39.7, 0.4, -5.3)],
		# Painted doors along the main street, near and in a row.
		["door_red", Vector3(62.1, 0, 2.4), Vector3(62.1, 1.25, 6.0)],
		["door_blue", Vector3(-60.9, 0, -2.4), Vector3(-60.9, 1.25, -6.0)],
		["door_faded", Vector3(-46.9, 0, 2.4), Vector3(-46.9, 1.25, 6.0)],
		["door_open", Vector3(-23.6, 0, -2.2), Vector3(-24.6, 1.2, -8.0)],
		["doors_row", Vector3(-14, 0, 1.5), Vector3(-60, 1.5, 5.0)],
		["houses", Vector3(36, 0, -3), Vector3(36, 3, -14)],
		["alley", Vector3(28, 0, 20.5), Vector3(60, 3, 20.5)],
		["tower", Vector3(-11, 0, -9), Vector3(-23, 7, -23)],
		["gate_outside", Vector3(0, 0, 98), Vector3(0, 4, 70)],
		# The sandbag position outside the south gate, from behind and above its end.
		["gate_post", Vector3(1.5, 0, 92), Vector3(7, 0.5, 87)],
		# Outside the wall, towards the hills at the map edge (rock on their slopes).
		["hills", Vector3(-20, 0, 92), Vector3(-60, 5, 128)],
		# The palm grove west of the town: from the open ground, from afar, and from among the palms.
		["grove", Vector3(-80, 0, 16), Vector3(-95, 5, 30)],
		["grove_far", Vector3(-122, 0, 64), Vector3(-95, 4, 30)],
		["grove_under", Vector3(-92, 0, 25), Vector3(-98, 7, 34)],
		# Standing right in front of a house wall (the rifle must not poke through it).
		["wall_close", Vector3(30, 0, 5.2), Vector3(30, 1.5, 12)],
	]
	# --wow-town-only=square,street: just those views (a slow software renderer), no frame rates.
	var only := String(GameState.cli.get("town-only", "")).split(",", false)
	# --wow-town-clean: no HUD, no touch buttons, no weapon in the hands (the lobby's map card).
	if GameState.cli.has("town-clean"):
		for layer in r.find_children("*", "CanvasLayer", true, false):
			(layer as CanvasLayer).visible = false
		var me := r.local_player as NetPlayer
		# (After the frame's own processing, which shows it again each frame.)
		RenderingServer.frame_pre_draw.connect(func() -> void:
			if is_instance_valid(me) and me.viewmodel:
				me.viewmodel.visible = false)
	for v: Array in views:
		if not only.is_empty() and not String(v[0]) in only:
			continue
		await _view(r, bot, v[1], v[2])
		await _shot(v[0])
	if not only.is_empty():
		get_tree().process_frame.disconnect(keep_closed)
		print("TOWN SHOTS DONE")
		r.leave()
		await _wait(0.5)
		get_tree().quit()
		return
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
		print("  town %-7s %s %6.1f fps avg   worst %5.1f ms   frames over 18 ms: %d of %d   draw calls %d   primitives %.0fk" % [place[0],
			["low", "medium", "high", "ultra"][Settings.graphics],
			frames / t, worst * 1000.0, slow, frames, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0])
	get_tree().process_frame.disconnect(keep_closed)
	print("TOWN SHOTS DONE")
	r.leave()
	await _wait(0.5)
	get_tree().quit()


## The walled yard nearest the square, from the alley behind it: its wall and open gate.
func _yard_views(map: TownMap) -> Array:
	if map.yards.is_empty():
		return []
	var best: Dictionary = map.yards[0]
	for y: Dictionary in map.yards:
		if (y["at"] as Transform3D).origin.length() < (best["at"] as Transform3D).origin.length():
			best = y
	var at: Transform3D = best["at"]
	var d: float = best["d"]
	var depth: float = best["depth"]
	var gx: float = best["gate_x"]
	return [
		["yard_gate", at * Vector3(gx + 1.5, 0, -d * 0.5 - depth - 2.6), at * Vector3(gx, 1.0, -d * 0.5 - depth * 0.5)],
		["yard_inside", at * Vector3(gx, 0, -d * 0.5 - depth + 0.8), at * Vector3(0.0, 1.5, -d * 0.5)],
	]


## The two-floor open house nearest the square: the stair from across the room, and upstairs
## looking along the rail over the opening.
func _two_floor_views(map: TownMap) -> Array:
	var best := {}
	for hs: Dictionary in map.open_houses:
		if hs["floors"] > 1 and (best.is_empty() or (hs["at"] as Transform3D).origin.length() < (best["at"] as Transform3D).origin.length()):
			best = hs
	if best.is_empty():
		return []
	var at: Transform3D = best["at"]
	var w: float = best["w"]
	var d: float = best["d"]
	var st := NajdiHouse._inner_stair(w, d)
	var fh := NajdiHouse.FLOOR_H
	return [
		["stair_inside", at * Vector3(w * 0.5 - NajdiHouse.WALL_T - 0.6, 0, st["z0"] + 0.6), at * Vector3(st["x1"], 1.4, (st["z0"] + st["z1"]) * 0.5)],
		["upstairs", at * Vector3(w * 0.25, fh, -d * 0.5 + 1.2), at * Vector3(st["x0"], fh + 0.3, st["z0"])],
	]


func _house_views(r: Node) -> Array:
	var map: TownMap = r.map as TownMap
	if map == null or map.open_houses.is_empty():
		return []
	var best: Dictionary = map.open_houses[0]
	for hs: Dictionary in map.open_houses:
		if (hs["at"] as Transform3D).origin.length() < (best["at"] as Transform3D).origin.length():
			best = hs
	var at: Transform3D = best["at"]
	var w: float = best["w"]
	var d: float = best["d"]
	var dx: float = best["door_x"]
	var t := NajdiHouse.WALL_T
	return [
		["house_door", at * Vector3(dx + 0.6, 0, d * 0.5 + 4.0), at * Vector3(dx, 1.2, d * 0.5)],
		["house_inside", at * Vector3(dx, 0, d * 0.5 - t - 0.6), at * Vector3(-w * 0.3, 1.0, -d * 0.5 + t)],
		["house_inside_out", at * Vector3(-w * 0.2, 0, -d * 0.5 + t + 1.0), at * Vector3(dx, 1.2, d * 0.5 + 3.0)],
	] + _two_floor_views(map) + _yard_views(map) + [
		# The covered souq: from its west end down its length, beside the goods, and from the east.
		["souq", Vector3(TownMap.SOUQ_X.x - 3.0, 0, 1.5), Vector3(TownMap.SOUQ_X.y, 1.4, -0.5)],
		["souq_goods", Vector3(31.0, 0, -1.0), Vector3(34.0, 0.8, 5.5)],
		["souq_east", Vector3(TownMap.SOUQ_X.y - 2.0, 0, -2.0), Vector3(TownMap.SOUQ_X.x, 1.5, 1.0)],
	]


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


## What the square view costs, part by part: each group of the scene hidden in turn
## (--wow-town-profile).
func _profile(r: Node, bot: Dictionary) -> void:
	var map: Node = get_tree().current_scene.find_children("*", "TownMap", true, false)[0]
	var chunks: Array[Node3D] = []
	var props: Array[Node3D] = []
	for c in map.get_children():
		if c is MeshInstance3D and String(c.name).begins_with("Chunk"):
			chunks.append(c)
		elif c is GeometryInstance3D and not c is MultiMeshInstance3D:
			props.append(c)
		elif c is Node3D and c.find_children("*", "MeshInstance3D", true, false).size() > 0 and not c is StaticBody3D:
			props.append(c)
	var folk: Node3D = r.get("townsfolk")
	var sun: DirectionalLight3D = r.get("_sun")
	await _view(r, bot, Vector3(13, 0, 13), Vector3(-6, 2, -6))
	await _wait(2.0)
	print("  profile: %d chunks, %d props" % [chunks.size(), props.size()])
	if GameState.cli.has("town-hold"):
		# Time for an outside profiler to sample the square view.
		print("  HOLD")
		await _wait(25.0)
	var cases := {"all": [], "no people": [folk], "no props": props, "no chunks": chunks}
	for c: String in cases:
		for n: Node3D in cases[c]:
			n.visible = false
		await _measure(c)
		for n: Node3D in cases[c]:
			n.visible = true
	sun.shadow_enabled = false
	await _measure("no shadows")
	sun.shadow_enabled = true
	var people: Array[Node] = folk.find_children("*", "GeometryInstance3D", true, false)
	for g: GeometryInstance3D in people:
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	await _measure("people cast no shadow")
	for g: GeometryInstance3D in people:
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	folk.process_mode = Node.PROCESS_MODE_DISABLED
	await _measure("people frozen")
	folk.process_mode = Node.PROCESS_MODE_INHERIT
	var plain := StandardMaterial3D.new()
	for g: GeometryInstance3D in people:
		g.material_override = plain
	await _measure("people plain material")
	for g: GeometryInstance3D in people:
		g.material_override = null
	await _measure("all again")


func _measure(label: String) -> void:
	await _wait(1.0)
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var frames := 0
	var t := 0.0
	var cpu := 0.0
	var process := 0.0
	while t < 4.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		frames += 1
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp)
		process += Performance.get_monitor(Performance.TIME_PROCESS)
	print("  %-22s %5.1f fps   process %5.2f ms   render cpu %5.2f ms   draw calls %4d   primitives %4.0fk   objects %4d   nodes %d" % [label, frames / t, process / frames * 1000.0, cpu / frames,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])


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
