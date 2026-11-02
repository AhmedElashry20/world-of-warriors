extends Node
## Fixed camera views of the range for before/after comparisons, plus a Medium frame-rate check.
##   host:   godot --path . -- --wow-host --wow-showcase=<dir>
##   client: godot --path . -- --wow-join --wow-showcase=1   (stands in view, then walks)
## Saves overview, cover, player_still, player_close, player_hit, player_walk, weapon_hip, weapon_ads, lean_fp, lean_tp, cases_ground, pistol_draw,
## pistol_hip, pistol_ads, dmr_hip, dmr_scope, shotgun_hip/pump/ads/reload, grenade_flight, grenade_blast, grenade_smoke(_late) (with
## --wow-blast-frames also the six frames after the blast), grenade_warning(_behind), pickup_ground, pickup_taken, window_dive, window_landed, dust_land, dust_cloud, door_open, door_shut, wall_hip and
## wall_ads (half a metre from a wall) PNGs into <dir>.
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
		# Stand still for 30 s (posed shots), then walk across the host's view.
		var t0 := Time.get_ticks_msec()
		r.input_source = func() -> NetInput:
			var f := NetInput.new()
			var t := (Time.get_ticks_msec() - t0) / 1000.0
			# Three-quarter view towards the host, so the close-up shows the face and the rifle.
			f.yaw = 2.3
			if t > 30.0:
				f.move = Vector2(0, -1) if int(t * 0.5) % 2 == 0 else Vector2(0, 1)
			return f
		r.status_changed.connect(func(key: String) -> void:
			if key == "range.disconnected":
				get_tree().quit())
		return
	var waited := 0.0
	# A second window can take many seconds to start while its shaders compile.
	while r.players.size() < 2 and waited < 40.0:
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
	var bot := {"buttons": 0, "yaw": 0.0, "pitch": -0.06, "move": Vector2.ZERO}
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.move = bot["move"]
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
	# The other window's player (a positive id; the bots' are negative), alive.
	for id in r.players:
		if r.players[id] != r.local_player and int(id) > 0 and r.players[id].alive:
			other = r.players[id]
	if other:
		_aim(r, bot, other.global_position + Vector3(0, 1.1, 0))
		bot["buttons"] = NetInput.AIM
		await _wait(1.0)
		await _shot("player_still")
		bot["buttons"] = 0
	if other:
		# Close-up: walk up to the other soldier and look at them with the rifle lowered.
		_aim(r, bot, other.global_position + Vector3(0, 1.0, 0))
		bot["move"] = Vector2(0, -1)
		while r.local_player.global_position.distance_to(other.global_position) > 3.2:
			_aim(r, bot, other.global_position + Vector3(0, 1.0, 0))
			await get_tree().physics_frame
		bot["move"] = Vector2.ZERO
		await _wait(0.6)
		r.local_player.viewmodel.get_child(0).visible = false
		await _wait(0.1)
		await _shot("player_close")
		# One round into the chest from here: the blood mist out of the far side (RangeFx, FLESH).
		# (Only if the range's bots have not shot him down meanwhile.)
		r.local_player.viewmodel.get_child(0).visible = true
		if other.alive:
			_aim(r, bot, other.global_position + Vector3(0, 1.25, 0))
			await _wait(0.4)
			bot["buttons"] = NetInput.FIRE
			await _wait(0.05)
			bot["buttons"] = 0
			await _wait(0.06)
			await _shot("player_hit")
			await _wait(0.6)
		_aim(r, bot, other.global_position + Vector3(0.4, 1.0, 0))
		bot["yaw"] += 0.6
		await _wait(0.2)
		r.local_player.viewmodel.get_child(0).visible = true
	_aim(r, bot, r.TARGETS[0] + Vector3(0, 1.0, 0))
	await _wait(1.2)
	bot["buttons"] = NetInput.FIRE
	await _wait(0.17)
	await _shot("weapon_hip")
	bot["buttons"] = NetInput.AIM
	await _wait(1.0)
	await _shot("weapon_ads")
	# Leaning out to the right, aimed: from the eye, then from behind (third person).
	bot["buttons"] = NetInput.AIM | NetInput.LEAN_RIGHT
	await _wait(0.8)
	await _shot("lean_fp")
	bot["buttons"] = NetInput.LEAN_RIGHT
	r.local_player.set_third_person(true)
	await _wait(1.0)
	await _shot("lean_tp")
	r.local_player.set_third_person(false)
	bot["buttons"] = 0
	await _wait(0.6)
	# Spent cases on the ground after a burst, looking down to the right.
	var yaw_cases: float = bot["yaw"]
	var pitch_cases: float = bot["pitch"]
	bot["buttons"] = NetInput.FIRE
	await _wait(0.5)
	bot["buttons"] = 0
	await _wait(1.2)
	bot["yaw"] = yaw_cases - 0.9
	bot["pitch"] = -1.05
	await _wait(0.6)
	await _shot("cases_ground")
	print("SHOWCASE cases heard landing: %d" % int(r._fx.played.get("case_tinkle", 0)))
	bot["yaw"] = yaw_cases
	bot["pitch"] = pitch_cases
	await _wait(0.6)
	# The pistol: early in the draw, then fired from the hip, then aimed.
	bot["buttons"] = NetInput.SECONDARY
	await _wait(0.1)
	await _shot("pistol_draw")
	await _wait(0.6)
	bot["buttons"] = NetInput.SECONDARY | NetInput.FIRE
	await _wait(0.04)
	await _shot("pistol_hip")
	bot["buttons"] = NetInput.SECONDARY | NetInput.AIM
	await _wait(0.8)
	await _shot("pistol_ads")
	bot["buttons"] = 0
	await _wait(0.8)
	# The marksman rifle: at the hip, then through the scope at the far end of the street.
	var me0: NetPlayer = r.local_player
	me0.loadout.choose_primary(2)
	me0.loadout.refill()
	await _wait(1.0)
	await _shot("dmr_hip")
	var pitch0: float = bot["pitch"]
	bot["pitch"] = 0.012
	bot["buttons"] = NetInput.AIM
	await _wait(1.0)
	await _shot("dmr_scope")
	bot["buttons"] = 0
	bot["pitch"] = pitch0
	# The shotgun: at the hip, mid-pump after a shot, aimed, and loading a shell.
	me0.loadout.choose_primary(3)
	me0.loadout.refill()
	await _wait(1.0)
	await _shot("shotgun_hip")
	bot["buttons"] = NetInput.FIRE
	await _wait(0.05)
	bot["buttons"] = 0
	await _wait(0.22)
	await _shot("shotgun_pump")
	await _wait(0.6)
	bot["buttons"] = NetInput.AIM
	await _wait(0.6)
	await _shot("shotgun_ads")
	bot["buttons"] = NetInput.RELOAD
	await _wait(0.05)
	bot["buttons"] = 0
	await _wait(0.25)
	await _shot("shotgun_reload")
	await _wait(1.0)
	me0.loadout.choose_primary(0)
	me0.loadout.refill()
	await _wait(0.8)
	# A grenade lobbed ahead: in flight, the blast, and the smoke after. With --wow-crosswind=N
	# the wind is pinned to N m/s blowing right to left across the view (to judge the drift).
	if GameState.cli.has("crosswind"):
		var air: AirFx = r.get_children().filter(func(c: Node) -> bool: return c is AirFx)[0]
		var left := -Basis(Vector3.UP, bot["yaw"]).x * float(GameState.cli["crosswind"])
		air._wind.set_fixed(Vector2(left.x, left.z))
		await _wait(0.2)
	bot["pitch"] = -0.3
	bot["buttons"] = NetInput.GRENADE
	await _wait(2.4)
	bot["buttons"] = 0
	await _wait(0.2)
	await _shot("grenade_flight")
	while not r._grenades.is_empty():
		await get_tree().process_frame
	if GameState.cli.has("blast-frames"):
		for i in 6:
			await _shot("grenade_blast_f%d" % i)
	await _wait(0.06)
	await _shot("grenade_blast")
	await _wait(0.5)
	await _shot("grenade_smoke")
	await _wait(1.5)
	await _shot("grenade_smoke_late")
	var cam_right: Vector3 = r.local_player.camera.global_basis.x
	print("SHOWCASE wind %.1f m/s, across the view %.1f m/s (+ to the right)" % [r._fx.wind.length(), r._fx.wind.dot(cam_right)])
	bot["pitch"] = -0.06
	# A grenade dropped at our feet: the warning on it, then pointing at it from behind us. The
	# player stays standing for the pictures (and gets up again after the blast).
	var me: NetPlayer = r.local_player
	var keep := func() -> void: me.hp = me.MAX_HP
	get_tree().physics_frame.connect(keep)
	bot["pitch"] = -1.2
	bot["buttons"] = NetInput.GRENADE
	await _wait(0.1)
	bot["buttons"] = 0
	await _wait(0.9)
	bot["pitch"] = -0.35
	await _wait(0.3)
	await _shot("grenade_warning")
	bot["yaw"] += PI
	bot["pitch"] = -0.06
	await _wait(0.3)
	await _shot("grenade_warning_behind")
	while not r._grenades.is_empty():
		await get_tree().process_frame
	get_tree().physics_frame.disconnect(keep)
	if not me.alive:
		me.respawn(me.global_position)
	bot["yaw"] -= PI
	await _wait(1.0)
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
	while t < 6.0:
		await get_tree().process_frame
		var dt := get_process_delta_time()
		t += dt
		frames += 1
		worst = maxf(worst, dt)
		slow += 1 if dt > 1.0 / 55.0 else 0
		if dt > 0.03:
			print("    slow frame %.0f ms at %.2f s" % [dt * 1000.0, t])
	print("  showcase medium  %6.1f fps avg   worst frame %5.1f ms   frames over 18 ms: %d of %d   draw calls %d   primitives %.0fk   objects %d" % [frames / t,
		worst * 1000.0, slow, frames, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)])
	print("  video memory %.0f MB (textures %.0f MB, buffers %.0f MB)" % [Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1e6,
		Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1e6, Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1e6])
	await _pickup_views(r, bot)
	await _window_views(r, bot)
	await _dust_views(r, bot)
	await _door_views(r, bot)
	await _wall_views(r, bot)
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


