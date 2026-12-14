extends Node
## The match HUD as a phone player sees it, for the UI work (pictures and the HUD's own cost):
##   godot --path . --resolution 1600x720 -- --wow-host --wow-bots=6 --wow-map=riyadh --wow-match=op --wow-touch --wow-ui-hud-shots=<dir>
## hud_street.png (on the ground, a few kills in the feed, a hit taken), hud_map.png (the map open),
## hud_bag.png (the backpack open), hud_bag_ground.png (with things on the ground in reach); --wow-ui-lean: hud_lean.png (the extra buttons, a lean, kneeling and the fists held). Prints "UIHUD cost": draw calls, 2D items, video memory and the
## frame's CPU time with the HUD shown and hidden, averaged over 60 frames each.

var _dir := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_dir = String(GameState.cli.get("ui-hud-shots", ""))
	# --wow-ui-perf: the performance box on for this run (not saved).
	if GameState.cli.has("ui-perf"):
		Settings.perf_stats = true
	# --wow-ui-ping=<ms>: the ping box shows this round trip as if connected (-1: offline).
	if GameState.cli.has("ui-ping"):
		Settings.ping_shown = true
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null or r.get("tdm") == null or r.tdm.phase != TdmMatch.Phase.PLAYING:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	await get_tree().create_timer(2.0).timeout
	var me: NetPlayer = r.local_player
	var view := [0.0, -0.05]
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = view[0]
		f.pitch = view[1]
		return f
	# Down in the street, looking along it.
	var area: Rect2 = r.fight_area()
	var stand := Vector3(area.get_center().x, 0.0, area.get_center().y)
	var hit: Dictionary = r.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(stand + Vector3(0, 400, 0), stand + Vector3(0, -50, 0)))
	if hit:
		stand = hit["position"] + Vector3(0, 0.1, 0)
	for i in 60:
		me.in_plane = false
		me.freefall = false
		me.chute = false
		me.global_position = stand
		me.velocity = Vector3.ZERO
		await get_tree().physics_frame
	# A few lines in the feed and a hit taken, as in a real fight.
	var ids: Array = r.players.keys()
	var mine: int = r.multiplayer.get_unique_id()
	var others: Array = ids.filter(func(i: int) -> bool: return i != mine)
	if others.size() >= 3:
		# (Each with what it was made with, as the game sends it.)
		r.last_kill_with = "rifle"
		r.kill_feed.emit(mine, others[0], true)
		r.last_kill_with = "shotgun"
		r.kill_feed.emit(others[1], others[2], false)
		r.last_kill_with = "grenade"
		r.kill_feed.emit(others[0] if others.size() < 4 else others[3], mine if false else others[1], false)
	me.armor = 72.0
	me.armor_level = 2
	me.helmet = 34.0
	me.helmet_level = 1
	me.loadout.boost = Loadout.BOOST_MAX * 0.6
	# (Some meds carried: --wow-ui-meds, for the meds chip by the throwable.)
	if GameState.cli.has("ui-meds"):
		me.loadout.bandages = 4
		me.loadout.kits = 1
	await get_tree().create_timer(1.0).timeout
	me.hp = me.hp * 0.62
	await get_tree().create_timer(0.2).timeout
	if GameState.cli.has("ui-ping"):
		for p: Node in r.find_children("*", "HudPing", true, false):
			p.fake_ms = int(GameState.cli["ui-ping"])
			p._read()
		await get_tree().create_timer(0.3).timeout
	await _save("hud_street.png")
	# --wow-ui-lean: the extra buttons shown, the right lean and down on one knee held on
	# (hud_lean.png), for the stance buttons' pictures; then no more.
	if GameState.cli.has("ui-lean"):
		Settings.touch_more_buttons = true
		for t: Node in r.find_children("*", "TouchControls", true, false):
			t.lean = 1
			t.crouching = true
			t.holster = true
			t.queue_redraw()
		await get_tree().create_timer(0.3).timeout
		await _save("hud_lean.png")
		print("UIHUD DONE")
		get_tree().quit()
		return
	# --wow-ui-cards-only: only the cards after a fall (no costs, map or bag).
	if GameState.cli.has("ui-cards-only"):
		await _watch_shots(r)
		print("UIHUD DONE")
		get_tree().quit()
		return
	await _cost(r)
	var hud: Node = r.find_children("*", "RangeHud", true, false)[0] if r.find_children("*", "RangeHud", true, false).size() > 0 else null
	if hud:
		hud.toggle_map()
		# A marker set a little way off, as a player would (its button shows on the bar).
		r.set("waypoint", me.global_position + Vector3(60, 0, -40))
		await get_tree().create_timer(0.8).timeout
		await _save("hud_map.png")
		# The map's frame alone (the dim and the bar), the world held still.
		var frames: Array = r.find_children("*", "HudMapFrame", true, false)
		if not frames.is_empty():
			get_tree().paused = true
			var with_f: Array = await _dc(30)
			(frames[0] as CanvasItem).visible = false
			(frames[0] as CanvasItem).set_process(false)
			var without_f: Array = await _dc(30)
			(frames[0] as CanvasItem).set_process(true)
			get_tree().paused = false
			print("UIHUD map frame: dc %+.0f objects %+.0f" % [with_f[0] - without_f[0], with_f[1] - without_f[1]])
		r.set("waypoint", Vector3.INF)
		hud.toggle_map()
		await get_tree().create_timer(0.4).timeout
		hud.toggle_bag()
		await get_tree().create_timer(0.8).timeout
		await _save("hud_bag.png")
		# The backpack alone: what it costs open (the world held still).
		var bags: Array = r.find_children("*", "HudBackpack", true, false)
		if not bags.is_empty():
			get_tree().paused = true
			var with_b: Array = await _dc(30)
			(bags[0] as CanvasItem).visible = false
			# (The HUD it hides drawn again, as when it is shut.)
			var root_was: float = hud._root.modulate.a
			hud._root.modulate.a = 1.0
			var without_b: Array = await _dc(30)
			hud._root.modulate.a = root_was
			(bags[0] as CanvasItem).visible = true
			get_tree().paused = false
			print("UIHUD backpack: frame dc open %.0f, shut %.0f (%+.0f); objects %+.0f" % [with_b[0], without_b[0], with_b[0] - without_b[0], with_b[1] - without_b[1]])
		# A few things on the ground at the feet (a gun, a backpack, a vest, bandages), as after a
		# fight: the ground column with its "Take" buttons (hud_bag_ground.png).
		var feet := me.global_position + Vector3(0.4, 0.0, -0.4)
		r._drop_pickup(0, 30, 60, feet)
		r._drop_pickup(111, 2, 0, feet)  # a backpack (Range KIND_BACKPACK), level 2
		r._drop_pickup(100, 3, 0, feet)  # a vest (KIND_VEST), level 3
		r._drop_pickup(107, 5, 0, feet)  # bandages (KIND_BANDAGE)
		await get_tree().create_timer(0.8).timeout
		await _save("hud_bag_ground.png")
		hud.toggle_bag()
		await _watch_shots(r)
	print("UIHUD DONE")
	get_tree().quit()


