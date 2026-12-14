extends Node
## The drop as the player sees himself (from behind and above: NetPlayer._place_tpp_camera) in a
## combat operation: out of the plane, falling free, under the canopy:
##   godot --path . --resolution 1280x720 -- --wow-host --wow-bots=0 --wow-map=cairo --wow-match=op --wow-drop-shots=<dir>[,name]
## drop_<name>_aboard.png (the view aboard, in the hold), _opening and _open (the rear doors
## opening, then open with the jump light green), _run (running down the hold), _door_1 and _door_2 (0.35 and 0.9 s out of the door),
## drop_<name>_free_1.png and _free_2.png (1.5 and 3.5 s after leaving the plane, looking down a
## little), drop_<name>_chute.png (2 s under the canopy). The graphics tier is fixed for the run
## (--wow-gfx=N, medium by default).

var _dir := ""
var _name := "now"


func _ready() -> void:
	var arg := String(GameState.cli.get("drop-shots", "")).split(",")
	_dir = arg[0]
	if arg.size() > 1:
		_name = arg[1]
	DirAccess.make_dir_recursive_absolute(_dir)
	Settings.auto_graphics = false
	Settings.graphics = clampi(int(GameState.cli.get("gfx", Quality.MEDIUM)), 0, 3)
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null or r.get("tdm") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	var me: NetPlayer = r.local_player
	var jump := [false]
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = me.yaw
		if me.in_plane and not r.plane.is_empty():
			f.yaw = atan2(-(r.plane[1] as Vector3).x, -(r.plane[1] as Vector3).z)
			f.pitch = r.PLANE_LOOK_PITCH
			if jump[0]:
				f.buttons = NetInput.JUMP
		elif me.freefall:
			f.pitch = -0.5
		elif me.chute:
			f.pitch = -0.2
		return f
	# Into the match (the warm-up cut short), then out of the plane once it is over the area.
	var waited := 0.0
	while not me.in_plane and waited < 90.0:
		if r.tdm.phase == TdmMatch.Phase.WARMUP:
			r.tdm.clock = minf(r.tdm.clock, 0.5)
		await get_tree().process_frame
		waited += get_process_delta_time()
	print("DROP in the plane: %s after %.1f s" % [me.in_plane, waited])
	await get_tree().create_timer(3.0).timeout
	await _shot("aboard")
	# The rear doors opening on the way in (Range.plane_door), then open with the jump light green.
	while r.plane_door() < 0.45:
		await get_tree().process_frame
	await _shot("opening")
	while r.plane_seconds() < 1.5:
		await get_tree().process_frame
	await _shot("open")
	jump[0] = true
	waited = 0.0
	while me.in_plane and me.plane_run < NetPlayer.PLANE_RUN * 0.55 and waited < 20.0:
		await get_tree().process_frame
		waited += get_process_delta_time()
	if me.in_plane:
		await _shot("run")
	waited = 0.0
	while not me.freefall and waited < 20.0:
		await get_tree().process_frame
		waited += get_process_delta_time()
	jump[0] = false
	print("DROP falling free: %s" % me.freefall)
	# The jump out of the door (NetPlayer.EXIT_SHOW): stepping off, then tipping into the dive.
	await get_tree().create_timer(0.35).timeout
	await _shot("door_1")
	await get_tree().create_timer(0.55).timeout
	await _shot("door_2")
	await get_tree().create_timer(0.6).timeout
	await _shot("free_1")
	await get_tree().create_timer(2.0).timeout
	await _shot("free_2")
	waited = 0.0
	while not me.chute and waited < 60.0:
		await get_tree().process_frame
		waited += get_process_delta_time()
	print("DROP under the canopy: %s after %.1f s more" % [me.chute, waited])
	await get_tree().create_timer(2.0).timeout
	await _shot("chute")
	# Down to the ground: a picture 1.5 m over it (the flare), and the speeds at touchdown.
	var last := me.velocity
	var flared := false
	waited = 0.0
	while me.chute and waited < 90.0:
		last = me.velocity
		if not flared and me.height_over_ground() < 1.5:
			flared = true
			print("DROP 1.5 m over the ground: %.2f m/s down, %.2f m/s across" % [-me.velocity.y, Vector2(me.velocity.x, me.velocity.z).length()])
			await _shot("flare")
		await get_tree().process_frame
		waited += get_process_delta_time()
	print("DROP touchdown: %.2f m/s down, %.2f m/s across (landed: %s)" % [-last.y, Vector2(last.x, last.z).length(), not me.chute])
	await _shot("landed")
	print("DROP DONE")
	# (--wow-drop-cost: then what each kind of thing costs the renderer where it landed, as
	# tools/draw_cost.gd's "here", which quits.)
	if GameState.cli.has("drop-cost"):
		GameState.cli["draw-cost"] = "here"
		GameState.cli["cost-after"] = 1.0
		add_child(load("res://tools/draw_cost.gd").new())
		return
	get_tree().quit()


func _shot(what: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_dir.path_join("drop_%s_%s.png" % [_name, what]))
	print("DROP shot %s: %d draw calls, %dk primitives, %d objects, video memory %d MB, static memory %d MB" % [what,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576,
		int(Performance.get_monitor(Performance.MEMORY_STATIC)) / 1048576])
	# (How far the others are: soldiers are most of what a crowded view draws.)
	var cam := get_viewport().get_camera_3d()
	if cam:
		var bands := [0, 0, 0, 0, 0]
		for n in get_tree().current_scene.find_children("*", "NetPlayer", true, false):
			var d := cam.global_position.distance_to((n as Node3D).global_position)
			bands[0 if d < 50.0 else 1 if d < 150.0 else 2 if d < 300.0 else 3 if d < 600.0 else 4] += 1
		print("DROP others %s: under 50 m %d, 50-150 %d, 150-300 %d, 300-600 %d, beyond %d" % ([what] + bands))