## Half a metre from the nearest wall ahead, at the hip and aiming: the rifle must pull back
## instead of poking through it or into the view.
func _wall_views(r: Node, bot: Dictionary) -> void:
	var me: Node3D = r.local_player
	var space := me.get_world_3d().direct_space_state
	var eye: Vector3 = me.eye_position()
	for i in 16:
		var yaw := TAU * i / 16.0
		var dir := Vector3(-sin(yaw), 0.0, -cos(yaw))
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, eye + dir * 40.0, 1))
		if hit.is_empty() or absf(hit["normal"].y) > 0.3:
			continue
		# A wall, not a post: rays half a metre to each side hit it at the same distance.
		var side := dir.cross(Vector3.UP) * 0.5
		var wide := true
		for s in [side, -side]:
			var h2 := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye + s, eye + s + dir * 40.0, 1))
			wide = wide and not h2.is_empty() and absf(eye.distance_to(h2["position"]) - eye.distance_to(hit["position"])) < 0.4
		if not wide:
			continue
		me.global_position = Vector3(hit["position"].x, me.global_position.y, hit["position"].z) - dir * 0.5
		bot["yaw"] = yaw
		bot["pitch"] = 0.0
		bot["buttons"] = 0
		# Bots in the range shoot at us; stay standing for the two pictures.
		var keep_alive := func() -> void: me.hp = me.MAX_HP
		get_tree().physics_frame.connect(keep_alive)
		await _wait(1.0)
		await _shot("wall_hip")
		bot["buttons"] = NetInput.AIM
		await _wait(1.0)
		await _shot("wall_ads")
		bot["buttons"] = 0
		get_tree().physics_frame.disconnect(keep_alive)
		return
	print("  showcase: no wall found for the wall views")


