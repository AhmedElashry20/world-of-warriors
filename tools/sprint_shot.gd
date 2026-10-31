extends Node
## The weapon while sprinting and while tactical sprinting, from the player's eye, on the range:
##   godot --path . --resolution 1280x720 -- --wow-host --wow-bots=0 --wow-sprint-shots=<dir>


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var dir := String(GameState.cli.get("sprint-shots", ""))
	DirAccess.make_dir_recursive_absolute(dir)
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	for i in 60:
		await get_tree().process_frame
	var me: NetPlayer = r.local_player
	me.global_position = Vector3(-50, RangeMap.height_at(-50, 60) + 0.1, 60)
	var tac := [false]
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.move = Vector2(0, -1)
		f.buttons = NetInput.SPRINT | (NetInput.TAC_SPRINT if tac[0] else 0)
		return f
	await get_tree().create_timer(1.2).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir.path_join("sprint.png"))
	tac[0] = true
	await get_tree().create_timer(0.8).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir.path_join("tactical.png"))
	print("SPRINT shots: tactical %.1f s left, %.2f m/s" % [me.tac_left, Vector2(me.velocity.x, me.velocity.z).length()])
	get_tree().quit()
