extends Node
## The third-person camera looking up (the owner's phone, Oct 31: looking up, the view sank to the
## ground and the ground showed oddly):
##   godot --path . -- --wow-host --wow-bots=0 --wow-map=abudhabi --wow-look-up-shots=<dir>
## look_up_<deg>.png at 0, 30, 55 and 75 degrees up, each with the camera's height over the feet
## and its distance from the eyes printed.

var _dir := ""


func _ready() -> void:
	_dir = String(GameState.cli.get("look-up-shots", ""))
	DirAccess.make_dir_recursive_absolute(_dir)
	_run.call_deferred()


func _run() -> void:
	var r: Node = null
	while r == null or r.get("local_player") == null:
		await get_tree().process_frame
		var cur := get_tree().current_scene
		r = cur if cur and cur.has_method("ping_ms") else null
	for i in 90:
		await get_tree().process_frame
	var me: NetPlayer = r.local_player
	me.set_third_person(true)
	var look := [0.0]
	var yaw := me.yaw
	r.input_source = func() -> NetInput:
		var f := NetInput.new()
		f.yaw = yaw
		f.pitch = look[0]
		return f
	for deg in [0, 30, 55, 75]:
		look[0] = deg_to_rad(deg)
		for i in 40:
			await get_tree().process_frame
		var cam := get_viewport().get_camera_3d()
		var eye := me.global_position + Vector3(0, me.eye_height(), 0)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_dir.path_join("look_up_%d.png" % deg))
		print("LOOKUP %d deg: camera %.2f m over the feet, %.2f m from the eyes" % [deg, cam.global_position.y - me.global_position.y, cam.global_position.distance_to(eye)])
	get_tree().quit()
