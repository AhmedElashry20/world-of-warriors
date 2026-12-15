extends Node
## A bot as the player sees it, for a look: on the range with one bot, the bot put 4 m in front of
## the player (the view kept on it), left at 40 health with two bandages and blinded (so it does
## not fight), shot after 8 s of real time (a fighting bot waits 3 s out of sight before it heals):
##   godot --path . --resolution 1280x720 -- --wow-host --wow-bots=1 --wow-bot-shots=<dir>
## With --wow-bot-smoke: the bot is not blinded, and stands 24 m off at 40 health with a smoke
## (the player kept alive): shot once its smoke cloud is up between them, and again 3 s later.
## With --wow-bot-flash: the player hides behind a wall 12 m from the bot, which has no frag and a
## stun grenade: shot from above and to the side as it goes off, and 2 s after (the bot coming on).
## With --wow-bot-corner: the bot 12 m off behind the edge of a 3 m wall, fighting the player (kept
## on their feet): shot hidden and leaning out (bot_corner_hidden.png, bot_corner_lean.png).
## With --wow-bot-limp=<health>: the bot, blinded, walks across 8 m off at that health; four frames
## a quarter second apart, side by side (bot_limp.png).


func _ready() -> void:
	# One graphics tier for every run (left to itself the game lowers it when frames are slow and
	# saves that: the next run starts lower).
	Settings.auto_graphics = false
	Settings.graphics = Quality.MEDIUM
	_run.call_deferred()


func _run() -> void:
	var dir := String(GameState.cli.get("bot-shots", ""))
	DirAccess.make_dir_recursive_absolute(dir)
	var r: Node = null
	while r == null or r.get("local_player") == null or r._bots.is_empty():
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	for i in 60:
		await get_tree().process_frame
	var me: NetPlayer = r.local_player
	var spot := Vector3(-50, RangeMap.height_at(-50, 45) + 0.1, 45)
	me.global_position = spot
	var brain: Variant = r._bots.values()[0]
	# The view follows the bot (it may go to cover before it heals).
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		var to: Vector3 = brain.body.global_position + Vector3(0, 0.8, 0) - me.eye_position()
		f.yaw = atan2(-to.x, -to.z)
		f.pitch = atan2(to.y, Vector2(to.x, to.z).length())
		return f
	if GameState.cli.has("bot-corner"):
		await _corner_shots(r, me, brain, dir)
		return
	if GameState.cli.has("bot-limp"):
		await _limp_shots(r, me, brain, spot, dir)
		return
	if GameState.cli.has("bot-flash"):
		await _flash_shots(r, me, brain, dir)
		return
	if GameState.cli.has("bot-smoke"):
		await _smoke_shots(r, me, brain, spot, dir)
		return
	if GameState.cli.has("bot-far"):
		await _far_shots(r, me, brain, spot, dir)
		return
	brain.body.global_position = spot + Vector3(0.6, 0.0, -4.0)
	brain.body.hp = 40.0
	brain.body.loadout.bandages = 2
	brain.blind(10.0)
	await get_tree().create_timer(8.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir.path_join("bot_heal.png"))
	print("BOT shot: state %d, hp %.0f, healing %.1f s left, %d bandages, crouched %s" % [brain.state, brain.body.hp, brain.body.loadout.heal_left, brain.body.loadout.bandages, brain.body.crouching])
	var lo: Loadout = brain.body.loadout
	print("BOT why: choice '%s', hp_now %.0f, busy %s (equip %.2f cook %.2f throw %.2f), out of sight %.1f, visible %s, cook %.2f" % [lo.heal_choice(), lo.hp_now, lo.is_busy(), lo.equip_left, lo.cook, lo.throw_left, brain._out_of_sight, brain._visible, brain._throw_cook])
	get_tree().quit()


## With --wow-bot-far: the bot, blinded, 45 m off (posed on its turns: SoldierModel._pose_by_turns),
## seen through a narrow view: four frames 0.25 s apart (bot_far_0..3.png).
func _far_shots(r: Node, me: NetPlayer, brain: Variant, spot: Vector3, dir: String) -> void:
	brain.body.global_position = spot + Vector3(3.0, 0.0, -45.0)
	brain.blind(30.0)
	await get_tree().create_timer(3.0).timeout
	for i in 4:
		var cam := get_viewport().get_camera_3d()
		if cam:
			cam.fov = 8.0
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(dir.path_join("bot_far_%d.png" % i))
		await get_tree().create_timer(0.25).timeout
	print("BOT far: %.1f m" % me.global_position.distance_to(brain.body.global_position))
	get_tree().quit()


func _smoke_shots(r: Node, me: NetPlayer, brain: Variant, spot: Vector3, dir: String) -> void:
	var at := Vector3(-50, RangeMap.height_at(-50, 21) + 0.1, 21)
	brain.body.global_position = at
	brain.body.loadout.smokes = 1
	brain.body.loadout.bandages = 2
	brain._smoke_wait = 0.0
	var keep := func() -> void:
		me.hp = me.MAX_HP
		if brain.body.loadout.heal_left <= 0.0 and r.smokes.is_empty():
			brain.body.hp = 40.0
	get_tree().physics_frame.connect(keep)
	var t := 0.0
	while r.smokes.is_empty() and t < 15.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	await get_tree().create_timer(1.5).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir.path_join("bot_smoke_1.png"))
	await get_tree().create_timer(3.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir.path_join("bot_smoke_2.png"))
	print("BOT smoke: cloud %s, %.1f s after the start; the bot healing %.1f s left, hp %.0f" % ["up" if not r.smokes.is_empty() else "none", t, brain.body.loadout.heal_left, brain.body.hp])
	get_tree().quit()


