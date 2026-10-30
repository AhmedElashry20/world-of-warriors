extends Node
## A bot as the player sees it, for a look: on the range with one bot, the bot put 4 m in front of
## the player (the view kept on it), left at 40 health with two bandages and blinded (so it does
## not fight), shot after 8 s of real time (a fighting bot waits 3 s out of sight before it heals):
##   godot --path . --resolution 1280x720 -- --wow-host --wow-bots=1 --wow-bot-shots=<dir>
## With --wow-bot-smoke: the bot is not blinded, and stands 24 m off at 40 health with a smoke
## (the player kept alive): shot once its smoke cloud is up between them, and again 3 s later.


func _ready() -> void:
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
	if GameState.cli.has("bot-smoke"):
		await _smoke_shots(r, me, brain, spot, dir)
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
