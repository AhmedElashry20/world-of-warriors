extends Node
## The grenade throw's drawn way (PUBG's line and ring) and where the grenade then really lands:
##   godot --path . -- --wow-host --wow-bots=0 --wow-map=abudhabi --wow-touch --wow-throw-arc-shots=<dir>
## throw_arc_<k>.png for two looks (two frags are carried), each with the drawn end and the thrown grenade's rest.

var _dir := ""


func _ready() -> void:
	_dir = String(GameState.cli.get("throw-arc-shots", ""))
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
	var fire := tc._centre(["", TouchControls.BUTTONS.filter(func(b: Array) -> bool: return b[0] == "fire")[0][1]])
	for k in 2:
		r._look_pitch = [-0.1, 0.3][k]
		tc.grenade_ready = true
		for i in 30:
			await get_tree().process_frame
		var drawn: Vector3 = r.throw_arc_end
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_dir.path_join("throw_arc_%d.png" % k))
		var before: Array = r._grenades.keys()
		# A tap on fire throws it (pressed and let go at once: no cooking).
		tc._touch(9, fire, true)
		await get_tree().process_frame
		tc._touch(9, fire, false)
		var gid := -999999
		for i in 30:
			await get_tree().process_frame
			for g: int in r._grenades.keys():
				if not before.has(g) and g >= 0:
					gid = g
			if gid != -999999:
				break
		var rest := Vector3.INF
		while r._grenades.has(gid):
			rest = (r._grenades[gid]["sim"] as GrenadeSim).position
			await get_tree().process_frame
		print("THROWARC %d (look %.2f): drawn end %s, the grenade's last place %s, %.2f m apart" % [k, r._look_pitch, drawn, rest, Vector2(drawn.x - rest.x, drawn.z - rest.z).length() if rest != Vector3.INF else -1.0])
		for i in 60:
			await get_tree().process_frame
	get_tree().quit()
