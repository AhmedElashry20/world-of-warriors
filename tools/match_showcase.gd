extends Node
## A team match in the town played by bots, for screenshots of the match display:
##   godot --path . -- --wow-host --wow-map=town --wow-match=tdm --wow-match-shots=<dir>
## The local player is driven by the same BotBrain as the bots. One screenshot every EVERY
## seconds (match_00.png ...): the warm-up, play, the scoreboard (Tab held for one shot) and, after
## the time is cut short, the results screen. Prints the score, kills and draw calls.
## --wow-match-every=N takes a shot every N seconds instead (a longer match on a big map).

const SHOTS := 18
## --wow-match-quick: stop after the first SHOTS_QUICK shots.
const SHOTS_QUICK := 3
const EVERY := 2.0
## Shot with Tab held, and the shot after which the match clock is cut to end the match.
const BOARD_SHOT := 11
const END_AFTER := 14

var _dir := ""


func _ready() -> void:
	_dir = String(GameState.cli.get("match-shots", ""))
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null or r.get("tdm") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	get_window().always_on_top = true
	DisplayServer.window_move_to_foreground()
	var me: NetPlayer = r.local_player
	var brain := BotBrain.new(me, 4242)
	var clear := func(from: Vector3, to: Vector3) -> bool:
		var q := PhysicsRayQueryParameters3D.create(from, to, 1)
		return me.get_world_3d().direct_space_state.intersect_ray(q).is_empty()
	var patrol: PackedVector3Array = r.map.waypoints
	# The town routes round its ring; a city district along its street graph.
	var route: Callable = (r.map as CityMap).route if r.map is CityMap else Townsfolk.route
	r.input_source = func() -> NetInput:
		if r.tdm.phase != TdmMatch.Phase.PLAYING:
			var idle := NetInput.new()
			idle.yaw = me.yaw
			return idle
		# Aboard the plane: looking the way it flies, a little down (the brain would jump).
		# --wow-match-jump: out at 40% of the way, then diving (looking down) until the parachute.
		if me.in_plane and not r.plane.is_empty():
			var ride := NetInput.new()
			ride.yaw = atan2(-(r.plane[1] as Vector3).x, -(r.plane[1] as Vector3).z)
			ride.pitch = r.PLANE_LOOK_PITCH
			if GameState.cli.has("match-jump") and r.plane_share() > 0.4:
				ride.buttons = NetInput.JUMP
			return ride
		if me.freefall or me.chute:
			var fall := NetInput.new()
			fall.yaw = me.yaw
			fall.pitch = -0.9 if me.freefall else -0.35
			fall.move = Vector2(0.0, -1.0)
			return fall
		return brain.think(get_physics_process_delta_time(), r._bot_enemies(1), clear, patrol, route)
	r.kill_feed.connect(func(k: int, v: int, head: bool) -> void:
		print("  MATCH kill %d -> %d%s" % [k, v, " (head)" if head else ""]))
	# --wow-match-results (with --wow-save-dir=<a scratch folder>): no play: the player given a
	# score and a look he saves for, the match ended at once, and one picture of what it earned.
	if GameState.cli.has("match-results"):
		GameState.challenges_state()["stars"] = 95
		GameState.shop_state()["goal"] = "city_gun_riyadh"
		while r.tdm.phase != TdmMatch.Phase.PLAYING:
			r.tdm.clock = minf(r.tdm.clock, 0.1)
			await get_tree().process_frame
		var mine_id: int = r.my_id()
		r.tdm.stats[mine_id] = [9, 3, 1240]
		r.tdm.scores[r.tdm.team_of(mine_id)] = 30
		r.tdm.clock = 0.05
		while r.tdm.phase != TdmMatch.Phase.RESULTS or r.last_match_xp < 0:
			await get_tree().process_frame
		for i in 6:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_dir.path_join("match_results.png"))
		print("MATCH pay %s" % [r.last_match_shop])
		var hud: Control = r.find_children("*", "MatchHud", true, false)[0]
		print("MATCH board %s of %s, scale %.3f" % [hud._board_panel.get_global_rect(), hud.size, hud._board.scale.y])
		get_tree().quit()
		return
	# --wow-match-loot (a combat operation, with --wow-touch): once landed, stand on a long gun
	# with a vest beside it and take one shot (match_loot.png) of the nearby list, then quit
	# (with --wow-match-crate, by a fallen bot's death crate instead).
	if GameState.cli.has("match-loot"):
		while r.tdm.phase != TdmMatch.Phase.PLAYING:
			if r.tdm.phase == TdmMatch.Phase.WARMUP:
				r.tdm.clock = minf(r.tdm.clock, 0.5)
			await get_tree().process_frame
		# Straight down on a street point inside the circle (not the whole fall).
		await get_tree().create_timer(0.5).timeout
		me.chute = false
		me.in_plane = false
		me.velocity = Vector3.ZERO
		var pts: PackedVector3Array = (r.map as CityMap).waypoints if r.map is CityMap else r.map.waypoints
		me.global_position = pts[pts.size() / 2]
		await get_tree().create_timer(0.5).timeout
		r.input_source = func() -> NetInput:
			var still := NetInput.new()
			still.yaw = me.yaw
			# (--wow-match-mates: level, to see the mates' names ahead.)
			still.pitch = -0.05 if GameState.cli.has("match-mates") else -0.5
			return still
		var spot := me.global_position
		# --wow-match-mates: the player's teammates stood ahead, 14 to 22 m out, names over them.
		if GameState.cli.has("match-mates"):
			var mine: int = r.tdm.team_of(r.multiplayer.get_unique_id() if r.multiplayer.has_multiplayer_peer() else 1)
			var k := 0
			for id in r.players:
				var b: NetPlayer = r.players[id]
				if b == me or not b.alive or r.tdm.team_of(id) != mine:
					continue
				b.global_position = spot + Basis(Vector3.UP, me.yaw) * Vector3(-4.0 + k * 4.0, 0, -14.0 - k * 4.0)
				k += 1
		if GameState.cli.has("match-crate"):
			# --wow-match-crate: a bot with a vest and a helmet falls 1.8 m in front: its death crate.
			var ahead := spot + Basis(Vector3.UP, me.yaw) * Vector3(0, 0, -1.8)
			for id in r.players:
				if id < 0 and r.players[id].alive:
					var b: NetPlayer = r.players[id]
					b.global_position = ahead
					b.armor = 55.0
					b.helmet = 30.0
					r._damage(r.ZONE_KILLER, null, b, 999.0, false)
					r._damage(r.ZONE_KILLER, null, b, 999.0, false)
					break
			me.global_position = spot + Basis(Vector3.UP, me.yaw) * Vector3(0, 0, -0.9)
		else:
			r._drop_pickup(0, 30, 60, spot + Vector3(0.3, 0, 0.2))
			r._drop_pickup(r.KIND_VEST, 0, 0, spot + Vector3(-0.6, 0, 0.3))
			r._drop_pickup(r.KIND_MEDKIT, 0, 0, spot + Vector3(0.1, 0, -0.8))
			# An ammo box in view, past the reach that takes it by walking over (listed, not taken).
			r._drop_pickup(r.KIND_AMMO, 0, 0, spot + Basis(Vector3.UP, me.yaw) * Vector3(0.4, 0, -1.6))
		# (--wow-match-waypoint: a map marker ahead on the right, on the minimap and the compass.)
		if GameState.cli.has("match-waypoint"):
			r.waypoint = me.global_position + Basis(Vector3.UP, me.yaw) * Vector3(25, 0, -60)
		await get_tree().create_timer(1.2).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_dir.path_join("match_loot.png"))
		# (With --wow-match-ui-cost: the HUD's draw calls on the ground, landed among the loot.)
		if GameState.cli.has("match-ui-cost"):
			await _ui_cost(get_viewport())
			# What the names over the mates cost: the same frame with and without them, eight
			# times in turn, the middle of the differences (part 59).
			if GameState.cli.has("match-mates"):
				for hud in get_tree().root.find_children("*", "Control", true, false):
					if hud.get_script() and String(hud.get_script().resource_path).ends_with("match_hud.gd"):
						var marks: CanvasItem = hud.get("_markers")
						var diffs: Array[int] = []
						for k in 8:
							RenderingServer.canvas_item_set_visible(marks.get_canvas_item(), true)
							var shown: int = await _canvas_draws(get_viewport())
							RenderingServer.canvas_item_set_visible(marks.get_canvas_item(), false)
							var hidden: int = await _canvas_draws(get_viewport())
							diffs.append(shown - hidden)
						RenderingServer.canvas_item_set_visible(marks.get_canvas_item(), marks.visible)
						diffs.sort()
						print("  UI COST mates' names %d (each: %s)" % [diffs[diffs.size() / 2], str(diffs)])
			# What the marker costs: the frame with and without it, eight times in turn (bots and
			# loot move the count by ten frame to frame), and the middle of the differences.
			if GameState.cli.has("match-waypoint"):
				var keep: Vector3 = r.waypoint
				var diffs: Array[int] = []
				for k in 8:
					r.waypoint = keep
					var with_pin: int = await _canvas_draws(get_viewport())
					r.waypoint = Vector3.INF
					var without_pin: int = await _canvas_draws(get_viewport())
					diffs.append(with_pin - without_pin)
				diffs.sort()
				print("  UI COST waypoint %d (each: %s)" % [diffs[diffs.size() / 2], str(diffs)])
		# --wow-match-map: the whole map open (match_map.png), then pinched to 2.5x about the player
		# (match_map_zoom.png).
		if GameState.cli.has("match-map"):
			r._hud.toggle_map()
			await get_tree().create_timer(1.0).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(_dir.path_join("match_map.png"))
			var mm: HudMinimap = r._hud._minimap
			var tex_size := Vector2(mm._tex.get_width(), mm._tex.get_height())
			var me_at: Vector2 = (HudMinimap.to_pixel(me.global_position, mm._corner, mm._px) - tex_size * 0.5) * (mm.size.x / tex_size.x) + mm.size * 0.5
			mm.zoom_map(2.5, me_at)
			await get_tree().create_timer(0.5).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(_dir.path_join("match_map_zoom.png"))
			# --wow-match-map-taps: a phone's taps on the open map, each with the mouse copy Android
			# makes of a finger: the close button, a tap beside the map, the Back button. Prints
			# whether the map stayed shut after each.
			if GameState.cli.has("match-map-taps"):
				var frame: HudMapFrame = r._hud._map_frame
				var view := get_viewport().get_visible_rect().size
				var close_at: Vector2 = frame.global_position + frame._close.get_center()
				var beside := Vector2(view.x * 0.5, view.y * 0.5)
				for step: Array in [["close button", close_at], ["tap beside", beside], ["back", Vector2.INF]]:
					if not mm.full:
						r._hud.toggle_map()
						await get_tree().create_timer(0.4).timeout
					if step[1] == Vector2.INF:
						if r._hud.has_method("back_pressed"):
							r._hud.call("back_pressed")
					else:
						await _phone_tap(step[1])
					await get_tree().create_timer(0.4).timeout
					print("  MAP TAP %s: map open after = %s" % [step[0], mm.full])
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png(_dir.path_join("match_map_closed.png"))
		# --wow-match-drive: then into the nearest car, driven ahead for 2.5 s (match_drive.png), and
		# a shot standing by it before (match_car.png).
		if GameState.cli.has("match-drive") and not r.vehicles.is_empty():
			var car: Vehicle = r.vehicles.values()[0]
			for c: Vehicle in r.vehicles.values():
				if c.global_position.distance_to(me.global_position) < car.global_position.distance_to(me.global_position):
					car = c
			me.global_position = car.global_transform * Vector3(-3.5, 0.1, 3.0)
			var face := car.global_position - me.global_position
			var stand := NetInput.new()
			stand.yaw = atan2(-face.x, -face.z)
			r.input_source = func() -> NetInput: return stand
			await get_tree().create_timer(0.8).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(_dir.path_join("match_car.png"))
			me.global_position = car.global_transform * Vector3(-2.0, 0.1, 0.0)
			# --wow-match-ride: a teammate bot takes the wheel first; the player is offered the seat
			# beside it (match_ride_prompt.png) and takes it (match_ride.png).
			if GameState.cli.has("match-ride"):
				for bid in r.players:
					if bid < 0 and r.tdm.team_of(bid) == r.tdm.team_of(me.peer_id) and r.players[bid].alive:
						var mate: NetPlayer = r.players[bid]
						mate.global_position = car.global_transform * Vector3(-2.0, 0.1, 0.0)
						r._server_enter_vehicle(mate)
						break
				me.global_position = car.global_transform * Vector3(2.4, 0.1, 0.6)
				var look_in := car.global_position - me.global_position
				var side := NetInput.new()
				side.yaw = atan2(-look_in.x, -look_in.z)
				r.input_source = func() -> NetInput: return side
				await get_tree().create_timer(0.8).timeout
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png(_dir.path_join("match_ride_prompt.png"))
				print("  MATCH ride: took seat %s" % r._server_enter_vehicle(me))
				var ahead := NetInput.new()
				ahead.yaw = car.yaw
				r.input_source = func() -> NetInput: return ahead
				await get_tree().create_timer(0.8).timeout
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png(_dir.path_join("match_ride.png"))
				print("  MATCH seats: %s, me in seat %d" % [str(car.seats), me.seat])
				print("MATCH DONE")
				r.leave()
				get_tree().quit()
				return
			print("  MATCH engine before: %s" % (car._engine.playing if car._engine else "none"))
			print("  MATCH got in: %s" % r._server_enter_vehicle(me))
			# An enemy bot standing in the way, held still: the drive runs it over (the kill feed's
			# car icon).
			r.bots_passive = true
			for bid in r.players:
				if bid < 0 and r.tdm.team_of(bid) != r.tdm.team_of(me.peer_id) and r.players[bid].alive:
					r.players[bid].global_position = car.global_transform * Vector3(0.4, 0.1, -16.0)
					break
			r.input_source = func() -> NetInput:
				var go := NetInput.new()
				go.yaw = car.yaw
				go.move = Vector2(0.0, -1.0)
				return go
			await get_tree().create_timer(2.5).timeout
			var hit := 0
			for bid in r.players:
				hit += 1 if bid < 0 and r.players[bid].get_meta("run_over_at", -1) != -1 else 0
			print("  MATCH drive: run over %d" % hit)
			if car._engine:
				print("  MATCH engine: playing %s, pitch %.2f, %.1f dB, at %.1f m/s" % [car._engine.playing, car._engine.pitch_scale, car._engine.volume_db, car.speed])
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(_dir.path_join("match_drive.png"))
		# --wow-match-strafe: then a sidestep to the right for 0.6 s (match_strafe.png, the weapon rolled
		# into it), and a jump, shot just after landing (match_land.png, the weapon's dip).
		if GameState.cli.has("match-strafe"):
			r.input_source = func() -> NetInput:
				var side := NetInput.new()
				side.yaw = me.yaw
				side.move = Vector2(1.0, 0.0)
				return side
			await get_tree().create_timer(0.6).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(_dir.path_join("match_strafe.png"))
			var vm: Viewmodel = me.viewmodel
			print("  MATCH strafe: weapon roll %.1f deg, offset %s" % [rad_to_deg(vm.rotation.z), vm.position.snapped(Vector3.ONE * 0.001)])
			var jumped := [false]
			r.input_source = func() -> NetInput:
				var hop := NetInput.new()
				hop.yaw = me.yaw
				if not jumped[0]:
					hop.buttons = NetInput.JUMP
					jumped[0] = true
				return hop
			var left_ground := false
			for i in 180:
				await get_tree().physics_frame
				if not me.grounded:
					left_ground = true
				elif left_ground:
					break
			# The weapon's height for 0.3 s after landing: its lowest against where it settles.
			var lows := []
			for i in 18:
				await get_tree().process_frame
				lows.append(me.viewmodel.position.y)
			print("  MATCH land: weapon height lowest %.3f, settled %.3f" % [lows.min(), lows.back()])
			print("  MATCH jump: left the ground %s" % left_ground)
			await get_tree().create_timer(0.07).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(_dir.path_join("match_land.png"))
		# --wow-match-ads: then aiming down the sights for a second (match_ads.png); with
		# --wow-match-primary=N the long gun is catalog entry N (2: the marksman rifle's scope).
		if GameState.cli.has("match-ads"):
			if GameState.cli.has("match-primary"):
				var idx := int(GameState.cli["match-primary"])
				me.loadout.choose_primary(idx)
				me.loadout.refill()
				me.loadout.slot = 0
			r.input_source = func() -> NetInput:
				var aim := NetInput.new()
				aim.yaw = me.yaw
				aim.buttons = NetInput.AIM
				return aim
			await get_tree().create_timer(1.5).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(_dir.path_join("match_ads.png"))
		# --wow-match-smoke: then a smoke grenade goes off 7 m in front (match_smoke.png, 3 s on).
		if GameState.cli.has("match-smoke"):
			var front := me.global_position + Basis(Vector3.UP, me.yaw) * Vector3(0, 0, -7.0)
			r.input_source = func() -> NetInput:
				var level := NetInput.new()
				level.yaw = me.yaw
				return level
			r._smoke_fx(-1, front)
			await get_tree().create_timer(3.0).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(_dir.path_join("match_smoke.png"))
		print("  MATCH loot shot: %d in reach" % r.pickups_in_reach().size())
		print("MATCH DONE")
		r.leave()
		get_tree().quit()
		return
	# --wow-match-wanted: once play starts, the nearest enemy bot is made wanted (Bounty): one shot
	# 1.5 s on of its word on the HUD and its mark on the minimap and compass (match_wanted.png).
	if GameState.cli.has("match-wanted"):
		while r.tdm.phase != TdmMatch.Phase.PLAYING:
			if r.tdm.phase == TdmMatch.Phase.WARMUP:
				r.tdm.clock = minf(r.tdm.clock, 0.5)
			await get_tree().process_frame
		await get_tree().create_timer(2.0).timeout
		var near := 0
		var best := INF
		for id: int in r.players:
			if id < 0 and r.tdm.enemies(me.peer_id, id):
				var d: float = (r.players[id] as Node3D).global_position.distance_to(me.global_position)
				if d < best:
					best = d
					near = id
		if near != 0 and r.bounty.on_streak(near, Bounty.STREAK):
			r._bounty_say("new", near, (r.players[near] as Node3D).global_position, 0)
		await get_tree().create_timer(1.5).timeout
		# (Rendered slowly here, game time lags the clock the showing fades by: shown afresh.)
		r.wanted_seen = Time.get_ticks_msec() - 400
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_dir.path_join("match_wanted.png"))
		print("  MATCH wanted: %d, %.0f m away" % [near, best])
		print("MATCH DONE")
		r.leave()
		get_tree().quit()
		return
	var t := 0.0
	var shot := 0
	var shots := SHOTS_QUICK if GameState.cli.has("match-quick") else SHOTS
	while shot < shots:
		await get_tree().process_frame
		t += get_process_delta_time()
		if shot == 2 and r.tdm.phase == TdmMatch.Phase.WARMUP:
			r.tdm.clock = minf(r.tdm.clock, 0.5)
		if t < float(GameState.cli.get("match-every", EVERY)) * (shot + 1):
			continue
		# --wow-match-fake-kill: your kills shown (part 47: the banner and the feed's lines), a
		# headshot before shot 6 and a plain one before shot 7, on the other side's first player.
		if (shot == 6 or shot == 7) and GameState.cli.has("match-fake-kill"):
			var foes: Array = r.tdm.teams.keys().filter(func(id: int) -> bool: return r.tdm.enemies(me.peer_id, id))
			if not foes.is_empty():
				r.kill_feed.emit(me.peer_id, foes[shot - 6], shot == 6)
				r._hud._on_hit(shot == 6, true)
				await get_tree().create_timer(0.45).timeout
		if shot == BOARD_SHOT:
			Input.action_press("scoreboard")
			await get_tree().create_timer(0.6).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_dir.path_join("match_%02d.png" % shot))
		if shot == BOARD_SHOT:
			Input.action_release("scoreboard")
		# Where the draw calls go (part 46 check): the 2D layers (HUD, board) against the 3D world.
		var vp := get_viewport()
		print("  MATCH shot %d draws: total %d, 3D %d, 2D %d" % [shot, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME) + vp.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME), vp.get_render_info(Viewport.RENDER_INFO_TYPE_CANVAS, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)])
		if shot == 8 and GameState.cli.has("match-ui-cost"):
			await _ui_cost(vp)
		print("  MATCH shot %d  phase %d  clock %.0f  score %d-%d  me hp %.0f at %s" % [shot, r.tdm.phase, r.tdm.clock, r.tdm.scores[0], r.tdm.scores[1], me.hp, me.global_position.snapped(Vector3.ONE * 0.1)])
		if shot == END_AFTER and r.tdm.phase == TdmMatch.Phase.PLAYING:
			# --wow-match-end=win / lose: the local player's team ahead / behind when time runs out
			# (the results' end video).
			var end := String(GameState.cli.get("match-end", ""))
			if end != "":
				var my_team := maxi(r.tdm.team_of(me.peer_id), 0)
				r.tdm.scores[my_team] = 5 if end == "win" else 1
				r.tdm.scores[1 - my_team] = 1 if end == "win" else 5
			r.tdm.clock = 0.2
		shot += 1
	var lines: PackedStringArray = []
	for id in r.tdm.stats:
		lines.append("%d(team %d): %d/%d" % [id, r.tdm.teams[id], r.tdm.stats[id][0], r.tdm.stats[id][1]])
	print("  MATCH kills/deaths: %s" % ", ".join(lines))
	print("  MATCH grenades thrown: %d" % (r._next_grenade - 1))
	print("  MATCH sounds played: %s" % r._fx.played)
	print("  MATCH draw calls %d, fps %d" % [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), Engine.get_frames_per_second()])
	print("MATCH DONE")
	r.leave()
	get_tree().quit()


