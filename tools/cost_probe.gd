extends Node
## What a team match costs a frame, for comparing team sizes on this machine:
##   godot --path . -- --wow-host --wow-map=riyadh --wow-match=tdm --wow-team-size=10 --wow-cost-probe=1
## After 20 s of play, 10 s of the engine's own counters averaged: frames a second, the time in
## _process and in _physics_process (ms a frame), draw calls, objects and primitives drawn; the
## nodes and memory at the end, and each timed script's share (FrameCost).
## The tier is fixed for the run (--wow-gfx=N, medium by default) and never lowered by itself:
## a slow machine (software GL) dropped it in the middle of a measurement and saved it.

func _ready() -> void:
	Settings.auto_graphics = false
	Settings.graphics = clampi(int(GameState.cli.get("gfx", Quality.MEDIUM)), 0, 3)
	Settings.changed.emit()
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
	r.set("physics_usec", 0)
	NetPlayer.phys_cb_usec = 0
	NetPlayer.slide_usec = 0
	NetPlayer.still_steps = 0
	NetPlayer.bot_steps = 0
	RigCopy.spent_usec = 0
	RigCopy.copies = 0
	var sums := {"process": 0.0, "physics": 0.0, "draws": 0.0, "objects": 0.0, "prims": 0.0}
	var wall0 := Time.get_ticks_usec()
	var phys0 := Engine.get_physics_frames()
	var ours0 := int(r.get("server_tick_usec")) if r.get("server_tick_usec") != null else 0
	if r.get("server_tick_worst_usec") != null:
		r.set("server_tick_worst_usec", 0)
		r.set("server_ticks_over_16ms", 0)
	var frames := 0
	var t := 0.0
	var cpu0 := _cpu_ticks()
	FrameCost.on = true
	FrameCost.usec.clear()
	FrameCost.calls.clear()
	SoldierModel.anim_usec = 0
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
	# (Linux: this process's user + system CPU over the window, from /proc/self/stat (get_line: the file reports length 0); -1 elsewhere.)
	var cpu1 := _cpu_ticks()
	if cpu0 >= 0 and cpu1 >= 0:
		_say("COST cpu: %.1f ms of CPU a second of the wall's (%d process frames, %.1f a second)" % [(cpu1 - cpu0) * 10.0 * 1.0 / maxf((Time.get_ticks_usec() - wall0) / 1000000.0, 0.001), frames, frames / t])
	# (The engine's "physics" is its last whole step: every script's _physics_process and the physics
	# server's own. Against the wall's clock: a server whose steps take longer than a tick runs slow.)
	var wall := (Time.get_ticks_usec() - wall0) / 1000000.0
	var steps := maxi(Engine.get_physics_frames() - phys0, 1)
	_say("COST clock: %.1f s of game in %.1f s of the wall's (%d physics steps, %.1f a second of the wall's; the range's own tick %.2f ms a step)" % [
		t, wall, steps, steps / wall, (int(r.get("server_tick_usec")) - ours0) / 1000.0 / steps if r.get("server_tick_usec") != null else 0.0])
	if r.get("server_tick_worst_usec") != null:
		_say("COST worst server tick %.1f ms; %d ticks over 16 ms" % [int(r.get("server_tick_worst_usec")) / 1000.0, int(r.get("server_ticks_over_16ms"))])
	var ticks := maxi(int(r.cost.get("ticks", 1)), 1)
	var parts := []
	for k: String in r.cost:
		if k != "ticks":
			parts.append("%s %.2f" % [k, float(r.cost[k]) / ticks / 1000.0])
	_say("COST server tick (ms each, %d ticks): %s" % [ticks, ", ".join(parts)])
	_say("COST physics callbacks: range %.2f ms a tick, players %.2f" % [float(r.get("physics_usec")) / 1000.0 / ticks, NetPlayer.phys_cb_usec / 1000.0 / ticks])
	_say("COST physics server: %d active objects, %d collision pairs, %d islands" % [Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS),
		Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS), Performance.get_monitor(Performance.PHYSICS_3D_ISLAND_COUNT)])
	_say("COST bodies: move_and_slide %.2f ms a tick" % (NetPlayer.slide_usec / 1000.0 / ticks))
	_say("COST bots standing still, no slide: %d of %d steps" % [NetPlayer.still_steps, NetPlayer.bot_steps])
	_say("COST NIMR bone copies: %.2f ms a frame (%d copies, %.3f ms each)" % [RigCopy.spent_usec / 1000.0 / maxf(frames, 1.0), RigCopy.copies, RigCopy.spent_usec / 1000.0 / maxf(RigCopy.copies, 1.0)])
	_say("COST soldiers' clips advanced: %.2f ms a frame" % (SoldierModel.anim_usec / 1000.0 / maxf(frames, 1.0)))
	_say("COST scripts, ms a frame: %s" % FrameCost.report(frames))
	_say("COST graphics tier %d; nodes %d, objects %d, static memory %.0f MB, video memory %.0f MB" % [Settings.graphics,
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_COUNT),
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
	_video_memory()
	get_tree().quit()


## The textures the drawn scene's materials use, by folder and by texture, the largest first
## (--wow-cost-vram): each texture's data as loaded (its mipmaps and compression included).
func _video_memory() -> void:
	if not GameState.cli.has("cost-vram"):
		return
	var seen := {}
	var mats: Array[Material] = []
	for n: Node in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if g.material_override:
			mats.append(g.material_override)
		var mesh: Mesh = null
		if g is MeshInstance3D:
			mesh = (g as MeshInstance3D).mesh
			for k in (g as MeshInstance3D).get_surface_override_material_count():
				var o := (g as MeshInstance3D).get_surface_override_material(k)
				if o:
					mats.append(o)
		elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh:
			mesh = (g as MultiMeshInstance3D).multimesh.mesh
		if mesh:
			for k in mesh.get_surface_count():
				var m := mesh.surface_get_material(k)
				if m:
					mats.append(m)
	var texs := {}
	for m: Material in mats:
		if seen.has(m):
			continue
		seen[m] = true
		for prop: Dictionary in m.get_property_list():
			var v: Variant = m.get(prop["name"])
			if v is Texture2D:
				texs[v] = true
		if m is ShaderMaterial and (m as ShaderMaterial).shader:
			for u: Dictionary in (m as ShaderMaterial).shader.get_shader_uniform_list():
				var v: Variant = (m as ShaderMaterial).get_shader_parameter(u["name"])
				if v is Texture2D:
					texs[v] = true
	var rows: Array = []
	var folders := {}
	var total := 0
	for t: Texture2D in texs:
		var img := t.get_image()
		var bytes := img.get_data_size() if img else 0
		total += bytes
		var dir := t.resource_path.get_base_dir() if t.resource_path != "" else "(made in code)"
		folders[dir] = int(folders.get(dir, 0)) + bytes
		rows.append([bytes, t.get_width(), t.get_height(), str(img.get_format()) if img else "?", t.resource_path])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) > int(b[0]))
	_say("COST textures in use: %d, %.0f MB" % [rows.size(), total / 1048576.0])
	var dirs := folders.keys()
	dirs.sort_custom(func(a: String, b: String) -> bool: return int(folders[a]) > int(folders[b]))
	for d: String in dirs.slice(0, 25):
		_say("COST vram folder %.1f MB %s" % [int(folders[d]) / 1048576.0, d])
	for r: Array in rows.slice(0, 40):
		_say("COST vram %.1f MB %dx%d fmt %s %s" % [int(r[0]) / 1048576.0, r[1], r[2], r[3], r[4]])
	# The meshes: vertices and indices (their levels of detail's too) by the node's name, its
	# numbers cut off (a vertex reckoned at 40 bytes, an index at 4).
	var mesh_seen := {}
	var by := {}
	var verts_all := 0
	var open_cols := {}
	for n: Node in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		var mesh: Mesh = null
		if n is MeshInstance3D:
			mesh = (n as MeshInstance3D).mesh
		elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh:
			mesh = (n as MultiMeshInstance3D).multimesh.mesh
		if not mesh is ArrayMesh or mesh_seen.has(mesh):
			continue
		mesh_seen[mesh] = true
		var bytes := 0
		for k in mesh.get_surface_count():
			var nv: int = mesh.surface_get_array_len(k)
			verts_all += nv
			bytes += nv * 40 + int(mesh.surface_get_array_index_len(k)) * 4
		var key := String(n.name).rstrip("0123456789_-@").trim_prefix("@")
		# (The city's own meshes have no names: by their first surface's look, and whether indexed.)
		if key == "MeshInstance3D" and mesh.get_surface_count() > 0:
			var m0 := (n as GeometryInstance3D).material_override
			if m0 == null and n is MeshInstance3D:
				m0 = (n as MeshInstance3D).get_active_material(0)
			var look := ""
			if m0 is ShaderMaterial and (m0 as ShaderMaterial).shader:
				look = (m0 as ShaderMaterial).shader.resource_path.get_file()
				var tex: Variant = (m0 as ShaderMaterial).get_shader_parameter("albedo_tex")
				if tex is Texture2D:
					look += " " + (tex as Texture2D).resource_path.get_file()
			elif m0 is StandardMaterial3D:
				look = "std " + ((m0 as StandardMaterial3D).albedo_texture.resource_path.get_file() if (m0 as StandardMaterial3D).albedo_texture else str((m0 as StandardMaterial3D).albedo_color))
			var nv0: int = mesh.surface_get_array_len(0)
			var ni0: int = mesh.surface_get_array_index_len(0)
			key = "MI %s%s" % [look, " (indexed)" if ni0 > 0 and ni0 > nv0 * 1.2 else (" (not indexed)" if ni0 == 0 else "")]
		by[key] = int(by.get(key, 0)) + bytes
		# (The window and door meshes' vertices by their colour, which says what part they are.)
		if key.begins_with("MI openings"):
			for k in mesh.get_surface_count():
				var cols: Variant = mesh.surface_get_arrays(k)[Mesh.ARRAY_COLOR]
				if cols is PackedColorArray:
					for col: Color in cols:
						var ck := "%.2f %.2f %.2f %.2f" % [col.r, col.g, col.b, col.a]
						open_cols[ck] = int(open_cols.get(ck, 0)) + 1
	var keys := by.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return int(by[a]) > int(by[b]))
	var mtotal := 0
	for k: String in keys:
		mtotal += int(by[k])
	_say("COST meshes: %d, %d vertices, about %.0f MB" % [mesh_seen.size(), verts_all, mtotal / 1048576.0])
	for k: String in keys.slice(0, 25):
		_say("COST vram mesh %.1f MB %s" % [int(by[k]) / 1048576.0, k])
	var ckeys := open_cols.keys()
	ckeys.sort_custom(func(a: String, b: String) -> bool: return int(open_cols[a]) > int(open_cols[b]))
	for k: String in ckeys.slice(0, 30):
		_say("COST openings colour %s: %d vertices" % [k, int(open_cols[k])])


## utime + stime of this process in clock ticks (100 a second), or -1 when /proc is not there.
func _cpu_ticks() -> int:
	var f := FileAccess.open("/proc/self/stat", FileAccess.READ)
	if f == null:
		return -1
	var line := f.get_line()
	# (Fields after the command's closing bracket: state is the first, utime the 12th, stime the 13th.)
	var rest := line.substr(line.rfind(")") + 2).split(" ")
	return int(rest[11]) + int(rest[12])


## Printed, and kept in user://cost_probe.txt (a phone's log may not show prints).
func _say(line: String) -> void:
	print(line)
	var f := FileAccess.open("user://cost_probe.txt", FileAccess.READ_WRITE if FileAccess.file_exists("user://cost_probe.txt") else FileAccess.WRITE)
	if f:
		f.seek_end()
		f.store_line("%s %s" % [Time.get_datetime_string_from_system(), line])
