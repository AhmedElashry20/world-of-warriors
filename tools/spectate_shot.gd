extends Node
## The spectator's camera with the teammate watched standing back to a house wall (the owner's
## phone, Oct 31: watching a bot from inside the house behind it, the walls unseen and the windows
## in the air):
##   godot --path . --resolution 1280x720 -- --wow-host --wow-map=cairo --wow-match=op --wow-spectate-shots=<dir>
## spectate_<k>.png for the first open houses' walls, and a line each: the camera's distance from
## the teammate's eyes and whether the eyes see it clear (no wall between).

var _dir := ""


func _ready() -> void:
	_dir = String(GameState.cli.get("spectate-shots", ""))
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null or r.get("tdm") == null or r.tdm.phase != TdmMatch.Phase.PLAYING:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	r.bots_passive = true
	var me: NetPlayer = r.local_player
	var city: CityMap = r.map as CityMap
	var mate: NetPlayer = null
	for id in r.players:
		var p: NetPlayer = r.players[id]
		if p != me and r.tdm.team_of(id) == r.tdm.team_of(me.peer_id):
			mate = p
			break
	if city == null or mate == null:
		print("SPECTATE no city or no teammate")
		get_tree().quit()
		return
	me.alive = false
	# The one the spectator's camera picks.
	while r.spectate.watching == 0:
		me.alive = false
		await get_tree().process_frame
	mate = r.players[r.spectate.watching]
	for k in mini(4, city.entered.size()):
		var poly: PackedVector2Array = city.entered[k]
		var i := (city.entered_doors[k] + 1) % poly.size()
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var mid := (a + b) * 0.5
		var dir := (b - a).normalized()
		var out := Vector2(dir.y, -dir.x)
		var at := mid + out * 0.7
		# Back to the wall: the camera's offset (behind, +Z of its facing) points at the wall.
		var to := mid - at
		var yaw := atan2(to.x, to.y)
		for f in 40:
			mate.global_position = Vector3(at.x, 0.1, at.y)
			mate.velocity = Vector3.ZERO
			mate.yaw = yaw
			mate.alive = true
			# Out of the plane and off the parachute (the round starts with everyone aboard).
			for p: NetPlayer in [me, mate]:
				p.in_plane = false
				p.chute = false
				p.freefall = false
			me.alive = false
			await get_tree().process_frame
		var cam := get_viewport().get_camera_3d()
		var eye := mate.global_position + Vector3(0, mate.eye_height(), 0)
		var space := mate.get_world_3d().direct_space_state
		var q := PhysicsRayQueryParameters3D.create(eye, cam.global_position, 1)
		q.exclude = [mate.get_rid()]
		var blocked := not space.intersect_ray(q).is_empty()
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_dir.path_join("spectate_%d.png" % k))
		print("SPECTATE %d: camera %s, %.2f m from the eyes, %s" % [k, "the spectator's" if cam is SpectateCam else cam.name, eye.distance_to(cam.global_position), "a wall between (inside)" if blocked else "clear"])
	print("SPECTATE DONE")
	get_tree().quit()