## A marksman rifle on the ground in front of the player: lying there with the prompt, then
## picked up (F).
func _pickup_views(r: Node, bot: Dictionary) -> void:
	var me: NetPlayer = r.local_player
	var at := me.global_position + Basis(Vector3.UP, float(bot["yaw"])) * Vector3(-0.5, 0.0, -1.7)
	r._drop_pickup(2, 6, 20, at)
	bot["pitch"] = -0.55
	await _wait(1.2)
	await _shot("pickup_ground")
	bot["buttons"] = NetInput.USE
	await _wait(0.1)
	bot["buttons"] = 0
	await _wait(1.0)
	bot["pitch"] = -0.3
	await _wait(0.4)
	await _shot("pickup_taken")
	bot["pitch"] = -0.06


## In the town: a run at a front window of the nearest open house and a jump: in the middle of
## the dive, and landed inside.
func _window_views(r: Node, bot: Dictionary) -> void:
	var map := r.map as TownMap
	if map == null:
		return
	var best := {}
	var best_win: Array = []
	for hs: Dictionary in map.open_houses:
		for wn: Array in hs["windows"]:
			if wn[0] == 0 and wn[2] == 0 and (best.is_empty() or (hs["at"] as Transform3D).origin.length() < (best["at"] as Transform3D).origin.length()):
				best = hs
				best_win = wn
	if best.is_empty():
		return
	var at: Transform3D = best["at"]
	var d: float = best["d"]
	var me: NetPlayer = r.local_player
	me.global_position = at * Vector3(float(best_win[1]), 0.05, d * 0.5 + 1.6)
	var dir := -(at.basis * Vector3.BACK)
	bot["yaw"] = atan2(-dir.x, -dir.z)
	bot["pitch"] = 0.0
	await _wait(0.6)
	bot["move"] = Vector2(0, -1)
	await _wait(0.25)
	bot["buttons"] = NetInput.JUMP
	await get_tree().physics_frame
	await get_tree().physics_frame
	bot["buttons"] = 0
	bot["move"] = Vector2.ZERO
	await _wait(FpsMovement.WINDOW_TIME * 0.45)
	await _shot("window_dive")
	await _wait(1.0)
	await _shot("window_landed")
	print("  showcase window dive: %s" % ("inside" if (at.affine_inverse() * me.global_position).z < d * 0.5 - NajdiHouse.WALL_T else "still outside"))


