extends Node
## Moving while healing (PUBG's: a walk at most), in the game:
##   godot --path . -- --wow-host --wow-bots=0 --wow-map=abudhabi --wow-heal-walk-shots=<dir>
## The speed held forward for 2 s, then the same while a bandage is under way; heal_walk.png.

var _dir := ""


func _ready() -> void:
	_dir = String(GameState.cli.get("heal-walk-shots", ""))
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	for i in 90:
		await get_tree().process_frame
	var me: NetPlayer = r.local_player
	var heal := [false]
	var yaw := me.yaw
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = yaw
		f.move = Vector2(0, -1)
		if heal[0]:
			f.buttons |= NetInput.HEAL
			heal[0] = false
		return f
	for k in 2:
		if k == 1:
			me.hp = 50.0
			heal[0] = true
			for i in 10:
				await get_tree().physics_frame
		var p0 := me.global_position
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 2000:
			await get_tree().physics_frame
		var v := Vector2(me.global_position.x - p0.x, me.global_position.z - p0.z).length() / 2.0
		print("HEALWALK %s: %.2f m/s (healing %.1f s left)" % ["healing" if k == 1 else "plain", v, me.loadout.heal_left])
		if k == 1:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(_dir.path_join("heal_walk.png"))
	get_tree().quit()
