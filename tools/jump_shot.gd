extends Node
## A jump while running, seen from behind (third person), for a look at the legs in the air:
##   godot --path . -- --wow-host --wow-bots=0 --wow-jump-shots=<dir> [--wow-jump-side] [--wow-jump-stand]
## jump_run.png running on the ground, jump_air.png at the top of the jump; the legs' state printed.
## Also the whole jump in steps (jump_seq_0_rise.png ...: rising, the top, coming down, touching
## down and after) for a strip. `--wow-jump-side`: seen from the side by a camera of its own at the
## body's height (the legs plain to see); `--wow-jump-stand`: a jump on the spot.

var _dir := ""
var _side := false
var _stand := false
var _cam: Camera3D


func _ready() -> void:
	_dir = String(GameState.cli.get("jump-shots", ""))
	_side = GameState.cli.has("jump-side")
	_stand = GameState.cli.has("jump-stand")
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
	var t := [0.0]
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		t[0] += 1.0 / 60.0
		f.move = Vector2.ZERO if _stand else Vector2(0, -1)
		f.yaw = PI
		f.buttons = (0 if _stand else NetInput.SPRINT) | (NetInput.JUMP if t[0] > 2.0 and t[0] < 2.25 else 0)
		return f
	if _side:
		_cam = Camera3D.new()
		_cam.fov = 40.0
		get_tree().current_scene.add_child(_cam)
		_cam.make_current()
	await get_tree().create_timer(1.8).timeout
	await _shot("run", me)
	# The jump in steps: each when it gets there.
	var seq := 0
	var was_grounded := true
	var left_at := -1.0
	var down_at := -1.0
	var wants := ["rise", "top", "fall", "touch", "land1", "land2", "land3"]
	while t[0] < 8.0 and seq < wants.size():
		await get_tree().process_frame
		_follow(me)
		var vy := me.velocity.y
		if was_grounded and not me.grounded:
			left_at = t[0]
		if not was_grounded and me.grounded and left_at > 0.0:
			down_at = t[0]
		was_grounded = me.grounded
		var want: String = wants[seq]
		var take := false
		match want:
			"rise": take = left_at > 0.0 and not me.grounded and vy > 1.0 and t[0] - left_at > 0.05
			"top": take = left_at > 0.0 and not me.grounded and vy < 0.6
			"fall": take = left_at > 0.0 and not me.grounded and vy < -1.8
			"touch": take = down_at > 0.0 and t[0] - down_at >= 0.04
			"land1": take = down_at > 0.0 and t[0] - down_at >= 0.14
			"land2": take = down_at > 0.0 and t[0] - down_at >= 0.26
			"land3": take = down_at > 0.0 and t[0] - down_at >= 0.45
		if take:
			if want == "top":
				await _shot("air", me)
			await _shot("seq_%d_%s" % [seq, want], me)
			seq += 1
	print("JUMP DONE")
	get_tree().quit()


func _follow(me: NetPlayer) -> void:
	if _cam:
		var p := me.global_position
		_cam.global_position = Vector3(p.x - 3.6, p.y + 1.0, p.z)
		_cam.look_at(Vector3(p.x, p.y + 0.85, p.z))


func _shot(name: String, me: NetPlayer) -> void:
	_follow(me)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(_dir.path_join("jump_%s.png" % name))
	# Cut round the body too (jump_<name>_body.png), wherever the camera has it.
	var cam := get_viewport().get_camera_3d()
	if cam:
		# (The picture is at the window's size, the camera's points at the viewport's.)
		var at := cam.unproject_position(me.global_position + Vector3(0.0, 0.9, 0.0)) * Vector2(img.get_size()) / get_viewport().get_visible_rect().size
		var side := mini(img.get_height(), 420)
		var x := clampi(int(at.x) - side / 2, 0, img.get_width() - side)
		var y := clampi(int(at.y) - side / 2, 0, img.get_height() - side)
		img.get_region(Rect2i(x, y, side, side)).save_png(_dir.path_join("jump_%s_body.png" % name))
	var body: SoldierModel = me.get("_soldier")
	print("JUMP %s: grounded %s, air %.2f, vy %.2f, speed %.1f, land %.2f x %.2f" % [name, me.grounded, me._air, me.velocity.y, Vector2(me.velocity.x, me.velocity.z).length(), body.land_time if body else -1.0, body.land_weight if body else 0.0])
