extends Node
## Being shot, for a look at the hurt arcs:
##   godot --path . -- --wow-host --wow-bots=3 --wow-hurt-shots=<dir>
## The player stands still in the open; once hits come from two places (or after 40 s) a picture
## (hurt.png) and the marks' angles on the screen are printed.

var _dir := ""


func _ready() -> void:
	_dir = String(GameState.cli.get("hurt-shots", ""))
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	var me: NetPlayer = r.local_player
	me.global_position = Vector3(0, 0.1, 12)
	r.input_source = func() -> NetInput: return NetInput.new()
	var t := 0.0
	var best := 0
	while t < 40.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		me.hp = maxf(me.hp, 60.0)
		var live: Array = r.hurt_marks.filter(func(m: Array) -> bool: return Time.get_ticks_msec() - int(m[1]) < 600)
		if live.size() > best:
			best = live.size()
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(_dir.path_join("hurt.png"))
			var angles := live.map(func(m: Array) -> String: return "%.0f°" % rad_to_deg(RangeHud.hurt_angle(me.camera.global_transform, m[0])))
			print("HURT marks %d at %s (%.1f s)" % [live.size(), ", ".join(angles), t])
			if best >= 2:
				break
	print("HURT DONE")
	get_tree().quit()
