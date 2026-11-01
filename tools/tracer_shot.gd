extends Node
## Tracers and the muzzle's light at night, for a look (the owner's night clip):
##   godot --path . --resolution 1280x720 -- --wow-host --wow-bots=0 --wow-time=night --wow-tracer-shots=<dir>
## Fires the rifle full-auto across the range for a second and takes pictures mid-burst from the
## shooter's eye (tracer_eye.png) and from the side, 12 m off (tracer_side.png); prints how many
## tracer and ball rounds were drawn.


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var dir := String(GameState.cli.get("tracer-shots", ""))
	DirAccess.make_dir_recursive_absolute(dir)
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	for i in 60:
		await get_tree().process_frame
	var me: NetPlayer = r.local_player
	var fire := [false]
	var yaw := [0.0]
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = yaw[0]
		f.pitch = 0.04
		f.buttons = NetInput.FIRE if fire[0] else 0
		return f
	var fx: RangeFx = r._fx
	print("TRACER darkness %.2f" % fx.darkness)
	for view in ["eye", "side"]:
		me.global_position = Vector3(0, 0.1, 14)
		me.loadout.weapons[me.loadout.primary].reserve = 300
		fx.played.clear()
		var side_cam: Camera3D = null
		if view == "side":
			side_cam = Camera3D.new()
			r.add_child(side_cam)
			side_cam.look_at_from_position(Vector3(12, 2.2, 6), Vector3(0, 1.2, -12))
			side_cam.make_current()
		fire[0] = true
		# (This machine draws about a frame a second, and a tracer crosses the range between two
		# frames: the game is slowed down twenty times while it fires, for the picture.)
		Engine.time_scale = 0.05
		var t0 := Time.get_ticks_msec()
		var shot_taken := false
		while Time.get_ticks_msec() - t0 < 40000 and not shot_taken:
			yaw[0] = sin(float(Time.get_ticks_msec() - t0) * 0.0004) * 0.06
			await get_tree().process_frame
			var flying := false
			for st: Variant in fx._tracer_state:
				if st != null and float(st[4]) == RangeFx.TRACER_ROUND_LENGTH and float(st[2]) > 15.0:
					flying = true
			if flying and int(fx.played.get("tracer", 0)) >= 2:
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png(dir.path_join("tracer_%s.png" % view))
				shot_taken = true
		Engine.time_scale = 1.0
		fire[0] = false
		print("TRACER %s: tracer=%d ball=%d muzzle_light=%d picture %s" % [view, fx.played.get("tracer", 0), fx.played.get("ball", 0), fx.played.get("muzzle_light", 0), shot_taken])
		if side_cam:
			side_cam.queue_free()
		for i in 30:
			await get_tree().process_frame
	get_tree().quit()
