extends Node
## A jump while running, seen from behind (third person), for a look at the legs in the air:
##   godot --path . -- --wow-host --wow-bots=0 --wow-jump-shots=<dir>
## jump_run.png running on the ground, jump_air.png at the top of the jump; the legs' state printed.

var _dir := ""


func _ready() -> void:
	_dir = String(GameState.cli.get("jump-shots", ""))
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
		f.move = Vector2(0, -1)
		f.yaw = PI
		f.buttons = NetInput.SPRINT | (NetInput.JUMP if t[0] > 2.0 and t[0] < 2.1 else 0)
		return f
	await get_tree().create_timer(1.8).timeout
	await _shot("run", me)
	var top := 0.0
	while t[0] < 3.5:
		await get_tree().process_frame
		if not me.grounded and me.velocity.y < 0.3 and me.velocity.y > -0.3:
			break
	await _shot("air", me)
	print("JUMP DONE")
	get_tree().quit()


func _shot(name: String, me: NetPlayer) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_dir.path_join("jump_%s.png" % name))
	print("JUMP %s: grounded %s, air %.2f, speed %.1f" % [name, me.grounded, me._air, Vector2(me.velocity.x, me.velocity.z).length()])
