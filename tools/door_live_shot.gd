extends Node
## A town door pushed open by hand, in a live game (NetPlayer.door_push), first person and then from
## behind (third person), shut again:
##   godot --path . --resolution 1280x720 -- --wow-host --wow-bots=0 --wow-map=town --wow-door-shots=<dir>
## door_fp_<i>.png and door_tp_<i>.png at 0.1, 0.2 and 0.35 s into the push.

var _dir := ""


func _ready() -> void:
	_dir = String(GameState.cli.get("door-shots", ""))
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
	var town = r.map
	if town == null or not town.has_method("door_middle") or town.open_houses.is_empty():
		print("DOOR no town doors on this map")
		get_tree().quit()
		return
	var me: NetPlayer = r.local_player
	var hs: Dictionary = town.open_houses[0]
	var at: Transform3D = hs["at"]
	var mid: Vector3 = town.door_middle(0)
	var out := (at.basis.z).normalized()
	var stand := mid + out * 1.1
	var face := atan2(out.x, out.z)
	var st := {"buttons": 0}
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = face
		f.pitch = -0.1
		f.buttons = st["buttons"]
		return f
	for view in ["fp", "tp"]:
		me.set_third_person(view == "tp")
		me.global_position = stand + Vector3(0, 0.1, 0)
		for i in 40:
			await get_tree().process_frame
		st["buttons"] = NetInput.USE
		var t0 := Time.get_ticks_msec()
		# (The server's answer comes a moment later; this machine draws slowly, so the pictures are
		# taken frame by frame from the moment the hand goes out, not by the clock.)
		while me.door_push_at < t0 and Time.get_ticks_msec() - t0 < 5000:
			await get_tree().process_frame
			if Time.get_ticks_msec() - t0 > 60:
				st["buttons"] = 0
		st["buttons"] = 0
		# (A frame here takes over a second and the push half of one: each picture holds the push at
		# its moment, 0.1, 0.2 and 0.35 s in, as the game would draw it then.)
		for k in 3:
			var at_s: float = [0.1, 0.2, 0.35][k]
			me.door_push_at = Time.get_ticks_msec() - int(at_s * 1000.0)
			await get_tree().process_frame
			me.door_push_at = Time.get_ticks_msec() - int(at_s * 1000.0)
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(_dir.path_join("door_%s_%d.png" % [view, k]))
		print("DOOR %s: open %s, push %d ms ago, me at %.2f m from the doorway" % [view, town.doors_list[0]["open"], Time.get_ticks_msec() - me.door_push_at, Vector2(me.global_position.x - mid.x, me.global_position.z - mid.z).length()])
		for i in 60:
			await get_tree().process_frame
	get_tree().quit()
