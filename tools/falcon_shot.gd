extends Node
## The falcon's before/after picture (docs/IDEAS.md 1), the same views every time:
##   godot --path . --resolution 1280x720 -- --wow-host --wow-bots=4 --wow-map=riyadh --wow-falcon-shots=<dir>[,name]
## falcon_<name>_before.png: on Riyadh's first street looking up at the sky 28 m over an enemy 30 m
## down it; falcon_<name>_after.png: the same view, X pressed at the enemy's feet, once the falcon
## circles there (the minimap has the ground it watches and the enemy it saw). Prints the
## bird's place on the screen (FALCON ... px) for a close-up crop.

const AT := Vector3(-178.9, 0.0, -166.6)
const YAW := -133.0

var _dir := ""
var _name := "now"


func _ready() -> void:
	var arg := String(GameState.cli.get("falcon-shots", "")).split(",")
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
	await get_tree().create_timer(6.0).timeout
	var me: NetPlayer = r.local_player
	var look := [deg_to_rad(YAW), 0.55, 0]
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = look[0]
		f.pitch = look[1]
		if look[2] > 0:
			f.buttons |= NetInput.FALCON
			look[2] -= 1
		return f
	me.global_position = AT
	var ahead := Basis(Vector3.UP, deg_to_rad(YAW)) * Vector3(0.0, 0.0, -30.0)
	var spot := AT + ahead
	var sky := func() -> void:
		var u := (spot + Vector3(0.0, FalconSim.HEIGHT, 0.0) - me.eye_position()).normalized()
		look[0] = atan2(-u.x, -u.z)
		look[1] = asin(u.y)
	sky.call()
	# An enemy bot, held on the open street 30 m ahead.
	var enemy: NetPlayer = null
	for id: int in r._bots:
		var body: NetPlayer = r._bots[id].body
		if body.alive and (r.tdm == null or r.tdm.enemies(id, me.peer_id)):
			enemy = body
			break
	var hold := func() -> void:
		# (Kept whole: shot dead by a bot, the player came back elsewhere and the view with him.)
		me.hp = me.MAX_HP
		if enemy:
			enemy.global_position = spot
			enemy.velocity = Vector3.ZERO
	get_tree().physics_frame.connect(hold)
	await _shot("before", r)
	# X at the enemy's feet.
	var eye := me.eye_position()
	var d := (spot - eye).normalized()
	look[0] = atan2(-d.x, -d.z)
	look[1] = asin(d.y)
	await get_tree().create_timer(0.4).timeout
	look[2] = 2
	var bird: FalconSim = null
	for i in 120:
		await get_tree().physics_frame
		if not r.falcons.is_empty():
			bird = r.falcons.values()[0]
			break
	print("FALCON released: %s" % (bird != null))
	if bird == null:
		get_tree().quit(1)
		return
	# The same view as before, once it circles there.
	await get_tree().create_timer(0.3).timeout
	sky.call()
	while bird.t < bird.out_time() + 2.5:
		await get_tree().physics_frame
	var cam := get_viewport().get_camera_3d()
	await _shot("after", r)
	var px := cam.unproject_position(bird.position_at(bird.t))
	print("FALCON on screen at %s px, %.1f m off, %d reports, enemy seen %s" % [px.round(), cam.global_position.distance_to(bird.position_at(bird.t)), r.falcon_reports, not r.falcon_marks.is_empty()])
	get_tree().physics_frame.disconnect(hold)
	get_tree().quit()


func _shot(which: String, _r: Node) -> void:
	for i in 20:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_dir.path_join("falcon_%s_%s.png" % [_name, which]))
	print("FALCON shot %s" % which)
