extends Node
## The same views every time, for the owner's before/after pictures of the look:
##   godot --path . --resolution 1280x720 -- --wow-host --wow-bots=0 --wow-map=riyadh --wow-look-shots=<dir>[,name]
## look_<name>_street.png down the open street where a Riyadh match first puts you (towards the
## old town's walls and the sky), look_<name>_back.png the other way, look_<name>_lane.png into a
## lane, look_<name>_wall.png 6 m from a house's door wall (windows and door close up).

const VIEWS := {"riyadh": [["street", Vector3(-178.9, 0.0, -166.6), -133.0], ["back", Vector3(-178.9, 0.0, -166.6), 47.0],
	["lane", Vector3(-132.4, 0.1, -351.4), 0.0]]}

var _dir := ""
var _name := "now"


func _ready() -> void:
	var arg := String(GameState.cli.get("look-shots", "")).split(",")
	_dir = arg[0]
	if arg.size() > 1:
		_name = arg[1]
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	# The facades are drawn on worker threads after the match starts.
	await get_tree().create_timer(6.0).timeout
	var me: NetPlayer = r.local_player
	var yaw := [0.0]
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = yaw[0]
		return f
	var views: Array = VIEWS.get(r.map_name, []).duplicate()
	# Close up: 6 m in front of the second open house's door wall (windows, the door), facing it.
	var city := r.map as CityMap
	if city and city.entered.size() > 1:
		var poly: PackedVector2Array = city.entered[1]
		var i: int = city.entered_doors[1]
		var wa := poly[i]
		var wb := poly[(i + 1) % poly.size()]
		var wd := (wb - wa).normalized()
		var at := (wa + wb) * 0.5 + Vector2(wd.y, -wd.x) * 6.0
		var to := (wa + wb) * 0.5 - at
		views.append(["wall", Vector3(at.x, 0.1, at.y), rad_to_deg(atan2(-to.x, -to.y))])
	for v: Array in views:
		me.global_position = v[1]
		yaw[0] = deg_to_rad(v[2])
		# Frames drawn over 3 s standing there (vsync off for a true count: --disable-vsync).
		for i in 30:
			await get_tree().process_frame
		var f0 := Engine.get_frames_drawn()
		await get_tree().create_timer(3.0).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_dir.path_join("look_%s_%s.png" % [_name, v[0]]))
		print("LOOK %s %s: %.1f fps, graphics tier %d, %d draw calls, %d k triangles" % [_name, v[0], (Engine.get_frames_drawn() - f0) / 3.0, Settings.graphics,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000])
	print("LOOK %s done" % _name)
	get_tree().quit()