## --wow-match-ui-cost: each HUD piece's share of the 2D draw calls, by hiding it for two frames;
## a piece that costs 6 or more is opened up and its own pieces measured the same way.
func _ui_cost(vp: Viewport) -> void:
	var base: int = await _canvas_draws(vp)
	print("  UI COST base 2D %d" % base)
	for layer in get_tree().root.find_children("*", "CanvasLayer", true, false):
		await _ui_cost_of(layer, vp, base, 0)


func _canvas_draws(vp: Viewport) -> int:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	return vp.get_render_info(Viewport.RENDER_INFO_TYPE_CANVAS, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)


func _ui_cost_of(n: Node, vp: Viewport, base: int, depth: int) -> void:
	for c in n.get_children():
		if not (c is CanvasItem) or not c.visible:
			continue
		# (Through the server: the HUD sets its pieces' visible itself every frame.)
		RenderingServer.canvas_item_set_visible(c.get_canvas_item(), false)
		var without: int = await _canvas_draws(vp)
		RenderingServer.canvas_item_set_visible(c.get_canvas_item(), c.visible)
		var d := base - without
		if d >= 2:
			var what: String = c.get_class() if c.get_script() == null else String(c.get_script().resource_path.get_file())
			print("  UI COST %s%4d  %s (%s, %d kids)" % ["  ".repeat(depth), d, c.name, what, c.get_child_count()])
		if d >= 6 and c.get_child_count() > 0 and depth < 4:
			await _ui_cost_of(c, vp, base, depth + 1)


## One finger tap as an Android phone sends it: the touch, then the mouse copy of it.
func _phone_tap(at: Vector2) -> void:
	for pressed: bool in [true, false]:
		var t := InputEventScreenTouch.new()
		t.index = 0
		t.position = at
		t.pressed = pressed
		Input.parse_input_event(t)
		var m := InputEventMouseButton.new()
		m.device = InputEvent.DEVICE_ID_EMULATION
		m.button_index = MOUSE_BUTTON_LEFT
		m.position = at
		m.global_position = at
		m.pressed = pressed
		Input.parse_input_event(m)
		await get_tree().process_frame
