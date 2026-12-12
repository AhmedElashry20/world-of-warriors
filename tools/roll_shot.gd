extends Node
## A landing roll seen from the side, at set times after touching down, for a look at the body
## through it: godot --path . -- --wow-host --wow-bots=0 --wow-roll-shots=<dir>
## roll_<ms>.png and roll_<ms>_body.png (cut round the body). The time since touching down is held
## by setting the body's landing and roll times back each frame.

const AT_MS := [60, 150, 250, 350, 450, 560, 650]

var _dir := ""
var _cam: Camera3D


func _ready() -> void:
	_dir = String(GameState.cli.get("roll-shots", ""))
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
	var me: NetPlayer = r.local_player
	me.set_third_person(true)
	me.global_position = Vector3(0, 0.1, 20)
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = PI
		return f
	_cam = Camera3D.new()
	_cam.fov = 40.0
	get_tree().current_scene.add_child(_cam)
	_cam.make_current()
	await get_tree().create_timer(1.5).timeout
	for ms: int in AT_MS:
		for i in 3:
			_hold(me, ms)
			_follow(me)
			await get_tree().process_frame
		_hold(me, ms)
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png(_dir.path_join("roll_%03d.png" % ms))
		var at := _cam.unproject_position(me.global_position + Vector3(0.0, 0.8, 0.0)) * Vector2(img.get_size()) / get_viewport().get_visible_rect().size
		var side := mini(img.get_height(), 420)
		var x := clampi(int(at.x) - side / 2, 0, img.get_width() - side)
		var y := clampi(int(at.y) - side / 2, 0, img.get_height() - side)
		img.get_region(Rect2i(x, y, side, side)).save_png(_dir.path_join("roll_%03d_body.png" % ms))
		var body: SoldierModel = me.get("_soldier")
		print("ROLL %d curl %s" % [ms, body.get("roll_curl")])
	print("ROLL DONE")
	get_tree().quit()


func _hold(me: NetPlayer, ms: int) -> void:
	me.set("_roll_at", Time.get_ticks_msec() - ms)
	me.set("_land_at", Time.get_ticks_msec() - ms)


func _follow(me: NetPlayer) -> void:
	var p := me.global_position
	_cam.global_position = Vector3(p.x - 3.6, p.y + 1.0, p.z)
	_cam.look_at(Vector3(p.x, p.y + 0.8, p.z))