## After a fall: the card watching a teammate (hud_watch.png), then the killer's card as a match
## with respawns shows it (hud_killer.png, the teammate camera held off).
func _watch_shots(r: Node) -> void:
	var me: NetPlayer = r.local_player
	r.bots_passive = true
	var mate := 0
	var enemy := 0
	for id in r.players:
		if id == me.peer_id:
			continue
		if r.tdm.team_of(id) == r.tdm.team_of(me.peer_id):
			mate = id if mate == 0 else mate
		elif enemy == 0:
			enemy = id
	for i in 60:
		me.alive = false
		await get_tree().process_frame
		if r.spectate and r.spectate.watching != 0:
			break
	if r.spectate and r.spectate.watching == 0:
		r.spectate.watching = mate
	await _card_shot(r, "hud_watch.png")
	if r.spectate:
		r.spectate.process_mode = Node.PROCESS_MODE_DISABLED
		r.spectate.watching = 0
		if me.camera:
			me.camera.make_current()
	r.killed_by = enemy
	await _card_shot(r, "hud_killer.png")


## The card made to look now (the match's own update may stand the player up between frames).
func _card_shot(r: Node, name: String) -> void:
	var hw: Array = r.find_children("*", "HudWatch", true, false)
	for i in 10:
		r.local_player.alive = false
		await get_tree().process_frame
	r.local_player.alive = false
	if not hw.is_empty():
		(hw[0] as HudWatch)._t = 0.0
		(hw[0] as HudWatch)._process(1.0)
		print("UIHUD card %s: %s" % [name, (hw[0] as HudWatch).showing])
	await _save(name)