func _flash_shots(r: Node, me: NetPlayer, brain: Variant, dir: String) -> void:
	# (Past the bots' grace for a player just spawned.)
	await get_tree().create_timer(4.0).timeout
	var ground := func(x: float, z: float) -> Vector3: return Vector3(x, RangeMap.height_at(x, z) + 0.05, z)
	me.global_position = ground.call(-50.0, 45.0)
	brain.body.global_position = ground.call(-50.0, 33.0)
	brain.body.loadout.grenades = 0
	brain.body.loadout.flashes = 1
	brain._grenade_wait = 0.0
	var keep := func() -> void: me.hp = me.MAX_HP
	get_tree().physics_frame.connect(keep)
	brain.hear_report(me.global_position)
	var t := 0.0
	while brain.state != 2 and t < 6.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(8.0, 3.0, 0.4)
	shape.shape = box
	wall.add_child(shape)
	var look := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = box.size
	look.mesh = bm
	wall.add_child(look)
	r.add_child(wall)
	wall.global_position = me.global_position + Vector3(0, 1.5, -2.5)
	# A camera over the scene, to the side: the bot, the wall and the player in one view.
	var cam := Camera3D.new()
	r.add_child(cam)
	cam.global_position = Vector3(-36.0, 11.0, 39.0)
	cam.look_at(Vector3(-50.0, 0.5, 39.0))
	cam.current = true
	var thrown := false
	t = 0.0
	while t < 10.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		var live := false
		for gid in r._grenades:
			if r._grenades[gid]["owner"] < 0 and r._grenades[gid]["flash"]:
				live = true
		if live:
			thrown = true
		elif thrown:
			break
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir.path_join("bot_flash_1.png"))
	await get_tree().create_timer(2.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir.path_join("bot_flash_2.png"))
	print("BOT flash: thrown %s; the bot %.1f m off now, blinded %.1f s" % [thrown, brain.body.global_position.distance_to(me.global_position), brain._blind_left])
	get_tree().quit()


func _limp_shots(r: Node, me: NetPlayer, brain: Variant, spot: Vector3, dir: String) -> void:
	var health := float(GameState.cli["bot-limp"])
	brain.blind(30.0)
	r._bots.erase(brain.body.peer_id)
	var body: NetPlayer = brain.body
	var start := spot + Vector3(-6.0, 0.0, -8.0)
	body.global_position = Vector3(start.x, RangeMap.height_at(start.x, start.z) + 0.1, start.z)
	var walk := func() -> void:
		body.hp = health
		var f := NetInput.new()
		f.move = Vector2(0, -1)
		f.yaw = -PI * 0.5
		f.buttons = NetInput.WALK
		body.simulate(f, get_physics_process_delta_time())
	get_tree().physics_frame.connect(walk)
	await get_tree().create_timer(1.0).timeout
	var frames: Array[Image] = []
	for k in 4:
		await RenderingServer.frame_post_draw
		frames.append(get_viewport().get_texture().get_image())
		await get_tree().create_timer(0.25).timeout
	var w := 320
	var h := 420
	var sheet := Image.create(w * 4, h, false, frames[0].get_format())
	for k in 4:
		sheet.blit_rect(frames[k], Rect2i(frames[k].get_width() / 2 - w / 2, frames[k].get_height() / 2 - h / 2 + 40, w, h), Vector2i(w * k, 0))
	sheet.save_png(dir.path_join("bot_limp.png"))
	print("BOT limp: health %.0f, injured %s, %.2f m/s" % [body.hp, body.injured(), Vector2(body.velocity.x, body.velocity.z).length()])
	get_tree().quit()


func _corner_shots(r: Node, me: NetPlayer, brain: Variant, dir: String) -> void:
	await get_tree().create_timer(3.0).timeout
	var ground := func(x: float, z: float) -> Vector3: return Vector3(x, RangeMap.height_at(x, z) + 0.05, z)
	me.global_position = ground.call(-50.0, 45.0)
	var post: Vector3 = ground.call(-50.0, 33.0)
	brain.body.global_position = post
	# The wall on the bot's left as it faces the player (+Z): its right is -X.
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.4, 3.0, 0.4)
	shape.shape = box
	wall.add_child(shape)
	var look := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = box.size
	look.mesh = bm
	wall.add_child(look)
	r.add_child(wall)
	wall.global_position = post + Vector3(0.6, 1.5, 1.5)
	var keep := func() -> void:
		me.hp = me.MAX_HP
		brain.body.global_position = Vector3(post.x, brain.body.global_position.y, post.z)
		brain.state = 2
		brain.target = me
		brain.last_known = me.global_position
		brain._cover = post
		brain._cover_lean = brain._cover_kind(post) if brain._clear.is_valid() else 1
		brain._cover_check = 100.0
	get_tree().physics_frame.connect(keep)
	var saw := {"hidden": false, "lean": false}
	var t := 0.0
	while t < 12.0 and not (saw["hidden"] and saw["lean"]):
		await RenderingServer.frame_post_draw
		t += get_process_delta_time()
		var lean: float = brain.body.lean
		if not saw["hidden"] and absf(lean) < 0.05 and brain._hiding and t > 1.0:
			get_viewport().get_texture().get_image().save_png(dir.path_join("bot_corner_hidden.png"))
			saw["hidden"] = true
		elif not saw["lean"] and absf(lean) > 0.95:
			get_viewport().get_texture().get_image().save_png(dir.path_join("bot_corner_lean.png"))
			saw["lean"] = true
	print("BOT corner: kind %d, hidden shot %s, leaning shot %s" % [brain._cover_lean, saw["hidden"], saw["lean"]])
	get_tree().quit()
