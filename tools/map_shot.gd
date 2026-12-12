extends Node
## The map, for the owner's pictures:
##   godot --path . -- --wow-host --wow-bots=0 --wow-map=riyadh --wow-touch --wow-map-shots=<dir>
## Waits for the picture from above and its shadows, puts a marker 140 m ahead, then shoots
## map_full.png (the whole map open), map_zoom.png (pinched in on the player) and map_hud.png
## (closed: the minimap and the compass with the marker).

var _dir := ""


func _ready() -> void:
	_dir = String(GameState.cli.get("map-shots", ""))
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	var mini: HudMinimap = r._hud._minimap
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 150000 and not (mini._aerial == 2 and mini._shaded and mini._task < 0):
		await get_tree().create_timer(0.5).timeout
	print("MAP aerial %d shaded %s after %.1f s" % [mini._aerial, mini._shaded, (Time.get_ticks_msec() - t0) / 1000.0])
	var me: NetPlayer = r.local_player
	var fwd := -me.camera.global_basis.z
	fwd.y = 0.0
	r.waypoint = me.global_position + fwd.normalized() * 140.0
	mini.full = true
	for i in 20:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_dir.path_join("map_full.png"))
	var at: Vector2 = mini._full_xf * HudMinimap.to_pixel(me.global_position, mini._corner, mini._px)
	mini.zoom_map(3.0, at)
	for i in 10:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_dir.path_join("map_zoom.png"))
	mini.full = false
	for i in 18:
		await get_tree().process_frame
	# Two enemies heard (the marks round the crosshair): steps to the right, a shot behind left.
	var right := me.camera.global_basis.x
	right.y = 0.0
	var now := Time.get_ticks_msec()
	r.sound_marks[900001] = [now, me.global_position + right.normalized() * 9.0 + fwd.normalized() * 3.0, 0, 1.0]
	r.sound_marks[900002] = [now, me.global_position - right.normalized() * 20.0 - fwd.normalized() * 25.0, 1, 0.9]
	for i in 2:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_dir.path_join("map_hud.png"))
	print("MAP SHOT DONE")
	get_tree().quit()
