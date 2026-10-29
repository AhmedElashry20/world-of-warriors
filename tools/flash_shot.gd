extends Node
## A stun grenade thrown a few metres ahead, for a look:
##   godot --path . -- --wow-host --wow-bots=0 --wow-flash-shots=<dir>
## flash_0.png as it goes off (the white at its strongest), flash_1.png 2.5 s on (fading), and the
## strength and length printed.

var _dir := ""


func _ready() -> void:
	_dir = String(GameState.cli.get("flash-shots", ""))
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	for i in 60:
		await get_tree().process_frame
	var me: NetPlayer = r.local_player
	var f := NetInput.new()
	f.yaw = me.yaw
	f.pitch = -0.15
	r._server_throw(me, f, 0.0, r.GRENADE_FLASH)
	var t := 0.0
	while r.flash_strength <= 0.0 and t < 6.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	for i in 2:
		await get_tree().process_frame
	await _shot("flash_0.png")
	print("FLASH strength %.2f for %.1f s (%.1f s after the throw)" % [r.flash_strength, r.flash_for, t])
	await get_tree().create_timer(2.5).timeout
	await _shot("flash_1.png")
	print("FLASH DONE")
	get_tree().quit()


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_dir.path_join(name))
