extends Node
## The run lock on the touch stick (PUBG's), in the game:
##   godot --path . -- --wow-host --wow-bots=0 --wow-map=abudhabi --wow-touch --wow-run-lock-shots=<dir>
## run_lock_reaching.png (the thumb over the lock), run_lock_on.png (let go, running on), and the
## distance run and speed in the 3 s after letting go printed.

var _dir := ""


func _ready() -> void:
	_dir = String(GameState.cli.get("run-lock-shots", ""))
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
	var home := Vector2(tc.size.x * TouchControls.STICK_HOME.x, tc.size.y * TouchControls.STICK_HOME.y)
	var rad := TouchControls.STICK_RADIUS * tc._scale()
	tc._touch(5, home, true)
	for i in 31:
		tc._drag(5, home + Vector2(0, -rad * 0.1 * i), Vector2(0, -rad * 0.1))
		await get_tree().process_frame
	await _shot("reaching")
	tc._touch(5, home + Vector2(0, -rad * 3.0), false)
	var p0 := me.global_position
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 3000:
		await get_tree().process_frame
	await _shot("on")
	var ran := Vector2(me.global_position.x - p0.x, me.global_position.z - p0.z).length()
	print("RUNLOCK locked %s; 3 s after letting go: %.1f m run (%.1f m/s), sprinting %s" % [tc.run_locked, ran, ran / 3.0, me.sprinting])
	get_tree().quit()


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_dir.path_join("run_lock_%s.png" % name))