## In the town: in front of the nearest open house's door, open, then shut with F.
func _door_views(r: Node, bot: Dictionary) -> void:
	var town := r.map as TownMap
	if town == null or town.doors_list.is_empty():
		return
	var best := 0
	for i in town.doors_list.size():
		if town.door_middle(i).length() < town.door_middle(best).length():
			best = i
	var at: Transform3D = town.open_houses[best]["at"]
	var mid := town.door_middle(best)
	var front := at.basis * Vector3.BACK
	var me: NetPlayer = r.local_player
	me.global_position = mid + front * 1.6 + at.basis * Vector3(0.6, 0, 0) + Vector3(0, 0.05, 0)
	var dir := (mid - me.global_position).normalized()
	bot["yaw"] = atan2(-dir.x, -dir.z)
	bot["pitch"] = -0.05
	await _wait(0.8)
	await _shot("door_open")
	bot["buttons"] = NetInput.USE
	await _wait(0.1)
	bot["buttons"] = 0
	await _wait(0.6)
	await _shot("door_shut")


## Sand kicked up: a sprinting jump onto open sand, seen looking down just after landing.
func _dust_views(r: Node, bot: Dictionary) -> void:
	var me: NetPlayer = r.local_player
	# Open sand, clear 12 m to the west (the run, yaw PI/2 looks along -X) and 6 m every other way.
	var space: PhysicsDirectSpaceState3D = r.get_world_3d().direct_space_state
	var spot := Vector3.INF
	for x in range(-40, 41, 4):
		for z in range(-40, 41, 4):
			var top := Vector3(x, 30, z)
			var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(top, top + Vector3.DOWN * 40, 1))
			if down.is_empty() or (down["position"] as Vector3).y > 0.6 or down["collider"].get_meta("surface", 1) != 1:
				continue
			var foot: Vector3 = down["position"]
			var open := true
			for d: Vector3 in [Vector3(-12, 0, 0), Vector3(6, 0, 0), Vector3(0, 0, 6), Vector3(0, 0, -6)]:
				open = open and space.intersect_ray(PhysicsRayQueryParameters3D.create(foot + Vector3.UP, foot + Vector3.UP + d, 1)).is_empty()
			if open:
				spot = foot
				break
		if spot != Vector3.INF:
			break
	me.global_position = spot + Vector3(0, 0.1, 0)
	bot["yaw"] = PI * 0.5
	bot["pitch"] = -0.2
	await _wait(0.6)
	bot["move"] = Vector2(0, -1)
	bot["buttons"] = NetInput.SPRINT
	await _wait(1.0)
	bot["buttons"] = NetInput.SPRINT | NetInput.JUMP
	await _wait(0.1)
	bot["buttons"] = NetInput.SPRINT
	while me.grounded:
		await get_tree().physics_frame
	while not me.grounded:
		await get_tree().physics_frame
	bot["move"] = Vector2.ZERO
	bot["buttons"] = 0
	bot["pitch"] = -0.95
	await _wait(0.3)
	await _shot("dust_land")
	print("SHOWCASE dust clouds: %d" % int(r._fx.played.get("dust", 0)))
	# The clouds themselves, as someone else's would look 3.5 m away: a landing from a sprint
	# (left) and a running stride (right), played directly.
	bot["pitch"] = -0.35
	await _wait(0.5)
	var eye := me.eye_position()
	var fwd := Hitscan.direction(bot["yaw"], 0.0)
	var side := fwd.cross(Vector3.UP)
	var ground := me.global_position.y
	var land_at := Vector3(eye.x, ground, eye.z) + fwd * 3.5 - side * 0.8
	var run_at := Vector3(eye.x, ground, eye.z) + fwd * 3.5 + side * 1.0
	r._fx.dust(land_at, 1.4, side * 5.0, r.dust_light(land_at))
	r._fx.dust(run_at, 0.75, side * 2.5, r.dust_light(run_at))
	await _wait(0.45)
	await _shot("dust_cloud")
	bot["pitch"] = 0.0
