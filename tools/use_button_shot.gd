extends Node
## The use button as PUBG's (shown only at something to use), for a look:
##   godot --path . -- --wow-host --wow-bots=0 --wow-touch --wow-use-shots=<dir>
## use_none.png in the open, use_pickup.png with a rifle at the feet, use_car.png by the range's
## car; the context printed each time.

var _dir := ""


func _ready() -> void:
	_dir = String(GameState.cli.get("use-shots", ""))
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
	r.input_source = func() -> NetInput: return NetInput.new()
	var open := Vector3(0, 0.1, 14)
	me.global_position = open
	await _shot("none", r)
	r._drop_pickup(0, 30, 60, open + Vector3(0.6, 0, -0.6))
	await _shot("pickup", r)
	for pid: int in r._pickups.keys():
		r._remove_pickup(pid)
	if not r.vehicles.is_empty():
		var car: Node3D = r.vehicles.values()[0]
		me.global_position = car.global_position + car.global_transform.basis.x * 2.2 + Vector3(0, 0.1, 0)
		await _shot("car", r)
	print("USE DONE")
	get_tree().quit()


func _shot(name: String, r: Node) -> void:
	for i in 20:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_dir.path_join("use_%s.png" % name))
	print("USE %s: context '%s', button shown %s" % [name, r.use_context(), r.touch._shows("use") if r.touch else "no touch"])
