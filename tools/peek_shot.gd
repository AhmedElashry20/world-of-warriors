extends Node
## The touch peek buttons in the game:
##   godot --path . -- --wow-host --wow-bots=0 --wow-map=abudhabi --wow-touch --wow-peek-shots=<dir>
## peek_none.png, peek_left.png, peek_right.png (first person), each with the player's lean.

var _dir := ""


func _ready() -> void:
	_dir = String(GameState.cli.get("peek-shots", ""))
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null or r.get("touch") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	for i in 90:
		await get_tree().process_frame
	var me: NetPlayer = r.local_player
	var tc: TouchControls = r.touch
	await _shot(me, "none")
	for n: String in ["lean_l", "lean_r"]:
		var at := tc._centre(["", TouchControls.BUTTONS.filter(func(b: Array) -> bool: return b[0] == n)[0][1]])
		tc._touch(6, at, true)
		tc._touch(6, at, false)
		for i in 40:
			await get_tree().process_frame
		await _shot(me, "left" if n == "lean_l" else "right")
	get_tree().quit()


func _shot(me: NetPlayer, name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_dir.path_join("peek_%s.png" % name))
	print("PEEK %s: lean %.2f, camera roll %.1f deg" % [name, me.lean, rad_to_deg(me.camera.global_rotation.z)])