func _save(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_dir.path_join(name))


## Averages over 60 frames of the draw calls, 2D items drawn and CPU frame time, HUD on then off.
func _cost(r: Node) -> void:
	var huds: Array = r.find_children("*", "RangeHud", true, false)
	var tc: Array = r.find_children("*", "TouchControls", true, false)
	var out := {}
	# 0: all shown, 1: the HUD hidden (the touch buttons shown), 2: both hidden.
	for shown in [0, 1, 2]:
		for h: Node in huds:
			(h as CanvasLayer).visible = shown == 0
		for t: Node in tc:
			(t as CanvasItem).visible = shown < 2
		for i in 20:
			await get_tree().process_frame
		var dc := 0.0
		var items := 0.0
		var cpu := 0.0
		for i in 60:
			await RenderingServer.frame_post_draw
			dc += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
			items += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
			cpu += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		out[shown] = [dc / 60.0, items / 60.0, cpu / 60.0, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0]
	print("UIHUD cost all shown: dc %.0f objects %.0f process %.2f ms tex %.1f MB" % out[0])
	print("UIHUD cost HUD hidden: dc %.0f objects %.0f process %.2f ms tex %.1f MB" % out[1])
	print("UIHUD cost both hidden: dc %.0f objects %.0f process %.2f ms tex %.1f MB" % out[2])
	print("UIHUD cost HUD = dc %+.0f objects %+.0f; touch buttons = dc %+.0f objects %+.0f" % [out[0][0] - out[1][0], out[0][1] - out[1][1], out[1][0] - out[2][0], out[1][1] - out[2][1]])
	# Each part of the HUD alone (hidden in turn, all else shown): where its draw calls go.
	for h: Node in huds:
		(h as CanvasLayer).visible = true
	for t: Node in tc:
		(t as CanvasItem).visible = true
	# The world held still while the parts are measured (bots and camera moving made the 3D
	# draw calls swing by more than a HUD part costs).
	get_tree().paused = true
	for h: Node in huds:
		await _explore(h, 0, "")
	get_tree().paused = false
	for h: Node in huds:
		(h as CanvasLayer).visible = true
	for t: Node in tc:
		(t as CanvasItem).visible = true


func _dc(frames: int) -> Array:
	for i in 6:
		await get_tree().process_frame
	var dc := 0.0
	var items := 0.0
	for i in frames:
		await RenderingServer.frame_post_draw
		dc += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		items += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
	return [dc / frames, items / frames]


## Hides each shown child of `node` in turn and prints what it costs; goes into the dear ones.
func _explore(node: Node, depth: int, path: String) -> void:
	var base := await _dc(20)
	for c: Node in node.get_children():
		if not (c is CanvasItem and (c as CanvasItem).visible):
			continue
		(c as CanvasItem).visible = false
		var less := await _dc(20)
		(c as CanvasItem).visible = true
		var d: float = base[0] - less[0]
		var o: float = base[1] - less[1]
		var label := path + "/" + String(c.name) + "(" + c.get_class() + ((":" + String(c.get_script().resource_path.get_file())) if c.get_script() else "") + ")"
		if d >= 4.0 or o >= 20.0:
			print("UIHUD part %s: dc %+.0f objects %+.0f" % [label, d, o])
			if depth < 4 and c.get_child_count() > 0:
				await _explore(c, depth + 1, label)
